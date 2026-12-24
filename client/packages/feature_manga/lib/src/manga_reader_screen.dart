import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class MangaReaderScreen extends StatefulWidget {
  const MangaReaderScreen({
    super.key,
    required this.book,
    this.chapters = const <BookChapter>[],
    this.initialChapterIndex = 0,
    this.loadChapterImages,
    this.onRefreshChapter,
    this.imageHeaders = const <String, String>{},
    this.onChapterChanged,
    this.onVerifyChallenge,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int initialChapterIndex;
  final Future<List<String>> Function(BookChapter chapter)? loadChapterImages;
  final Future<List<String>> Function(BookChapter chapter)? onRefreshChapter;
  final Map<String, String> imageHeaders;
  final ValueChanged<int>? onChapterChanged;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )?
  onVerifyChallenge;

  @override
  State<MangaReaderScreen> createState() => _MangaReaderScreenState();
}

class _MangaReaderScreenState extends State<MangaReaderScreen> {
  final PageController _pageController = PageController();
  final ScrollController _scrollController = ScrollController();

  bool _showOverlay = false;
  bool _webtoonMode = true;
  bool _loading = false;
  String? _errorMessage;
  AntiBotChallengeException? _pendingChallenge;

  late int _chapterIndex;
  int _loadGeneration = 0;
  int _currentPageIndex = 0;
  List<String> _imageUrls = const <String>[];
  final Map<int, int> _pageReloadSalts = <int, int>{};
  static const int _maxDecodedDataUrls = 40;
  final Map<String, Uint8List> _decodedDataUrls = <String, Uint8List>{};
  final Map<String, bool> _localFileExists = <String, bool>{};
  final TransformationController _pageZoomController = TransformationController();
  bool _pageZoomed = false;

  @override
  void initState() {
    super.initState();
    _pageZoomController.addListener(() {
      final scale = _pageZoomController.value.getMaxScaleOnAxis();
      final zoomed = scale > 1.05;
      if (zoomed != _pageZoomed && mounted) {
        setState(() => _pageZoomed = zoomed);
      }
    });
    _chapterIndex = widget.chapters.isEmpty
        ? 0
        : widget.initialChapterIndex.clamp(0, widget.chapters.length - 1);
    unawaited(_loadChapter(_chapterIndex, notifyChapterChange: false));
  }

  void _precacheNearby(int currentIndex) {
    final generation = _loadGeneration;
    if (!mounted || generation != _loadGeneration) return;
    for (var offset = 1; offset <= 2; offset++) {
      if (!mounted || generation != _loadGeneration) return;
      final idx = currentIndex + offset;
      if (idx < 0 || idx >= _imageUrls.length) continue;
      final target = MediaStreamTarget.parse(
        _imageUrls[idx],
        baseHeaders: widget.imageHeaders,
      );
      if (target.url.startsWith('http://') ||
          target.url.startsWith('https://')) {
        unawaited(
          precacheImage(
            NetworkImage(
              target.url,
              headers: target.headers.isEmpty ? null : target.headers,
            ),
            context,
          ).catchError((_) {}),
        );
      }
    }
  }

  void _toggleDoubleTapZoom() {
    if (_pageZoomController.value.getMaxScaleOnAxis() > 1.05) {
      _pageZoomController.value = Matrix4.identity();
    } else {
      _pageZoomController.value = Matrix4.diagonal3Values(2.2, 2.2, 1.0);
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _pageZoomController.dispose();
    _pageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<List<String>> _extractUrlsFromText(String raw) async {
    final urls = <String>[];
    final seen = <String>{};
    for (final line in raw.split(RegExp(r'[\r\n]+'))) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      var candidate = trimmed;
      if (trimmed.startsWith('[IMG:') && trimmed.endsWith(']')) {
        candidate = trimmed.substring(5, trimmed.length - 1).trim();
      }
      final parsed = MediaStreamTarget.parse(candidate);
      final cleanUrl = parsed.url;
      final isRemoteOrData =
          cleanUrl.startsWith('http://') ||
          cleanUrl.startsWith('https://') ||
          cleanUrl.startsWith('data:image/');
      final isExistingFile =
          !isRemoteOrData && cleanUrl.isNotEmpty && await File(cleanUrl).exists();
      if ((isRemoteOrData || isExistingFile) && seen.add(candidate)) {
        urls.add(candidate);
      }
    }
    return urls;
  }

  Future<Map<String, bool>> _resolveLocalFileExistence(
    List<String> images,
  ) async {
    final resolved = <String, bool>{};
    for (final source in images) {
      final url = MediaStreamTarget.parse(
        source,
        baseHeaders: widget.imageHeaders,
      ).url;
      if (url.isEmpty ||
          url.startsWith('http://') ||
          url.startsWith('https://') ||
          url.startsWith('data:image/') ||
          resolved.containsKey(url)) {
        continue;
      }
      resolved[url] = await File(url).exists();
    }
    return resolved;
  }

  Future<void> _loadChapter(
    int index, {
    bool notifyChapterChange = true,
    bool forceRefresh = false,
  }) async {
    if (widget.chapters.isEmpty) {
      setState(() {
        _loading = false;
        _imageUrls = const <String>[];
        _errorMessage = '当前漫画暂无可用章节';
        _pendingChallenge = null;
      });
      return;
    }

    final generation = ++_loadGeneration;
    final safeIdx = index.clamp(0, widget.chapters.length - 1);
    final chapter = widget.chapters[safeIdx];
    _decodedDataUrls.clear();
    _localFileExists.clear();
    setState(() {
      _chapterIndex = safeIdx;
      _currentPageIndex = 0;
      _loading = true;
      _errorMessage = null;
      _pendingChallenge = null;
    });

    if (notifyChapterChange) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _loadGeneration) {
          widget.onChapterChanged?.call(safeIdx);
        }
      });
    }

    try {
      var images = <String>[];
      final refreshLoader = widget.onRefreshChapter;
      if (forceRefresh && refreshLoader != null) {
        images = await refreshLoader(chapter);
      } else if (widget.loadChapterImages != null) {
        images = await widget.loadChapterImages!(chapter);
      } else if (chapter.content != null && chapter.content!.trim().isNotEmpty) {
        images = await _extractUrlsFromText(chapter.content!);
      }
      final fileExistsMap = await _resolveLocalFileExistence(images);
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      _localFileExists
        ..clear()
        ..addAll(fileExistsMap);
      setState(() {
        _loading = false;
        _imageUrls = images;
        if (images.isEmpty) {
          _errorMessage = '本话未提取到可显示的漫画图片';
        }
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      if (images.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && generation == _loadGeneration) {
            _precacheNearby(0);
          }
        });
      }
    } on AntiBotChallengeException catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _imageUrls = const <String>[];
        _pendingChallenge = error;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _imageUrls = const <String>[];
        _errorMessage = '漫画章节加载失败: $error';
      });
    }
  }

  Future<void> _verifyAndRetry() async {
    final challenge = _pendingChallenge;
    final verifier = widget.onVerifyChallenge;
    if (challenge == null || verifier == null) {
      await _loadChapter(
        _chapterIndex,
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
      await _loadChapter(
        _chapterIndex,
        notifyChapterChange: false,
        forceRefresh: true,
      );
    }
  }

  void _openTocSheet() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '漫画话数目录 (${widget.chapters.length})',
        builder: (sheetContext) => SizedBox(
          height: 360,
          child: widget.chapters.isEmpty
              ? Center(
                  child: Text(
                    '暂无漫画目录',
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
                        vertical: 11,
                      ),
                      borderColor: active ? ctx.tokens.accent : null,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_loadChapter(index));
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
                              Icons.menu_book_rounded,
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

  Widget _buildImageItem(AppTokens tokens, String source, int index) {
    final target = MediaStreamTarget.parse(
      source,
      baseHeaders: widget.imageHeaders,
    );
    final url = target.url;
    final headers = target.headers.isEmpty ? null : target.headers;
    final pageSalt = _pageReloadSalts[index] ?? 0;
    final key = ValueKey<String>('$url#$pageSalt');

    Widget buildErrorCard(String reason) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: FloatingCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: <Widget>[
              Icon(Icons.broken_image_outlined, color: tokens.inkMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '第 ${index + 1} 页图片加载失败 ($reason)',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.inkSecondary, fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 8),
              MinimalPill(
                label: '重试',
                onTap: () {
                  if (url.startsWith('http://') || url.startsWith('https://')) {
                    unawaited(NetworkImage(url, headers: headers).evict());
                  }
                  setState(() {
                    _pageReloadSalts[index] = (_pageReloadSalts[index] ?? 0) + 1;
                  });
                },
              ),
            ],
          ),
        ),
      );
    }

    final mq = MediaQuery.maybeOf(context);
    int? cacheWidth;
    if (mq != null &&
        mq.size.width.isFinite &&
        mq.size.width > 0 &&
        mq.devicePixelRatio.isFinite &&
        mq.devicePixelRatio > 0) {
      cacheWidth = (mq.size.width * mq.devicePixelRatio).round().clamp(1, 4096);
    }

    if (url.startsWith('data:image/')) {
      final commaIdx = url.indexOf(',');
      if (commaIdx > 0) {
        try {
          var bytes = _decodedDataUrls.remove(url);
          if (bytes == null) {
            bytes = base64Decode(
              base64.normalize(url.substring(commaIdx + 1).trim()),
            );
            while (_decodedDataUrls.length >= _maxDecodedDataUrls) {
              _decodedDataUrls.remove(_decodedDataUrls.keys.first);
            }
          }
          _decodedDataUrls[url] = bytes;
          return Image.memory(
            bytes,
            key: key,
            cacheWidth: cacheWidth,
            fit: _webtoonMode ? BoxFit.fitWidth : BoxFit.contain,
            width: _webtoonMode ? double.infinity : null,
            errorBuilder: (_, error, _) => buildErrorCard('$error'),
          );
        } catch (error) {
          return buildErrorCard('$error');
        }
      }
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        key: key,
        headers: headers,
        cacheWidth: cacheWidth,
        fit: _webtoonMode ? BoxFit.fitWidth : BoxFit.contain,
        width: _webtoonMode ? double.infinity : null,
        loadingBuilder: (context, child, progress) {
          if (progress == null) {
            return child;
          }
          final expected = progress.expectedTotalBytes;
          final value = expected != null && expected > 0
              ? progress.cumulativeBytesLoaded / expected
              : null;
          return SizedBox(
            height: 220,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CircularProgressIndicator(value: value, strokeWidth: 2),
                  const SizedBox(height: 8),
                  Text(
                    '第 ${index + 1} 页加载中...',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
        },
        errorBuilder: (_, error, _) => buildErrorCard('$error'),
      );
    }

    if (_localFileExists[url] == true) {
      return Image.file(
        File(url),
        key: key,
        cacheWidth: cacheWidth,
        fit: _webtoonMode ? BoxFit.fitWidth : BoxFit.contain,
        width: _webtoonMode ? double.infinity : null,
        errorBuilder: (_, error, _) => buildErrorCard('$error'),
      );
    }
    return buildErrorCard('无效图片路径');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final currentChapter =
        widget.chapters.isEmpty ? null : widget.chapters[_chapterIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: _webtoonMode
                ? (_) => setState(() => _showOverlay = !_showOverlay)
                : (details) {
                    final width = MediaQuery.sizeOf(context).width;
                    final dx = details.localPosition.dx;
                    if (dx < width * 0.25) {
                      if (_currentPageIndex > 0) {
                        unawaited(
                          _pageController.previousPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          ),
                        );
                      } else if (_chapterIndex > 0) {
                        unawaited(_loadChapter(_chapterIndex - 1));
                      }
                    } else if (dx > width * 0.75) {
                      if (_currentPageIndex + 1 < _imageUrls.length) {
                        unawaited(
                          _pageController.nextPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                          ),
                        );
                      } else if (_chapterIndex + 1 < widget.chapters.length) {
                        unawaited(_loadChapter(_chapterIndex + 1));
                      }
                    } else {
                      setState(() => _showOverlay = !_showOverlay);
                    }
                  },
            child: _loading
                ? const CenteredLoading(
                    color: Colors.white,
                    semanticLabel: '正在加载漫画',
                  )
                : _imageUrls.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: FloatingCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  _errorMessage ?? '本话暂无图片',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    MinimalPill(
                                      label: _pendingChallenge != null &&
                                              widget.onVerifyChallenge != null
                                          ? '去验证'
                                          : '重试',
                                      selected: true,
                                      onTap: () => unawaited(_verifyAndRetry()),
                                    ),
                                    const SizedBox(width: 8),
                                    MinimalPill(
                                      label: '目录',
                                      onTap: _openTocSheet,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : _webtoonMode
                        ? InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 3.5,
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: EdgeInsets.zero,
                              itemCount: _imageUrls.length,
                              itemBuilder: (context, index) => _buildImageItem(
                                tokens,
                                _imageUrls[index],
                                index,
                              ),
                            ),
                          )
                        : PageView.builder(
                            controller: _pageController,
                            physics: _pageZoomed
                                ? const NeverScrollableScrollPhysics()
                                : null,
                            itemCount: _imageUrls.length,
                            onPageChanged: (idx) {
                              _pageZoomController.value = Matrix4.identity();
                              setState(() => _currentPageIndex = idx);
                              _precacheNearby(idx);
                            },
                            itemBuilder: (context, index) => GestureDetector(
                              onDoubleTap: _toggleDoubleTapZoom,
                              child: InteractiveViewer(
                                transformationController:
                                    index == _currentPageIndex
                                        ? _pageZoomController
                                        : null,
                                minScale: 1.0,
                                maxScale: 3.5,
                                child: Center(
                                  child: _buildImageItem(
                                    tokens,
                                    _imageUrls[index],
                                    index,
                                  ),
                                ),
                              ),
                            ),
                          ),
          ),
          if (_imageUrls.isNotEmpty)
            Positioned(
              right: 12,
              bottom: _showOverlay ? 88 : 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  _webtoonMode
                      ? '${currentChapter?.title ?? widget.book.title} (${_imageUrls.length}P)'
                      : '${_currentPageIndex + 1} / ${_imageUrls.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          if (_showOverlay)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    borderRadius: 16,
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          visualDensity: VisualDensity.compact,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                currentChapter?.title ?? widget.book.originName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        MinimalPill(
                          label: _webtoonMode ? '条漫' : '翻页',
                          selected: true,
                          onTap: () =>
                              setState(() => _webtoonMode = !_webtoonMode),
                        ),
                        const SizedBox(width: 6),
                        MinimalPill(
                          label: '目录',
                          onTap: _openTocSheet,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_showOverlay)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: FloatingCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        borderRadius: 20,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            MinimalPill(
                              label: '上一话',
                              onTap: _chapterIndex > 0
                                  ? () => unawaited(
                                        _loadChapter(_chapterIndex - 1),
                                      )
                                  : null,
                            ),
                            Text(
                              '第 ${_chapterIndex + 1} / ${widget.chapters.isEmpty ? 1 : widget.chapters.length} 话',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            MinimalPill(
                              label: '下一话',
                              selected: true,
                              onTap: _chapterIndex + 1 < widget.chapters.length
                                  ? () => unawaited(
                                        _loadChapter(_chapterIndex + 1),
                                      )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
