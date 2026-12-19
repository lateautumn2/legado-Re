import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SourceVariableSnapshot {
  const SourceVariableSnapshot({
    this.savedVariable = '',
    this.loginUiItems = const <RowUiItem>[],
    this.cacheEntries = const <String, String>{},
  });

  final String savedVariable;
  final List<RowUiItem> loginUiItems;
  final Map<String, String> cacheEntries;
}

Future<void> showSourceVariableSheet({
  required BuildContext context,
  required BookSource source,
  Future<SourceVariableSnapshot> Function(BookSource source)? onLoadSnapshot,
  required Future<void> Function(
    String newVariable, {
    Map<String, String>? updatedCacheEntries,
  })
  onSaveVariable,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '${source.name} · 变量',
    builder: (_) => _SourceVariableSheetBody(
      source: source,
      onLoadSnapshot: onLoadSnapshot,
      onSaveVariable: onSaveVariable,
    ),
  );
}

class _SourceVariableSheetBody extends StatefulWidget {
  const _SourceVariableSheetBody({
    required this.source,
    required this.onLoadSnapshot,
    required this.onSaveVariable,
  });

  final BookSource source;
  final Future<SourceVariableSnapshot> Function(BookSource source)?
      onLoadSnapshot;
  final Future<void> Function(
    String newVariable, {
    Map<String, String>? updatedCacheEntries,
  })
  onSaveVariable;

  @override
  State<_SourceVariableSheetBody> createState() =>
      _SourceVariableSheetBodyState();
}

class _SourceVariableSheetBodyState extends State<_SourceVariableSheetBody> {
  final TextEditingController _rawController = TextEditingController();
  final TextEditingController _newKeyController = TextEditingController();
  final TextEditingController _newValueController = TextEditingController();
  final Map<String, TextEditingController> _fieldControllers =
      <String, TextEditingController>{};
  final Map<String, String> _selectedChoices = <String, String>{};
  final Set<String> _cacheKeys = <String>{};

  late List<RowUiItem> _items;
  bool _loadingSnapshot = false;
  bool _saving = false;
  bool _rawEditedManually = false;
  bool _userEditedAnyField = false;
  bool _suppressRawDirty = false;
  String? _statusText;

  @override
  void initState() {
    super.initState();
    _items = BookSource.parseLoginUi(widget.source.loginUi);
    final initialMerged = _buildMergedInitialText(
      savedVar: _resolveInitialRawVariable(widget.source),
      items: _items,
      cacheEntries: const <String, String>{},
    );
    _rawController.text = initialMerged;
    _rawController.addListener(() {
      if (!_suppressRawDirty) {
        _rawEditedManually = true;
        _userEditedAnyField = true;
      }
    });
    _syncFieldsFromState(_items, _decodeMap(_rawController.text));
    if (widget.onLoadSnapshot != null) {
      unawaited(_loadRemoteSnapshot());
    }
  }

