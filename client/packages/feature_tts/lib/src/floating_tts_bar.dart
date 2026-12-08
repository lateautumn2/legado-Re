import 'dart:async';
import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:feature_tts/src/system_tts_engine.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:material_ui/material_ui.dart';

class _TtsSegment {
  const _TtsSegment({
    required this.text,
    required this.startOffset,
    required this.endOffset,
  });

  final String text;
  final int startOffset;
  final int endOffset;
}

class FloatingTtsBar extends StatefulWidget {
  const FloatingTtsBar({
    super.key,
    required this.bookTitle,
    required this.onClose,
    this.chapterTitle = '',
    this.chapterText = '',
    this.initialStartText,
    this.initialCharOffset,
    this.onPlayingChanged,
    this.engine,
    this.engineKind = TtsEngineKind.systemTts,
    this.onChapterFinished,
  });

  final String bookTitle;
  final VoidCallback onClose;
  final String chapterTitle;
  final String chapterText;
  final String? initialStartText;
  final int? initialCharOffset;
  final ValueChanged<bool>? onPlayingChanged;
  final TtsEnginePort? engine;
  final TtsEngineKind engineKind;
  final VoidCallback? onChapterFinished;

  @override
  State<FloatingTtsBar> createState() => _FloatingTtsBarState();
}

class _FloatingTtsBarState extends State<FloatingTtsBar> {
  static const List<double> _rates = <double>[0.8, 1.0, 1.2, 1.5, 1.8, 2.0];

  TtsEnginePort? _ownedEngine;
  late TtsEnginePort _activeEngine;
  List<_TtsSegment> _segments = const <_TtsSegment>[];
  int _segmentIndex = 0;
  bool _playing = true;
  double _rate = 1.0;

