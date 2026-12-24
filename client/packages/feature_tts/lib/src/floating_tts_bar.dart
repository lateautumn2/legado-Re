import 'dart:async';
import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:feature_tts/src/system_tts_engine.dart';
import 'package:feature_tts/src/tts_audio_helpers.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:flutter/foundation.dart' show listEquals;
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
    this.initialRate = 1.0,
    this.onRateChanged,
    this.onOpenTtsSettings,
    this.onPlayingChanged,
    this.pageBreaks = const <int>[],
    this.onSpeechOffset,
    this.engine,
    this.engineKind = TtsEngineKind.systemTts,
    this.onChapterFinished,
    this.cacheSegments = 15,
    this.backgroundPlay = true,
    this.allowSimultaneousPlay = false,
  });

  final String bookTitle;
  final VoidCallback onClose;
  final String chapterTitle;
  final String chapterText;
  final String? initialStartText;
  final int? initialCharOffset;
  final double initialRate;
  final ValueChanged<double>? onRateChanged;
  final VoidCallback? onOpenTtsSettings;
  final ValueChanged<bool>? onPlayingChanged;
  final List<int> pageBreaks;
  final ValueChanged<int>? onSpeechOffset;
  final TtsEnginePort? engine;
  final TtsEngineKind engineKind;
  final VoidCallback? onChapterFinished;
  final int cacheSegments;
  final bool backgroundPlay;
  final bool allowSimultaneousPlay;

  @override
  State<FloatingTtsBar> createState() => _FloatingTtsBarState();
}

