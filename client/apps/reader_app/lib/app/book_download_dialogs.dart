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
      return AlertDialog(
        scrollable: true,
        title: const _DownloadDialogHeading(
          title: '选择书籍存储目录',
          icon: Icons.folder_open_outlined,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '建议选择公共目录，方便在文件管理器中找到下载的书籍。也可以继续用默认目录。',
              style: Theme.of(dialogContext).textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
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
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fraction = progress == null || progress.total <= 0
        ? null
        : (progress.completed / progress.total).clamp(0.0, 1.0);
    final status = _cancelled
        ? '正在取消…'
        : progress == null
        ? '正在准备目录…'
        : '${progress.completed} / ${progress.total} 章';

    return PopScope(
      canPop: false,
      child: AlertDialog(
        scrollable: true,
        title: const _DownloadDialogHeading(
          title: '全文下载',
          icon: Icons.download_rounded,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: _cancelled,
                    child: Text(status, style: text.bodyMedium),
                  ),
                ),
                if (fraction != null) ...[
                  const SizedBox(width: 12),
                  Text(
                    '${(fraction * 100).round()}%',
                    style: text.labelLarge?.copyWith(color: colors.primary),
                    textAlign: TextAlign.end,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
              value: fraction,
              semanticsLabel: '下载进度',
            ),
          ],
        ),
        actions: [
          OutlinedButton(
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

class _DownloadDialogHeading extends StatelessWidget {
  const _DownloadDialogHeading({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    return Row(
      children: [
        DecoratedBox(
          decoration: finish.decoration(
            tokens,
            AppSurfaceRole.pill,
            elevated: false,
            selected: true,
          ),
          child: finish.adorn(
            tokens,
            AppSurfaceRole.pill,
            Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(icon, size: 20, color: colors.onPrimaryContainer),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(child: Text(title)),
      ],
    );
  }
}
