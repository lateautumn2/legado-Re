import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/src/layout_contract.dart';
import 'package:reader_engine/src/text_paginator.dart';

class MinimalReaderCanvas extends StatefulWidget {
  const MinimalReaderCanvas({
    super.key,
    required this.pages,
    required this.currentPageIndex,
    required this.chapterTitle,
    required this.scrollParagraphs,
    required this.settings,
    required this.bookTitle,
    this.progressLabel = '0.0%',
    this.isBookmarked = false,
    this.onTapCenter,
    this.onTapPrevious,
    this.onTapNext,
    this.onPreviousChapter,
    this.onNextChapter,
  });

  final List<TextPageData> pages;
  final int currentPageIndex;
  final String chapterTitle;
  final List<TextPageParagraph> scrollParagraphs;
  final ReaderSettings settings;
  final String bookTitle;
  final String progressLabel;
  final bool isBookmarked;
  final VoidCallback? onTapCenter;
  final VoidCallback? onTapPrevious;
  final VoidCallback? onTapNext;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;

  @override
  State<MinimalReaderCanvas> createState() => _MinimalReaderCanvasState();
}

class _MinimalReaderCanvasState extends State<MinimalReaderCanvas> {
  int _turnDirection = 1;
  int _lastPageIndex = 0;

  @override
  void didUpdateWidget(covariant MinimalReaderCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentPageIndex != oldWidget.currentPageIndex) {
      _turnDirection = widget.currentPageIndex >= _lastPageIndex ? 1 : -1;
      _lastPageIndex = widget.currentPageIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final safePages = widget.pages.isEmpty
        ? <TextPageData>[
            TextPageData(
              pageIndex: 0,
              totalPages: 1,
              chapterTitle: widget.chapterTitle,
              paragraphs: const <TextPageParagraph>[
                TextPageParagraph(text: '正在加载章节内容...'),
              ],
            ),
          ]
        : widget.pages;
    final clampedIndex =
        widget.currentPageIndex.clamp(0, safePages.length - 1);
    final currentPage = safePages[clampedIndex];

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.pageDown ||
            key == LogicalKeyboardKey.space) {
          widget.onTapNext?.call();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.pageUp) {
          widget.onTapPrevious?.call();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isScrollMode =
              widget.settings.pageTurnMode == PageTurnMode.scroll;
          final useTwoColumns = !isScrollMode &&
              TextPaginator.isTwoColumnLayout(
                constraints.maxWidth,
                widget.settings,
              );
          final secondPage = (useTwoColumns && clampedIndex + 1 < safePages.length)
              ? safePages[clampedIndex + 1]
              : null;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              if (isScrollMode) {
                widget.onTapCenter?.call();
                return;
              }
              final dx = details.localPosition.dx;
              final width = constraints.maxWidth;
              if (dx < width * 0.28) {
                widget.onTapPrevious?.call();
              } else if (dx > width * 0.72) {
                widget.onTapNext?.call();
              } else {
                widget.onTapCenter?.call();
              }
            },
            onHorizontalDragEnd: isScrollMode
                ? null
                : (details) {
                    final velocity = details.primaryVelocity ?? 0.0;
                    if (velocity < -180) {
                      widget.onTapNext?.call();
                    } else if (velocity > 180) {
                      widget.onTapPrevious?.call();
                    }
                  },
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.settings.horizontalPadding,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            widget.chapterTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 11.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        if (widget.isBookmarked) ...<Widget>[
                          const SizedBox(width: 8),
                          Icon(
                            Icons.bookmark_rounded,
                            size: 13,
                            color: tokens.accent,
                          ),
                        ],
                        const SizedBox(width: 10),
                        Text(
                          widget.bookTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const HairlineDivider(),
                    const SizedBox(height: 16),
                    Expanded(
                      child: isScrollMode
                          ? _buildScrollBody(tokens)
                          : _buildPaginatedAnimated(
                              tokens: tokens,
                              leftPage: currentPage,
                              rightPage: secondPage,
                              twoColumns: useTwoColumns,
                            ),
                    ),
                    const SizedBox(height: 10),
                    const HairlineDivider(),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          isScrollMode
                              ? '连续滚动阅读'
                              : secondPage != null
                                  ? '第 ${clampedIndex + 1}-${clampedIndex + 2} / ${safePages.length} 页'
                                  : '第 ${clampedIndex + 1} / ${safePages.length} 页',
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        Text(
                          widget.progressLabel,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPaginatedAnimated({
    required AppTokens tokens,
    required TextPageData leftPage,
    required TextPageData? rightPage,
    required bool twoColumns,
  }) {
    final noAnim = widget.settings.pageTurnMode == PageTurnMode.none;
    final key = ValueKey<String>(
      '${leftPage.chapterTitle}:${leftPage.pageIndex}',
    );

    final content = twoColumns
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _buildColumn(tokens, leftPage.paragraphs)),
              const SizedBox(width: 28),
              const SizedBox(
                height: double.infinity,
                child: HairlineDivider(axis: Axis.vertical),
              ),
              const SizedBox(width: 28),
              Expanded(
                child: rightPage != null
                    ? _buildColumn(tokens, rightPage.paragraphs)
                    : const SizedBox.shrink(),
              ),
            ],
          )
        : _buildColumn(tokens, leftPage.paragraphs);

    if (noAnim) {
      return SizedBox.expand(child: content);
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 190),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final offsetAnimation = Tween<Offset>(
          begin: Offset(_turnDirection * 0.06, 0),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offsetAnimation, child: child),
        );
      },
      child: SizedBox.expand(key: key, child: content),
    );
  }

  Widget _buildColumn(AppTokens tokens, List<TextPageParagraph> paragraphs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: paragraphs
          .map(
            (paragraph) => Padding(
              padding: EdgeInsets.only(
                bottom: paragraph.isHeading
                    ? widget.settings.paragraphSpacing + 8.0
                    : widget.settings.paragraphSpacing,
              ),
              child: Text(
                paragraph.text,
                style: paragraph.isHeading
                    ? TextStyle(
                        color: tokens.inkPrimary,
                        fontSize: widget.settings.fontSize + 3.0,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      )
                    : TextStyle(
                        color: tokens.inkPrimary,
                        fontSize: widget.settings.fontSize,
                        height: widget.settings.lineHeight,
                      ),
              ),
            ),
          )
          .toList(growable: false),
    );
  }

  Widget _buildScrollBody(AppTokens tokens) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      children: <Widget>[
        if (widget.onPreviousChapter != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: MinimalPill(
                label: '上一章',
                icon: Icons.arrow_upward_rounded,
                onTap: widget.onPreviousChapter,
              ),
            ),
          ),
        ...widget.scrollParagraphs.map(
          (paragraph) => Padding(
            padding: EdgeInsets.only(
              bottom: paragraph.isHeading
                  ? widget.settings.paragraphSpacing + 8.0
                  : widget.settings.paragraphSpacing,
            ),
            child: Text(
              paragraph.text,
              style: paragraph.isHeading
                  ? TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: widget.settings.fontSize + 3.0,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    )
                  : TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: widget.settings.fontSize,
                      height: widget.settings.lineHeight,
                    ),
            ),
          ),
        ),
        if (widget.onNextChapter != null)
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 20),
            child: Center(
              child: MinimalPill(
                label: '下一章',
                icon: Icons.arrow_downward_rounded,
                selected: true,
                onTap: widget.onNextChapter,
              ),
            ),
          ),
      ],
    );
  }
}
