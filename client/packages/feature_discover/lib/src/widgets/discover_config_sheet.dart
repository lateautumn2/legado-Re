import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:material_ui/material_ui.dart';

class DiscoverVariableSheetBody extends StatefulWidget {
  const DiscoverVariableSheetBody({
    super.key,
    required this.source,
    required this.initialItems,
    required this.onSaveVariable,
    this.onShowTip,
    this.onResolveLoginUi,
    this.onResolveLoginWebUrl,
    this.onExecuteLoginAction,
    this.onOpenWebUrl,
    this.onOpenWebView,
    this.onAfterActionReload,
  });

  final BookSource source;
  final List<RowUiItem> initialItems;
  final Future<void> Function(String newVariable) onSaveVariable;
  final void Function(String message, {bool isError})? onShowTip;
  final Future<List<RowUiItem>> Function()? onResolveLoginUi;
  final Future<String?> Function()? onResolveLoginWebUrl;
  final Future<DiscoverActionFeedback> Function(
    String action,
    Map<String, String> formValues,
  )? onExecuteLoginAction;
  final Future<void> Function(String url, String title)? onOpenWebUrl;
  final Future<void> Function()? onOpenWebView;
  final VoidCallback? onAfterActionReload;

  @override
  State<DiscoverVariableSheetBody> createState() =>
      _DiscoverVariableSheetBodyState();
}

class _DiscoverVariableSheetBodyState extends State<DiscoverVariableSheetBody> {
  late final TextEditingController _rawController;
  final Map<String, TextEditingController> _fieldControllers =
      <String, TextEditingController>{};
  final Map<String, String> _selectedChoices = <String, String>{};
  late List<RowUiItem> _items;
  bool _loadingUi = false;
  bool _runningAction = false;
  int _actionSeq = 0;
  String? _runningActionLabel;
  bool _saving = false;
  bool _rawJsonToggled = false;
  late bool _showRawJson;

  bool get _hasNonButtonControl =>
      _items.any((item) => item.type.toLowerCase() != 'button');

  @override
  void initState() {
    super.initState();
    _rawController = TextEditingController(text: widget.source.variable);
    _items = widget.initialItems;
    _showRawJson = !_hasNonButtonControl;
    _syncControlsFromItems(_items);
    if (widget.onResolveLoginUi != null &&
        (widget.source.hasJsLoginUi || widget.source.isQysg)) {
      unawaited(_loadDynamicLoginUi());
    }
  }

  void _syncControlsFromItems(List<RowUiItem> items) {
    final parsed = _decodeVariableMap(_rawController.text);
    for (final item in items) {
      final type = item.type.toLowerCase();
      if (type == 'button') {
        continue;
      }
      final savedVal = parsed[item.name]?.toString();
      if (type == 'toggle' || type == 'select') {
        final fallback = item.defaultValue ??
            (item.chars.isNotEmpty
                ? item.chars.first
                : (type == 'toggle' ? '开' : ''));
        final current = _selectedChoices[item.name];
        if (current == null ||
            (item.chars.isNotEmpty && !item.chars.contains(current))) {
          _selectedChoices[item.name] =
              (savedVal != null &&
                      (item.chars.isEmpty || item.chars.contains(savedVal)))
                  ? savedVal
                  : fallback;
        }
      } else {
        final existingController = _fieldControllers[item.name];
        if (existingController == null) {
          _fieldControllers[item.name] = TextEditingController(
            text: savedVal ?? item.defaultValue ?? '',
          );
        } else if (savedVal != null && existingController.text.isEmpty) {
          existingController.text = savedVal;
        }
      }
    }
  }

  Future<void> _loadDynamicLoginUi() async {
    final resolver = widget.onResolveLoginUi;
    if (resolver == null) {
      return;
    }
    setState(() => _loadingUi = true);
    try {
      final resolved = await resolver();
      if (!mounted) {
        return;
      }
      setState(() {
        _items = resolved;
        _syncControlsFromItems(resolved);
        if (!_rawJsonToggled) {
          _showRawJson = !_hasNonButtonControl;
        }
        _loadingUi = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingUi = false;
      });
      widget.onShowTip?.call('动态登录 UI 解析失败: $error', isError: true);
    }
  }

