import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/book_download.dart';
import 'package:reader_app/app/book_download_dialogs.dart';
import 'package:reader_app/app/providers.dart';
import 'package:rule_engine/rule_engine.dart';

class ChapterDownloadRouteArgs {
  const ChapterDownloadRouteArgs(this.book, {this.initialChapters = const []});

  final Book book;
  final List<BookChapter> initialChapters;
}

class ChapterDownloadScreen extends ConsumerStatefulWidget {
  const ChapterDownloadScreen({super.key, required this.args});

  final ChapterDownloadRouteArgs args;
  Book get book => args.book;

  @override
  ConsumerState<ChapterDownloadScreen> createState() =>
      _ChapterDownloadScreenState();
}

class _ChapterDownloadScreenState extends ConsumerState<ChapterDownloadScreen> {
  List<BookChapter> _catalog = const [];
  final Set<String> _selectedIds = <String>{};
  final Set<String> _cachedIds = <String>{};
  BookDownloadFormat _format = BookDownloadFormat.txt;
  bool _applyReplaceRules = true;
  bool _loading = true;
  bool _preparing = false;
  bool _downloading = false;
  bool _cancelled = false;
  String? _catalogError;
  String? _result;
  BookDownloadProgress? _progress;

  static String _chapterKey(BookChapter chapter) =>
      chapter.id.isNotEmpty ? chapter.id : '${chapter.index}:${chapter.url}';

