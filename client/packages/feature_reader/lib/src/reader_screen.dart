import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.book,
    required this.readerSettings,
    required this.themePreset,
    required this.onUpdateReaderSettings,
    required this.onSelectThemePreset,
    this.aiSheetBuilder,
    this.ttsOverlayBuilder,
  });

  final Book book;
  final ReaderSettings readerSettings;
  final ThemePreset themePreset;
  final ValueChanged<ReaderSettings> onUpdateReaderSettings;
  final ValueChanged<ThemePreset> onSelectThemePreset;
  final WidgetBuilder? aiSheetBuilder;
  final Widget Function(BuildContext context, VoidCallback onClose)?
      ttsOverlayBuilder;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  bool _showOverlay = false;
  bool _showTtsBar = false;
  int _pageIndex = 0;

  static const List<List<String>> _samplePages = <List<String>>[
    <String>[
      '极简线条与悬浮卡片构成了新版阅读器的视觉秩序。正文区保持纯净留白，没有任何常驻色块或厚重工具栏打断视线。',
      '轻触屏幕中央即可唤出顶部极简返回条与底部悬浮控制胶囊；所有高级配置均收敛至单张悬浮卡片内完成。',
      '底层分页与排版引擎将在 M2 阶段接入旧版自研 EpubLayoutEngine 盒模型与中文避头尾规则，确保 Android、iOS 与 Windows 三端一致。',
      '书源解析将采用纯 Dart + QuickJS 本地执行，同时在规则路由器中预留远端自建轻量代理通道，为后续复杂反爬站点留出平滑扩展路径。',
    ],
    <String>[
      '第二页预览：在桌面端或宽屏平板下，当宽度达到双栏阈值时，阅读画布会自动切分为左右双页并伴随 0.85px 极细中缝线。',
      '过去上千行的碎片化配置项（如九宫格点击微调、六槽位页眉自由拼装、自定义背景拉伸等）已在重构中彻底精简，保留最高频的字号、行距、主题与翻页模式。',
      '你可以点击下方控制栏中的“排版”即时调整字体大小、行高、翻页方式和纸感主题，感受所见即所得的轻盈体验。',
    ],
  ];

  void _nextPage() {
    setState(() {
      _pageIndex = (_pageIndex + 1) % _samplePages.length;
    });
  }

  void _previousPage() {
    setState(() {
      _pageIndex =
          (_pageIndex - 1 + _samplePages.length) % _samplePages.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final page = TextPageData(
      pageIndex: _pageIndex,
      totalPages: _samplePages.length,
      chapterTitle: widget.book.currentChapterTitle.isEmpty
          ? '第一章 序幕'
          : widget.book.currentChapterTitle,
      paragraphs: _samplePages[_pageIndex],
    );

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: Stack(
        children: <Widget>[
          MinimalReaderCanvas(
            page: page,
            settings: widget.readerSettings,
            bookTitle: widget.book.title,
            progressLabel: '${(widget.book.progress * 100).toStringAsFixed(1)}%',
            onTapCenter: () => setState(() => _showOverlay = !_showOverlay),
            onTapPrevious: _previousPage,
            onTapNext: _nextPage,
          ),
          if (_showOverlay)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    borderRadius: 16,
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.inkPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                widget.book.originName,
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
                        MinimalPill(
                          label: widget.book.isLocal ? '本地' : '换源',
                          onTap: () => _openTocSheet(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_showTtsBar && widget.ttsOverlayBuilder != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: _showOverlay ? 90 : 20,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: widget.ttsOverlayBuilder!(
                    context,
                    () => setState(() => _showTtsBar = false),
                  ),
                ),
              ),
            ),
          if (_showOverlay)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: FloatingCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        borderRadius: tokens.radiusDock,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: <Widget>[
                            _ReaderActionItem(
                              icon: Icons.format_list_bulleted_rounded,
                              label: '目录',
                              onTap: () => _openTocSheet(context),
                            ),
                            _ReaderActionItem(
                              icon: Icons.text_fields_rounded,
                              label: '排版',
                              onTap: () => _openTypographySheet(context),
                            ),
                            _ReaderActionItem(
                              icon: Icons.headphones_outlined,
                              label: '听书',
                              selected: _showTtsBar,
                              onTap: () =>
                                  setState(() => _showTtsBar = !_showTtsBar),
                            ),
                            _ReaderActionItem(
                              icon: Icons.auto_awesome_outlined,
                              label: 'AI',
                              onTap: () => _openAiSheet(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openTocSheet(BuildContext context) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '章节目录',
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: List<Widget>.generate(5, (index) {
              final active = index == 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FloatingCard(
                  elevated: false,
                  backgroundColor:
                      active ? tokens.accentSoft : tokens.cardSurfaceSubtle,
                  borderColor: active ? tokens.accent : tokens.hairlineBorder,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '第 ${index + 1} 章 示例章节标题',
                          style: TextStyle(
                            color: active ? tokens.accent : tokens.inkPrimary,
                            fontSize: 13.5,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (active)
                        Text(
                          '当前',
                          style: TextStyle(color: tokens.accent, fontSize: 11.5),
                        ),
                    ],
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  void _openTypographySheet(BuildContext context) {
    var localSettings = widget.readerSettings;
    var localTheme = widget.themePreset;

    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '阅读排版 (精简卡)',
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (innerContext, setSheetState) {
              final tokens = innerContext.tokens;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '字号',
                        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                      ),
                      Text(
                        localSettings.fontSize.toStringAsFixed(0),
                        style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: localSettings.fontSize,
                    min: 14,
                    max: 26,
                    divisions: 12,
                    onChanged: (value) {
                      setSheetState(() {
                        localSettings = localSettings.copyWith(fontSize: value);
                      });
                      widget.onUpdateReaderSettings(localSettings);
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '行距',
                        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                      ),
                      Text(
                        localSettings.lineHeight.toStringAsFixed(2),
                        style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: localSettings.lineHeight,
                    min: 1.3,
                    max: 2.2,
                    divisions: 9,
                    onChanged: (value) {
                      setSheetState(() {
                        localSettings =
                            localSettings.copyWith(lineHeight: value);
                      });
                      widget.onUpdateReaderSettings(localSettings);
                    },
                  ),
                  const SizedBox(height: 8),
                  const HairlineDivider(),
                  const SizedBox(height: 12),
                  Text(
                    '翻页模式',
                    style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PageTurnMode.values.map((mode) {
                      final label = switch (mode) {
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
                          widget.onUpdateReaderSettings(localSettings);
                        },
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '阅读主题',
                    style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <ThemePreset>[
                      ThemePreset.paperLight,
                      ThemePreset.warmPaper,
                      ThemePreset.inkDark,
                    ].map((preset) {
                      final label = switch (preset) {
                        ThemePreset.system => '跟随系统',
                        ThemePreset.paperLight => '纸感浅色',
                        ThemePreset.warmPaper => '护眼暖纸',
                        ThemePreset.inkDark => '暗夜深色',
                      };
                      return MinimalPill(
                        label: label,
                        selected: localTheme == preset,
                        onTap: () {
                          setSheetState(() => localTheme = preset);
                          widget.onSelectThemePreset(preset);
                        },
                      );
                    }).toList(growable: false),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _openAiSheet(BuildContext context) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: 'AI 阅读助手',
        builder: (sheetContext) {
          if (widget.aiSheetBuilder != null) {
            return widget.aiSheetBuilder!(sheetContext);
          }
          return Text(
            'AI 阅读助手将在当前章节上下文中为你总结与解读。',
            style: Theme.of(sheetContext).textTheme.bodyMedium,
          );
        },
      ),
    );
  }
}

class _ReaderActionItem extends StatelessWidget {
  const _ReaderActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = selected ? tokens.accent : tokens.inkSecondary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
