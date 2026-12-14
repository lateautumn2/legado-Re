import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SourceManageScreen extends StatefulWidget {
  const SourceManageScreen({
    super.key,
    required this.sources,
    required this.onToggleSource,
    this.onImportJsonText,
    this.onImportJsonFile,
    this.onDeleteSource,
    this.onCreateSource,
    this.onEditSource,
    this.onDebugSource,
    this.onValidateSource,
    this.onLoginSource,
    this.onSearchSource,
    this.onEditSourceVariable,
  });

  final List<BookSource> sources;
  final void Function(String url, bool enabled) onToggleSource;
  final Future<int> Function(String rawJson)? onImportJsonText;
  final Future<int> Function()? onImportJsonFile;
  final ValueChanged<String>? onDeleteSource;
  final VoidCallback? onCreateSource;
  final ValueChanged<BookSource>? onEditSource;
  final ValueChanged<BookSource>? onDebugSource;
  final Future<bool> Function(BookSource source)? onValidateSource;
  final FutureOr<void> Function(BookSource source)? onLoginSource;
  final ValueChanged<BookSource>? onSearchSource;
  final FutureOr<void> Function(BookSource source)? onEditSourceVariable;

  @override
  State<SourceManageScreen> createState() => _SourceManageScreenState();
}

enum _SourceQuickFilter { all, searchable, enabled }

enum _SourceMenuAction { create, validate }

enum _SourceRowAction { login, search, debug, variable, delete }

