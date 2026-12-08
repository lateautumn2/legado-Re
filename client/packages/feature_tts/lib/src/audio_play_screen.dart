import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AudioPlayScreen extends StatefulWidget {
  const AudioPlayScreen({
    super.key,
    required this.book,
    this.chapters = const <BookChapter>[],
    this.initialChapterIndex = 0,
    this.loadAudioUrl,
    this.requestHeaders = const <String, String>{},
    this.onChapterChanged,
    this.onOpenBookInfo,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int initialChapterIndex;
  final Future<String?> Function(BookChapter chapter)? loadAudioUrl;
  final Map<String, String> requestHeaders;
  final ValueChanged<int>? onChapterChanged;
  final VoidCallback? onOpenBookInfo;

  @override
  State<AudioPlayScreen> createState() => _AudioPlayScreenState();
}

class _AudioPlayScreenState extends State<AudioPlayScreen> {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;
  Timer? _sleepTimer;

  late int _chapterIndex;
  bool _loading = false;
  bool _isPlaying = false;
  double _speed = 1.0;
  int _sleepMinutes = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _currentAudioUrl;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _chapterIndex = widget.chapters.isEmpty
        ? 0
        : widget.initialChapterIndex.clamp(0, widget.chapters.length - 1);
    if (widget.chapters.isNotEmpty) {
      _ensurePlayer();
      unawaited(_loadAndPlayChapter(_chapterIndex, autoPlay: false));
    }
  }

  AudioPlayer? _ensurePlayer() {
    if (_player != null) {
      return _player;
    }
    AudioPlayer? created;
    runZonedGuarded(
      () {
        final instance = AudioPlayer();
        _player = instance;
        created = instance;
        _bindPlayerStreams(instance);
      },
      (error, _) {
        // Absorb GlobalAudioScope MissingPluginException in headless tests.
        if (error is MissingPluginException && mounted) {
          setState(() => _errorMessage = '当前运行环境不支持系统音频播放插件');
        }
      },
    );
    return created;
  }

  void _bindPlayerStreams(AudioPlayer player) {
    try {
      _stateSub = player.onPlayerStateChanged.listen((state) {
        if (!mounted) {
          return;
        }
        setState(() {
          _isPlaying = state == PlayerState.playing;
        });
      });
      _positionSub = player.onPositionChanged.listen((pos) {
        if (!mounted) {
          return;
        }
        setState(() => _position = pos);
      });
      _durationSub = player.onDurationChanged.listen((dur) {
        if (!mounted) {
          return;
        }
        setState(() => _duration = dur);
      });
      _completeSub = player.onPlayerComplete.listen((_) {
        if (!mounted) {
          return;
        }
        if (_chapterIndex + 1 < widget.chapters.length) {
          unawaited(_loadAndPlayChapter(_chapterIndex + 1, autoPlay: true));
        } else {
          setState(() {
            _isPlaying = false;
            _position = Duration.zero;
          });
        }
      });
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {
      // Ignore listener setup failures in non-UI environments.
    }
  }

  Future<void> _loadAndPlayChapter(int index, {required bool autoPlay}) async {
    if (widget.chapters.isEmpty) {
      return;
    }
    final safeIdx = index.clamp(0, widget.chapters.length - 1);
    final chapter = widget.chapters[safeIdx];
    setState(() {
      _chapterIndex = safeIdx;
      _loading = true;
      _errorMessage = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    widget.onChapterChanged?.call(safeIdx);

    try {
      String? url;
      if (widget.loadAudioUrl != null) {
        url = await widget.loadAudioUrl!(chapter);
      } else if (chapter.url.trim().isNotEmpty) {
        url = chapter.url.trim();
      }
      if (!mounted) {
        return;
      }
      if (url == null || url.trim().isEmpty) {
        setState(() {
          _loading = false;
          _currentAudioUrl = null;
          _errorMessage = '未能解析出本集音频播放地址';
        });
        return;
      }
      _currentAudioUrl = url.trim();
      setState(() => _loading = false);
      if (autoPlay) {
        await _playCurrent();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _errorMessage = '音频地址解析失败: $error';
      });
    }
  }

  Future<void> _playCurrent() async {
    final url = _currentAudioUrl;
    if (url == null || url.isEmpty) {
      return;
    }
    final player = _ensurePlayer();
    if (player == null) {
      return;
    }
    try {
      await player.setPlaybackRate(_speed);
      await player.play(UrlSource(url));
      if (mounted) {
        setState(() {
          _isPlaying = true;
          _errorMessage = null;
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _errorMessage = '当前运行环境不支持系统音频播放插件');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = '音频播放失败: $error');
      }
    }
  }

  Future<void> _togglePlayPause() async {
    final player = _ensurePlayer();
    if (player == null) {
      return;
    }
    if (_isPlaying) {
      try {
        await player.pause();
      } catch (_) {}
      if (mounted) {
        setState(() => _isPlaying = false);
      }
      return;
    }
    if (_position > Duration.zero && _currentAudioUrl != null) {
      try {
        await player.resume();
        if (mounted) {
          setState(() => _isPlaying = true);
        }
        return;
      } catch (_) {}
    }
    await _playCurrent();
  }

  Future<void> _cycleSpeed() async {
    const speeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];
    final nextIdx = (speeds.indexOf(_speed) + 1) % speeds.length;
    final nextSpeed = speeds[nextIdx];
    setState(() => _speed = nextSpeed);
    try {
      await _player?.setPlaybackRate(nextSpeed);
    } catch (_) {}
  }

  void _cycleSleepTimer() {
    const options = <int>[0, 15, 30, 60];
    final nextIdx = (options.indexOf(_sleepMinutes) + 1) % options.length;
    final nextMin = options[nextIdx];
    _sleepTimer?.cancel();
    setState(() => _sleepMinutes = nextMin);
    if (nextMin > 0) {
      _sleepTimer = Timer(Duration(minutes: nextMin), () async {
        try {
          await _player?.pause();
        } catch (_) {}
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _sleepMinutes = 0;
          });
        }
      });
    }
  }

  void _openTocSheet() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '有声章节目录 (${widget.chapters.length})',
        builder: (sheetContext) => SizedBox(
          height: 360,
          child: widget.chapters.isEmpty
              ? Center(
                  child: Text(
                    '暂无有声分集目录',
                    style: Theme.of(sheetContext).textTheme.bodyMedium,
                  ),
                )
              : ListView.separated(
                  itemCount: widget.chapters.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, index) {
                    final chapter = widget.chapters[index];
                    final active = index == _chapterIndex;
                    return FloatingCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      borderColor: active ? ctx.tokens.accent : null,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_loadAndPlayChapter(index, autoPlay: true));
                      },
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              chapter.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active
                                    ? ctx.tokens.accent
                                    : ctx.tokens.inkPrimary,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (active)
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 16,
                              color: ctx.tokens.accent,
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    unawaited(_stateSub?.cancel());
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_completeSub?.cancel());
    final player = _player;
    if (player != null) {
      unawaited(player.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final chapter = widget.chapters.isEmpty
        ? null
        : widget.chapters[_chapterIndex];
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final currentMs =
        _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('有声听书'),
        actions: <Widget>[
          if (widget.onOpenBookInfo != null)
            IconButton(
              tooltip: '书籍详情',
              onPressed: widget.onOpenBookInfo,
              icon: const Icon(Icons.info_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          FloatingCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: <Widget>[
                MinimalBookCover(
                  title: widget.book.title,
                  author: widget.book.author,
                  mediaLabel: '听书',
                  coverUrl: widget.book.coverUrl,
                  width: 120,
                  height: 164,
                ),
                const SizedBox(height: 18),
                Text(
                  widget.book.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.book.author} - ${widget.book.originName}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                const HairlineDivider(),
                const SizedBox(height: 12),
                Text(
                  chapter?.title ?? '暂无剧集',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.accent,
                      ),
                ),
                if (_loading) ...<Widget>[
                  const SizedBox(height: 10),
                  const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
                if (_errorMessage != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                ],
                const SizedBox(height: 12),
                Slider(
                  value: currentMs,
                  min: 0,
                  max: maxMs,
                  onChanged: _duration.inMilliseconds > 0
                      ? (v) async {
                          final target = Duration(milliseconds: v.round());
                          setState(() => _position = target);
                          try {
                            await _player?.seek(target);
                          } catch (_) {}
                        }
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        _formatDuration(_position),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        _formatDuration(_duration),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    IconButton(
                      tooltip: '上一集',
                      onPressed: _chapterIndex > 0
                          ? () => unawaited(
                                _loadAndPlayChapter(
                                  _chapterIndex - 1,
                                  autoPlay: true,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.skip_previous_rounded, size: 30),
                    ),
                    const SizedBox(width: 18),
                    FloatingCard(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 99,
                      borderColor: tokens.accent,
                      backgroundColor: tokens.accentSoft,
                      onTap: () => unawaited(_togglePlayPause()),
                      child: Icon(
                        _isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 32,
                        color: tokens.accent,
                      ),
                    ),
                    const SizedBox(width: 18),
                    IconButton(
                      tooltip: '下一集',
                      onPressed: _chapterIndex + 1 < widget.chapters.length
                          ? () => unawaited(
                                _loadAndPlayChapter(
                                  _chapterIndex + 1,
                                  autoPlay: true,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.skip_next_rounded, size: 30),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    MinimalPill(
                      label: '语速 ${_speed}x',
                      icon: Icons.speed_rounded,
                      onTap: () => unawaited(_cycleSpeed()),
                    ),
                    MinimalPill(
                      label:
                          _sleepMinutes == 0 ? '定时关闭' : '$_sleepMinutes 分钟后停',
                      icon: Icons.timer_outlined,
                      selected: _sleepMinutes > 0,
                      onTap: _cycleSleepTimer,
                    ),
                    MinimalPill(
                      label: '目录 (${widget.chapters.length})',
                      icon: Icons.format_list_bulleted_rounded,
                      onTap: _openTocSheet,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
