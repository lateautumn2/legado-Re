import 'package:design_system/design_system.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:material_ui/material_ui.dart';

class FloatingTtsBar extends StatefulWidget {
  const FloatingTtsBar({
    super.key,
    required this.bookTitle,
    required this.onClose,
    this.engineKind = TtsEngineKind.systemTts,
  });

  final String bookTitle;
  final VoidCallback onClose;
  final TtsEngineKind engineKind;

  @override
  State<FloatingTtsBar> createState() => _FloatingTtsBarState();
}

class _FloatingTtsBarState extends State<FloatingTtsBar> {
  bool _playing = true;
  double _rate = 1.0;

  void _cycleRate() {
    setState(() {
      if (_rate < 1.25) {
        _rate = 1.25;
      } else if (_rate < 1.5) {
        _rate = 1.5;
      } else {
        _rate = 1.0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return FloatingCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 18,
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () => setState(() => _playing = !_playing),
            icon: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: tokens.accent,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  widget.bookTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  widget.engineKind == TtsEngineKind.systemTts
                      ? '系统 TTS 朗读中'
                      : 'HTTP TTS 朗读中',
                  style: TextStyle(color: tokens.inkMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          MinimalPill(
            label: '${_rate}x',
            onTap: _cycleRate,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: widget.onClose,
            icon: Icon(Icons.close_rounded, size: 18, color: tokens.inkMuted),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
