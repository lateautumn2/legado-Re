import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

import 'cloth_book_cover.dart';

class MinimalBookCover extends StatelessWidget {
  const MinimalBookCover({
    super.key,
    required this.title,
    required this.author,
    required this.mediaLabel,
    this.coverUrl,
    this.local = false,
    this.width,
    this.height,
    this.compact = false,
    this.borderRadius,
    this.showMediaBadge = true,
    this.showEditorialText = true,
  });

  final String title;
  final String author;
  final String mediaLabel;
  final String? coverUrl;
  final bool local;
  final double? width;
  final double? height;
  final bool compact;
  final double? borderRadius;
  final bool showMediaBadge;
  final bool showEditorialText;

  static const List<Color> _lightTints = <Color>[
    Color(0xFFF3EFE6),
    Color(0xFFEAF0EE),
    Color(0xFFF2EAE6),
    Color(0xFFECEEF4),
    Color(0xFFEDF1E8),
    Color(0xFFF1EDF3),
  ];

  static const List<Color> _darkTints = <Color>[
    Color(0xFF1F2127),
    Color(0xFF1A2324),
    Color(0xFF251F1E),
    Color(0xFF1D202A),
    Color(0xFF1C231E),
    Color(0xFF231E27),
  ];

  Color _pickEditorialTint(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? _darkTints : _lightTints;
    final index = title.runes.fold<int>(
      0,
      (value, codePoint) => (value * 31 + codePoint) % 0x7fffffff,
    );
    return palette[index % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    // A book is not a button. Keep its aspect and the cover art corners intact.
    final borderRadius = BorderRadius.circular(
      this.borderRadius ??
          switch (finish.style) {
            AppStyle.geometric || AppStyle.editorial => 2.0,
            _ => compact ? 6.0 : 9.0,
          },
    );
    final hasOuterBorder =
        this.borderRadius != 0 && finish.style == AppStyle.classic;
    final url = coverUrl?.trim() ?? '';
    final hasNetworkCover =
        url.startsWith('http://') || url.startsWith('https://');

    final editorialCover = local
        ? ClothBookCover(
            title: title,
            author: author,
            borderRadius: borderRadius,
            showTitle: showEditorialText,
            mediaLabel: showMediaBadge ? mediaLabel.trim() : null,
          )
        : _buildEditorialCover(context, tokens, borderRadius, hasOuterBorder);

    Widget body = editorialCover;
    if (hasNetworkCover) {
      body = ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            editorialCover,
            Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            if (hasOuterBorder)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  border: Border.all(
                    color: tokens.hairlineBorder,
                    width: tokens.hairlineWidth,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return SizedBox(width: width, height: height, child: body);
  }

  Widget _buildEditorialCover(
    BuildContext context,
    AppTokens tokens,
    BorderRadius borderRadius,
    bool hasOuterBorder,
  ) {
    final paperTint = _pickEditorialTint(context);
    final finish = AppComponentStyle.of(context);
    final spineColor = tokens.inkMuted.withValues(alpha: .25);
    final hasSpine = finish.serif || finish.style == AppStyle.classic;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              tokens.cardSurface.withValues(alpha: 0.30),
              paperTint,
            ),
            paperTint,
            Color.alphaBlend(tokens.accent.withValues(alpha: 0.06), paperTint),
          ],
          stops: const [0.0, 0.56, 1.0],
        ),
        borderRadius: borderRadius,
        border: hasOuterBorder
            ? Border.all(
                color: tokens.hairlineBorder,
                width: tokens.hairlineWidth,
              )
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final spineLeft = hasSpine
              ? (constraints.maxWidth * .11).clamp(5.0, 12.0)
              : 0.0;
          // The cover caption duplicates accessible result text. Keep its
          // typesetting proportional to the cover at large system text sizes.
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Stack(
              children: <Widget>[
                if (hasSpine)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: spineLeft,
                    child: SizedBox(
                      width: tokens.hairlineWidth,
                      child: ColoredBox(color: spineColor),
                    ),
                  ),
                if (!showEditorialText)
                  Center(
                    child: Icon(
                      Icons.auto_stories_outlined,
                      color: tokens.inkMuted,
                      size: compact ? 18 : 24,
                    ),
                  )
                else
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      spineLeft + (compact ? 6 : 9),
                      compact ? 6 : 9,
                      compact ? 6 : 9,
                      compact ? 6 : 9,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (showMediaBadge)
                          Align(
                            alignment: Alignment.topRight,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 4 : 6,
                                vertical: compact ? 1.5 : 2,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.cardSurface.withValues(
                                  alpha: 0.78,
                                ),
                                borderRadius: finish.radius(
                                  tokens,
                                  AppSurfaceRole.pill,
                                ),
                              ),
                              child: Text(
                                mediaLabel,
                                style: TextStyle(
                                  color: tokens.inkSecondary,
                                  fontSize: compact ? 7.5 : 9,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          ),
                        const Spacer(),
                        if (!compact) ...<Widget>[
                          Container(
                            width: 18,
                            height: 1.2,
                            color: tokens.accent.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 6),
                        ],
                        Text(
                          title,
                          maxLines: compact ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkPrimary,
                            fontSize: compact ? 9.5 : 13,
                            fontFamily: finish.serif ? 'serif' : null,
                            fontWeight: FontWeight.w600,
                            height: 1.22,
                            letterSpacing: -0.1,
                          ),
                        ),
                        if (!compact && author.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