class _SourceManageScreenState extends State<SourceManageScreen> {
  static const _sourceTagPadding = EdgeInsets.symmetric(
    horizontal: 7,
    vertical: 2.5,
  );
  final _moreMenuAnchor = GlobalKey();
  final Map<String, GlobalKey> _rowMenuAnchors = <String, GlobalKey>{};
  final TextEditingController _filterController = TextEditingController();
  String _filter = '';
  _SourceQuickFilter _quickFilter = _SourceQuickFilter.all;
  bool _validating = false;
  int _validatedDone = 0;
  int _validatedTotal = 0;

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  List<BookSource> get _filteredSources {
    Iterable<BookSource> current = widget.sources;
    switch (_quickFilter) {
      case _SourceQuickFilter.all:
        break;
      case _SourceQuickFilter.searchable:
        current = current.where(
          (source) => source.searchUrl != null && source.searchUrl!.isNotEmpty,
        );
      case _SourceQuickFilter.enabled:
        current = current.where((source) => source.enabled);
    }
    if (_filter.isEmpty) {
      return current.toList(growable: false);
    }
    final q = _filter.toLowerCase();
    return current
        .where(
          (source) =>
              source.name.toLowerCase().contains(q) ||
              source.group.toLowerCase().contains(q) ||
              source.url.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  Future<void> _openMoreMenu() async {
    final action = await showFloatingMenu<_SourceMenuAction>(
      context: context,
      anchorKey: _moreMenuAnchor,
      items: [
        if (widget.onCreateSource != null)
          const FloatingMenuItem(
            value: _SourceMenuAction.create,
            label: '新建书源',
            icon: Icons.add_rounded,
          ),
        if (widget.onValidateSource != null)
          const FloatingMenuItem(
            value: _SourceMenuAction.validate,
            label: '校验当前书源',
            icon: Icons.fact_check_outlined,
          ),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case _SourceMenuAction.create:
        widget.onCreateSource?.call();
      case _SourceMenuAction.validate:
        await _validateVisibleSources();
      case null:
        break;
    }
  }

  Future<void> _openRowMenu(BookSource source) async {
    final anchorKey = _rowMenuAnchors[source.url];
    if (anchorKey == null) return;
    final items = <FloatingMenuItem<_SourceRowAction>>[
      if (widget.onLoginSource != null)
        const FloatingMenuItem(
          value: _SourceRowAction.login,
          label: '登录',
          icon: Icons.login_rounded,
        ),
      if (widget.onSearchSource != null)
        const FloatingMenuItem(
          value: _SourceRowAction.search,
          label: '搜索',
          icon: Icons.search_rounded,
        ),
      if (widget.onDebugSource != null)
        const FloatingMenuItem(
          value: _SourceRowAction.debug,
          label: '调试',
          icon: Icons.bug_report_outlined,
        ),
      if (widget.onEditSourceVariable != null)
        const FloatingMenuItem(
          value: _SourceRowAction.variable,
          label: '变量',
          icon: Icons.tune_rounded,
        ),
      if (widget.onDeleteSource != null)
        const FloatingMenuItem(
          value: _SourceRowAction.delete,
          label: '删除',
          icon: Icons.delete_outline_rounded,
        ),
    ];
    if (items.isEmpty) return;
    final action = await showFloatingMenu<_SourceRowAction>(
      context: context,
      anchorKey: anchorKey,
      items: items,
    );
    if (!mounted) return;
    switch (action) {
      case _SourceRowAction.login:
        await widget.onLoginSource?.call(source);
      case _SourceRowAction.search:
        widget.onSearchSource?.call(source);
      case _SourceRowAction.debug:
        widget.onDebugSource?.call(source);
      case _SourceRowAction.variable:
        await widget.onEditSourceVariable?.call(source);
      case _SourceRowAction.delete:
        widget.onDeleteSource?.call(source.url);
      case null:
        break;
    }
  }

  Future<void> _validateVisibleSources() async {
    final validator = widget.onValidateSource;
    final visible = _filteredSources;
    if (validator == null || visible.isEmpty || _validating) {
      return;
    }
    setState(() {
      _validating = true;
      _validatedDone = 0;
      _validatedTotal = visible.length;
    });
    var passCount = 0;
    for (final source in visible) {
      bool ok = false;
      try {
        ok = await validator(source);
      } catch (_) {
        ok = false;
      }
      if (!mounted) {
        return;
      }
      if (ok) passCount++;
      setState(() => _validatedDone++);
    }
    if (mounted) {
      setState(() => _validating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('校验完成: $passCount / ${visible.length} 个书源有效'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final visible = _filteredSources;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('书源管理'),
        actions: <Widget>[
          MinimalPill(
            label: '导入书源',
            icon: Icons.add_rounded,
            selected: true,
            onTap: () => _showImportSheet(context),
          ),
          if (widget.onCreateSource != null || widget.onValidateSource != null)
            IconButton(
              key: _moreMenuAnchor,
              tooltip: '更多操作',
              icon: const Icon(Icons.more_vert_rounded),
              onPressed: _openMoreMenu,
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_validating) ...<Widget>[
            LinearProgressIndicator(
              value: _validatedTotal > 0
                  ? _validatedDone / _validatedTotal
                  : null,
              minHeight: 2,
              color: tokens.accent,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '正在校验书源 $_validatedDone / $_validatedTotal ...',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: FloatingCard(
              elevated: false,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              borderRadius: 14,
              child: Row(
                children: <Widget>[
                  Icon(Icons.search_rounded, size: 18, color: tokens.inkMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _filterController,
                      onChanged: (value) =>
                          setState(() => _filter = value.trim()),
                      decoration: InputDecoration(
                        hintText: '筛选书源名称、分组或域名 (${widget.sources.length})',
                        hintStyle: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 13,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  MinimalPill(
                    label: '全部 (${widget.sources.length})',
                    selected: _quickFilter == _SourceQuickFilter.all,
                    onTap: () =>
                        setState(() => _quickFilter = _SourceQuickFilter.all),
                  ),
                  MinimalPill(
                    label:
                        '可搜索 (${widget.sources.where((s) => s.searchUrl != null && s.searchUrl!.isNotEmpty).length})',
                    selected: _quickFilter == _SourceQuickFilter.searchable,
                    onTap: () => setState(
                      () => _quickFilter = _SourceQuickFilter.searchable,
                    ),
                  ),
                  MinimalPill(
                    label:
                        '已启用 (${widget.sources.where((s) => s.enabled).length})',
                    selected: _quickFilter == _SourceQuickFilter.enabled,
                    onTap: () => setState(
                      () => _quickFilter = _SourceQuickFilter.enabled,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      '暂无匹配的书源',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final source = visible[index];
                      final hasExplore =
                          source.exploreUrl?.trim().isNotEmpty == true;
                      return FloatingCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    source.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      MinimalPill(
                                        label: source.isQysg ? '轻悦时光' : '阅读',
                                        padding: _sourceTagPadding,
                                      ),
                                      if (hasExplore)
                                        const MinimalPill(
                                          label: '发现',
                                          selected: true,
                                          padding: _sourceTagPadding,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: source.enabled,
                              onChanged: (value) =>
                                  widget.onToggleSource(source.url, value),
                            ),
                            if (widget.onEditSource != null)
                              IconButton(
                                tooltip: '编辑书源',
                                onPressed: () => widget.onEditSource!(source),
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: tokens.inkMuted,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            if (widget.onLoginSource != null ||
                                widget.onSearchSource != null ||
                                widget.onDebugSource != null ||
                                widget.onEditSourceVariable != null ||
                                widget.onDeleteSource != null)
                              IconButton(
                                key: _rowMenuAnchors.putIfAbsent(
                                  source.url,
                                  GlobalKey.new,
                                ),
                                tooltip: '书源更多操作',
                                onPressed: () => unawaited(_openRowMenu(source)),
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  size: 18,
                                  color: tokens.inkMuted,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showImportSheet(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '导入书源',
        builder: (sheetContext) {
          return _ImportSourceSheetBody(
            onImportJsonText: widget.onImportJsonText,
            onImportJsonFile: widget.onImportJsonFile,
            onSuccess: (message) {
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(message),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ImportSourceSheetBody extends StatefulWidget {
  const _ImportSourceSheetBody({
    required this.onImportJsonText,
    required this.onImportJsonFile,
    required this.onSuccess,
  });

  final Future<int> Function(String rawJson)? onImportJsonText;
  final Future<int> Function()? onImportJsonFile;
  final ValueChanged<String> onSuccess;

  @override
  State<_ImportSourceSheetBody> createState() => _ImportSourceSheetBodyState();
}

class _ImportSourceSheetBodyState extends State<_ImportSourceSheetBody> {
  final TextEditingController _textController = TextEditingController();
  String? _errorText;
  bool _importing = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String _formatImportError(Object error) {
    if (error is StateError) {
      return error.message;
    }
    if (error is FormatException) {
      return '书源格式无效 (${error.message})';
    }
    return '$error';
  }

  Future<void> _importText() async {
    final handler = widget.onImportJsonText;
    if (handler == null) {
      Navigator.of(context).pop();
      return;
    }
    final raw = _textController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorText = '请先输入书源链接或粘贴 JSON');
      return;
    }
    setState(() {
      _importing = true;
      _errorText = null;
    });
    try {
      final count = await handler(raw);
      if (!mounted) {
        return;
      }
      if (count == 0) {
        setState(() {
          _importing = false;
          _errorText = '未识别到有效书源';
        });
        return;
      }
      Navigator.of(context).pop();
      widget.onSuccess('已导入 $count 个书源');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _errorText = '导入失败: ${_formatImportError(error)}';
      });
    }
  }

  Future<void> _importFile() async {
    final handler = widget.onImportJsonFile;
    if (handler == null) {
      return;
    }
    setState(() {
      _importing = true;
      _errorText = null;
    });
    try {
      final count = await handler();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      if (count > 0) {
        widget.onSuccess('已从文件导入 $count 个书源');
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _errorText = '文件导入失败: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FloatingInput(
          controller: _textController,
          hint: '支持阅读，轻悦时光书源',
          maxLines: 6,
          minLines: 4,
          literal: true,
        ),
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (widget.onImportJsonFile != null)
              MinimalPill(
                label: '本地 JSON/HTML',
                icon: Icons.folder_open_outlined,
                onTap: _importing ? null : _importFile,
              ),
            MinimalPill(
              label: _importing ? '导入中...' : '获取并导入',
              icon: Icons.check_rounded,
              selected: true,
              onTap: _importing ? null : _importText,
            ),
          ],
        ),
      ],
    );
  }
}
