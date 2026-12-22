import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_directory_migration.dart';
import 'package:reader_app/app/book_download.dart';
import 'package:reader_app/app/providers.dart';

enum _DestinationAction { choose, useDefault }

typedef WholeBookDownload =
    Future<File> Function(
      void Function(BookDownloadProgress) onProgress,
      bool Function() isCancelled,
    );

/// Suggests a user-visible directory without taking the user to settings.
Future<bool> confirmBookDownloadDirectory(
  BuildContext context,
  WidgetRef ref,
) async {
  if (ref.read(bookFileStorageProvider).customPath != null) return true;
  final choice = await showAppDialog<_DestinationAction>(
    context: context,
    builder: (dialogContext) {
      void choose(_DestinationAction? action) =>
          Navigator.of(dialogContext).pop(action);
      const buttonPadding = EdgeInsets.symmetric(horizontal: 6);
      final textStyle = TextButton.styleFrom(padding: buttonPadding);
      Widget cancel() => TextButton(
        style: textStyle,
        onPressed: () => choose(null),
        child: const Text('取消'),
      );
      Widget useDefault() => TextButton(
        style: textStyle,
        onPressed: () => choose(_DestinationAction.useDefault),
        child: const Text('用默认目录'),
      );
      Widget chooseFolder() => FilledButton(
        style: FilledButton.styleFrom(padding: buttonPadding),
        onPressed: () => choose(_DestinationAction.choose),
        child: const Text('选择目录'),
      );

      final availableWidth = MediaQuery.sizeOf(dialogContext).width - 128;
      final scaledLabel = MediaQuery.textScalerOf(dialogContext).scale(14);
      final stackActions = availableWidth < scaledLabel * 14;
      final tokens = dialogContext.tokens;
      return AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.folder_open_outlined,
                size: 18,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('选择书籍存储目录')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.cardSurfaceSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: tokens.hairlineBorder,
                  width: tokens.hairlineWidth,
                ),
              ),
              child: Text(
                '建议选择公共目录，方便在文件管理器中找到下载的书籍。也可以继续使用应用默认目录。',
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  color: tokens.inkSecondary,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (stackActions)
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 6,
                overflowSpacing: 6,
                children: [cancel(), useDefault(), chooseFolder()],
              )
            else
              Row(
                children: [
                  Expanded(flex: 2, child: cancel()),
                  const SizedBox(width: 4),
                  Expanded(flex: 4, child: useDefault()),
                  const SizedBox(width: 4),
                  Expanded(flex: 4, child: chooseFolder()),
                ],
              ),
          ],
        ),
      );
    },
  );
  if (!context.mounted || choice == null) return false;
  if (choice == _DestinationAction.useDefault) return true;
  try {
    final path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择书籍存储目录',
    );
    if (!context.mounted || path == null) return false;
    final result = await ref
        .read(bookFileDirectoryProvider.notifier)
        .moveTo(path);
    if (!context.mounted) return false;
    if (result.oldCopiesKept > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('目录已切换，旧目录有 ${result.oldCopiesKept} 个副本未删除。')),
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is BookDirectoryMigrationException
                ? error.message
                : '无法切换到该目录，请选择应用可写的文件夹。',
          ),
        ),
      );
    }
    return false;
  }
}

Future<void> showWholeBookDownload(
  BuildContext context, {
  required WholeBookDownload download,
}) async {
  final result = await showAppDialog<({String? path, String? error})>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _WholeBookDownloadDialog(download: download),
  );
  if (!context.mounted || result == null) return;
  final message = result.error ?? '已下载：${result.path}';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class _WholeBookDownloadDialog extends StatefulWidget {
  const _WholeBookDownloadDialog({required this.download});

  final WholeBookDownload download;

  @override
  State<_WholeBookDownloadDialog> createState() =>
      _WholeBookDownloadDialogState();
}

class _WholeBookDownloadDialogState extends State<_WholeBookDownloadDialog> {
  BookDownloadProgress? _progress;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    // Push the dialog before starting any I/O or reporting a synchronous error.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
  }

  Future<void> _run() async {
    try {
      final file = await widget.download((progress) {
        if (mounted && !_cancelled) setState(() => _progress = progress);
      }, () => _cancelled || !mounted);
      if (mounted) Navigator.of(context).pop((path: file.path, error: null));
    } on BookDownloadCancelled {
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      final message = error is FileSystemException
          ? '无法写入书籍存储目录，请在阅读设置中检查'
          : '下载失败：$error';
      Navigator.of(context).pop((path: null, error: message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final fraction = progress == null || progress.total <= 0
        ? null
        : (progress.completed / progress.total).clamp(0.0, 1.0);
    final phaseTitle = _cancelled
        ? '正在取消…'
        : progress == null
        ? '正在准备目录…'
        : '正在下载章节…';
    final countText = progress == null
        ? '正在获取章节列表'
        : '${progress.completed} / ${progress.total} 章';
    final percentText = fraction == null ? '--' : '${(fraction * 100).round()}%';

    return PopScope(
      canPop: false,
      child: AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _cancelled ? Icons.hourglass_top_rounded : Icons.download_rounded,
                size: 18,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('全文下载')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              liveRegion: _cancelled,
                              child: Text(
                                phaseTitle,
                                style: text.bodyMedium?.copyWith(
                                  color: tokens.inkPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              countText,
                              style: text.bodySmall?.copyWith(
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
                        percentText,
                        style: text.titleLarge?.copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: fraction,
                      minHeight: 6,
                      backgroundColor: tokens.hairlineBorder,
                      valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                      semanticsLabel: '下载进度',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 14, color: tokens.inkMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '取消时会自动清理未完成的临时文件，不影响已有文件',
                    style: text.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _cancelled
                ? null
                : () => setState(() => _cancelled = true),
            child: Text(_cancelled ? '正在清理…' : '取消下载'),
          ),
        ],
      ),
    );
  }
}