  String _resolveInitialRawVariable(BookSource source) {
    if (source.variable.trim().isNotEmpty) {
      return source.variable;
    }
    final raw = source.rawJson.trim();
    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['variable'] is String) {
          final builtIn = (decoded['variable'] as String).trim();
          if (builtIn.isNotEmpty) {
            return builtIn;
          }
        }
      } catch (_) {}
    }
    return '';
  }

  Map<String, String> _decodeMap(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) {
      return <String, String>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final result = <String, String>{};
        for (final entry in decoded.entries) {
          if (entry.key != null && entry.value != null) {
            result[entry.key.toString()] = entry.value.toString();
          }
        }
        return result;
      }
    } catch (_) {}
    return <String, String>{};
  }

  String _buildMergedInitialText({
    required String savedVar,
    required List<RowUiItem> items,
    required Map<String, String> cacheEntries,
  }) {
    final trimmed = savedVar.trim();
    if (trimmed.isNotEmpty &&
        !trimmed.startsWith('{') &&
        cacheEntries.isEmpty &&
        items.every((item) => item.type.toLowerCase() == 'button')) {
      return savedVar;
    }

    final merged = <String, String>{};
    for (final item in items) {
      final type = item.type.toLowerCase();
      if (type == 'button') continue;
      final fallback = item.defaultValue ??
          (item.chars.isNotEmpty
              ? item.chars.first
              : (type == 'toggle' ? '开' : null));
      if (fallback != null && fallback.isNotEmpty) {
        merged[item.name] = fallback;
      }
    }
    for (final entry in cacheEntries.entries) {
      if (entry.key == 'LoginInfo') continue;
      merged[entry.key] = entry.value;
    }
    final loginInfoRaw = cacheEntries['LoginInfo'];
    if (loginInfoRaw != null && loginInfoRaw.trim().startsWith('{')) {
      merged.addAll(_decodeMap(loginInfoRaw));
    }
    if (trimmed.startsWith('{')) {
      merged.addAll(_decodeMap(trimmed));
    } else if (trimmed.isNotEmpty && merged.isEmpty) {
      return savedVar;
    }
    if (merged.isEmpty) {
      return trimmed;
    }
    return const JsonEncoder.withIndent('  ').convert(merged);
  }

  void _syncFieldsFromState(
    List<RowUiItem> items,
    Map<String, String> values,
  ) {
    final itemMap = <String, RowUiItem>{
      for (final item in items)
        if (item.type.toLowerCase() != 'button') item.name: item,
    };

    for (final entry in itemMap.entries) {
      final item = entry.value;
      final type = item.type.toLowerCase();
      final val = values[item.name] ?? item.defaultValue;
      if (type == 'toggle' || type == 'select') {
        final fallback = item.chars.isNotEmpty
            ? item.chars.first
            : (type == 'toggle' ? '开' : '');
        _selectedChoices[item.name] = val ?? fallback;
      } else {
        final controller = _fieldControllers.putIfAbsent(
          item.name,
          () => TextEditingController(),
        );
        controller.text = val ?? '';
      }
    }

    for (final entry in values.entries) {
      if (itemMap.containsKey(entry.key)) continue;
      final controller = _fieldControllers.putIfAbsent(
        entry.key,
        () => TextEditingController(),
      );
      controller.text = entry.value;
    }
  }

  Future<void> _loadRemoteSnapshot() async {
    final loader = widget.onLoadSnapshot;
    if (loader == null) return;
    setState(() => _loadingSnapshot = true);
    try {
      final snapshot = await loader(widget.source);
      if (!mounted) return;
      _cacheKeys
        ..clear()
        ..addAll(
          snapshot.cacheEntries.keys.where((k) => k != 'LoginInfo'),
        );
      final items = snapshot.loginUiItems.isNotEmpty
          ? snapshot.loginUiItems
          : _items;
      final effectiveVar = snapshot.savedVariable.trim().isNotEmpty
          ? snapshot.savedVariable
          : _resolveInitialRawVariable(widget.source);
      final mergedText = _buildMergedInitialText(
        savedVar: effectiveVar,
        items: items,
        cacheEntries: snapshot.cacheEntries,
      );
      setState(() {
        _items = items;
        if (!_userEditedAnyField) {
          _suppressRawDirty = true;
          try {
            _rawController.text = mergedText;
          } finally {
            _suppressRawDirty = false;
          }
          _rawEditedManually = false;
          _syncFieldsFromState(_items, _decodeMap(mergedText));
        }
        _loadingSnapshot = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingSnapshot = false;
        _statusText = '读取默认/缓存变量失败: $error';
      });
    }
  }

  void _addCustomVariable() {
    final key = _newKeyController.text.trim();
    if (key.isEmpty) {
      setState(() => _statusText = '请输入变量名');
      return;
    }
    final value = _newValueController.text;
    setState(() {
      _statusText = null;
      final existing = _fieldControllers.putIfAbsent(
        key,
        () => TextEditingController(),
      );
      existing.text = value;
      _newKeyController.clear();
      _newValueController.clear();
      _syncRawJsonFromFields();
    });
  }

  void _syncRawJsonFromFields() {
    _userEditedAnyField = true;
    _rawEditedManually = false;
    final map = _decodeMap(_rawController.text);
    for (final entry in _fieldControllers.entries) {
      if (entry.value.text.isEmpty) {
        map.remove(entry.key);
      } else {
        map[entry.key] = entry.value.text;
      }
    }
    for (final entry in _selectedChoices.entries) {
      if (entry.value.isEmpty) {
        map.remove(entry.key);
      } else {
        map[entry.key] = entry.value;
      }
    }
    _suppressRawDirty = true;
    try {
      _rawController.text =
          map.isEmpty ? '' : const JsonEncoder.withIndent('  ').convert(map);
    } finally {
      _suppressRawDirty = false;
    }
  }

  Future<void> _save({bool clear = false}) async {
    setState(() {
      _saving = true;
      _statusText = null;
    });
    try {
      String nextVariable = '';
      Map<String, String>? nextCache;
      if (!clear) {
        final rawTrimmed = _rawController.text.trim();
        if (_rawEditedManually) {
          if (rawTrimmed.startsWith('{')) {
            final decoded = jsonDecode(rawTrimmed);
            if (decoded is! Map) {
              throw const FormatException('变量 JSON 必须是对象格式');
            }
            final merged = <String, String>{
              for (final entry in decoded.entries)
                entry.key.toString(): entry.value?.toString() ?? '',
            };
            if (_cacheKeys.isNotEmpty) {
              nextCache = <String, String>{};
              for (final key in _cacheKeys) {
                if (merged.containsKey(key)) {
                  nextCache[key] = merged[key]!;
                }
              }
            }
            final variableMap = <String, String>{
              for (final entry in merged.entries)
                if (!_cacheKeys.contains(entry.key)) entry.key: entry.value,
            };
            nextVariable = variableMap.isEmpty ? '' : jsonEncode(variableMap);
          } else {
            nextVariable = rawTrimmed;
          }
        } else if (_fieldControllers.isNotEmpty || _selectedChoices.isNotEmpty) {
          final merged = _decodeMap(_rawController.text);
          for (final entry in _fieldControllers.entries) {
            if (entry.value.text.isEmpty) {
              merged.remove(entry.key);
            } else {
              merged[entry.key] = entry.value.text;
            }
          }
          for (final entry in _selectedChoices.entries) {
            if (entry.value.isEmpty) {
              merged.remove(entry.key);
            } else {
              merged[entry.key] = entry.value;
            }
          }
          if (_cacheKeys.isNotEmpty) {
            nextCache = <String, String>{};
            for (final key in _cacheKeys) {
              if (merged.containsKey(key)) {
                nextCache[key] = merged[key]!;
              }
            }
          }
          final variableMap = <String, String>{
            for (final entry in merged.entries)
              if (!_cacheKeys.contains(entry.key)) entry.key: entry.value,
          };
          nextVariable = variableMap.isEmpty ? '' : jsonEncode(variableMap);
        } else {
          nextVariable = rawTrimmed;
        }
      } else if (_cacheKeys.isNotEmpty) {
        nextCache = const <String, String>{};
      }
      await widget.onSaveVariable(
        nextVariable,
        updatedCacheEntries: nextCache,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _statusText = '保存失败: $error';
        });
      }
    }
  }

  @override
  void dispose() {
    _rawController.dispose();
    _newKeyController.dispose();
    _newValueController.dispose();
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final uiControls = _items
        .where((item) => item.type.toLowerCase() != 'button')
        .toList(growable: false);
    final extraKeys = _fieldControllers.keys
        .where((k) => uiControls.every((item) => item.name != k))
        .toList(growable: false);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_loadingSnapshot) ...<Widget>[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 10),
          ],
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final item in uiControls) ...<Widget>[
                    Text(
                      item.name,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.inkPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 6),
                    if (item.type.toLowerCase() == 'toggle')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Builder(
                          builder: (context) {
                            final options = item.chars.isNotEmpty
                                ? item.chars
                                : const <String>['开', '关'];
                            final current =
                                _selectedChoices[item.name] ?? options.first;
                            return MinimalPill(
                              label: '$current (点击切换)',
                              selected: true,
                              onTap: () {
                                final idx = options.indexOf(current);
                                final next =
                                    options[(idx + 1) % options.length];
                                setState(() {
                                  _selectedChoices[item.name] = next;
                                  _syncRawJsonFromFields();
                                });
                              },
                            );
                          },
                        ),
                      )
                    else if (item.type.toLowerCase() == 'select')
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final opt in item.chars)
                            MinimalPill(
                              label: opt,
                              selected: _selectedChoices[item.name] == opt,
                              onTap: () => setState(() {
                                _selectedChoices[item.name] = opt;
                                _syncRawJsonFromFields();
                              }),
                            ),
                        ],
                      )
                    else
                      TextField(
                        controller: _fieldControllers[item.name],
                        obscureText: item.type.toLowerCase() == 'password',
                        onChanged: (_) => _syncRawJsonFromFields(),
                        decoration: InputDecoration(
                          hintText: item.defaultValue?.isNotEmpty == true
                              ? '默认: ${item.defaultValue}'
                              : '输入 ${item.name}',
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                  for (final key in extraKeys) ...<Widget>[
                    Text(
                      _cacheKeys.contains(key) ? '$key (缓存)' : key,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.inkPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _fieldControllers[key],
                      onChanged: (_) => _syncRawJsonFromFields(),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    '新增变量',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.inkSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _newKeyController,
                          decoration: const InputDecoration(
                            hintText: '键名',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _newValueController,
                          decoration: const InputDecoration(
                            hintText: '变量值',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '添加',
                        onTap: _saving ? null : _addCustomVariable,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _rawController,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: '完整变量 (JSON / 文本)',
                      hintText: '{"key": "value"}',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_statusText != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _statusText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              MinimalPill(
                label: '清空',
                onTap: _saving ? null : () => _save(clear: true),
              ),
              const SizedBox(width: 8),
              MinimalPill(
                label: _saving ? '保存中...' : '保存',
                selected: true,
                onTap: _saving ? null : () => _save(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
