import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

class AudioPlayScreen extends StatefulWidget {
  const AudioPlayScreen({
    super.key,
    required this.book,
    this.chapters = const <BookChapter>[],
    this.initialChapterIndex = 0,
    this.loadAudioUrl,
    this.onRefreshEpisode,
    this.requestHeaders = const <String, String>{},
    this.onChapterChanged,
    this.onOpenBookInfo,
    this.onVerifyChallenge,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int initialChapterIndex;
  final Future<String?> Function(BookChapter chapter)? loadAudioUrl;
  final Future<String?> Function(BookChapter chapter)? onRefreshEpisode;
  final Map<String, String> requestHeaders;
  final ValueChanged<int>? onChapterChanged;
  final VoidCallback? onOpenBookInfo;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )?
  onVerifyChallenge;

  @override
  State<AudioPlayScreen> createState() => _AudioPlayScreenState();
}

class _AudioPlayScreenState extends State<AudioPlayScreen> {
  AudioPlayer? _audioPlayer;
  VideoPlayerController? _mediaController;
  final Expando<bool> _mediaControllerDisposed = Expando<bool>();
  HttpServer? _proxyServer;
  HttpClient? _proxyClient;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;
  Timer? _sleepTimer;

  late int _chapterIndex;
  int _loadGeneration = 0;
  bool _loading = false;
  bool _isPlaying = false;
  bool _wasPlaying = false;
  bool _isSeeking = false;
  double _seekDraftMs = 0.0;
  bool _completionDispatched = false;
  double _speed = 1.0;
  int _sleepMinutes = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  MediaStreamTarget? _currentTarget;
  String? _errorMessage;
  AntiBotChallengeException? _pendingChallenge;

  bool get _preferMedia3Controller =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    _chapterIndex = widget.chapters.isEmpty
        ? 0
        : widget.initialChapterIndex.clamp(0, widget.chapters.length - 1);
    if (widget.chapters.isNotEmpty) {
      unawaited(
        _loadAndPlayChapter(
          _chapterIndex,
          autoPlay: false,
          notifyChapterChange: false,
        ),
      );
    }
  }

  Future<void> _safeDisposeMediaController(
    VideoPlayerController? controller,
  ) async {
    if (controller == null || _mediaControllerDisposed[controller] == true) {
      return;
    }
    _mediaControllerDisposed[controller] = true;
    controller.removeListener(_onMediaControllerChanged);
    try {
      await controller.dispose();
    } catch (_) {}
  }

  Future<void> _disposeBackends() async {
    _completionDispatched = false;
    _wasPlaying = false;
    final media = _mediaController;
    _mediaController = null;
    await _safeDisposeMediaController(media);

    await _stateSub?.cancel();
    _stateSub = null;
    await _positionSub?.cancel();
    _positionSub = null;
    await _durationSub?.cancel();
    _durationSub = null;
    await _completeSub?.cancel();
    _completeSub = null;

    final audio = _audioPlayer;
    _audioPlayer = null;
    if (audio != null) {
      try {
        await audio.dispose();
      } catch (_) {}
    }

    await _closeProxy();
  }

  Future<void> _closeProxy() async {
    final server = _proxyServer;
    _proxyServer = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    final client = _proxyClient;
    _proxyClient = null;
    client?.close(force: true);
  }

  void _onMediaControllerChanged() {
    final controller = _mediaController;
    if (!mounted || controller == null) {
      return;
    }
    final value = controller.value;
    if (value.hasError && _errorMessage == null) {
      _wasPlaying = false;
      setState(() {
        _isPlaying = false;
        _errorMessage = '音频解码失败: ${value.errorDescription ?? '播放异常'}';
      });
      return;
    }
    if (!value.isInitialized) {
      return;
    }
    final duration = value.duration;
    final position = value.position;
    final wasPlaying = _wasPlaying;
    _wasPlaying = value.isPlaying;
    final ended =
        wasPlaying &&
        !_isSeeking &&
        duration > Duration.zero &&
        !value.isPlaying &&
        position >= duration - const Duration(milliseconds: 250);

    setState(() {
      _isPlaying = value.isPlaying;
      if (!_isSeeking) {
        _position = position;
      }
      _duration = duration;
    });

    if (ended && !_completionDispatched) {
      _completionDispatched = true;
      _handleTrackCompleted();
    } else if (value.isPlaying) {
      _completionDispatched = false;
    }
  }

  void _handleTrackCompleted() {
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
  }

  AudioPlayer? _ensureAudioPlayer() {
    if (_audioPlayer != null) {
      return _audioPlayer;
    }
    AudioPlayer? created;
    runZonedGuarded(
      () {
        final instance = AudioPlayer();
        _audioPlayer = instance;
        created = instance;
        _bindAudioPlayerStreams(instance);
      },
      (error, _) {
        if (error is MissingPluginException && mounted) {
          setState(() => _errorMessage = '当前运行环境不支持系统音频播放插件');
        }
      },
    );
    return created;
  }