class _FloatingTtsBarState extends State<FloatingTtsBar>
    with WidgetsBindingObserver {
  static const List<double> _rates = <double>[0.8, 1.0, 1.2, 1.5, 1.8, 2.0, 2.5];
  static const int _maxConsecutiveEmptySkips = 5;

  TtsEnginePort? _ownedEngine;
  late TtsEnginePort _activeEngine;
  List<_TtsSegment> _segments = const <_TtsSegment>[];
  int _segmentIndex = 0;
  bool _playing = true;
  late double _rate;
  String? _errorMessage;
  int _prefetchGeneration = 0;
  int _speakRequestToken = 0;
  int _consecutiveEmptySkips = 0;
  Timer? _sleepTimer;
  int _sleepPresetIndex = 0; // 0=off, 1=15m, 2=30m, 3=60m, 4=end-of-chapter
  int _sleepRemainingSeconds = 0;
  bool _stopAfterChapter = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rate = _nearestRate(widget.initialRate);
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.backgroundPlay &&
        _playing &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      unawaited(_togglePlayPause());
    }
  }

  double _nearestRate(double raw) {
    var best = _rates[1];
    var bestDiff = double.infinity;
    for (final candidate in _rates) {
      final diff = (candidate - raw).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = candidate;
      }
    }
    return best;
  }

  void _initEngine() {
    if (widget.engine != null) {
      final oldOwned = _ownedEngine;
      if (oldOwned != null && !identical(oldOwned, widget.engine)) {
        oldOwned.setCompletionHandler(null);
        oldOwned.setErrorHandler(null);
        unawaited(oldOwned.dispose());
        _ownedEngine = null;
      }
      _activeEngine = widget.engine!;
    } else {
      final oldOwned = _ownedEngine;
      if (oldOwned != null) {
        oldOwned.setCompletionHandler(null);
        oldOwned.setErrorHandler(null);
        unawaited(oldOwned.dispose());
      }
      _ownedEngine = SystemTtsEngine();
      _activeEngine = _ownedEngine!;
    }
    _activeEngine.setCompletionHandler(_handleSegmentCompleted);
    _activeEngine.setErrorHandler(_handleEngineError);
    _applyAudioSession();
  }

  void _applyAudioSession() {
    final sessionEngine = _activeEngine;
    if (sessionEngine is TtsAudioSessionCapable) {
      unawaited(
        (sessionEngine as TtsAudioSessionCapable).configureAudioSession(
          backgroundPlay: widget.backgroundPlay,
          allowSimultaneousPlay: widget.allowSimultaneousPlay,
        ),
      );
    }
  }

  static bool _isSkippableEmptySegmentError(String message) {
    final lower = message.toLowerCase();
    return message.contains('段内容为空') ||
        message.contains('文本为空') ||
        message.contains('内容为空') ||
        lower.contains('empty text') ||
        lower.contains('text is empty') ||
        lower.contains('content is empty') ||
        lower.contains('segment is empty');
  }

  void _handleEngineError(String message) {
    if (!mounted) return;
    final canAdvance =
        _segmentIndex + 1 < _segments.length ||
        widget.onChapterFinished != null ||
        _segmentIndex > 0;
    if (_playing &&
        canAdvance &&
        _isSkippableEmptySegmentError(message) &&
        _consecutiveEmptySkips < _maxConsecutiveEmptySkips) {
      _consecutiveEmptySkips++;
      _advanceToNextSegment();
      return;
    }
    setState(() {
      _playing = false;
      _errorMessage = message;
    });
    _notifyPlaying(false);
  }

  void _notifyPlaying(bool playing) {
    widget.onPlayingChanged?.call(playing);
  }

  void _rebuildSegments({_TtsSegment? inFlight}) {
    // Preserve the paginator's UTF-16 offsets through indentation and images.
    final cleaned = widget.chapterText.replaceAllMapped(
      RegExp(r'\[(?:IMG|DP):[^\]]+\]'),
      (match) => ' ' * (match.end - match.start),
    );
    final anchor = widget.initialStartText == null
        ? widget.initialCharOffset
        : null;
    final list = <_TtsSegment>[];
    void addSegment(int start, int end) {
      if (start >= end) return;
      final text = normalizeTtsText(cleaned.substring(start, end));
      if (hasSpeakableTtsText(text)) {
        list.add(_TtsSegment(text: text, startOffset: start, endOffset: end));
      }
    }

    // Split before synthesis so engines without word callbacks also turn
    // exactly when the previous page finishes, even inside a long sentence.
    final cuts = <int>[
      ...widget.pageBreaks,
      if (anchor != null) anchor,
      if (inFlight != null) inFlight.endOffset,
    ]..sort();
    var cut = 0;
    var cursor = 0;
    void finish(int end) {
      while (cut < cuts.length && cuts[cut] < end) {
        final boundary = cuts[cut++];
        if (boundary <= cursor) continue;
        addSegment(cursor, boundary);
        cursor = boundary;
      }
      addSegment(cursor, end);
    }

    for (final match in RegExp(r'[\r\n。！？；;]+').allMatches(cleaned)) {
      finish(match.start);
      cursor = match.end;
    }
    finish(cleaned.length);
    if (list.isEmpty) {
      final title = normalizeTtsText(widget.chapterTitle);
      if (hasSpeakableTtsText(title)) {
        list.add(
          _TtsSegment(text: title, startOffset: 0, endOffset: title.length),
        );
      }
    }
    _segments = list;
    if (inFlight != null && list.isNotEmpty) {
      final next = list.indexWhere((s) => s.startOffset >= inFlight.endOffset);
      _segmentIndex = next < 0 ? list.length - 1 : math.max(0, next - 1);
    } else if (anchor != null && list.isNotEmpty) {
      final next = list.indexWhere((segment) => segment.startOffset >= anchor);
      _segmentIndex = next < 0 ? list.length - 1 : next;
    } else {
      _segmentIndex = _resolveInitialSegmentIndex();
    }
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
          .map(normalizeTtsText)
          .firstWhere(
            hasSpeakableTtsText,
            orElse: () => normalizeTtsText(rawStartText),
          );

      final matches = <int>[];
      if (hasSpeakableTtsText(firstClause)) {
        for (var i = 0; i < _segments.length; i++) {
          final segClean = _segments[i].text.replaceAll('\u3000', '');
          if (segClean.contains(firstClause) ||
              firstClause.contains(segClean)) {
            matches.add(i);
          }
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
      oldWidget.engine?.setErrorHandler(null);
      unawaited(oldWidget.engine?.stop());
      _initEngine();
      _errorMessage = null;
      _consecutiveEmptySkips = 0;
      if (_playing && _segments.isNotEmpty) {
        unawaited(_speakCurrentSegment());
      }
    }
    if (oldWidget.backgroundPlay != widget.backgroundPlay ||
        oldWidget.allowSimultaneousPlay != widget.allowSimultaneousPlay) {
      _applyAudioSession();
    }
    if (oldWidget.cacheSegments != widget.cacheSegments && _playing) {
      _schedulePrefetch();
    }
    final textChanged = oldWidget.chapterText != widget.chapterText ||
        oldWidget.chapterTitle != widget.chapterTitle;
    final anchorChanged = oldWidget.initialStartText != widget.initialStartText ||
        oldWidget.initialCharOffset != widget.initialCharOffset;
    if (!textChanged && !anchorChanged &&
        !listEquals(oldWidget.pageBreaks, widget.pageBreaks)) {
      // Reflow or a preference change must not restart the current utterance.
      _rebuildSegments(
        inFlight: _segments.isEmpty ? null : _segments[_segmentIndex],
      );
      if (_playing) _schedulePrefetch();
    }
    if (textChanged || anchorChanged) {
      _rebuildSegments();
      if (anchorChanged &&
          (widget.initialStartText != null ||
              widget.initialCharOffset != null)) {
        _playing = true;
        _consecutiveEmptySkips = 0;
      }
      final shouldReportPlaying = _playing && _segments.isNotEmpty;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _notifyPlaying(shouldReportPlaying);
        }
      });
      if (_playing && _segments.isNotEmpty) {
        final playGen = ++_speakRequestToken;
        unawaited(
          _activeEngine.stop().then((_) async {
            if (!mounted || !_playing || playGen != _speakRequestToken) return;
            await _speakCurrentSegment();
          }),
        );
      }
    }
  }

  void _handleSegmentCompleted() {
    if (!mounted || !_playing) {
      return;
    }
    _consecutiveEmptySkips = 0;
    _advanceToNextSegment();
  }

  void _advanceToNextSegment() {
    if (_segmentIndex + 1 < _segments.length) {
      setState(() => _segmentIndex++);
      unawaited(_speakCurrentSegment());
      return;
    }
    if (_stopAfterChapter) {
      setState(() {
        _sleepPresetIndex = 0;
        _stopAfterChapter = false;
        _playing = false;
      });
      unawaited(_activeEngine.stop());
      _notifyPlaying(false);
      return;
    }
    if (widget.onChapterFinished != null) {
      widget.onChapterFinished!();
    } else {
      setState(() => _playing = false);
      _notifyPlaying(false);
    }
  }

  void _cycleSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepPresetIndex = (_sleepPresetIndex + 1) % 5;
    switch (_sleepPresetIndex) {
      case 1:
        _startSleepCountdown(15 * 60);
      case 2:
        _startSleepCountdown(30 * 60);
      case 3:
        _startSleepCountdown(60 * 60);
      case 4:
        setState(() {
          _sleepRemainingSeconds = 0;
          _stopAfterChapter = true;
        });
      default:
        setState(() {
          _sleepRemainingSeconds = 0;
          _stopAfterChapter = false;
        });
    }
  }

  void _startSleepCountdown(int seconds) {
    setState(() {
      _stopAfterChapter = false;
      _sleepRemainingSeconds = seconds;
    });
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_sleepRemainingSeconds <= 1) {
        timer.cancel();
        _sleepTimer = null;
        setState(() {
          _sleepRemainingSeconds = 0;
          _playing = false;
        });
        unawaited(_activeEngine.stop());
        _notifyPlaying(false);
        return;
      }
      setState(() => _sleepRemainingSeconds--);
    });
  }

  String _formatSleepLabel() {
    if (_stopAfterChapter) return '章末';
    if (_sleepRemainingSeconds <= 0) return '定时';
    final m = (_sleepRemainingSeconds / 60).ceil();
    return '${m}m';
  }

  Future<void> _speakCurrentSegment() async {
    if (_segments.isEmpty) {
      return;
    }
    if (_errorMessage != null && mounted) {
      setState(() => _errorMessage = null);
    }
    final safeIdx = _segmentIndex.clamp(0, _segments.length - 1);
    _schedulePrefetch();
    final segment = _segments[safeIdx];
    // Initial playback can be requested during the parent reader's build.
    scheduleMicrotask(() {
      if (mounted && _playing && _segments.isNotEmpty &&
          identical(_segments[_segmentIndex], segment)) {
        widget.onSpeechOffset?.call(segment.startOffset);
      }
    });
    await _activeEngine.speak(segment.text, rate: _rate);
  }

  void _schedulePrefetch() {
    final prefetcher = _activeEngine;
    if (prefetcher is! TtsPrefetchCapable ||
        widget.cacheSegments <= 0 ||
        _segments.isEmpty) {
      return;
    }
    final gen = ++_prefetchGeneration;
    final startIdx = _segmentIndex + 1;
    final endIdx = math.min(_segments.length - 1, _segmentIndex + widget.cacheSegments);
    if (startIdx > endIdx) {
      return;
    }
    final targets = <String>[
      for (var i = startIdx; i <= endIdx; i++) _segments[i].text,
    ];
    final rate = _rate;
    unawaited(() async {
      for (final text in targets) {
        if (!mounted || !_playing || gen != _prefetchGeneration) {
          return;
        }
        await (prefetcher as TtsPrefetchCapable).prefetch(text, rate: rate);
      }
    }());
  }

  Future<void> _togglePlayPause() async {
    if (_playing) {
      setState(() => _playing = false);
      _notifyPlaying(false);
      await _activeEngine.pause();
    } else {
      _consecutiveEmptySkips = 0;
      setState(() {
        _playing = true;
        _errorMessage = null;
      });
      _notifyPlaying(_segments.isNotEmpty);
      await _speakCurrentSegment();
    }
  }

  Future<void> _stepSegment(int delta) async {
    if (_segments.isEmpty) {
      return;
    }
    _consecutiveEmptySkips = 0;
    final next = (_segmentIndex + delta).clamp(0, _segments.length - 1);
    final playGen = ++_speakRequestToken;
    setState(() {
      _segmentIndex = next;
      _playing = true;
      _errorMessage = null;
    });
    _notifyPlaying(true);
    await _activeEngine.stop();
    if (!mounted || !_playing || playGen != _speakRequestToken) {
      return;
    }
    await _speakCurrentSegment();
  }

  void _cycleRate() {
    _consecutiveEmptySkips = 0;
    final idx = _rates.indexOf(_rate);
    final nextRate = _rates[(idx + 1) % _rates.length];
    setState(() => _rate = nextRate);
    widget.onRateChanged?.call(nextRate);
    if (_playing) {
      final playGen = ++_speakRequestToken;
      unawaited(
        _activeEngine.stop().then((_) async {
          if (!mounted || !_playing || playGen != _speakRequestToken) return;
          await _speakCurrentSegment();
        }),
      );
    }
  }

  Future<void> _close() async {
    _consecutiveEmptySkips = 0;
    _activeEngine.setCompletionHandler(null);
    _activeEngine.setErrorHandler(null);
    await _activeEngine.stop();
    _notifyPlaying(false);
    widget.onClose();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _prefetchGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    _activeEngine.setCompletionHandler(null);
    _activeEngine.setErrorHandler(null);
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
    final statusLabel = _errorMessage != null
        ? _errorMessage!
        : _segments.isEmpty
            ? '暂无可朗读文本'
            : '${kind.label} · 第 ${_segmentIndex + 1} / ${_segments.length} 段';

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
                  style: TextStyle(
                    color: _errorMessage != null
                        ? Theme.of(context).colorScheme.error
                        : tokens.inkMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          MinimalPill(
            label: _formatSleepLabel(),
            selected: _stopAfterChapter || _sleepRemainingSeconds > 0,
            onTap: _cycleSleepTimer,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          ),
          const SizedBox(width: 4),
          MinimalPill(
            label: '${_rate}x',
            onTap: _cycleRate,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          ),
          if (widget.onOpenTtsSettings != null)
            IconButton(
              tooltip: 'TTS 管理',
              onPressed: widget.onOpenTtsSettings,
              icon: Icon(Icons.tune_rounded, size: 17, color: tokens.inkSecondary),
              visualDensity: VisualDensity.compact,
            ),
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
