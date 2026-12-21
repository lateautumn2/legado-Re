import 'package:material_ui/material_ui.dart';

final RegExp _asciiRunPattern = RegExp(r'^[\x20-\x7e]+$');

/// Splits [title] into single CJK characters and grouped Latin/ASCII runs so
/// English words rotate cleanly on narrow vertical book spines.
List<String> archiveSpineRuns(String title) {
  final runs = <String>[];
  final latin = StringBuffer();

  void flush() {
    final value = latin.toString().trim();
    if (value.isNotEmpty) {
      runs.add(value);
    }
    latin.clear();
  }

  for (final glyph in title.characters) {
    if (_asciiRunPattern.hasMatch(glyph)) {
      latin.write(glyph);
    } else {
      flush();
      if (glyph.trim().isNotEmpty) {
        runs.add(glyph);
      }
    }
  }
  flush();
  return runs;
}

class ArchiveSpineTitle extends StatelessWidget {
  const ArchiveSpineTitle(
    this.title, {
    super.key,
    required this.color,
    this.maxRuns = 8,
  });

  final String title;
  final Color color;
  final int maxRuns;

  @override
  Widget build(BuildContext context) {
    final runs = archiveSpineRuns(title);
    final style = TextStyle(
      fontSize: 9.2,
      height: 1.08,
      fontWeight: FontWeight.w600,
      color: color,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final run in runs.take(maxRuns))
            _asciiRunPattern.hasMatch(run)
                ? RotatedBox(
                    quarterTurns: 1,
                    child: Text(
                      run.characters.length > 22
                          ? '${run.characters.take(21)}…'
                          : run,
                      maxLines: 1,
                      style: style,
                    ),
                  )
                : Text(
                    run,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
          if (runs.length > maxRuns)
            Text(
              '…',
              style: style,
            ),
        ],
      ),
    );
  }
}
