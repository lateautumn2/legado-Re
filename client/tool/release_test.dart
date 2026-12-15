import 'dart:io';

import 'package:test/test.dart';

import 'release.dart';

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void rejects(void Function() body, String message) {
  try {
    body();
  } on FormatException {
    return;
  }
  throw StateError(message);
}

File _locateGradleProperties() {
  final candidates = <File>[
    File.fromUri(
      Platform.script.resolve('../apps/reader_app/android/gradle.properties'),
    ),
    File('${Directory.current.path}/apps/reader_app/android/gradle.properties'),
    File(
      '${Directory.current.path}/client/apps/reader_app/android/gradle.properties',
    ),
  ];
  for (final candidate in candidates) {
    if (candidate.existsSync()) {
      return candidate;
    }
  }
  throw FileSystemException(
    'Unable to locate apps/reader_app/android/gradle.properties from '
    '${Directory.current.path} or ${Platform.script}',
  );
}

void main() {
  test('Reading Re release validation', () {
    final version = ReleaseVersion.parseTag('3.26.121101');
  check(version.pubspecVersion == '3.26.121101+26121101', 'pubspec metadata');
  check(version.androidCode == 26121101, 'Android chronological code');
  check(version.iosBuild == '2612.11.1', 'iOS build component widths');
  version.verifyPubspec('name: reader_app\nversion: 3.26.121101+26121101\n');
  rejects(
    () => version.verifyPubspec('version: 3.26.121102+26121101\n'),
    'Reject tag and metadata disagreement',
  );
  final january = ReleaseVersion.parseTag('3.27.010101');
  check(january.tag == '3.27.010101', 'Preserve leading month zero in tag');
  check(january.pubspecVersion == '3.27.10101+27010101', 'Canonical pubspec');
  check(
    january.androidCode > version.androidCode,
    'Increasing across new year',
  );
  check(
    ReleaseVersion.parseTag('4.26.121102').androidCode > version.androidCode,
    'Increasing across same-day major bump',
  );
  for (final bad in [
    'v3.26.121101',
    '3.26.121100',
    '3.26.023001',
    '3.26.130101',
    '3.26.10101',
    '99999.26.121101',
    '3.26.121101\n',
  ]) {
    rejects(() => ReleaseVersion.parseTag(bad), 'Reject invalid tag: $bad');
  }
  check(
    ReleaseVersion.parseTag('3.28.022901').androidCode == 28022901,
    'Valid leap date',
  );
  check(
    ReleaseVersion.fromPubspec(
          'version: 3.27.10101+27010101 # January\n',
        ).tag ==
        january.tag,
    'Branch validation restores the January tag from canonical metadata',
  );
  rejects(
    () => ReleaseVersion.fromPubspec('version: 3.27.10101+27010102\n'),
    'Branch verification rejects mismatched Android metadata',
  );
  final android = flutterBuildArguments(version, 'apk-arm64');
  check(
    android.join(' ') ==
        'build apk --release --target-platform=android-arm64 --split-per-abi '
            '--build-name=3.26.121101 --build-number=26121101',
    'ARM64 split release targets one ABI with the chronological manifest code',
  );
  final gradleProperties = _locateGradleProperties().readAsStringSync();
  check(
    gradleProperties
        .split(RegExp(r'\r?\n'))
        .contains('force-version-code-ignoring-abi=true'),
    'Gradle must not add an ABI-specific version offset',
  );
  check(
    flutterBuildArguments(version, 'ios').contains('--no-codesign') &&
        flutterBuildArguments(
          version,
          'ios',
        ).contains('--build-number=2612.11.1'),
    'Branch iOS uses a correctly versioned unsigned device build',
  );
  check(
    flutterBuildArguments(
      version,
      'ipa',
      exportOptionsPlist: '/tmp/export.plist',
    ).contains('--export-options-plist=/tmp/export.plist'),
    'Release export forwards explicit signing configuration',
  );
  check(
    flutterBuildArguments(version, 'windows').join(' ') ==
        'build windows --release --build-name=3.26.121101 '
            '--build-number=26121101',
    'Windows release uses the same human-readable tag',
  );
    stdout.writeln('Reading Re release validation passed.');
  });
}
