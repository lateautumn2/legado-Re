import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/src/reader_style_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

export 'package:design_system/design_system.dart' show showReaderTocSheet;

String _screenWakeModeLabel(ReaderScreenWakeMode mode) => switch (mode) {
      ReaderScreenWakeMode.system => '跟随系统',
      ReaderScreenWakeMode.oneMinute => '1 分钟',
      ReaderScreenWakeMode.twoMinutes => '2 分钟',
      ReaderScreenWakeMode.fiveMinutes => '5 分钟',
      ReaderScreenWakeMode.tenMinutes => '10 分钟',
      ReaderScreenWakeMode.always => '常亮',
    };

typedef ReaderSearchMatch = ({
  int chapterIndex,
  String chapterTitle,
  String snippet,
});

Future<void> showReaderMoreSheet({
  required BuildContext context,
  required Book book,
  required BookSource? matchedSource,
  required bool isBookmarked,
  required VoidCallback onOpenBookInfo,
  required VoidCallback onOpenSourceLogin,
  required VoidCallback onOpenContentAddress,
  required Future<bool> Function() onToggleBookmark,
  required VoidCallback onOpenSearch,
  required VoidCallback onOpenReplaceRules,
  required VoidCallback onOpenChangeSource,
  required VoidCallback onRefreshChapter,
  VoidCallback? onOpenChapterDownload,
}) {
  var localBookmarked = isBookmarked;

  return showFloatingSheet<void>(
    context: context,
    title: '书籍与更多功能',
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (innerContext, setSheetState) {
          final tokens = innerContext.tokens;
          final authorText =
              book.author.trim().isEmpty ? '未知作者' : book.author.trim();

          return Column(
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
                    MinimalBookCover(
                      title: book.title,
                      author: authorText,
                      mediaLabel: book.mediaType.name.toUpperCase(),
                      coverUrl: book.effectiveCoverUrl,
                      local: book.isLocal,
                      width: 50,
                      height: 68,
                      compact: true,
                      borderRadius: 9,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            book.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            authorText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            book.originName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    MinimalPill(
                      label: '详情',
                      selected: true,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenBookInfo();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.login_rounded,
                      label: '书源登录',
                      dimmed: book.isLocal || matchedSource == null,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenSourceLogin();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.link_rounded,
                      label: '正文地址',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenContentAddress();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: localBookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      label: localBookmarked ? '已添书签' : '添加书签',
                      selected: localBookmarked,
                      onTap: () async {
                        final nextState = await onToggleBookmark();
                        if (innerContext.mounted) {
                          setSheetState(() => localBookmarked = nextState);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.search_rounded,
                      label: '搜索正文',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenSearch();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.cleaning_services_outlined,
                      label: '替换净化',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenReplaceRules();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.swap_horiz_rounded,
                      label: '换源',
                      dimmed: book.isLocal,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onOpenChangeSource();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.refresh_rounded,
                      label: '刷新',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onRefreshChapter();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MoreGridTile(
                      icon: Icons.download_rounded,
                      label: '分章下载',
                      dimmed: onOpenChapterDownload == null,
                      onTap: onOpenChapterDownload == null
                          ? null
                          : () {
                              Navigator.of(sheetContext).pop();
                              onOpenChapterDownload();
                            },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
}

class _MoreGridTile extends StatelessWidget {
  const _MoreGridTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.dimmed = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final boxBg = selected ? tokens.accentSoft : tokens.cardSurfaceSubtle;
    final borderColor = selected ? tokens.accent : tokens.hairlineBorder;
    final iconColor = selected ? tokens.accent : tokens.inkSecondary;

    final box = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: boxBg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: borderColor, width: tokens.hairlineWidth),
      ),
      child: Icon(icon, size: 20, color: iconColor),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        box,
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? tokens.accent : tokens.inkSecondary,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ],
    );

    return AppPressInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: dimmed ? Opacity(opacity: 0.48, child: content) : content,
      ),
    );
  }
}

Future<void> showReaderContentAddressSheet({
  required BuildContext context,
  required Book book,
  required String chapterTitle,
  required String chapterUrl,
  required VoidCallback onCopied,
  Future<void> Function(String url)? onOpenBrowser,
}) {
  final effectiveChapterUrl = chapterUrl.trim();
  final tocUrl =
      book.tocUrl.trim().isNotEmpty ? book.tocUrl.trim() : book.bookUrl.trim();
  final copyTarget =
      effectiveChapterUrl.isNotEmpty ? effectiveChapterUrl : tocUrl;
  final canOpenBrowser = !book.isLocal &&
      onOpenBrowser != null &&
      (effectiveChapterUrl.startsWith('http://') ||
          effectiveChapterUrl.startsWith('https://'));

  return showFloatingSheet<void>(
    context: context,
    title: '正文地址',
    builder: (sheetContext) {
      final tokens = sheetContext.tokens;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _AddressInfoRow(
            label: '当前章节',
            value: chapterTitle.trim().isEmpty ? '未命名章节' : chapterTitle.trim(),
          ),
          const SizedBox(height: 10),
          _AddressInfoRow(
            label: '章节地址',
            value: effectiveChapterUrl.isEmpty
                ? '暂无可用正文地址'
                : effectiveChapterUrl,
          ),
          if (tocUrl.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _AddressInfoRow(
              label: book.isLocal ? '本地路径' : '目录地址',
              value: tocUrl,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              MinimalPill(
                label: '复制地址',
                icon: Icons.copy_rounded,
                onTap: copyTarget.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: copyTarget),
                        );
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        onCopied();
                      },
              ),
              if (canOpenBrowser) ...<Widget>[
                const SizedBox(width: 8),
                MinimalPill(
                  label: '浏览器打开',
                  icon: Icons.open_in_browser_rounded,
                  selected: true,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(onOpenBrowser(effectiveChapterUrl));
                  },
                ),
              ],
            ],
          ),
          if (book.isLocal) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '本地书籍不支持外部浏览器打开。',
              style: TextStyle(color: tokens.inkMuted, fontSize: 11.5),
            ),
          ],
        ],
      );
    },
  );
}

