import 'dart:async';

import 'package:core_domain/core_domain.dart';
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
    this.httpHeaders = const <String, String>{},
    this.onChapterChanged,
    this.inBookshelf = true,
    this.onToggleShelf,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int initialChapterIndex;
  final Future<String?> Function(BookChapter chapter)? loadVideoUrl;
  final Map<String, String> httpHeaders;
  final ValueChanged<int>? onChapterChanged;
  final bool inBookshelf;
  final VoidCallback? onToggleShelf;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen>
    with SingleTickerProviderStateMixin {
  static const List<double> _speeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];

  late final TabController _tabController;
  VideoPlayerController? _controller;

  late int _chapterIndex;
  bool _loadingStream = false;
  bool _showControls = true;
  bool _fullscreen = false;
  double _playbackSpeed = 1.0;
  String? _streamUrl;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _chapterIndex = widget.chapters.isEmpty
        ? 0
        : widget.initialChapterIndex.clamp(0, widget.chapters.length - 1);
    if (widget.chapters.isNotEmpty) {
      unawaited(_loadEpisode(_chapterIndex, autoPlay: true));
    }
  }

  @override
  void dispose() {
    if (_fullscreen) {
      unawaited(
        SystemChrome.setPreferredOrientations(<DeviceOrientation>[
          DeviceOrientation.portraitUp,
        ]),
      );
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
      );
    }
    _disposeController();
    _tabController.dispose();
    super.dispose();
  }

  void _disposeController() {
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_onControllerTick);
      unawaited(old.dispose());
    }
  }

  void _onControllerTick() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadEpisode(int index, {required bool autoPlay}) async {
    if (widget.chapters.isEmpty) {
      return;
    }
    final safeIdx = index.clamp(0, widget.chapters.length - 1);
    final chapter = widget.chapters[safeIdx];
    _disposeController();
    setState(() {
      _chapterIndex = safeIdx;
      _loadingStream = true;
      _errorMessage = null;
      _streamUrl = null;
    });
    widget.onChapterChanged?.call(safeIdx);

    try {
      String? url;
      if (widget.loadVideoUrl != null) {
        url = await widget.loadVideoUrl!(chapter);
      } else if (chapter.url.trim().isNotEmpty) {
        url = chapter.url.trim();
      }
      if (!mounted) {
        return;
      }
      if (url == null || url.trim().isEmpty) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '未能解析出本集视频播放地址';
        });
        return;
      }

      final cleanedUrl = url.trim();
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(cleanedUrl),
        httpHeaders: widget.httpHeaders,
      );
      _controller = controller;
      _streamUrl = cleanedUrl;
      await controller.initialize();
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onControllerTick);
      await controller.setPlaybackSpeed(_playbackSpeed);
      if (autoPlay) {
        await controller.play();
      }
      setState(() => _loadingStream = false);
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '当前运行环境不支持系统视频播放插件';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingStream = false;
          _errorMessage = '视频加载失败: $error';
        });
      }
    }
  }

  Future<void> _togglePlayPause() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    if (controller.value.isPlaying) {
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
        await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
          DeviceOrientation.portraitUp,
        ]);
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
    final curMs = position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final episodeTitle = widget.chapters.isEmpty
        ? widget.book.title
        : widget.chapters[_chapterIndex].title;

    return ColoredBox(
      color: Colors.black,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            if (initialized)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio > 0
                      ? controller.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(controller),
                ),
              )
            else if (_loadingStream)
              const Positioned.fill(
                child: CenteredLoading(
                  color: Colors.white,
                  semanticLabel: '正在加载视频',
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(20),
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
                          label: '重试加载',
                          selected: true,
                          onTap: () => unawaited(
                            _loadEpisode(_chapterIndex, autoPlay: true),
                          ),
                        ),
                      ),
                  ],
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
                      if (initialized)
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
                                  onChanged: initialized &&
                                          duration.inMilliseconds > 0
                                      ? (v) => unawaited(
                                            controller.seekTo(
                                              Duration(milliseconds: v.round()),
                                            ),
                                          )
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
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    if (_fullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(child: _buildViewport()),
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
                    TabBar(
                      controller: _tabController,
                      labelColor: tokens.accent,
                      unselectedLabelColor: tokens.inkSecondary,
                      indicatorColor: tokens.accent,
                      tabs: const <Tab>[
                        Tab(text: '简介'),
                        Tab(text: '目录'),
                        Tab(text: '信息'),
                      ],
                    ),
                    const HairlineDivider(),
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
              coverUrl: widget.book.coverUrl,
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