  Map<String, Object?> _decodeVariableMap(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final result = <String, Object?>{};
        for (final entry in decoded.entries) {
          if (entry.key is String) {
            result[entry.key as String] = entry.value;
          }
        }
        return result;
      }
    } catch (_) {}
    return <String, Object?>{};
  }

  Map<String, String> _collectFormValues() {
    final values = <String, String>{};
    for (final entry in _fieldControllers.entries) {
      values[entry.key] = entry.value.text;
    }
    for (final entry in _selectedChoices.entries) {
      values[entry.key] = entry.value;
    }
    return values;
  }

  void _applyUpdatedUiData(Map<String, String> updatedUiData) {
    for (final entry in updatedUiData.entries) {
      if (_fieldControllers.containsKey(entry.key)) {
        _fieldControllers[entry.key]!.text = entry.value;
      } else {
        _selectedChoices[entry.key] = entry.value;
      }
    }
  }

  Future<void> _handleButtonTap(RowUiItem btn) async {
    final trimmedAction = btn.action?.trim() ?? '';
    final lowerAction = trimmedAction.toLowerCase();
    if (!lowerAction.startsWith('@js') &&
        !lowerAction.startsWith('<js>') &&
        (lowerAction.startsWith('http://') ||
            lowerAction.startsWith('https://')) &&
        widget.onOpenWebUrl != null) {
      await widget.onOpenWebUrl!(
        trimmedAction,
        '${widget.source.name} · ${btn.name}',
      );
      return;
    }

    if (trimmedAction.isEmpty && !widget.source.isQysg) {
      widget.onShowTip?.call('「${btn.name}」未配置可执行动作');
      return;
    }

    final executor = widget.onExecuteLoginAction;
    if (executor == null) {
      widget.onShowTip?.call(
        trimmedAction.isEmpty
            ? '已选择动作「${btn.name}」'
            : '已触发「${btn.name}」',
      );
      return;
    }

    final seq = ++_actionSeq;
    setState(() {
      _runningAction = true;
      _runningActionLabel = btn.name;
    });
    try {
      final feedback = await executor(trimmedAction, _collectFormValues());
      if (!mounted || seq != _actionSeq) {
        return;
      }
      final toast = feedback.toasts.isNotEmpty
          ? feedback.toasts.last
          : feedback.message;
      final tipText = (toast != null && toast.trim().isNotEmpty)
          ? toast.trim()
          : '已执行「${btn.name}」';
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
        if (feedback.updatedUiData != null) {
          _applyUpdatedUiData(feedback.updatedUiData!);
        }
        if (feedback.updatedVariable != null) {
          _rawController.text = feedback.updatedVariable!;
        }
      });
      widget.onShowTip?.call(tipText);
      if (feedback.refreshUi) {
        await _loadDynamicLoginUi();
      }
      if (feedback.refreshExplore || feedback.updatedVariable != null) {
        widget.onAfterActionReload?.call();
      }
    } on TimeoutException {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
      });
      widget.onShowTip?.call(
        '执行「${btn.name}」超时，请检查网络或点击右上角改用网页验证',
        isError: true,
      );
    } catch (error) {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
      });
      widget.onShowTip?.call('执行「${btn.name}」失败: $error', isError: true);
    }
  }

  Future<void> _handleOpenWebViewTap() async {
    final opener = widget.onOpenWebView;
    if (opener == null || _runningAction || _saving) {
      return;
    }
    final seq = ++_actionSeq;
    setState(() {
      _runningAction = true;
      _runningActionLabel = '正在打开网页验证';
    });
    try {
      await opener();
    } catch (error) {
      if (mounted && seq == _actionSeq) {
        widget.onShowTip?.call('打开网页验证失败: $error', isError: true);
      }
    } finally {
      if (mounted && seq == _actionSeq) {
        setState(() {
          _runningAction = false;
          _runningActionLabel = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _rawController.dispose();
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
    });
    try {
      var nextValue = '';
      if (_fieldControllers.isNotEmpty || _selectedChoices.isNotEmpty) {
        final merged = _decodeVariableMap(_rawController.text);
        for (final entry in _fieldControllers.entries) {
          final value = entry.value.text;
          if (value.isEmpty) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = value;
          }
        }
        for (final entry in _selectedChoices.entries) {
          if (entry.value.isEmpty) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = entry.value;
          }
        }
        nextValue = merged.isEmpty ? '' : jsonEncode(merged);
      } else {
        nextValue = _rawController.text.trim();
      }
      await widget.onSaveVariable(nextValue);
      if (mounted) {
        widget.onShowTip?.call('已保存配置并刷新');
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
        });
        widget.onShowTip?.call(
          '保存失败: $error',
          isError: true,
        );
      }
    }
  }

  InputDecoration _fieldDecoration(
    AppTokens tokens, {
    String? hintText,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    ),
  }) {
    final radius = BorderRadius.circular(12);
    final hairline = BorderSide(
      color: tokens.hairlineBorder,
      width: tokens.hairlineWidth,
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 13.5),
      isDense: true,
      filled: true,
      fillColor: tokens.cardSurfaceSubtle,
      contentPadding: contentPadding,
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: hairline,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: hairline,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: tokens.accent,
          width: 1.25,
        ),
      ),
    );
  }

  Widget _buildRawJsonSection(BuildContext context, AppTokens tokens) {
    final reduced = AppMotion.reduced(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              setState(() {
                _rawJsonToggled = true;
                _showRawJson = !_showRawJson;
              });
            },
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.data_object_rounded,
                    size: 15,
                    color: tokens.inkMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '高级：源变量 JSON',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _showRawJson ? 0.5 : 0.0,
                    duration: reduced ? Duration.zero : AppMotion.tab,
                    curve: AppMotion.settle,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: reduced ? Duration.zero : AppMotion.tab,
          curve: AppMotion.settle,
          alignment: Alignment.topCenter,
          child: _showRawJson
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextField(
                    controller: _rawController,
                    minLines: 2,
                    maxLines: 5,
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                    decoration: _fieldDecoration(
                      tokens,
                      hintText: '{"pageSize": 20}',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final orderedChildren = <Widget>[];
    final pendingButtons = <RowUiItem>[];

    void flushButtons() {
      if (pendingButtons.isEmpty) {
        return;
      }
      final snapshot = List<RowUiItem>.from(pendingButtons);
      pendingButtons.clear();
      orderedChildren.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: snapshot
              .map(
                (btn) => MinimalPill(
                  label: btn.name,
                  onTap: (_saving || _runningAction)
                      ? null
                      : () => unawaited(_handleButtonTap(btn)),
                ),
              )
              .toList(growable: false),
        ),
      );
      orderedChildren.add(const SizedBox(height: 12));
    }

    for (final item in _items) {
      final itemType = item.type.toLowerCase();
      if (itemType == 'button') {
        final act = item.action?.trim() ?? '';
        if (act.isEmpty &&
            (item.name.contains('===') ||
                item.name.contains('---') ||
                item.name.contains('───'))) {
          flushButtons();
          orderedChildren.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Center(
                child: Text(
                  item.name,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                      ),
                ),
              ),
            ),
          );
          continue;
        }
        pendingButtons.add(item);
        continue;
      }

      flushButtons();
      orderedChildren.add(
        Text(
          item.name,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
        ),
      );
      orderedChildren.add(const SizedBox(height: 6));
      if (itemType == 'toggle') {
        final options =
            item.chars.isNotEmpty ? item.chars : const <String>['开', '关'];
        final current = _selectedChoices[item.name] ?? options.first;
        orderedChildren.add(
          MinimalPill(
            label: '$current (点击切换)',
            selected: true,
            onTap: () {
              final idx = options.indexOf(current);
              final next = options[(idx + 1) % options.length];
              setState(() => _selectedChoices[item.name] = next);
            },
          ),
        );
      } else if (itemType == 'select') {
        orderedChildren.add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final opt in item.chars)
                MinimalPill(
                  label: opt,
                  selected: _selectedChoices[item.name] == opt,
                  onTap: () => setState(() => _selectedChoices[item.name] = opt),
                ),
            ],
          ),
        );
      } else {
        orderedChildren.add(
          TextField(
            controller: _fieldControllers[item.name],
            obscureText: itemType == 'password',
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 13.5,
            ),
            decoration: _fieldDecoration(
              tokens,
              hintText: '输入 ${item.name}',
            ),
          ),
        );
      }
      orderedChildren.add(const SizedBox(height: 10));
    }
    flushButtons();

    final finish = AppComponentStyle.of(context);
    final maxSheetHeight =
        (MediaQuery.sizeOf(context).height * 0.78).clamp(280.0, 520.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.source.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 18,
                      fontFamily: finish.serif ? 'serif' : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onOpenWebView != null)
                  IconButton(
                    tooltip: '网页 / 人机验证',
                    onPressed: (_saving || _runningAction)
                        ? null
                        : () => unawaited(_handleOpenWebViewTap()),
                    icon: Icon(
                      Icons.verified_user_outlined,
                      size: 19,
                      color: tokens.inkSecondary,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  tooltip: '保存并刷新',
                  onPressed:
                      (_saving || _runningAction) ? null : () => _save(),
                  icon: _saving
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.accent,
                          ),
                        )
                      : Icon(
                          Icons.check_rounded,
                          size: 19,
                          color: tokens.accent,
                        ),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: tokens.inkMuted,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          const HairlineDivider(),
          if (_loadingUi || _runningAction) ...<Widget>[
            const LinearProgressIndicator(minHeight: 2),
            if (_runningAction)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  '正在执行「${_runningActionLabel ?? '操作'}」…',
                  style: TextStyle(
                    color: tokens.accent,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ...orderedChildren,
                  _buildRawJsonSection(context, tokens),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
