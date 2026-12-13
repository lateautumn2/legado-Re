import 'dart:async';
import 'dart:io';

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
  final choice = await showDialog<_DestinationAction>(
    context: context,
    builder: (dialogContext) {
      void choose(_DestinationAction? action) =>
          Navigator.of(dialogContext).pop(action);
      final buttonStyle = TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
      );
      return AlertDialog(
        title: const Text('选择书籍存储目录'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('建议选择可写的公共目录，下载后更容易在文件管理器里找到。也可以继续使用默认目录。'),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: buttonStyle,
                    onPressed: () => choose(null),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextButton(
                    style: buttonStyle,
                    onPressed: () => choose(_DestinationAction.useDefault),
                    child: const Text('用默认目录'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed: () => choose(_DestinationAction.choose),
                    child: const Text('选择目录'),
                  ),
                ),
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
  final result = await showDialog<({String? path, String? error})>(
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
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('全文下载'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _cancelled
                  ? '正在取消…'
                  : progress == null
                  ? '正在准备目录…'
                  : '${progress.completed} / ${progress.total} 章',
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: progress == null
                  ? null
                  : progress.completed / progress.total,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _cancelled
                ? null
                : () => setState(() => _cancelled = true),
            child: const Text('取消下载'),
          ),
        ],
      ),
    );
  }
}