class _AddressInfoRow extends StatelessWidget {
  const _AddressInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FloatingCard(
      elevated: false,
      backgroundColor: tokens.cardSurfaceSubtle,
      borderRadius: 12,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: tokens.inkMuted,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

class ReaderLoginActionFeedback {
  const ReaderLoginActionFeedback({
    this.updatedVariable,
    this.updatedUiData,
    this.refreshUi = false,
    this.toasts = const <String>[],
    this.message,
  });

  final String? updatedVariable;
  final Map<String, String>? updatedUiData;
  final bool refreshUi;
  final List<String> toasts;
  final String? message;
}

Future<void> showReaderSourceLoginUiSheet({
  required BuildContext context,
  required BookSource source,
  required List<RowUiItem> fields,
  required Future<void> Function(String variableJson) onSaveVariables,
  String? webLoginUrl,
  Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onOpenWebUrl,
  Future<ReaderLoginActionFeedback> Function(
    String action,
    Map<String, String> formValues,
  )? onExecuteAction,
  Future<List<RowUiItem>> Function()? onRefreshFields,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '${source.name} · 登录配置',
    builder: (_) => _SourceLoginUiSheetBody(
      source: source,
      fields: fields,
      onSaveVariables: onSaveVariables,
      webLoginUrl: webLoginUrl,
      onOpenWebUrl: onOpenWebUrl,
      onExecuteAction: onExecuteAction,
      onRefreshFields: onRefreshFields,
    ),
  );
}

class _SourceLoginUiSheetBody extends StatefulWidget {
  const _SourceLoginUiSheetBody({
    required this.source,
    required this.fields,
    required this.onSaveVariables,
    this.webLoginUrl,
    this.onOpenWebUrl,
    this.onExecuteAction,
    this.onRefreshFields,
  });

  final BookSource source;
  final List<RowUiItem> fields;
  final Future<void> Function(String variableJson) onSaveVariables;
  final String? webLoginUrl;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onOpenWebUrl;
  final Future<ReaderLoginActionFeedback> Function(
    String action,
    Map<String, String> formValues,
  )? onExecuteAction;
  final Future<List<RowUiItem>> Function()? onRefreshFields;

  @override
  State<_SourceLoginUiSheetBody> createState() =>
      _SourceLoginUiSheetBodyState();
}

class _SourceLoginUiSheetBodyState extends State<_SourceLoginUiSheetBody> {
  final Map<String, String> _existingMap = <String, String>{};
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final Map<String, String> _selectedChoices = <String, String>{};
  late List<RowUiItem> _fields;
  bool _runningAction = false;
  String? _runningButtonName;
  int _actionSeq = 0;
  bool _saving = false;
  String? _statusText;

  @override
  void initState() {
    super.initState();
    _fields = widget.fields;
    _loadExistingMap(widget.source.variable);
    _syncControls(_fields);
  }

  void _loadExistingMap(String raw) {
    _existingMap.clear();
    if (raw.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            _existingMap[entry.key.toString()] =
                entry.value?.toString() ?? '';
          }
        }
      } catch (_) {}
    }
  }

  void _syncControls(List<RowUiItem> fields) {
    for (final item in fields) {
      final type = item.type.toLowerCase();
      if (type == 'button') {
        continue;
      }
      final savedVal = _existingMap[item.name];
      if (type == 'toggle' || type == 'select') {
        final fallback = item.defaultValue ??
            (item.chars.isNotEmpty
                ? item.chars.first
                : (type == 'toggle' ? '开' : ''));
        _selectedChoices.putIfAbsent(item.name, () => savedVal ?? fallback);
      } else {
        final existing = _controllers[item.name];
        if (existing == null) {
          _controllers[item.name] = TextEditingController(
            text: savedVal ?? item.defaultValue ?? '',
          );
        } else if (savedVal != null && existing.text.isEmpty) {
          existing.text = savedVal;
        }
      }
    }
  }

  Map<String, String> _collectFormValues() {
    final values = <String, String>{};
    for (final entry in _controllers.entries) {
      values[entry.key] = entry.value.text;
    }
    for (final entry in _selectedChoices.entries) {
      values[entry.key] = entry.value;
    }
    return values;
  }

  Future<void> _handleButtonTap(RowUiItem btn) async {
    final action = btn.action?.trim() ?? '';
    if (!action.startsWith('@js') &&
        !action.startsWith('<js>') &&
        (action.startsWith('http://') || action.startsWith('https://')) &&
        widget.onOpenWebUrl != null) {
      await widget.onOpenWebUrl!(
        action,
        '${widget.source.name} · ${btn.name}',
        const <String, String>{},
      );
      return;
    }

    final executor = widget.onExecuteAction;
    if (executor == null) {
      setState(() => _statusText = '已点击「${btn.name}」');
      return;
    }
    final seq = ++_actionSeq;
    setState(() {
      _runningAction = true;
      _runningButtonName = btn.name;
      _statusText = '正在执行「${btn.name}」…';
    });
    try {
      final feedback = await executor(action, _collectFormValues());
      if (!mounted || seq != _actionSeq) {
        return;
      }
      if (feedback.updatedVariable != null) {
        _loadExistingMap(feedback.updatedVariable!);
      }
      if (feedback.updatedUiData != null) {
        for (final entry in feedback.updatedUiData!.entries) {
          if (_controllers.containsKey(entry.key)) {
            _controllers[entry.key]!.text = entry.value;
          } else {
            _selectedChoices[entry.key] = entry.value;
          }
        }
      }
      List<RowUiItem>? refreshedFields;
      if (feedback.refreshUi && widget.onRefreshFields != null) {
        try {
          refreshedFields = await widget.onRefreshFields!();
        } catch (_) {}
      }
      if (!mounted || seq != _actionSeq) {
        return;
      }
      final toast = feedback.toasts.isNotEmpty
          ? feedback.toasts.last
          : feedback.message;
      setState(() {
        _runningAction = false;
        _runningButtonName = null;
        if (refreshedFields != null) {
          _fields = refreshedFields;
          _syncControls(_fields);
        }
        _statusText = (toast != null && toast.trim().isNotEmpty)
            ? toast.trim()
            : '已执行「${btn.name}」';
      });
    } on TimeoutException {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningButtonName = null;
        _statusText = '执行「${btn.name}」超时，请检查网络或尝试「网页登录」';
      });
    } catch (error) {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningButtonName = null;
        _statusText = '执行「${btn.name}」失败: $error';
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final buttonItems = _fields
        .where((item) => item.type.toLowerCase() == 'button')
        .toList(growable: false);
    final controlItems = _fields
        .where((item) => item.type.toLowerCase() != 'button')
        .toList(growable: false);
    final hasWebUrl = widget.webLoginUrl != null &&
        widget.webLoginUrl!.trim().startsWith('http') &&
        widget.onOpenWebUrl != null;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 460),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (buttonItems.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: buttonItems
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
              const SizedBox(height: 12),
            ],
            for (final item in controlItems) ...<Widget>[
              Text(
                item.name,
                style: TextStyle(
                  color: tokens.inkSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              if (item.type.toLowerCase() == 'toggle')
                Builder(
                  builder: (context) {
                    final options = item.chars.isNotEmpty
                        ? item.chars
                        : const <String>['开', '关'];
                    final current =
                        _selectedChoices[item.name] ?? options.first;
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: MinimalPill(
                        label: '$current (点击切换)',
                        selected: true,
                        onTap: () {
                          final idx = options.indexOf(current);
                          final next = options[(idx + 1) % options.length];
                          setState(() => _selectedChoices[item.name] = next);
                        },
                      ),
                    );
                  },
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
                        onTap: () =>
                            setState(() => _selectedChoices[item.name] = opt),
                      ),
                  ],
                )
              else
                TextField(
                  controller: _controllers[item.name],
                  obscureText: item.type.toLowerCase() == 'password',
                  decoration: InputDecoration(
                    hintText: '请输入${item.name}',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            if (_statusText != null || _runningAction) ...<Widget>[
              Row(
                children: <Widget>[
                  if (_runningAction) ...<Widget>[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      _statusText ?? '正在执行「${_runningButtonName ?? '操作'}」…',
                      style: TextStyle(
                        color: tokens.accent,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: <Widget>[
                if (hasWebUrl)
                  MinimalPill(
                    label: '网页登录',
                    icon: Icons.public_outlined,
                    onTap: (_saving || _runningAction)
                        ? null
                        : () => unawaited(
                              widget.onOpenWebUrl!(
                                widget.webLoginUrl!.trim(),
                                '${widget.source.name} 登录',
                                const <String, String>{},
                              ),
                            ),
                  ),
                MinimalPill(
                  label: '取消',
                  onTap: _saving ? null : () => Navigator.of(context).pop(),
                ),
                MinimalPill(
                  label: _saving ? '保存中...' : '保存登录信息',
                  selected: true,
                  onTap: (_saving || _runningAction)
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            final nextMap = <String, String>{
                              ..._existingMap,
                              for (final entry in _controllers.entries)
                                entry.key: entry.value.text,
                              for (final entry in _selectedChoices.entries)
                                entry.key: entry.value,
                            };
                            await widget.onSaveVariables(jsonEncode(nextMap));
                            if (context.mounted) {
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
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showReaderTypographySheet({
  required BuildContext context,
  required ReaderSettings initialSettings,
  required ThemePreset initialThemePreset,
  bool canFollowAppStyle = false,
  required AccentPreset accentPreset,
  int? customAccentRgb,
  required ValueChanged<ReaderSettings> onUpdateSettings,
  required ValueChanged<ThemePreset> onSelectThemePreset,
}) {
  var localSettings = initialSettings;
  var localTheme = initialThemePreset;

  return showFloatingSheet<void>(
    context: context,
    title: '阅读排版',
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (innerContext, setSheetState) {
          final tokens = innerContext.tokens;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _TypographySliderRow(
                label: '字号',
                valueText: localSettings.fontSize.toStringAsFixed(0),
                value: localSettings.fontSize.clamp(14.0, 26.0),
                min: 14,
                max: 26,
                divisions: 12,
                decreaseLabel: 'A-',
                increaseLabel: 'A+',
                onStep: (delta) {
                  final next = (localSettings.fontSize + delta).clamp(
                    14.0,
                    26.0,
                  );
                  setSheetState(() {
                    localSettings = localSettings.copyWith(fontSize: next);
                  });
                  onUpdateSettings(localSettings);
                },
                onChanged: (value) {
                  setSheetState(() {
                    localSettings = localSettings.copyWith(fontSize: value);
                  });
                  onUpdateSettings(localSettings);
                },
              ),
              _TypographySliderRow(
                label: '行距',
                valueText: localSettings.lineHeight.toStringAsFixed(2),
                value: localSettings.lineHeight.clamp(1.3, 2.2),
                min: 1.3,
                max: 2.2,
                divisions: 9,
                decreaseLabel: '-',
                increaseLabel: '+',
                onStep: (delta) {
                  final next = (localSettings.lineHeight + delta * 0.1).clamp(
                    1.3,
                    2.2,
                  );
                  setSheetState(() {
                    localSettings = localSettings.copyWith(lineHeight: next);
                  });
                  onUpdateSettings(localSettings);
                },
                onChanged: (value) {
                  setSheetState(() {
                    localSettings = localSettings.copyWith(lineHeight: value);
                  });
                  onUpdateSettings(localSettings);
                },
              ),
              _TypographySliderRow(
                label: '页边距',
                valueText: localSettings.horizontalPadding.toStringAsFixed(0),
                value: localSettings.horizontalPadding.clamp(12.0, 36.0),
                min: 12,
                max: 36,
                divisions: 12,
                decreaseLabel: '-',
                increaseLabel: '+',
                onStep: (delta) {
                  final next = (localSettings.horizontalPadding + delta * 2.0)
                      .clamp(12.0, 36.0);
                  setSheetState(() {
                    localSettings = localSettings.copyWith(
                      horizontalPadding: next,
                    );
                  });
                  onUpdateSettings(localSettings);
                },
                onChanged: (value) {
                  setSheetState(() {
                    localSettings = localSettings.copyWith(
                      horizontalPadding: value,
                    );
                  });
                  onUpdateSettings(localSettings);
                },
              ),
              const SizedBox(height: 6),
              const HairlineDivider(),
              const SizedBox(height: 12),
              Text(
                '翻页模式',
                style: TextStyle(
                  color: tokens.inkPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: PageTurnMode.values
                    .map((mode) {
                      final label = switch (mode) {
                        PageTurnMode.simulation => '仿真',
                        PageTurnMode.cover => '覆盖',
                        PageTurnMode.slide => '滑动',
                        PageTurnMode.scroll => '滚动',
                        PageTurnMode.none => '无动画',
                      };
                      return MinimalPill(
                        label: label,
                        selected: localSettings.pageTurnMode == mode,
                        onTap: () {
                          setSheetState(() {
                            localSettings = localSettings.copyWith(
                              pageTurnMode: mode,
                            );
                          });
                          onUpdateSettings(localSettings);
                        },
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: 14),
              if (canFollowAppStyle)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('跟随应用风格'),
                  value: localSettings.followAppStyle,
                  onChanged: (follow) {
                    setSheetState(() {
                      localSettings = localSettings.copyWith(
                        followAppStyle: follow,
                      );
                    });
                    onUpdateSettings(localSettings);
                  },
                ),
              ReaderStylePicker(
                tokens: canFollowAppStyle && localSettings.followAppStyle
                    ? tokens
                    : AppTheme.resolveTokens(
                        localTheme,
                        accentPreset,
                        customAccentRgb: customAccentRgb,
                        platformBrightness: MediaQuery.platformBrightnessOf(innerContext),
                      ),
                style: localSettings.style,
                onSelect: (style) {
                  setSheetState(() {
                    localSettings = localSettings.copyWith(style: style);
                  });
                  onUpdateSettings(localSettings);
                },
              ),
              const SizedBox(height: 12),
              if (!canFollowAppStyle || !localSettings.followAppStyle) ...[
                Text(
                  '主题色',
                  style: TextStyle(
                    color: tokens.inkPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.paperLight,
                        accentPreset: accentPreset,
                        label: '纯净昼白',
                        selected: localTheme == ThemePreset.paperLight,
                        onTap: () {
                          setSheetState(
                            () => localTheme = ThemePreset.paperLight,
                          );
                          onSelectThemePreset(ThemePreset.paperLight);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.warmPaper,
                        accentPreset: accentPreset,
                        label: '护眼暖纸',
                        selected: localTheme == ThemePreset.warmPaper,
                        onTap: () {
                          setSheetState(
                            () => localTheme = ThemePreset.warmPaper,
                          );
                          onSelectThemePreset(ThemePreset.warmPaper);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.inkDark,
                        accentPreset: accentPreset,
                        label: '暗夜深色',
                        selected: localTheme == ThemePreset.inkDark,
                        onTap: () {
                          setSheetState(() => localTheme = ThemePreset.inkDark);
                          onSelectThemePreset(ThemePreset.inkDark);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.mistBlue,
                        accentPreset: accentPreset,
                        label: '雾蓝',
                        selected: localTheme == ThemePreset.mistBlue,
                        onTap: () {
                          setSheetState(
                            () => localTheme = ThemePreset.mistBlue,
                          );
                          onSelectThemePreset(ThemePreset.mistBlue);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.softPink,
                        accentPreset: accentPreset,
                        label: '浅粉',
                        selected: localTheme == ThemePreset.softPink,
                        onTap: () {
                          setSheetState(
                            () => localTheme = ThemePreset.softPink,
                          );
                          onSelectThemePreset(ThemePreset.softPink);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PaperThemeSwatch(
                        preset: ThemePreset.softOrange,
                        accentPreset: accentPreset,
                        label: '橘黄',
                        selected: localTheme == ThemePreset.softOrange,
                        onTap: () {
                          setSheetState(
                            () => localTheme = ThemePreset.softOrange,
                          );
                          onSelectThemePreset(ThemePreset.softOrange);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      );
    },
  );
}

class _TypographySliderRow extends StatelessWidget {
  const _TypographySliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.decreaseLabel,
    required this.increaseLabel,
    required this.onStep,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String decreaseLabel;
  final String increaseLabel;
  final ValueChanged<double> onStep;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                color: tokens.inkPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            MinimalPill(
              label: decreaseLabel,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              onTap: () => onStep(-1),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              child: Text(
                valueText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: tokens.inkSecondary,
                  fontSize: 12,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            MinimalPill(
              label: increaseLabel,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              onTap: () => onStep(1),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

Future<void> showReaderSettingsSheet({
  required BuildContext context,
  required ReaderSettings initialSettings,
  required ValueChanged<ReaderSettings> onUpdateSettings,
  required VoidCallback onLockScreen,
  TtsSettings? initialTtsSettings,
  ValueChanged<TtsSettings>? onUpdateTtsSettings,
}) {
  var localSettings = initialSettings;
  var localTtsSettings = initialTtsSettings ?? const TtsSettings();
  const maxAutoTurnSeconds = 30;
  var autoTurnSeconds = localSettings.effectiveAutoTurnSeconds;

  return showFloatingSheet<void>(
    context: context,
    title: '阅读设置',
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (innerContext, setSheetState) {
          final tokens = innerContext.tokens;

          Widget sectionLabel(String text) => Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  text,
                  style: TextStyle(
                    color: tokens.inkMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );

          Widget groupCard(List<Widget> children) => FloatingCard(
                elevated: false,
                backgroundColor: tokens.cardSurfaceSubtle,
                borderRadius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              );

          void update(ReaderSettings next) {
            setSheetState(() => localSettings = next);
            onUpdateSettings(next);
          }

          void updateTts(TtsSettings next) {
            setSheetState(() => localTtsSettings = next);
            onUpdateTtsSettings?.call(next);
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              sectionLabel('显示设置'),
              groupCard(<Widget>[
                MinimalSettingRow(
                  icon: Icons.fullscreen_rounded,
                  title: '隐藏状态栏',
                  trailing: Switch.adaptive(
                    value: localSettings.hideStatusBar,
                    onChanged: (v) => update(
                      localSettings.copyWith(hideStatusBar: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.screen_lock_portrait_rounded,
                  title: '锁定屏幕',
                  subtitle: '防误触拦截翻页与菜单',
                  trailing: MinimalPill(
                    label: '立即锁定',
                    selected: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onLockScreen();
                    },
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.lightbulb_outline_rounded,
                  title: '屏幕常亮',
                  subtitle: '无操作达设定时长后，恢复系统自动息屏',
                  trailing: PopupMenuButton<ReaderScreenWakeMode>(
                    tooltip: '选择屏幕常亮时长',
                    initialValue: localSettings.screenWakeMode,
                    onSelected: (mode) => update(
                      localSettings.copyWith(screenWakeMode: mode),
                    ),
                    itemBuilder: (_) => [
                      for (final mode in ReaderScreenWakeMode.values)
                        PopupMenuItem(
                          value: mode,
                          child: Text(_screenWakeModeLabel(mode)),
                        ),
                    ],
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_screenWakeModeLabel(localSettings.screenWakeMode)),
                        const Icon(Icons.arrow_drop_down_rounded),
                      ],
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.horizontal_rule_rounded,
                  title: '分割线',
                  subtitle: '开启时固定页眉页尾，关闭后随正文翻动',
                  trailing: Switch.adaptive(
                    value: localSettings.showPageDividers,
                    onChanged: (v) => update(
                      localSettings.copyWith(showPageDividers: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.percent_rounded,
                  title: '显示进度',
                  trailing: Switch.adaptive(
                    value: localSettings.showProgress,
                    onChanged: (v) => update(
                      localSettings.copyWith(showProgress: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.format_align_center_rounded,
                  title: '标题对齐方式',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      MinimalPill(
                        label: '居左',
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        selected: localSettings.titleAlignment ==
                            ReaderTitleAlignment.left,
                        onTap: () => update(
                          localSettings.copyWith(
                            titleAlignment: ReaderTitleAlignment.left,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      MinimalPill(
                        label: '居中',
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        selected: localSettings.titleAlignment ==
                            ReaderTitleAlignment.center,
                        onTap: () => update(
                          localSettings.copyWith(
                            titleAlignment: ReaderTitleAlignment.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.translate_rounded,
                  title: '繁简转换',
                  trailing: Switch.adaptive(
                    value: localSettings.traditionalChinese,
                    onChanged: (v) => update(
                      localSettings.copyWith(traditionalChinese: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.chrome_reader_mode_outlined,
                  title: '宽屏双栏',
                  trailing: Switch.adaptive(
                    value: localSettings.twoColumnOnWideScreen,
                    onChanged: (v) => update(
                      localSettings.copyWith(twoColumnOnWideScreen: v),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              sectionLabel('翻页设置'),
              groupCard(<Widget>[
                MinimalSettingRow(
                  icon: Icons.volume_up_outlined,
                  title: '音量键翻页',
                  subtitle: '听书播放时自动让渡给系统音量',
                  trailing: Switch.adaptive(
                    value: localSettings.volumeKeyPageTurn,
                    onChanged: (v) => update(
                      localSettings.copyWith(volumeKeyPageTurn: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '自动翻页方式',
                        style: TextStyle(
                          color: tokens.inkPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: ReaderAutoTurnMode.values.map((mode) {
                          return MinimalPill(
                            label: mode == ReaderAutoTurnMode.timed ? '定时翻页' : '进度线翻页',
                            selected: localSettings.autoTurnMode == mode,
                            onTap: () => update(localSettings.copyWith(autoTurnMode: mode)),
                          );
                        }).toList(growable: false),
                      ),
                      if (localSettings.autoTurnMode == ReaderAutoTurnMode.sweep)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '进度线自上而下揭开下一页；滚动模式仍按间隔翻页。',
                            style: TextStyle(color: tokens.inkMuted, fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '自动阅读间隔',
                            style: TextStyle(
                              color: tokens.inkPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '$autoTurnSeconds秒',
                            style: TextStyle(
                              color: tokens.inkSecondary,
                              fontSize: 13,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      Semantics(
                        label: '自动阅读间隔',
                        child: Slider(
                          key: const ValueKey('reader-auto-turn-interval'),
                          min: 1,
                          max: maxAutoTurnSeconds.toDouble(),
                          divisions: maxAutoTurnSeconds - 1,
                          value: autoTurnSeconds.clamp(1, maxAutoTurnSeconds)
                              .toDouble(),
                          semanticFormatterCallback: (value) => '${value.round()}秒',
                          onChanged: (value) => setSheetState(
                            () => autoTurnSeconds = value.round(),
                          ),
                          onChangeEnd: (value) {
                            final seconds = value.round();
                            if (seconds != localSettings.effectiveAutoTurnSeconds) {
                              update(localSettings.copyWith(autoTurnSeconds: seconds));
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              sectionLabel('菜单设置'),
              groupCard(<Widget>[
                MinimalSettingRow(
                  icon: Icons.linear_scale_rounded,
                  title: '菜单滑动条',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      MinimalPill(
                        label: '按章节',
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        selected: localSettings.menuSliderMode ==
                            ReaderMenuSliderMode.chapter,
                        onTap: () => update(
                          localSettings.copyWith(
                            menuSliderMode: ReaderMenuSliderMode.chapter,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      MinimalPill(
                        label: '按分页',
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        selected: localSettings.menuSliderMode ==
                            ReaderMenuSliderMode.page,
                        onTap: () => update(
                          localSettings.copyWith(
                            menuSliderMode: ReaderMenuSliderMode.page,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ]),
              if (onUpdateTtsSettings != null) ...<Widget>[
                const SizedBox(height: 14),
                sectionLabel('TTS 设置'),
                groupCard(<Widget>[
                  MinimalSettingRow(
                    icon: Icons.auto_stories_outlined,
                    title: '听书自动翻页',
                    subtitle: '读完当前页后自动翻到下一页',
                    trailing: Switch.adaptive(
                      value: localTtsSettings.autoPageTurn,
                      onChanged: (value) => updateTts(
                        localTtsSettings.copyWith(autoPageTurn: value),
                      ),
                    ),
                  ),
                  const HairlineDivider(),
                  MinimalSettingRow(
                    icon: Icons.cached_rounded,
                    title: '朗读缓存',
                    subtitle: '提前缓存 ${localTtsSettings.cacheSegments} 段（默认 15 段）',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        MinimalPill(
                          label: '-1',
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          onTap: localTtsSettings.cacheSegments > 0
                              ? () => updateTts(
                                    localTtsSettings.copyWith(
                                      cacheSegments:
                                          localTtsSettings.cacheSegments - 1,
                                    ),
                                  )
                              : null,
                        ),
                        const SizedBox(width: 6),
                        MinimalPill(
                          label: '+1',
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          onTap: localTtsSettings.cacheSegments < 50
                              ? () => updateTts(
                                    localTtsSettings.copyWith(
                                      cacheSegments:
                                          localTtsSettings.cacheSegments + 1,
                                    ),
                                  )
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const HairlineDivider(),
                  MinimalSettingRow(
                    icon: Icons.headphones_rounded,
                    title: '后台播放',
                    trailing: Switch.adaptive(
                      value: localTtsSettings.backgroundPlay,
                      onChanged: (v) => updateTts(
                        localTtsSettings.copyWith(backgroundPlay: v),
                      ),
                    ),
                  ),
                  const HairlineDivider(),
                  MinimalSettingRow(
                    icon: Icons.graphic_eq_rounded,
                    title: '同时播放',
                    trailing: Switch.adaptive(
                      value: localTtsSettings.allowSimultaneousPlay,
                      onChanged: (v) => updateTts(
                        localTtsSettings.copyWith(allowSimultaneousPlay: v),
                      ),
                    ),
                  ),
                ]),
              ],
            ],
          );
        },
      );
    },
  );
}

Future<void> showReaderHighlightEditorSheet({
  required BuildContext context,
  required String selectedText,
  String initialNote = '',
  int initialColorIndex = 0,
  required Future<void> Function(int colorIndex, String note) onSave,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '划线与笔记',
    builder: (_) => _HighlightEditorSheetBody(
      selectedText: selectedText,
      initialNote: initialNote,
      initialColorIndex: initialColorIndex,
      onSave: onSave,
    ),
  );
}

class _HighlightEditorSheetBody extends StatefulWidget {
  const _HighlightEditorSheetBody({
    required this.selectedText,
    required this.initialNote,
    required this.initialColorIndex,
    required this.onSave,
  });

  final String selectedText;
  final String initialNote;
  final int initialColorIndex;
  final Future<void> Function(int colorIndex, String note) onSave;

  @override
  State<_HighlightEditorSheetBody> createState() =>
      _HighlightEditorSheetBodyState();
}

class _HighlightEditorSheetBodyState extends State<_HighlightEditorSheetBody> {
  late final TextEditingController _noteController;
  late int _selectedColor;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.initialNote);
    _selectedColor = widget.initialColorIndex.clamp(0, 3);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final swatches = tokens.highlightPalette.swatches;
    final activeSwatch = tokens.highlightPalette.byIndex(_selectedColor);
    final hasNoteText = _noteController.text.trim().isNotEmpty;
    final cleanQuote = widget.selectedText.replaceAll('\u3000', '').trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FloatingCard(
          elevated: false,
          backgroundColor: tokens.cardSurfaceSubtle,
          borderRadius: 12,
          padding: const EdgeInsets.all(12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  width: 3.5,
                  decoration: BoxDecoration(
                    color: activeSwatch.underline,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    cleanQuote,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Text(
              '划线颜色',
              style: TextStyle(
                color: tokens.inkSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            for (final sw in swatches) ...<Widget>[
              _ColorSwatchDot(
                swatch: sw,
                selected: _selectedColor == sw.index,
                onTap: () => setState(() => _selectedColor = sw.index),
              ),
              if (sw.index < swatches.length - 1) const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _noteController,
          maxLines: 4,
          minLines: 2,
          maxLength: 2000,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: '写下批注或想法（可选，留空即仅保存划线）',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            MinimalPill(
              label: '取消',
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            MinimalPill(
              label: hasNoteText ? '保存笔记' : '保存划线',
              selected: true,
              onTap: () async {
                await widget.onSave(
                  _selectedColor,
                  _noteController.text.trim(),
                );
                if (mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> showReaderHighlightViewSheet({
  required BuildContext context,
  required ReadingHighlight highlight,
  required Future<void> Function(int colorIndex) onChangeColor,
  required VoidCallback onEditNote,
  required VoidCallback onCopyQuote,
  required Future<void> Function() onDelete,
}) {
  var currentColor = highlight.colorIndex.clamp(0, 3);
  final cleanQuote = highlight.selectedText.replaceAll('\u3000', '').trim();

  return showFloatingSheet<void>(
    context: context,
    title: '划线详情',
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (innerContext, setSheetState) {
          final tokens = innerContext.tokens;
          final swatches = tokens.highlightPalette.swatches;
          final activeSwatch = tokens.highlightPalette.byIndex(currentColor);

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              FloatingCard(
                elevated: false,
                backgroundColor: tokens.cardSurfaceSubtle,
                borderRadius: 12,
                padding: const EdgeInsets.all(12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        width: 3.5,
                        decoration: BoxDecoration(
                          color: activeSwatch.underline,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cleanQuote,
                          style: TextStyle(
                            color: tokens.inkPrimary,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (highlight.hasNote) ...<Widget>[
                const SizedBox(height: 10),
                FloatingCard(
                  elevated: false,
                  backgroundColor: tokens.cardSurface,
                  borderRadius: 12,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    highlight.note.trim(),
                    style: TextStyle(
                      color: tokens.inkSecondary,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Text(
                    '切换颜色',
                    style: TextStyle(
                      color: tokens.inkSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  for (final sw in swatches) ...<Widget>[
                    _ColorSwatchDot(
                      swatch: sw,
                      selected: currentColor == sw.index,
                      onTap: () {
                        setSheetState(() => currentColor = sw.index);
                        unawaited(onChangeColor(sw.index));
                      },
                    ),
                    if (sw.index < swatches.length - 1)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  MinimalPill(
                    label: '复制',
                    icon: Icons.copy_rounded,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onCopyQuote();
                    },
                  ),
                  MinimalPill(
                    label: '删除',
                    icon: Icons.delete_outline_rounded,
                    onTap: () async {
                      await onDelete();
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                  ),
                  MinimalPill(
                    label: '编辑笔记',
                    icon: Icons.edit_outlined,
                    selected: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onEditNote();
                    },
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
}

class _ColorSwatchDot extends StatelessWidget {
  const _ColorSwatchDot({
    required this.swatch,
    required this.selected,
    required this.onTap,
  });

  final ReaderHighlightSwatch swatch;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: swatch.name,
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? swatch.underline : tokens.hairlineBorder,
              width: selected ? 2.0 : tokens.hairlineWidth,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: swatch.swatch,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showReaderQuickPurifySheet({
  required BuildContext context,
  required String selectedText,
  required String defaultScope,
  required Future<void> Function(ReplaceRule rule) onSaveRule,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '快速替换净化',
    builder: (_) => _QuickPurifySheetBody(
      selectedText: selectedText,
      defaultScope: defaultScope,
      onSaveRule: onSaveRule,
    ),
  );
}

class _QuickPurifySheetBody extends StatefulWidget {
  const _QuickPurifySheetBody({
    required this.selectedText,
    required this.defaultScope,
    required this.onSaveRule,
  });

  final String selectedText;
  final String defaultScope;
  final Future<void> Function(ReplaceRule rule) onSaveRule;

  @override
  State<_QuickPurifySheetBody> createState() => _QuickPurifySheetBodyState();
}

class _QuickPurifySheetBodyState extends State<_QuickPurifySheetBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _patternCtrl;
  late final TextEditingController _replacementCtrl;
  late final TextEditingController _scopeCtrl;
  bool _isRegex = false;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final cleanPattern = widget.selectedText.replaceAll('\u3000', '').trim();
    final prefix =
        cleanPattern.length > 10 ? cleanPattern.substring(0, 10) : cleanPattern;
    _nameCtrl = TextEditingController(
      text: prefix.isEmpty ? '快速净化' : '快速净化 · $prefix',
    );
    _patternCtrl = TextEditingController(text: cleanPattern);
    _replacementCtrl = TextEditingController();
    _scopeCtrl = TextEditingController(text: widget.defaultScope);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _patternCtrl.dispose();
    _replacementCtrl.dispose();
    _scopeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final patternEmpty = _patternCtrl.text.isEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: '规则名称',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _patternCtrl,
          maxLines: 3,
          minLines: 1,
          onChanged: (_) => setState(() => _errorText = null),
          decoration: const InputDecoration(
            labelText: '匹配内容',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _replacementCtrl,
          decoration: const InputDecoration(
            labelText: '替换为（留空即删除）',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _scopeCtrl,
          decoration: const InputDecoration(
            labelText: '作用域（可选，留空全局生效）',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        MinimalSettingRow(
          title: '正则表达式',
          trailing: Switch.adaptive(
            value: _isRegex,
            onChanged: (v) => setState(() => _isRegex = v),
          ),
        ),
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _errorText!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            MinimalPill(
              label: '取消',
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            MinimalPill(
              label: _saving ? '保存中...' : '保存并立即净化',
              selected: !patternEmpty,
              onTap: patternEmpty || _saving
                  ? null
                  : () async {
                      final pattern = _patternCtrl.text;
                      if (_isRegex) {
                        try {
                          RegExp(pattern);
                        } catch (err) {
                          setState(() => _errorText = '正则表达式有误: $err');
                          return;
                        }
                      }
                      setState(() => _saving = true);
                      try {
                        final rule = ReplaceRule(
                          id: 'rr-${DateTime.now().microsecondsSinceEpoch}',
                          name: _nameCtrl.text.trim().isEmpty
                              ? '快速净化'
                              : _nameCtrl.text.trim(),
                          pattern: pattern,
                          replacement: _replacementCtrl.text,
                          isRegex: _isRegex,
                          enabled: true,
                          scope: _scopeCtrl.text.trim(),
                        );
                        await widget.onSaveRule(rule);
                        if (mounted) {
                          Navigator.of(context).pop();
                        }
                      } catch (err) {
                        if (mounted) {
                          setState(() {
                            _saving = false;
                            _errorText = '保存失败: $err';
                          });
                        }
                      }
                    },
            ),
          ],
        ),
        SizedBox(height: tokens.hairlineWidth),
      ],
    );
  }
}

Future<void> showReaderSearchSheet({
  required BuildContext context,
  String? initialQuery,
  required Future<List<ReaderSearchMatch>> Function(String query) onSearch,
  required ValueChanged<int> onSelectMatch,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '全书内容搜索',
    builder: (sheetContext) => _ReaderSearchSheetBody(
      initialQuery: initialQuery,
      onSearch: onSearch,
      onSelectMatch: (chapterIndex) {
        Navigator.of(sheetContext).pop();
        onSelectMatch(chapterIndex);
      },
    ),
  );
}

class _ReaderSearchSheetBody extends StatefulWidget {
  const _ReaderSearchSheetBody({
    this.initialQuery,
    required this.onSearch,
    required this.onSelectMatch,
  });

  final String? initialQuery;
  final Future<List<ReaderSearchMatch>> Function(String query) onSearch;
  final ValueChanged<int> onSelectMatch;

  @override
  State<_ReaderSearchSheetBody> createState() => _ReaderSearchSheetBodyState();
}

class _ReaderSearchSheetBodyState extends State<_ReaderSearchSheetBody> {
  late final TextEditingController _controller;
  bool _searching = false;
  bool _searched = false;
  int _searchGeneration = 0;
  List<ReaderSearchMatch> _matches = const <ReaderSearchMatch>[];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery ?? '');
    if ((widget.initialQuery ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_executeSearch());
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _executeSearch() async {
    final q = _controller.text.trim();
    if (q.isEmpty) {
      return;
    }
    final generation = ++_searchGeneration;
    setState(() {
      _searching = true;
      _searched = true;
    });
    try {
      final res = await widget.onSearch(q);
      if (!mounted || generation != _searchGeneration) {
        return;
      }
      setState(() {
        _searching = false;
        _matches = res;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) {
        return;
      }
      setState(() {
        _searching = false;
        _matches = const <ReaderSearchMatch>[];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_executeSearch()),
                  decoration: const InputDecoration(
                    hintText: '搜索本章或已缓存章节关键字',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MinimalPill(
                label: _searching ? '搜索中' : '搜索',
                selected: true,
                onTap: _searching ? null : () => unawaited(_executeSearch()),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _searching
                ? const CenteredLoading(semanticLabel: '正在搜索正文')
                : !_searched
                    ? Center(
                        child: Text(
                          '输入关键词并点击搜索，可直达对应章节',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    : _matches.isEmpty
                        ? Center(
                            child: Text(
                              '未在已缓存章节中找到匹配内容',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          )
                        : ListView.separated(
                            itemCount: _matches.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final item = _matches[idx];
                              return FloatingCard(
                                padding: const EdgeInsets.all(12),
                                onTap: () =>
                                    widget.onSelectMatch(item.chapterIndex),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      item.chapterTitle,
                                      style: Theme.of(ctx).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.snippet,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.bodySmall,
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
}
