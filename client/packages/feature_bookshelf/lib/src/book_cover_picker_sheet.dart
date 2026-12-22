import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a bottom sheet letting the user assign an individual custom cover for
/// [book] (uploading a new <=3MB image or choosing from the managed cover
/// library). Individual covers always take priority over the unified default
/// cover and the book's own cover.
Future<void> showBookCoverPickerSheet({
  required BuildContext context,
  required Book book,
  required List<BookCoverAsset> uploadedCovers,
  required Future<BookCoverAsset?> Function()? onUploadCover,
  required Future<void> Function(String? customCoverPath) onSelectCover,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '设置书籍封面',
    builder: (sheetContext) => _BookCoverPickerContent(
      book: book,
      initialCovers: uploadedCovers,
      onUploadCover: onUploadCover,
      onSelectCover: onSelectCover,
    ),
  );
}

class _BookCoverPickerContent extends StatefulWidget {
  const _BookCoverPickerContent({
    required this.book,
    required this.initialCovers,
    required this.onUploadCover,
    required this.onSelectCover,
  });

  final Book book;
  final List<BookCoverAsset> initialCovers;
  final Future<BookCoverAsset?> Function()? onUploadCover;
  final Future<void> Function(String? customCoverPath) onSelectCover;

  @override
  State<_BookCoverPickerContent> createState() =>
      _BookCoverPickerContentState();
}

class _BookCoverPickerContentState extends State<_BookCoverPickerContent> {
  late List<BookCoverAsset> _covers = List<BookCoverAsset>.from(
    widget.initialCovers,
  );
  bool _busy = false;
  String? _error;

  String _sourceLabel(BuildContext context) {
    if (widget.book.hasCustomCover) return '当前：单独设置（最高优先级）';
    if (hasAnyBookCover(widget.book.coverUrl)) {
      return widget.book.isLocal ? '当前：书籍内置封面' : '当前：在线原封面';
    }
    final unified = BookCoverImageScope.maybeOf(context)?.defaultCoverUrl;
    if (hasAnyBookCover(unified)) return '当前：统一默认书封';
    return '当前：默认布面封面';
  }

  Future<void> _handleUpload() async {
    final uploader = widget.onUploadCover;
    if (uploader == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final asset = await uploader();
      if (!mounted || asset == null) return;
      final alreadyHas = _covers.any((e) => e.path == asset.path);
      if (!alreadyHas) {
        _covers = <BookCoverAsset>[asset, ..._covers];
      }
      await widget.onSelectCover(asset.path);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSelect(String? path) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSelectCover(path);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final book = widget.book;
    final currentCustom = book.customCoverUrl?.trim();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FloatingCard(
              elevated: false,
              backgroundColor: tokens.cardSurfaceSubtle,
              borderRadius: 14,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 48,
                    height: 64,
                    child: MinimalBookCover(
                      title: book.title,
                      author: book.author,
                      mediaLabel: book.isLocal ? '本地' : '在线',
                      coverUrl: book.effectiveCoverUrl,
                      local: book.isLocal,
                      borderRadius: 7,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _sourceLabel(context),
                          style: TextStyle(
                            color: book.hasCustomCover
                                ? tokens.accent
                                : tokens.inkSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '单独设置的封面优先级高于统一默认书封',
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...<Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .error
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: <Widget>[
                if (widget.onUploadCover != null)
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('book-cover-upload-btn'),
                      onPressed: _busy ? null : _handleUpload,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_rounded, size: 18),
                      label: const Text('上传图片 (≤3MB)'),
                    ),
                  ),
                if (book.hasCustomCover) ...<Widget>[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('book-cover-reset-btn'),
                    onPressed: _busy ? null : () => unawaited(_handleSelect(null)),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('恢复默认'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '从已上传书封中选择（${_covers.length} 张）',
              style: TextStyle(
                color: tokens.inkSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            if (_covers.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 24),
                decoration: BoxDecoration(
                  color: tokens.cardSurfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.hairlineBorder,
                    width: tokens.hairlineWidth,
                  ),
                ),
                child: Center(
                  child: Text(
                    '暂无已上传图片，可直接点击上方「上传图片」',
                    style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _covers.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (context, index) {
                  final asset = _covers[index];
                  final selected = currentCustom == asset.path;
                  return GestureDetector(
                    onTap: _busy
                        ? null
                        : () => unawaited(_handleSelect(asset.path)),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? tokens.accent
                              : tokens.hairlineBorder,
                          width: selected ? 2.0 : tokens.hairlineWidth,
                        ),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(selected ? 2 : 0),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            MinimalBookCover(
                              title: '',
                              author: '',
                              mediaLabel: '',
                              coverUrl: asset.path,
                              showEditorialText: false,
                              showMediaBadge: false,
                              borderRadius: selected ? 8 : 9,
                            ),
                            if (selected)
                              Positioned(
                                right: 5,
                                top: 5,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: tokens.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 12,
                                    color: tokens.canvasBg,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
