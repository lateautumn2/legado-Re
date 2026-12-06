import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/src/layout_contract.dart';

class MinimalReaderCanvas extends StatelessWidget {
  const MinimalReaderCanvas({
    super.key,
    required this.page,
    required this.settings,
    required this.bookTitle,
    this.progressLabel = '34.0%',
    this.onTapCenter,
    this.onTapPrevious,
    this.onTapNext,
  });

  final TextPageData page;
  final ReaderSettings settings;
  final String bookTitle;
  final String progressLabel;
  final VoidCallback? onTapCenter;
  final VoidCallback? onTapPrevious;
  final VoidCallback? onTapNext;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns =
            settings.twoColumnOnWideScreen && constraints.maxWidth >= 900;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final dx = details.localPosition.dx;
            final width = constraints.maxWidth;
            if (dx < width * 0.28) {
              onTapPrevious?.call();
            } else if (dx > width * 0.72) {
              onTapNext?.call();
            } else {
              onTapCenter?.call();
            }
          },
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: settings.horizontalPadding,
                vertical: 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          page.chapterTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11.5,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        bookTitle,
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
                  const SizedBox(height: 18),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: settings.pageTurnMode == PageTurnMode.scroll
                          ? const BouncingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      child: useTwoColumns
                          ? _buildTwoColumnBody(tokens)
                          : _buildSingleColumnBody(tokens, page.paragraphs),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const HairlineDivider(),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '第 ${page.pageIndex + 1} / ${page.totalPages} 页',
                        style: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 11.5,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      Text(
                        progressLabel,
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
    );
  }

  Widget _buildSingleColumnBody(AppTokens tokens, List<String> paragraphs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: paragraphs
          .map(
            (text) => Padding(
              padding: EdgeInsets.only(bottom: settings.paragraphSpacing),
              child: Text(
                text,
                style: TextStyle(
                  color: tokens.inkPrimary,
                  fontSize: settings.fontSize,
                  height: settings.lineHeight,
                ),
              ),
            ),
          )
          .toList(growable: false),
    );
  }

  Widget _buildTwoColumnBody(AppTokens tokens) {
    final split = (page.paragraphs.length / 2).ceil();
    final left = page.paragraphs.sublist(0, split);
    final right = page.paragraphs.sublist(split);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: _buildSingleColumnBody(tokens, left)),
        const SizedBox(width: 28),
        const SizedBox(
          height: 460,
          child: HairlineDivider(axis: Axis.vertical),
        ),
        const SizedBox(width: 28),
        Expanded(child: _buildSingleColumnBody(tokens, right)),
      ],
    );
  }
}
