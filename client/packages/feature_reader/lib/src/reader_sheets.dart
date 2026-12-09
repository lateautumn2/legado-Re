import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef ReaderSearchMatch = ({
  int chapterIndex,
  String chapterTitle,
  String snippet,
});

String _formatShortTime(int epochMs) {
  if (epochMs <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$m-$d $hh:$mm';
}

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
  required VoidCallback onTapBatchDownloadPlaceholder,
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
                      coverUrl: book.coverUrl,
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
                      label: '批量下载',
                      dimmed: true,
                      badgeText: '敬请期待',
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onTapBatchDownloadPlaceholder();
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
    this.badgeText,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final bool dimmed;
  final String? badgeText;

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
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            box,
            if (badgeText != null && badgeText!.isNotEmpty)
              Positioned(
                top: -6,
                right: -12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.cardSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: tokens.hairlineBorder,
                      width: tokens.hairlineWidth,
                    ),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      color: tokens.inkMuted,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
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

    return InkWell(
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
    setState(() {
      _runningAction = true;
      _statusText = null;
    });
    try {
      final feedback = await executor(action, _collectFormValues());
      if (!mounted) {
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
      if (!mounted) {
        return;
      }
      final toast = feedback.toasts.isNotEmpty
          ? feedback.toasts.last
          : feedback.message;
      setState(() {
        _runningAction = false;
        if (refreshedFields != null) {
          _fields = refreshedFields;
          _syncControls(_fields);
        }
        _statusText = (toast != null && toast.trim().isNotEmpty)
            ? toast.trim()
            : '已执行「${btn.name}」';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _runningAction = false;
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
            if (_statusText != null) ...<Widget>[
              Text(
                _statusText!,
                style: TextStyle(
                  color: tokens.accent,
                  fontSize: 12.5,
                ),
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

Future<void> showReaderTocSheet({
  required BuildContext context,
  required List<BookChapter> chapters,
  required int currentChapterIndex,
  required List<Bookmark> bookmarks,
  required List<ReadingHighlight> highlights,
  required ValueChanged<int> onSelectChapter,
  required ValueChanged<Bookmark> onSelectBookmark,
  required ValueChanged<String> onDeleteBookmark,
  required ValueChanged<ReadingHighlight> onSelectHighlight,
  required Future<void> Function(ReadingHighlight highlight) onEditHighlight,
  required ValueChanged<String> onDeleteHighlight,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: null,
    contentPadding: const EdgeInsets.only(top: 2, bottom: 14),
    builder: (_) => _TocSheetBody(
      chapters: chapters,
      currentChapterIndex: currentChapterIndex,
      bookmarks: bookmarks,
      highlights: highlights,
      onSelectChapter: onSelectChapter,
      onSelectBookmark: onSelectBookmark,
      onDeleteBookmark: onDeleteBookmark,
      onSelectHighlight: onSelectHighlight,
      onEditHighlight: onEditHighlight,
      onDeleteHighlight: onDeleteHighlight,
    ),
  );
}

class _TocSheetBody extends StatefulWidget {
  const _TocSheetBody({
    required this.chapters,
    required this.currentChapterIndex,
    required this.bookmarks,
    required this.highlights,
    required this.onSelectChapter,
    required this.onSelectBookmark,
    required this.onDeleteBookmark,
    required this.onSelectHighlight,
    required this.onEditHighlight,
    required this.onDeleteHighlight,
  });

  final List<BookChapter> chapters;
  final int currentChapterIndex;
  final List<Bookmark> bookmarks;
  final List<ReadingHighlight> highlights;
  final ValueChanged<int> onSelectChapter;
  final ValueChanged<Bookmark> onSelectBookmark;
  final ValueChanged<String> onDeleteBookmark;
  final ValueChanged<ReadingHighlight> onSelectHighlight;
  final Future<void> Function(ReadingHighlight highlight) onEditHighlight;
  final ValueChanged<String> onDeleteHighlight;

  @override
  State<_TocSheetBody> createState() => _TocSheetBodyState();
}

class _TocSheetBodyState extends State<_TocSheetBody> {
  static const double _tocListHeight = 368.0;
  static const double _tocRowMinHeight = 46.0;
  static const double _tocRowStride = 46.75;

  int _activeTab = 0; // 0: 目录, 1: 书签, 2: 笔记
  bool _tocDesc = false; // 默认正序
  bool _bookmarkDesc = true; // 默认倒序
  bool _highlightDesc = true; // 默认倒序

  late final ScrollController _tocScrollController;
  late List<Bookmark> _localBookmarks;
  late List<ReadingHighlight> _localHighlights;

  @override
  void initState() {
    super.initState();
    final initialVisualIndex = widget.chapters.indexWhere(
      (c) => c.index == widget.currentChapterIndex,
    );
    final initialOffset = initialVisualIndex > 0
        ? math.max(
            0.0,
            initialVisualIndex * _tocRowStride -
                (_tocListHeight - _tocRowStride) / 2,
          )
        : 0.0;
    _tocScrollController = ScrollController(initialScrollOffset: initialOffset);
    _localBookmarks = List<Bookmark>.from(widget.bookmarks);
    _localHighlights = List<ReadingHighlight>.from(widget.highlights);
  }

  @override
  void dispose() {
    _tocScrollController.dispose();
    super.dispose();
  }

  void _locateCurrentChapter(List<BookChapter> orderedChapters) {
    if (!_tocScrollController.hasClients || orderedChapters.isEmpty) {
      return;
    }
    final visualIndex = orderedChapters.indexWhere(
      (c) => c.index == widget.currentChapterIndex,
    );
    if (visualIndex < 0) {
      return;
    }
    final viewportHeight = _tocScrollController.position.viewportDimension;
    final centeredOffset = visualIndex * _tocRowStride -
        math.max(0.0, (viewportHeight - _tocRowStride) / 2);
    final targetOffset = centeredOffset.clamp(
      0.0,
      _tocScrollController.position.maxScrollExtent,
    );
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _tocScrollController.jumpTo(targetOffset);
      return;
    }
    unawaited(
      _tocScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isDesc = switch (_activeTab) {
      0 => _tocDesc,
      1 => _bookmarkDesc,
      _ => _highlightDesc,
    };
    final indicatorAlignment = switch (_activeTab) {
      0 => Alignment.bottomLeft,
      1 => Alignment.bottomCenter,
      _ => Alignment.bottomRight,
    };
    final summaryText = switch (_activeTab) {
      0 => widget.chapters.isEmpty
          ? '共 0 章'
          : '共 ${widget.chapters.length} 章 · 当前第 ${(widget.currentChapterIndex + 1).clamp(1, widget.chapters.length)} 章',
      1 => '共 ${_localBookmarks.length} 条书签',
      _ => '共 ${_localHighlights.length} 条划线与笔记',
    };

    final orderedChapters = _tocDesc
        ? widget.chapters.reversed.toList(growable: false)
        : widget.chapters;
    final orderedBookmarks = List<Bookmark>.from(_localBookmarks)
      ..sort(
        (a, b) => _bookmarkDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );
    final orderedHighlights = List<ReadingHighlight>.from(_localHighlights)
      ..sort(
        (a, b) => _highlightDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 14, right: 10),
          child: SizedBox(
            height: 44,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Stack(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _TocFlatTabItem(
                              label: '目录',
                              count: '${widget.chapters.length}',
                              selected: _activeTab == 0,
                              onTap: () => setState(() => _activeTab = 0),
                            ),
                          ),
                          Expanded(
                            child: _TocFlatTabItem(
                              label: '书签',
                              count: '${_localBookmarks.length}',
                              selected: _activeTab == 1,
                              onTap: () => setState(() => _activeTab = 1),
                            ),
                          ),
                          Expanded(
                            child: _TocFlatTabItem(
                              label: '笔记',
                              count: '${_localHighlights.length}',
                              selected: _activeTab == 2,
                              onTap: () => setState(() => _activeTab = 2),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          child: AnimatedAlign(
                            key: const ValueKey<String>(
                              'toc-tab-indicator-align',
                            ),
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            alignment: indicatorAlignment,
                            child: FractionallySizedBox(
                              widthFactor: 1 / 3,
                              child: Center(
                                child: Container(
                                  width: 26,
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    color: tokens.accent,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Semantics(
                  label: '关闭',
                  button: true,
                  child: Tooltip(
                    message: '关闭',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(10),
                        splashColor: tokens.accentSoft,
                        highlightColor:
                            tokens.accentSoft.withValues(alpha: 0.45),
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: Center(
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: tokens.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const HairlineDivider(),
        Material(
          color: tokens.cardSurfaceSubtle,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          summaryText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_activeTab == 0 &&
                          widget.chapters.isNotEmpty) ...<Widget>[
                        _TocSubbarAction(
                          icon: Icons.my_location_rounded,
                          label: '定位',
                          onTap: () => _locateCurrentChapter(orderedChapters),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: tokens.hairlineWidth,
                            height: 12,
                            child: ColoredBox(color: tokens.hairlineBorder),
                          ),
                        ),
                      ],
                      _TocSubbarAction(
                        icon: Icons.swap_vert_rounded,
                        label: isDesc ? '倒序' : '正序',
                        onTap: () {
                          setState(() {
                            if (_activeTab == 0) {
                              _tocDesc = !_tocDesc;
                            } else if (_activeTab == 1) {
                              _bookmarkDesc = !_bookmarkDesc;
                            } else {
                              _highlightDesc = !_highlightDesc;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const HairlineDivider(),
            ],
          ),
        ),
        SizedBox(
          height: _tocListHeight,
          child: switch (_activeTab) {
            0 => orderedChapters.isEmpty
                ? const _EmptySheetState(
                    icon: Icons.format_list_bulleted_rounded,
                    message: '暂无章节目录',
                  )
                : ListView.separated(
                    controller: _tocScrollController,
                    padding: EdgeInsets.zero,
                    itemCount: orderedChapters.length,
                    separatorBuilder: (_, _) => const HairlineDivider(),
                    itemBuilder: (itemCtx, idx) {
                      final ch = orderedChapters[idx];
                      final active = ch.index == widget.currentChapterIndex;
                      return _TocChapterRow(
                        title: ch.title,
                        active: active,
                        minHeight: _tocRowMinHeight,
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onSelectChapter(ch.index);
                        },
                      );
                    },
                  ),
            1 => orderedBookmarks.isEmpty
                ? const _EmptySheetState(
                    icon: Icons.bookmark_border_rounded,
                    message: '暂无书签，可在右上角「更多」中添加书签',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: orderedBookmarks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (itemCtx, idx) {
                      final bm = orderedBookmarks[idx];
                      return FloatingCard(
                        elevated: false,
                        backgroundColor: tokens.cardSurfaceSubtle,
                        borderRadius: 13,
                        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onSelectBookmark(bm);
                        },
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    bm.chapterTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    bm.excerpt,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  if (bm.createdAtEpochMs > 0) ...<Widget>[
                                    const SizedBox(height: 3),
                                    Text(
                                      _formatShortTime(bm.createdAtEpochMs),
                                      style: TextStyle(
                                        color: tokens.inkMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '删除书签',
                              onPressed: () {
                                widget.onDeleteBookmark(bm.id);
                                setState(() {
                                  _localBookmarks = _localBookmarks
                                      .where((item) => item.id != bm.id)
                                      .toList(growable: false);
                                });
                              },
                              icon: Icon(
                                Icons.delete_outline_rounded,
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
            _ => orderedHighlights.isEmpty
                ? const _EmptySheetState(
                    icon: Icons.edit_note_rounded,
                    message: '暂无划线与笔记，长按正文选择文字即可添加',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: orderedHighlights.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (itemCtx, idx) {
                      final hl = orderedHighlights[idx];
                      final swatch =
                          tokens.highlightPalette.byIndex(hl.colorIndex);
                      return FloatingCard(
                        elevated: false,
                        backgroundColor: tokens.cardSurfaceSubtle,
                        borderRadius: 13,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onSelectHighlight(hl);
                        },
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(
                                width: 3.5,
                                decoration: BoxDecoration(
                                  color: swatch.underline,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      hl.selectedText
                                          .replaceAll('\u3000', '')
                                          .trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: tokens.inkPrimary,
                                        fontSize: 12.5,
                                        height: 1.45,
                                      ),
                                    ),
                                    if (hl.hasNote) ...<Widget>[
                                      const SizedBox(height: 6),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.cardSurface,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: tokens.hairlineBorder,
                                            width: tokens.hairlineWidth,
                                          ),
                                        ),
                                        child: Text(
                                          hl.note.trim(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: tokens.inkSecondary,
                                            fontSize: 12,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            '${hl.chapterTitle}${hl.createdAtEpochMs > 0 ? ' · ${_formatShortTime(hl.createdAtEpochMs)}' : ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: tokens.inkMuted,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () {
                                            Navigator.of(context).pop();
                                            unawaited(
                                              widget.onEditHighlight(hl),
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            child: Text(
                                              '编辑',
                                              style: TextStyle(
                                                color: tokens.accent,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () {
                                            widget.onDeleteHighlight(hl.id);
                                            setState(() {
                                              _localHighlights =
                                                  _localHighlights
                                                      .where(
                                                        (item) =>
                                                            item.id != hl.id,
                                                      )
                                                      .toList(growable: false);
                                            });
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            child: Text(
                                              '删除',
                                              style: TextStyle(
                                                color: tokens.inkMuted,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          },
        ),
      ],
    );
  }
}

class _TocFlatTabItem extends StatelessWidget {
  const _TocFlatTabItem({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: tokens.accentSoft,
          highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          color:
                              selected ? tokens.inkPrimary : tokens.inkMuted,
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        count,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          color: selected
                              ? tokens.accent
                              : tokens.inkMuted.withValues(alpha: 0.80),
                          fontSize: 11,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TocSubbarAction extends StatelessWidget {
  const _TocSubbarAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      splashColor: tokens.accentSoft,
      highlightColor: tokens.accentSoft,
      hoverColor: tokens.accentSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: tokens.inkSecondary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: tokens.inkSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TocChapterRow extends StatelessWidget {
  const _TocChapterRow({
    required this.title,
    required this.active,
    required this.minHeight,
    required this.onTap,
  });

  final String title;
  final bool active;
  final double minHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: active ? tokens.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: tokens.accentSoft,
        highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
        hoverColor: active ? tokens.accentSoft : tokens.cardSurfaceSubtle,
        child: Stack(
          children: <Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 13,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? tokens.accent : tokens.inkPrimary,
                          fontSize: 13.5,
                          height: 1.45,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (active) ...<Widget>[
                      const SizedBox(width: 12),
                      Text(
                        '当前',
                        style: TextStyle(
                          color: tokens.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (active)
              Positioned(
                key: const ValueKey<String>('toc-current-chapter-indicator'),
                left: 0,
                top: 10,
                bottom: 10,
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(3),
                      bottomRight: Radius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptySheetState extends StatelessWidget {
  const _EmptySheetState({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 28, color: tokens.inkMuted),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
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
  required AccentPreset accentPreset,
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
                  final next =
                      (localSettings.fontSize + delta).clamp(14.0, 26.0);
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
                  final next = (localSettings.lineHeight + delta * 0.1)
                      .clamp(1.3, 2.2);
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
                    localSettings =
                        localSettings.copyWith(horizontalPadding: next);
                  });
                  onUpdateSettings(localSettings);
                },
                onChanged: (value) {
                  setSheetState(() {
                    localSettings =
                        localSettings.copyWith(horizontalPadding: value);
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
                children: PageTurnMode.values.map((mode) {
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
                        localSettings =
                            localSettings.copyWith(pageTurnMode: mode);
                      });
                      onUpdateSettings(localSettings);
                    },
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 14),
              Text(
                '纸感主题',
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
                      label: '纸感浅色',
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
                        setSheetState(
                          () => localTheme = ThemePreset.inkDark,
                        );
                        onSelectThemePreset(ThemePreset.inkDark);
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
  required int activeAutoTurnSeconds,
  required ValueChanged<ReaderSettings> onUpdateSettings,
  required ValueChanged<int> onSetAutoTurnSeconds,
  required VoidCallback onLockScreen,
}) {
  var localSettings = initialSettings;
  var localAutoSeconds = activeAutoTurnSeconds;
  const intervals = <int>[0, 3, 5, 8, 12];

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
                  trailing: Switch.adaptive(
                    value: localSettings.keepScreenOn,
                    onChanged: (v) => update(
                      localSettings.copyWith(keepScreenOn: v),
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
                        '自动阅读间隔',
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
                        children: intervals.map((sec) {
                          return MinimalPill(
                            label: sec == 0 ? '关闭' : '$sec秒',
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            selected: localAutoSeconds == sec,
                            onTap: () {
                              setSheetState(() {
                                localAutoSeconds = sec;
                                if (sec > 0) {
                                  localSettings = localSettings.copyWith(
                                    autoTurnSeconds: sec,
                                  );
                                }
                              });
                              if (sec > 0) {
                                onUpdateSettings(
                                  localSettings.copyWith(autoTurnSeconds: sec),
                                );
                              }
                              onSetAutoTurnSeconds(sec);
                            },
                          );
                        }).toList(growable: false),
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
    setState(() {
      _searching = true;
      _searched = true;
    });
    final res = await widget.onSearch(q);
    if (!mounted) {
      return;
    }
    setState(() {
      _searching = false;
      _matches = res;
    });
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
                ? const Center(child: CircularProgressIndicator())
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
