import 'dart:async';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_download.dart';
import 'package:reader_app/app/book_download_dialogs.dart';
import 'package:reader_app/app/providers.dart';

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
  final Set<int> _selected = {};
  bool _loading = true;
  bool _preparing = false;
  bool _downloading = false;
  bool _cancelled = false;
  String? _catalogError;
  String? _result;
  BookDownloadProgress? _progress;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCatalog());
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _catalogError = null;
    });
    try {
      final catalog = widget.args.initialChapters.isNotEmpty
          ? widget.args.initialChapters
          : await ref
                .read(onlineBookServiceProvider)
                .loadCatalogForDownload(
                  widget.book,
                  isCancelled: () => !mounted,
                );
      if (!mounted) return;
      setState(() {
        _catalog = [...catalog]..sort((a, b) => a.index.compareTo(b.index));
        _selected.clear();
      });
    } catch (_) {
      if (mounted) setState(() => _catalogError = '目录加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startDownload() async {
    if (_preparing || _downloading || _selected.isEmpty) return;
    final selection = [
      for (var i = 0; i < _catalog.length; i++)
        if (_selected.contains(i)) _catalog[i],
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
    return Scaffold(
      backgroundColor: context.tokens.canvasBg,
      appBar: AppBar(title: const Text('分章下载')),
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
                        onPressed: _loadCatalog,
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
                  spacing: 8,
                  children: [
                    Text('已选 ${_selected.length} / $selectable 章'),
                    TextButton(
                      onPressed: _preparing || _selected.length == selectable
                          ? null
                          : () => setState(() {
                              for (var i = 0; i < _catalog.length; i++) {
                                if (!_catalog[i].isVolume) _selected.add(i);
                              }
                            }),
                      child: const Text('全选'),
                    ),
                    TextButton(
                      onPressed: _preparing || _selected.isEmpty
                          ? null
                          : () => setState(_selected.clear),
                      child: const Text('清空'),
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
                    return CheckboxListTile(
                      value: _selected.contains(index),
                      title: Text(chapter.title),
                      onChanged: _preparing
                          ? null
                          : (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selected.add(index);
                                } else {
                                  _selected.remove(index);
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
                      Text(
                        _cancelled
                            ? '正在取消…'
                            : '${progress?.completed ?? 0} / ${progress?.total ?? _selected.length} 章',
                      ),
                      LinearProgressIndicator(
                        value: progress == null
                            ? null
                            : progress.completed / progress.total,
                      ),
                      TextButton(
                        onPressed: _cancelled
                            ? null
                            : () => setState(() => _cancelled = true),
                        child: const Text('取消下载'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: _preparing || _selected.isEmpty
                            ? null
                            : _startDownload,
                        child: const Text('下载所选章节'),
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