  @override
  void initState() {
    super.initState();
    unawaited(_loadCatalog());
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _catalogError = null;
    });
    try {
      final catalog = (!forceRefresh && widget.args.initialChapters.isNotEmpty)
          ? widget.args.initialChapters
          : await ref
                .read(onlineBookServiceProvider)
                .loadCatalogForDownload(
                  widget.book,
                  isCancelled: () => !mounted,
                );
      final cachedRows = await ref
          .read(chapterRepositoryProvider)
          .listChapters(widget.book.id);
      final cached = <String>{
        for (final row in cachedRows)
          if ((row.content ?? '').trim().isNotEmpty) _chapterKey(row),
      };
      if (!mounted) return;
      final sorted = [...catalog]..sort((a, b) => a.index.compareTo(b.index));
      final validIds = sorted.map(_chapterKey).toSet();
      setState(() {
        _catalog = sorted;
        _cachedIds
          ..clear()
          ..addAll(cached);
        if (forceRefresh) {
          _selectedIds.retainAll(validIds);
        } else {
          _selectedIds.clear();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _catalogError = '目录加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectTail(int count) {
    final downloadable = _catalog.where((c) => !c.isVolume).toList(growable: false);
    final start = downloadable.length > count ? downloadable.length - count : 0;
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(downloadable.sublist(start).map(_chapterKey));
    });
  }

  void _selectUncached() {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(
          _catalog
              .where((c) => !c.isVolume && !_cachedIds.contains(_chapterKey(c)))
              .map(_chapterKey),
        );
    });
  }

  void _invertSelection() {
    setState(() {
      for (final chapter in _catalog) {
        if (chapter.isVolume) continue;
        final key = _chapterKey(chapter);
        if (!_selectedIds.remove(key)) {
          _selectedIds.add(key);
        }
      }
    });
  }

  Future<void> _startDownload() async {
    if (_preparing || _downloading || _selectedIds.isEmpty) return;
    final selection = [
      for (final chapter in _catalog)
        if (!chapter.isVolume && _selectedIds.contains(_chapterKey(chapter)))
          chapter,
    ];
    final subset =
        selection.length != _catalog.where((c) => !c.isVolume).length;
    setState(() {
      _preparing = true;
      _cancelled = false;
      _result = null;
      _progress = null;
    });
    bool cancelled() => !mounted || _cancelled;
    try {
      if (!await confirmBookDownloadDirectory(context, ref) || !mounted) return;
      final online = ref.read(onlineBookServiceProvider);
      final downloadService = ref.read(bookDownloadServiceProvider);
      final storage = ref.read(bookFileStorageProvider);
      final activeRules = _applyReplaceRules
          ? ref
              .read(replaceRulesProvider)
              .where((r) => r.enabled)
              .toList(growable: false)
          : const <ReplaceRule>[];
      const replaceEngine = ReplaceRuleEngine();
      Uint8List? coverBytes;
      if (_format == BookDownloadFormat.epub &&
          (widget.book.effectiveCoverUrl?.trim().isNotEmpty ?? false)) {
        try {
          coverBytes = await ref
              .read(bookCoverCacheProvider)
              .load(widget.book.effectiveCoverUrl!.trim())
              .timeout(const Duration(seconds: 4));
        } catch (_) {
          coverBytes = null;
        }
      }
      final downloadConcurrency = ref
          .read(appSettingsProvider)
          .sourceSettings
          .downloadConcurrency
          .clamp(1, 8);
      setState(() => _downloading = true);
      final output = await ref
          .read(bookDirectoryMigrationProvider)
          .withFiles(
            () => downloadService.download(
              book: widget.book,
              storage: storage,
              loadChapters: () async => selection,
              loadContent: (chapter) => online.loadChapterForDownload(
                widget.book,
                chapter,
                isCancelled: cancelled,
              ),
              selectedSubset: subset,
              format: _format,
              concurrency: downloadConcurrency,
              maxRetries: 2,
              coverBytes: coverBytes,
              transformContent: activeRules.isEmpty
                  ? null
                  : (content) => replaceEngine.apply(
                      content,
                      activeRules,
                      bookTitle: widget.book.title,
                      sourceUrl: widget.book.sourceUrl,
                    ),
              onProgress: (progress) {
                if (!cancelled()) setState(() => _progress = progress);
              },
              isCancelled: cancelled,
            ),
          );
      if (mounted) setState(() => _result = '已下载：${output.path}');
    } on BookDownloadCancelled {
      if (mounted) setState(() => _result = '下载已取消');
    } on FileSystemException {
      if (mounted) {
        setState(() => _result = '无法写入书籍存储目录，请在阅读设置中检查');
      }
    } catch (error) {
      if (mounted) setState(() => _result = '下载失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _preparing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectable = _catalog.where((chapter) => !chapter.isVolume).length;
    final progress = _progress;
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('分章下载'),
        actions: [
          IconButton(
            tooltip: '刷新目录',
            onPressed: _loading || _downloading
                ? null
                : () => unawaited(_loadCatalog(forceRefresh: true)),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(
                widget.book.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_catalogError != null)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_catalogError!),
                      TextButton(
                        onPressed: () => unawaited(_loadCatalog(forceRefresh: true)),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                ),
              )
            else if (selectable == 0)
              const Expanded(child: Center(child: Text('目录中没有可下载的章节')))
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text('已选 ${_selectedIds.length} / $selectable 章'),
                    TextButton(
                      onPressed: _preparing || _selectedIds.length == selectable
                          ? null
                          : () => setState(() {
                              for (final chapter in _catalog) {
                                if (!chapter.isVolume) {
                                  _selectedIds.add(_chapterKey(chapter));
                                }
                              }
                            }),
                      child: const Text('全选'),
                    ),
                    TextButton(
                      onPressed: _preparing ? null : _invertSelection,
                      child: const Text('反选'),
                    ),
                    TextButton(
                      onPressed: _preparing ? null : _selectUncached,
                      child: const Text('未缓存'),
                    ),
                    TextButton(
                      onPressed: _preparing ? null : () => _selectTail(50),
                      child: const Text('后50章'),
                    ),
                    TextButton(
                      onPressed: _preparing ? null : () => _selectTail(100),
                      child: const Text('后100章'),
                    ),
                    TextButton(
                      onPressed: _preparing || _selectedIds.isEmpty
                          ? null
                          : () => setState(_selectedIds.clear),
                      child: const Text('清空'),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    MinimalPill(
                      label: 'TXT',
                      selected: _format == BookDownloadFormat.txt,
                      onTap: _preparing
                          ? null
                          : () => setState(() => _format = BookDownloadFormat.txt),
                    ),
                    MinimalPill(
                      label: 'EPUB',
                      selected: _format == BookDownloadFormat.epub,
                      onTap: _preparing
                          ? null
                          : () => setState(() => _format = BookDownloadFormat.epub),
                    ),
                    FilterChip(
                      label: const Text('应用替换净化'),
                      selected: _applyReplaceRules,
                      onSelected: _preparing
                          ? null
                          : (value) => setState(() => _applyReplaceRules = value),
                    ),
                  ],
                ),
              ),
              const HairlineDivider(),
              Expanded(
                child: ListView.builder(
                  itemCount: _catalog.length,
                  itemBuilder: (context, index) {
                    final chapter = _catalog[index];
                    if (chapter.isVolume) {
                      return ListTile(
                        title: Text(
                          chapter.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      );
                    }
                    final key = _chapterKey(chapter);
                    final cached = _cachedIds.contains(key);
                    return CheckboxListTile(
                      value: _selectedIds.contains(key),
                      title: Text(chapter.title),
                      secondary: cached
                          ? Text(
                              '已缓存',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: tokens.inkMuted),
                            )
                          : null,
                      onChanged: _preparing
                          ? null
                          : (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selectedIds.add(key);
                                } else {
                                  _selectedIds.remove(key);
                                }
                              });
                            },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_result != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SelectableText(_result!),
                      ),
                    if (_downloading) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: tokens.cardSurfaceSubtle,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: tokens.hairlineBorder,
                            width: tokens.hairlineWidth,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _cancelled ? '正在取消…' : '正在下载章节…',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: tokens.inkPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${progress?.completed ?? 0} / ${progress?.total ?? _selectedIds.length} 章',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: tokens.inkSecondary,
                                              fontFeatures: const <FontFeature>[
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  progress == null || progress.total <= 0
                                      ? '--'
                                      : '${((progress.completed / progress.total).clamp(0.0, 1.0) * 100).round()}%',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        color: tokens.accent,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: progress == null || progress.total <= 0
                                    ? null
                                    : progress.completed / progress.total,
                                minHeight: 6,
                                backgroundColor: tokens.hairlineBorder,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  tokens.accent,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  size: 13,
                                  color: tokens.inkMuted,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    '取消时会自动清理未完成的临时文件，不影响已有文件',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: tokens.inkMuted,
                                          fontSize: 11.5,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: _cancelled
                            ? null
                            : () => setState(() => _cancelled = true),
                        child: const Text('取消下载'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: _preparing || _selectedIds.isEmpty
                            ? null
                            : _startDownload,
                        child: Text(
                          _format == BookDownloadFormat.epub
                              ? '导出所选为 EPUB'
                              : '下载所选章节',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