  @override
  void initState() {
    super.initState();
    _initEngine();
    _rebuildSegments();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onPlayingChanged?.call(_playing && _segments.isNotEmpty);
      }
    });
    if (_segments.isNotEmpty) {
      unawaited(_speakCurrentSegment());
    }
  }

  void _initEngine() {
    if (widget.engine != null) {
      _activeEngine = widget.engine!;
    } else {
      _ownedEngine = SystemTtsEngine();
      _activeEngine = _ownedEngine!;
    }
    _activeEngine.setCompletionHandler(_handleSegmentCompleted);
  }

  void _notifyPlaying(bool playing) {
    widget.onPlayingChanged?.call(playing);
  }

  void _rebuildSegments() {
    final cleaned = widget.chapterText
        .replaceAll(RegExp(r'\[IMG:[^\]]+\]'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      final title = widget.chapterTitle.trim();
      _segments = title.isEmpty
          ? const <_TtsSegment>[]
          : <_TtsSegment>[
              _TtsSegment(text: title, startOffset: 0, endOffset: title.length),
            ];
      _segmentIndex = 0;
      return;
    }

    final splitter = RegExp(r'[\r\n。！？；;]+');
    final list = <_TtsSegment>[];
    var cursor = 0;
    for (final match in splitter.allMatches(cleaned)) {
      if (match.start > cursor) {
        final raw = cleaned.substring(cursor, match.start);
        final t = raw.trim();
        if (t.isNotEmpty) {
          list.add(
            _TtsSegment(
              text: t,
              startOffset: cursor,
              endOffset: match.start,
            ),
          );
        }
      }
      cursor = match.end;
    }
    if (cursor < cleaned.length) {
      final t = cleaned.substring(cursor).trim();
      if (t.isNotEmpty) {
        list.add(
          _TtsSegment(
            text: t,
            startOffset: cursor,
            endOffset: cleaned.length,
          ),
        );
      }
    }

    _segments = list.isEmpty
        ? <_TtsSegment>[
            _TtsSegment(
              text: cleaned,
              startOffset: 0,
              endOffset: cleaned.length,
            ),
          ]
        : list;
    _segmentIndex = _resolveInitialSegmentIndex();
  }

  int _resolveInitialSegmentIndex() {
    if (_segments.isEmpty) {
      return 0;
    }
    final targetOffset = widget.initialCharOffset;
    final rawStartText = widget.initialStartText
        ?.replaceAll('\u3000', '')
        .trim();

    if (rawStartText != null && rawStartText.isNotEmpty) {
      // Take the first meaningful clause so selections spanning sentences still match.
      final firstClause = rawStartText
          .split(RegExp(r'[\r\n。！？；;]+'))
          .map((s) => s.trim())
          .firstWhere((s) => s.isNotEmpty, orElse: () => rawStartText);

      final matches = <int>[];
      for (var i = 0; i < _segments.length; i++) {
        final segClean = _segments[i].text.replaceAll('\u3000', '');
        if (segClean.contains(firstClause) ||
            firstClause.contains(segClean)) {
          matches.add(i);
        }
      }
      if (matches.isNotEmpty) {
        if (targetOffset == null || matches.length == 1) {
          return matches.first;
        }
        var bestIdx = matches.first;
        var bestDist = 1 << 30;
        for (final m in matches) {
          final dist = (_segments[m].startOffset - targetOffset).abs();
          if (dist < bestDist) {
            bestDist = dist;
            bestIdx = m;
          }
        }
        return bestIdx;
      }
    }

    if (targetOffset != null && targetOffset >= 0) {
      var bestIdx = 0;
      var bestDist = 1 << 30;
      for (var i = 0; i < _segments.length; i++) {
        final seg = _segments[i];
        if (targetOffset >= seg.startOffset && targetOffset <= seg.endOffset) {
          return i;
        }
        final dist = math.min(
          (targetOffset - seg.startOffset).abs(),
          (targetOffset - seg.endOffset).abs(),
        );
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = i;
        }
      }
      return bestIdx;
    }

    return 0;
  }

  @override
  void didUpdateWidget(covariant FloatingTtsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.engine != widget.engine) {
      oldWidget.engine?.setCompletionHandler(null);
      _initEngine();
    }
    final textChanged = oldWidget.chapterText != widget.chapterText ||
        oldWidget.chapterTitle != widget.chapterTitle;
    final anchorChanged = oldWidget.initialStartText != widget.initialStartText ||
        oldWidget.initialCharOffset != widget.initialCharOffset;
    if (textChanged || anchorChanged) {
      _rebuildSegments();
      if (anchorChanged &&
          (widget.initialStartText != null ||
              widget.initialCharOffset != null)) {
        _playing = true;
      }
      _notifyPlaying(_playing && _segments.isNotEmpty);
      if (_playing && _segments.isNotEmpty) {
        unawaited(_activeEngine.stop().then((_) => _speakCurrentSegment()));
      }
    }
  }

  void _handleSegmentCompleted() {
    if (!mounted || !_playing) {
      return;
    }
    if (_segmentIndex + 1 < _segments.length) {
      setState(() => _segmentIndex++);
      unawaited(_speakCurrentSegment());
      return;
    }
    if (widget.onChapterFinished != null) {
      widget.onChapterFinished!();
    } else {
      setState(() => _playing = false);
      _notifyPlaying(false);
    }
  }

  Future<void> _speakCurrentSegment() async {
    if (_segments.isEmpty) {
      return;
    }
    final safeIdx = _segmentIndex.clamp(0, _segments.length - 1);
    await _activeEngine.speak(_segments[safeIdx].text, rate: _rate);
  }

  Future<void> _togglePlayPause() async {
    if (_playing) {
      setState(() => _playing = false);
      _notifyPlaying(false);
      await _activeEngine.pause();
    } else {
      setState(() => _playing = true);
      _notifyPlaying(_segments.isNotEmpty);
      await _speakCurrentSegment();
    }
  }

  Future<void> _stepSegment(int delta) async {
    if (_segments.isEmpty) {
      return;
    }
    final next = (_segmentIndex + delta).clamp(0, _segments.length - 1);
    setState(() {
      _segmentIndex = next;
      _playing = true;
    });
    _notifyPlaying(true);
    await _activeEngine.stop();
    await _speakCurrentSegment();
  }

  void _cycleRate() {
    final idx = _rates.indexOf(_rate);
    final nextRate = _rates[(idx + 1) % _rates.length];
    setState(() => _rate = nextRate);
    if (_playing) {
      unawaited(_activeEngine.stop().then((_) => _speakCurrentSegment()));
    }
  }

  Future<void> _close() async {
    _activeEngine.setCompletionHandler(null);
    await _activeEngine.stop();
    _notifyPlaying(false);
    widget.onClose();
  }

  @override
  void dispose() {
    _activeEngine.setCompletionHandler(null);
    unawaited(_activeEngine.stop());
    if (_ownedEngine != null) {
      unawaited(_ownedEngine!.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final kind = widget.engine?.kind ?? widget.engineKind;
    final statusLabel = _segments.isEmpty
        ? '暂无可朗读文本'
        : '${kind == TtsEngineKind.systemTts ? '系统 TTS' : 'HTTP TTS'} - 第 ${_segmentIndex + 1} / ${_segments.length} 段';

    return FloatingCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderRadius: 18,
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: '上一段',
            onPressed:
                _segments.isEmpty ? null : () => unawaited(_stepSegment(-1)),
            icon: Icon(
              Icons.skip_previous_rounded,
              size: 18,
              color: tokens.inkSecondary,
            ),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: _playing ? '暂停朗读' : '继续朗读',
            onPressed: () => unawaited(_togglePlayPause()),
            icon: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: tokens.accent,
            ),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: '下一段',
            onPressed:
                _segments.isEmpty ? null : () => unawaited(_stepSegment(1)),
            icon: Icon(
              Icons.skip_next_rounded,
              size: 18,
              color: tokens.inkSecondary,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  widget.chapterTitle.isNotEmpty
                      ? '${widget.bookTitle} - ${widget.chapterTitle}'
                      : widget.bookTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.inkMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          MinimalPill(
            label: '${_rate}x',
            onTap: _cycleRate,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '关闭听书',
            onPressed: () => unawaited(_close()),
            icon: Icon(Icons.close_rounded, size: 18, color: tokens.inkMuted),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
