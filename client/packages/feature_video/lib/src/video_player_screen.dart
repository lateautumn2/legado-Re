import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.book,
    this.chapters = const <BookChapter>[],
    this.initialChapterIndex = 0,
    this.loadVideoUrl,
    this.onRefreshEpisode,
    this.httpHeaders = const <String, String>{},
    this.onChapterChanged,
    this.inBookshelf = true,
    this.onToggleShelf,
    this.onVerifyChallenge,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int initialChapterIndex;
  final Future<String?> Function(BookChapter chapter)? loadVideoUrl;
  final Future<String?> Function(BookChapter chapter)? onRefreshEpisode;
  final Map<String, String> httpHeaders;
  final ValueChanged<int>? onChapterChanged;
  final bool inBookshelf;
  final VoidCallback? onToggleShelf;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )?
  onVerifyChallenge;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen>
    with SingleTickerProviderStateMixin {
  static const List<double> _speeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];

  late final TabController _tabController;
  VideoPlayerController? _controller;
  final Expando<bool> _controllerDisposed = Expando<bool>();

  late int _chapterIndex;
  int _loadGeneration = 0;
  bool _loadingStream = false;
  bool _showControls = true;
  bool _fullscreen = false;
  double _playbackSpeed = 1.0;
  String? _streamUrl;
  String? _errorMessage;
  AntiBotChallengeException? _pendingChallenge;
  Timer? _autoHideTimer;
  bool _isSeeking = false;
  double _seekDraftMs = 0.0;
  bool _wasPlaying = false;
  bool _autoAdvancing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _chapterIndex = widget.chapters.isEmpty
        ? 0
        : widget.initialChapterIndex.clamp(0, widget.chapters.length - 1);
    if (widget.chapters.isNotEmpty) {
      unawaited(
        _loadEpisode(
          _chapterIndex,
          autoPlay: true,
          notifyChapterChange: false,
        ),
      );
    }
  }

  void _scheduleAutoHide() {
    _autoHideTimer?.cancel();
    final controller = _controller;
    if (!_showControls ||
        controller == null ||
        !controller.value.isInitialized ||
        !controller.value.isPlaying) {
      return;
    }
    _autoHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _showControls && !_isSeeking) {
        setState(() => _showControls = false);
      }
    });
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _loadGeneration++;
    if (_fullscreen) {
      unawaited(
        SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]),
      );
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
      );
    }
    _disposeController();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _safeDisposeController(VideoPlayerController? controller) async {
    if (controller == null || _controllerDisposed[controller] == true) {
      return;
    }
    _controllerDisposed[controller] = true;
    controller.removeListener(_onControllerTick);
    try {
      await controller.dispose();
    } catch (_) {}
  }

  void _disposeController() {
    final old = _controller;
    _controller = null;
    _wasPlaying = false;
    unawaited(_safeDisposeController(old));
  }

  void _onControllerTick() {
    final controller = _controller;
    if (!mounted || controller == null) {
      return;
    }
    if (controller.value.hasError && _errorMessage == null) {
      _wasPlaying = false;
      setState(() {
        _errorMessage = '视频播放错误: ${controller.value.errorDescription ?? '无法解码流'}';
      });
      return;
    }
    final dur = controller.value.duration;
    final pos = controller.value.position;
    final isPlaying = controller.value.isPlaying;
    final wasPlaying = _wasPlaying;
    _wasPlaying = isPlaying;
    if (!_autoAdvancing &&
        wasPlaying &&
        !isPlaying &&
        !_isSeeking &&
        controller.value.isInitialized &&
        dur > Duration.zero &&
        pos >= dur - const Duration(milliseconds: 300) &&
        _chapterIndex + 1 < widget.chapters.length) {
      _autoAdvancing = true;
      final nextIndex = _chapterIndex + 1;
      unawaited(
        _loadEpisode(nextIndex, autoPlay: true).whenComplete(() {
          _autoAdvancing = false;
        }),
      );
      return;
    }
    if (!_isSeeking) {
      setState(() {});
    }
  }

  Future<void> _loadEpisode(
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
    _disposeController();
    setState(() {
      _chapterIndex = safeIdx;
      _loadingStream = true;
      _errorMessage = null;
      _pendingChallenge = null;
      _streamUrl = null;
    });

    if (notifyChapterChange) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _loadGeneration) {
          widget.onChapterChanged?.call(safeIdx);
        }
      });
    }

    try {
      String? url;
      final refreshLoader = widget.onRefreshEpisode;
      if (forceRefresh && refreshLoader != null) {
        url = await refreshLoader(chapter);
      } else if (widget.loadVideoUrl != null) {
        url = await widget.loadVideoUrl!(chapter);
      } else if (chapter.url.trim().isNotEmpty) {
        url = chapter.url.trim();
      }
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      final target = url == null
          ? null
          : MediaStreamTarget.parse(
              url,
              baseHeaders: widget.httpHeaders,
              stripFragment: true,
            );
      if (target == null || target.url.isEmpty) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '未能解析出本集视频播放地址';
        });
        return;
      }

      final uri = Uri.tryParse(target.url);
      if (uri == null || !uri.hasScheme) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '无效的视频播放地址: ${target.url}';
        });
        return;
      }

      final controller = VideoPlayerController.networkUrl(
        uri,
        httpHeaders: target.headers,
        formatHint: target.isHls ? VideoFormat.hls : null,
      );
      _controller = controller;
      _streamUrl = target.url;
      await controller.initialize();
      if (!mounted ||
          generation != _loadGeneration ||
          !identical(_controller, controller)) {
        await _safeDisposeController(controller);
        return;
      }
      controller.addListener(_onControllerTick);
      await controller.setPlaybackSpeed(_playbackSpeed);
      if (autoPlay) {
        await controller.play();
      }
      _wasPlaying = controller.value.isPlaying;
      setState(() => _loadingStream = false);
    } on AntiBotChallengeException catch (error) {
      final failed = _controller;
      _controller = null;
      unawaited(_safeDisposeController(failed));
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadingStream = false;
          _pendingChallenge = error;
          _errorMessage = error.message;
        });
      }
    } on MissingPluginException {
      final failed = _controller;
      _controller = null;
      unawaited(_safeDisposeController(failed));
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '当前运行环境不支持系统视频播放插件';
        });
      }
    } catch (error) {
      final failed = _controller;
      _controller = null;
      unawaited(_safeDisposeController(failed));
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '视频加载失败: $error';
        });
      }
    }
  }

  Future<void> _verifyAndRetry() async {
    final challenge = _pendingChallenge;
    final verifier = widget.onVerifyChallenge;
    if (challenge == null || verifier == null) {
      await _loadEpisode(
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
      await _loadEpisode(
        _chapterIndex,
        autoPlay: true,
        notifyChapterChange: false,
        forceRefresh: true,
      );
    }
  }

  Future<void> _togglePlayPause() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    if (controller.value.isPlaying) {
      _wasPlaying = false;
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  Future<void> _cycleSpeed() async {
    final nextIdx = (_speeds.indexOf(_playbackSpeed) + 1) % _speeds.length;
    final nextSpeed = _speeds[nextIdx];
    setState(() => _playbackSpeed = nextSpeed);
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      await controller.setPlaybackSpeed(nextSpeed);
    }
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() => _fullscreen = next);
    try {
      if (next) {
        await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    } catch (_) {
      // Orientation APIs may throw in unit tests.
    }
  }

  String _formatDuration(Duration d) {
    final total = d.inSeconds;
    final hours = total ~/ 3600;
    final mins = ((total % 3600) ~/ 60).toString().padLeft(2, '0');
    final secs = (total % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mins:$secs' : '$mins:$secs';
  }

  Widget _buildViewport() {
    final controller = _controller;
    final initialized = controller != null && controller.value.isInitialized;
    final position = initialized ? controller.value.position : Duration.zero;
    final duration = initialized ? controller.value.duration : Duration.zero;
    final maxMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final curMs = _isSeeking
        ? _seekDraftMs.clamp(0.0, maxMs)
        : position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final episodeTitle = widget.chapters.isEmpty
        ? widget.book.title
        : widget.chapters[_chapterIndex].title;

    return ColoredBox(
      color: Colors.black,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _showControls = !_showControls);
          _scheduleAutoHide();
        },
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            if (initialized && !controller.value.hasError)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio > 0
                      ? controller.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(controller),
                ),
              ),
            if (_showControls)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.black.withValues(alpha: 0.55),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.68),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: <Widget>[
                            IconButton(
                              onPressed: () {
                                if (_fullscreen) {
                                  unawaited(_toggleFullscreen());
                                } else {
                                  Navigator.of(context).maybePop();
                                }
                              },
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${widget.book.title} - $episodeTitle',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (initialized && !controller.value.hasError)
                        IconButton(
                          onPressed: () => unawaited(_togglePlayPause()),
                          icon: Icon(
                            controller.value.isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_filled_rounded,
                            color: Colors.white,
                            size: 46,
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                        child: Row(
                          children: <Widget>[
                            Text(
                              _formatDuration(position),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                  trackHeight: 2.5,
                                ),
                                child: Slider(
                                  value: curMs,
                                  min: 0,
                                  max: maxMs,
                                  activeColor: context.tokens.accent,
                                  inactiveColor: Colors.white30,
                                  onChangeStart: initialized &&
                                          duration.inMilliseconds > 0
                                      ? (v) {
                                          _autoHideTimer?.cancel();
                                          setState(() {
                                            _isSeeking = true;
                                            _seekDraftMs = v;
                                          });
                                        }
                                      : null,
                                  onChanged: initialized &&
                                          duration.inMilliseconds > 0
                                      ? (v) => setState(() => _seekDraftMs = v)
                                      : null,
                                  onChangeEnd: initialized &&
                                          duration.inMilliseconds > 0
                                      ? (v) {
                                          setState(() => _isSeeking = false);
                                          unawaited(
                                            controller.seekTo(
                                              Duration(milliseconds: v.round()),
                                            ),
                                          );
                                          _scheduleAutoHide();
                                        }
                                      : null,
                                ),
                              ),
                            ),
                            Text(
                              _formatDuration(duration),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => unawaited(_cycleSpeed()),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${_playbackSpeed}x',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => unawaited(_toggleFullscreen()),
                              icon: Icon(
                                _fullscreen
                                    ? Icons.fullscreen_exit_rounded
                                    : Icons.fullscreen_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if ((!initialized || controller.value.hasError) && _loadingStream)
              const Positioned.fill(
                child: IgnorePointer(
                  child: CenteredLoading(
                    color: Colors.white,
                    semanticLabel: '正在加载视频',
                  ),
                ),
              )
            else if (!initialized || controller.value.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 40,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.play_circle_outline_rounded,
                      size: 40,
                      color: Colors.white54,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage ??
                          (widget.chapters.isEmpty
                              ? '暂无视频剧集'
                              : '点击播放或选择下方剧集'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                    if (_errorMessage != null && widget.chapters.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: MinimalPill(
                          label: _pendingChallenge != null &&
                                  widget.onVerifyChallenge != null
                              ? '去验证'
                              : '重试加载',
                          selected: true,
                          onTap: () => unawaited(_verifyAndRetry()),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    if (_fullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _fullscreen) {
            unawaited(_toggleFullscreen());
          }
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(child: SizedBox.expand(child: _buildViewport())),
        ),
      );
    }

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: Column(
        children: <Widget>[
          SafeArea(
            bottom: false,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: _buildViewport(),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: FloatingCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: <Widget>[
                    CapsuleMaterialTabBar(
                      controller: _tabController,
                      labels: const <String>['简介', '目录', '信息'],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: <Widget>[
                          _buildIntroTab(context),
                          _buildTocTab(context),
                          _buildInfoTab(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntroTab(BuildContext context) {
    final tags = widget.book.kind
        .split(RegExp(r'[,，|/\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(5)
        .toList(growable: false);
    return ListView(
      padding: const EdgeInsets.only(top: 14),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MinimalBookCover(
              title: widget.book.title,
              author: widget.book.author,
              mediaLabel: '视频',
              coverUrl: widget.book.effectiveCoverUrl,
              width: 72,
              height: 98,
              compact: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.book.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '作者/演职: ${widget.book.author}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '书源: ${widget.book.originName}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (widget.onToggleShelf != null) ...<Widget>[
                    const SizedBox(height: 10),
                    MinimalPill(
                      label: widget.inBookshelf ? '已在书架' : '加入书架',
                      selected: widget.inBookshelf,
                      onTap: widget.onToggleShelf,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (tags.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: tags
                .map((tag) => MinimalPill(label: tag))
                .toList(growable: false),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          widget.book.intro.trim().isEmpty
              ? '暂无视频简介说明。'
              : widget.book.intro.trim(),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildTocTab(BuildContext context) {
    if (widget.chapters.isEmpty) {
      return Center(
        child: Text(
          '暂无可选剧集',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List<Widget>.generate(widget.chapters.length, (index) {
          final chapter = widget.chapters[index];
          final active = index == _chapterIndex;
          return MinimalPill(
            label: chapter.title,
            selected: active,
            onTap: () => unawaited(_loadEpisode(index, autoPlay: true)),
          );
        }),
      ),
    );
  }

  Widget _buildInfoTab(BuildContext context) {
    final controller = _controller;
    final initialized = controller != null && controller.value.isInitialized;
    final size = initialized ? controller.value.size : Size.zero;
    return ListView(
      padding: const EdgeInsets.only(top: 12),
      children: <Widget>[
        MinimalSettingRow(
          title: '播放源',
          subtitle: widget.book.originName,
        ),
        const HairlineDivider(),
        MinimalSettingRow(
          title: '当前播放地址',
          subtitle: _streamUrl ?? '未加载流地址',
        ),
        const HairlineDivider(),
        MinimalSettingRow(
          title: '分辨率与时长',
          subtitle: initialized
              ? '${size.width.toInt()} x ${size.height.toInt()} - ${_formatDuration(controller.value.duration)}'
              : '尚未初始化解码流',
        ),
        const HairlineDivider(),
        const MinimalSettingRow(
          title: '纯净播放器说明',
          subtitle: '已按重构规范移除弹幕功能',
        ),
      ],
    );
  }
}
