import 'dart:convert';
import 'dart:io';

/// `major.YY.MMDDNN`: date and daily sequence are never reset for a new major.
class ReleaseVersion {
  ReleaseVersion._(this.major, this.year, this.month, this.day, this.sequence);

  factory ReleaseVersion.parseTag(String tag) {
    final match = RegExp(
      r'^([1-9]\d{0,4})\.(\d{2})\.(\d{2})(\d{2})(\d{2})$',
    ).firstMatch(tag);
    if (match == null || match.end != tag.length) {
      throw FormatException(
        'Tag must be major.YY.MMDDNN (e.g. 3.26.121101).',
        tag,
      );
    }
    final [major, year, month, day, sequence] = [
      for (var group = 1; group <= 5; group++) int.parse(match[group]!),
    ];
    final date = DateTime.utc(2000 + year, month, day);
    if (major > 65535 ||
        date.year != 2000 + year ||
        date.month != month ||
        date.day != day ||
        sequence < 1) {
      throw FormatException('Invalid release date, major or sequence.', tag);
    }
    return ReleaseVersion._(major, year, month, day, sequence);
  }

  final int major, year, month, day, sequence;
  static String _two(int value) => value.toString().padLeft(2, '0');

  String get _dateSequence => '${_two(month)}${_two(day)}${_two(sequence)}';
  String get tag => '$major.${_two(year)}.$_dateSequence';
  String get pubspecName => '$major.$year.${int.parse(_dateSequence)}';
  int get androidCode => int.parse('${_two(year)}$_dateSequence');
  String get iosBuild => '${year * 100 + month}.$day.$sequence';
  String get pubspecVersion => '$pubspecName+$androidCode';

  factory ReleaseVersion.fromPubspec(String yaml) {
    final match = RegExp(
      r'^version:[^\S\r\n]*([1-9]\d{0,4})\.(\d{1,2})\.(\d{1,6})\+\d+(?:[ \t]*(?:#[^\r\n]*)?)\r?$',
      multiLine: true,
    ).firstMatch(yaml);
    if (match == null) {
      throw const FormatException('Missing release pubspec version.');
    }
    final version = ReleaseVersion.parseTag(
      '${match[1]}.${match[2]!.padLeft(2, '0')}.${match[3]!.padLeft(6, '0')}',
    );
    version.verifyPubspec(yaml);
    return version;
  }

  void verifyPubspec(String yaml) {
    final version = RegExp(
      r'^version:\s*([^\r\n#]+)',
      multiLine: true,
    ).firstMatch(yaml)?.group(1)?.trim();
    if (version != pubspecVersion) {
      throw FormatException(
        'Tag $tag requires pubspec version: $pubspecVersion. Found: $version',
      );
    }
  }

  String buildNumberFor(String target) =>
      target == 'ipa' || target == 'ios' ? iosBuild : androidCode.toString();

  Map<String, Object> get metadata => {
    'versionName': tag,
    'androidCode': androidCode,
    'iosBuild': iosBuild,
  };
}

const _targets = {'apk', 'apk-arm64', 'appbundle', 'ipa', 'ios', 'windows'};

List<String> flutterBuildArguments(
  ReleaseVersion version,
  String target, {
  bool debug = false,
  String? exportOptionsPlist,
}) => [
  'build',
  target == 'apk-arm64' ? 'apk' : target,
  if (debug) '--debug' else '--release',
  if (target == 'apk-arm64') ...[
    '--target-platform=android-arm64',
    '--split-per-abi',
  ],
  if (target == 'ios') '--no-codesign',
  if (target == 'ipa' && exportOptionsPlist != null)
    '--export-options-plist=$exportOptionsPlist',
  '--build-name=${version.tag}',
  '--build-number=${version.buildNumberFor(target)}',
];

Future<void> main(List<String> args) async {
  final inspect =
      args.length == 2 && (args[0] == 'verify' || args[0] == 'metadata');
  final build =
      args.length >= 3 &&
      args.length <= 4 &&
      args[0] == 'build' &&
      _targets.contains(args[1]) &&
      (args.length == 3 ||
          ((args[1] == 'apk' || args[1] == 'apk-arm64') &&
              args[3] == '--debug'));
  final currentTag = args.length == 1 && args[0] == 'current-tag';
  if (!inspect && !build && !currentTag) {
    stderr.writeln(
      'Usage: dart client/tool/release.dart <verify|metadata> <tag>\n'
      '       dart client/tool/release.dart current-tag\n'
      '       dart client/tool/release.dart build <apk|apk-arm64|appbundle|ipa|ios|windows> <tag> [--debug for APK]',
    );
    exitCode = 64;
    return;
  }
  try {
    final client = File.fromUri(Platform.script).parent.parent;
    final app = client.uri.resolve('apps/reader_app/');
    final pubspec = await File.fromUri(
      app.resolve('pubspec.yaml'),
    ).readAsString();
    if (currentTag) {
      stdout.writeln(ReleaseVersion.fromPubspec(pubspec).tag);
      return;
    }
    final version = ReleaseVersion.parseTag(args[inspect ? 1 : 2]);
    version.verifyPubspec(pubspec);
    if (args[0] == 'metadata') {
      stdout.writeln(jsonEncode(version.metadata));
      return;
    }
    stdout.writeln(
      '${version.tag}: Android ${version.androidCode}, iOS ${version.iosBuild}',
    );
    if (!build) return;
    final target = args[1];
    final sdkBin = Platform.environment['READING_RE_FLUTTER_BIN'];
    final exportOptionsPath =
        Platform.environment['READING_RE_IOS_EXPORT_OPTIONS_PLIST'];
    final flutter = Platform.isWindows ? 'flutter.bat' : 'flutter';
    final command = sdkBin == null
        ? flutter
        : '${Directory(sdkBin).absolute.path}${Platform.pathSeparator}$flutter';
    final process = await Process.start(
      command,
      flutterBuildArguments(
        version,
        target,
        debug: args.length == 4,
        exportOptionsPlist: exportOptionsPath,
      ),
      workingDirectory: Directory.fromUri(app).path,
      runInShell: Platform.isWindows,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await process.exitCode;
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 65;
  } on IOException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