  void _bindAudioPlayerStreams(AudioPlayer player) {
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
        if (!mounted || _isSeeking) {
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
        _handleTrackCompleted();
      });
    } on MissingPluginException {
      // Ignore missing audio plugin in headless tests.
    } catch (_) {
      // Ignore listener setup failures in non-UI environments.
    }
  }

  Future<String> _resolveAudioPlayersPlayableUrl(
    MediaStreamTarget target,
  ) async {
    if (target.headers.isEmpty ||
        kIsWeb ||
        (!target.url.startsWith('http://') &&
            !target.url.startsWith('https://'))) {
      return target.url;
    }
    await _closeProxy();
    final client = HttpClient()..autoUncompress = false;
    _proxyClient = client;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _proxyServer = server;
    unawaited(() async {
      await for (final req in server) {
        try {
          final upstreamReq = await client.openUrl(
            req.method,
            Uri.parse(target.url),
          );
          upstreamReq.followRedirects = true;
          target.headers.forEach(upstreamReq.headers.set);
          final range = req.headers.value(HttpHeaders.rangeHeader);
          if (range != null && range.isNotEmpty) {
            upstreamReq.headers.set(HttpHeaders.rangeHeader, range);
          }
          final upstreamRes = await upstreamReq.close();
          req.response.statusCode = upstreamRes.statusCode;
          for (final name in const <String>[
            HttpHeaders.contentTypeHeader,
            HttpHeaders.contentLengthHeader,
            HttpHeaders.contentRangeHeader,
            HttpHeaders.acceptRangesHeader,
          ]) {
            final value = upstreamRes.headers.value(name);
            if (value != null && value.isNotEmpty) {
              req.response.headers.set(name, value);
            }
          }
          await upstreamRes.pipe(req.response);
        } catch (_) {
          try {
            req.response.statusCode = HttpStatus.badGateway;
            await req.response.close();
          } catch (_) {}
        }
      }
    }());
    return 'http://127.0.0.1:${server.port}/stream';
  }

  Future<void> _loadAndPlayChapter(
    int index, {
    required bool autoPlay,
    bool notifyChapterChange = true,
    bool forceRefresh = false,
  }) async {
    if (widget.chapters.isEmpty) {
      return;
    }
    final generation = ++_loadGeneration;
    final safeIdx = index.clamp(0, widget.chapters.length - 1);
    final chapter = widget.chapters[safeIdx];

    await _disposeBackends();
    if (!mounted || generation != _loadGeneration) {
      return;
    }

    setState(() {
      _chapterIndex = safeIdx;
      _loading = true;
      _isPlaying = false;
      _errorMessage = null;
      _pendingChallenge = null;
      _position = Duration.zero;
      _duration = Duration.zero;
      _currentTarget = null;
    });

    if (notifyChapterChange) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _loadGeneration) {
          widget.onChapterChanged?.call(safeIdx);
        }
      });
    }

    try {
      String? rawUrl;
      final refreshLoader = widget.onRefreshEpisode;
      if (forceRefresh && refreshLoader != null) {
        rawUrl = await refreshLoader(chapter);
      } else if (widget.loadAudioUrl != null) {
        rawUrl = await widget.loadAudioUrl!(chapter);
      } else if (chapter.url.trim().isNotEmpty) {
        rawUrl = chapter.url.trim();
      }
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      final target = rawUrl == null
          ? null
          : MediaStreamTarget.parse(
              rawUrl,
              baseHeaders: widget.requestHeaders,
              stripFragment: true,
            );
      if (target == null || target.url.isEmpty) {
        setState(() {
          _loading = false;
          _currentTarget = null;
          _errorMessage = '未能解析出本集音频播放地址';
        });
        return;
      }
      _currentTarget = target;
      if (autoPlay) {
        await _prepareAndMaybePlay(
          target,
          autoPlay: true,
          generation: generation,
        );
      } else {
        setState(() => _loading = false);
      }
    } on AntiBotChallengeException catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _pendingChallenge = error;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _errorMessage = '音频地址解析失败: $error';
      });
    }
  }

  Future<void> _prepareAndMaybePlay(
    MediaStreamTarget target, {
    required bool autoPlay,
    required int generation,
  }) async {
    final uri = Uri.tryParse(target.url);
    final isHttp =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');

    if (_preferMedia3Controller && isHttp) {
      VideoPlayerController? controller;
      try {
        controller = VideoPlayerController.networkUrl(
          uri,
          httpHeaders: target.headers,
          formatHint: target.isHls ? VideoFormat.hls : null,
        );
        _mediaController = controller;
        await controller.initialize();
        if (!mounted ||
            generation != _loadGeneration ||
            !identical(_mediaController, controller)) {
          await _safeDisposeMediaController(controller);
          return;
        }
        controller.addListener(_onMediaControllerChanged);
        await controller.setPlaybackSpeed(_speed);
        if (autoPlay) {
          await controller.play();
        }
        _wasPlaying = controller.value.isPlaying;
        setState(() {
          _loading = false;
          _duration = controller!.value.duration;
          _position = controller.value.position;
          _isPlaying = controller.value.isPlaying;
          _errorMessage = null;
        });
        return;
      } on MissingPluginException {
        if (identical(_mediaController, controller)) {
          _mediaController = null;
        }
        await _safeDisposeMediaController(controller);
      } on UnimplementedError {
        if (identical(_mediaController, controller)) {
          _mediaController = null;
        }
        await _safeDisposeMediaController(controller);
      } catch (error) {
        if (identical(_mediaController, controller)) {
          _mediaController = null;
        }
        await _safeDisposeMediaController(controller);
        if (!mounted || generation != _loadGeneration) {
          return;
        }
        setState(() {
          _loading = false;
          _isPlaying = false;
          _errorMessage = '音频播放失败: $error';
        });
        return;
      }
    }

    final player = _ensureAudioPlayer();
    if (player == null) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
      return;
    }
    try {
      final sourceUrl = await _resolveAudioPlayersPlayableUrl(target);
      if (!mounted || generation != _loadGeneration) {
        await _closeProxy();
        return;
      }
      await player.setPlaybackRate(_speed);
      if (autoPlay) {
        await player.play(UrlSource(sourceUrl));
      } else {
        await player.setSource(UrlSource(sourceUrl));
      }
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _isPlaying = autoPlay;
          _errorMessage = null;
        });
      }
    } on MissingPluginException {
      await _closeProxy();
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _errorMessage = '当前运行环境不支持系统音频播放插件';
        });
      }
    } catch (error) {
      await _closeProxy();
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _errorMessage = '音频播放失败: $error';
        });
      }
    }
  }

  Future<void> _playCurrent() async {
    final target = _currentTarget;
    if (target == null || target.url.isEmpty) {
      await _loadAndPlayChapter(_chapterIndex, autoPlay: true);
      return;
    }
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    await _disposeBackends();
    if (!mounted || generation != _loadGeneration) {
      return;
    }
    await _prepareAndMaybePlay(
      target,
      autoPlay: true,
      generation: generation,
    );
  }

  Future<void> _togglePlayPause() async {
    final media = _mediaController;
    if (media != null && media.value.isInitialized) {
      if (media.value.isPlaying) {
        _wasPlaying = false;
        await media.pause();
      } else {
        await media.play();
      }
      return;
    }

    if (_isPlaying) {
      try {
        await _audioPlayer?.pause();
      } catch (_) {}
      if (mounted) {
        setState(() => _isPlaying = false);
      }
      return;
    }
    if (_audioPlayer != null &&
        _position > Duration.zero &&
        _currentTarget != null) {
      try {
        await _audioPlayer!.resume();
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
      final media = _mediaController;
      if (media != null && media.value.isInitialized) {
        await media.setPlaybackSpeed(nextSpeed);
      } else {
        await _audioPlayer?.setPlaybackRate(nextSpeed);
      }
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
        _wasPlaying = false;
        try {
          await _mediaController?.pause();
          await _audioPlayer?.pause();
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

  Future<void> _verifyAndRetry() async {
    final challenge = _pendingChallenge;
    final verifier = widget.onVerifyChallenge;
    if (challenge == null || verifier == null) {
      await _loadAndPlayChapter(
        _chapterIndex,
        autoPlay: true,
        notifyChapterChange: false,
        forceRefresh: true,
      );
      return;
    }
    final ok = await verifier(
      challenge.challengeUrl,
      '${widget.book.title} - 人机验证',
      challenge.headers,
    );
    if (ok && mounted) {
      await _loadAndPlayChapter(
        _chapterIndex,
        autoPlay: true,
        notifyChapterChange: false,
        forceRefresh: true,
      );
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
    _loadGeneration++;
    _sleepTimer?.cancel();
    unawaited(_disposeBackends());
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
    final currentMs = _isSeeking
        ? _seekDraftMs.clamp(0.0, maxMs)
        : _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final displayedPosition = _isSeeking
        ? Duration(milliseconds: currentMs.round())
        : _position;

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
                  coverUrl: widget.book.effectiveCoverUrl,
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
                  const SizedBox(height: 8),
                  MinimalPill(
                    label: _pendingChallenge != null &&
                            widget.onVerifyChallenge != null
                        ? '去验证'
                        : '重试加载',
                    selected: true,
                    onTap: () => unawaited(_verifyAndRetry()),
                  ),
                ],
                const SizedBox(height: 12),
                Slider(
                  value: currentMs,
                  min: 0,
                  max: maxMs,
                  onChangeStart: _duration.inMilliseconds > 0
                      ? (v) {
                          setState(() {
                            _isSeeking = true;
                            _seekDraftMs = v;
                          });
                        }
                      : null,
                  onChanged: _duration.inMilliseconds > 0
                      ? (v) => setState(() => _seekDraftMs = v)
                      : null,
                  onChangeEnd: _duration.inMilliseconds > 0
                      ? (v) async {
                          final target = Duration(milliseconds: v.round());
                          setState(() {
                            _isSeeking = false;
                            _position = target;
                          });
                          try {
                            final media = _mediaController;
                            if (media != null && media.value.isInitialized) {
                              await media.seekTo(target);
                            } else {
                              await _audioPlayer?.seek(target);
                            }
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
                        _formatDuration(displayedPosition),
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
