import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/app_log_store.dart';

/// Shows runtime logs directly in a floating sheet on the current screen
/// (opened from Bookshelf -> More -> 查看日志) with icon-only copy and clear
/// actions placed next to the close button.
Future<void> showAppRuntimeLogSheet(
  BuildContext context, {
  AppLogStore? store,
}) {
  final effectiveStore = store ?? AppLogStore.instance;
  void showToast(BuildContext ctx, String message) {
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  return showFloatingSheet<void>(
    context: context,
    title: '运行日志',
    titleActions: <Widget>[
      ValueListenableBuilder<int>(
        valueListenable: effectiveStore.revision,
        builder: (btnContext, _, _) {
          final hasLogs = effectiveStore.entries.isNotEmpty;
          final iconColor = btnContext.tokens.inkSecondary;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                key: const ValueKey('runtime-log-copy-all'),
                tooltip: '复制',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.copy_rounded, size: 18, color: iconColor),
                onPressed: !hasLogs
                    ? null
                    : () => unawaited(() async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: effectiveStore.formatRuntimeText(),
                          ),
                        );
                        if (btnContext.mounted) {
                          showToast(btnContext, '已复制日志');
                        }
                      }()),
              ),
              IconButton(
                key: const ValueKey('runtime-log-clear-all'),
                tooltip: '一键清除',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: iconColor,
                ),
                onPressed: !hasLogs
                    ? null
                    : () {
                        effectiveStore.clearRuntime();
                        showToast(btnContext, '已清除运行日志');
                      },
              ),
            ],
          );
        },
      ),
    ],
    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    builder: (sheetContext) => _RuntimeLogSheetBody(store: effectiveStore),
  );
}

class _RuntimeLogSheetBody extends StatefulWidget {
  const _RuntimeLogSheetBody({required this.store});

  final AppLogStore store;

  @override
  State<_RuntimeLogSheetBody> createState() => _RuntimeLogSheetBodyState();
}

class _RuntimeLogSheetBodyState extends State<_RuntimeLogSheetBody> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToBottom();
    widget.store.revision.addListener(_handleNewLog);
  }

  @override
  void dispose() {
    widget.store.revision.removeListener(_handleNewLog);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleNewLog() {
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final listHeight = (MediaQuery.sizeOf(context).height * 0.45).clamp(
      140.0,
      420.0,
    );

    return ValueListenableBuilder<int>(
      valueListenable: widget.store.revision,
      builder: (context, _, _) {
        final entries = widget.store.entries;
        final fullText = widget.store.formatRuntimeText();
        final dateKey = widget.store.currentDateKey;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '$dateKey · 每日自动清理',
              style: textTheme.bodySmall?.copyWith(
                color: tokens.inkMuted,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    '暂无运行日志',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.inkMuted,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: listHeight,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: SelectableText(
                    fullText,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkPrimary,
                      fontFamily: 'monospace',
                      height: 1.55,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Persistent timestamped `.txt` error log list opened from About -> 错误日志.
/// Shows an empty page when no error log files exist (no placeholder card).
class ErrorLogScreen extends StatefulWidget {
  const ErrorLogScreen({
    super.key,
    this.store,
    this.onExportFile,
  });

  final AppLogStore? store;
  final Future<String> Function(String filePath)? onExportFile;

  @override
  State<ErrorLogScreen> createState() => _ErrorLogScreenState();
}

class _ErrorLogScreenState extends State<ErrorLogScreen> {
  AppLogStore get _store => widget.store ?? AppLogStore.instance;

  bool _loading = true;
  String? _busyPath;
  List<ErrorLogFileInfo> _files = const <ErrorLogFileInfo>[];
  String? _expandedPath;
  final Map<String, String> _contentCache = <String, String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final files = await _store.listErrorLogs();
    if (!mounted) return;
    setState(() {
      _files = files;
      _loading = false;
      final validPaths = files.map((f) => f.path).toSet();
      _contentCache.removeWhere((k, _) => !validPaths.contains(k));
      if (_expandedPath != null && !validPaths.contains(_expandedPath)) {
        _expandedPath = null;
      }
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  Future<void> _toggleExpand(ErrorLogFileInfo file) async {
    if (_expandedPath == file.path) {
      setState(() => _expandedPath = null);
      return;
    }
    var content = _contentCache[file.path];
    if (content == null) {
      content = await _store.readErrorLogFile(file.path);
      if (!mounted) return;
      _contentCache[file.path] = content;
    }
    setState(() => _expandedPath = file.path);
  }

  Future<void> _export(ErrorLogFileInfo file) async {
    if (_busyPath != null) return;
    setState(() => _busyPath = file.path);
    try {
      final msg = await (widget.onExportFile ?? _store.exportErrorLogFile)(
        file.path,
      );
      if (mounted) _showMessage(msg);
    } catch (error) {
      if (mounted) _showMessage('导出失败: $error');
    } finally {
      if (mounted) setState(() => _busyPath = null);
    }
  }

  Future<void> _delete(ErrorLogFileInfo file) async {
    if (_busyPath != null) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除错误日志'),
        content: Text('确定删除 ${file.name} 吗？删除后无法恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyPath = file.path);
    try {
      await _store.deleteErrorLogFile(file.path);
      if (mounted) _showMessage('已删除 ${file.name}');
    } finally {
      if (mounted) setState(() => _busyPath = null);
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('错误日志'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _loading || _busyPath != null
                ? null
                : () => unawaited(_reload()),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _files.isEmpty
          ? const SizedBox.shrink()
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              itemCount: _files.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final file = _files[index];
                final expanded = _expandedPath == file.path;
                final busy = _busyPath == file.path;
                final content = _contentCache[file.path] ?? '';

                return FloatingCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => unawaited(_toggleExpand(file)),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.description_outlined,
                              size: 20,
                              color: tokens.inkSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    file.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall?.copyWith(
                                      color: tokens.inkPrimary,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    AppLogStore.formatBytes(file.bytes),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: ValueKey('error-log-export-${file.name}'),
                              tooltip: '导出 TXT',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.download_outlined,
                                size: 19,
                                color: tokens.inkSecondary,
                              ),
                              onPressed: busy
                                  ? null
                                  : () => unawaited(_export(file)),
                            ),
                            IconButton(
                              key: ValueKey('error-log-delete-${file.name}'),
                              tooltip: '删除',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
                                color: tokens.inkSecondary,
                              ),
                              onPressed: busy
                                  ? null
                                  : () => unawaited(_delete(file)),
                            ),
                          ],
                        ),
                      ),
                      if (expanded && content.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        const HairlineDivider(),
                        const SizedBox(height: 10),
                        SelectableText(
                          content,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkPrimary,
                            fontFamily: 'monospace',
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}
