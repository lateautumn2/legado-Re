import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

typedef ParagraphCommentWebViewBuilder = Widget Function(
  BuildContext context,
  String url,
  String title,
  Map<String, String> headers,
  ValueListenable<int> reloadSignal,
);

/// Resolves a paragraph-comment `showCmt` URL against the book source's base
/// URL when it is relative (e.g. `/get_para_review?...`).
String? resolveParagraphCommentUrl(String? sourceUrl, String? rawUrl) {
  final raw = (rawUrl ?? '').trim();
  if (raw.isEmpty) return null;
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    return raw;
  }
  final baseStr = (sourceUrl ?? '').split('#').first.trim();
  if (baseStr.isEmpty) return null;
  final base = Uri.tryParse(baseStr);
  if (base != null && base.hasScheme && base.host.isNotEmpty) {
    final resolved = base.resolve(raw).toString();
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return resolved;
    }
  }
  return null;
}

/// Opens a bottom popup displaying the source's original paragraph-comment
/// webpage directly inside an embedded WebView.
Future<void> showParagraphCommentsSheet({
  required BuildContext context,
  required String paragraphText,
  required ParagraphCommentMarker marker,
  String? sourceUrl,
  Map<String, String> headers = const <String, String>{},
  ParagraphCommentWebViewBuilder? webViewBuilder,
  Future<void> Function(String url, String title)? onOpenWebUrl,
  Future<void> Function(ParagraphCommentMarker marker)? onRunSourceAction,
}) {
  final cmt = ParagraphCommentMarker.parseShowCmt(marker.action);
  final resolvedUrl = resolveParagraphCommentUrl(sourceUrl, cmt?.url);
  final pageTitle = (cmt?.title ?? '').trim().isEmpty ? '段评' : cmt!.title.trim();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _ParagraphCommentsWebSheet(
      paragraphText: paragraphText,
      marker: marker,
      url: resolvedUrl,
      pageTitle: pageTitle,
      headers: headers,
      webViewBuilder: webViewBuilder,
      onOpenWebUrl: onOpenWebUrl,
      onRunSourceAction: onRunSourceAction,
    ),
  );
}

class _ParagraphCommentsWebSheet extends StatefulWidget {
  const _ParagraphCommentsWebSheet({
    required this.paragraphText,
    required this.marker,
    required this.url,
    required this.pageTitle,
    required this.headers,
    this.webViewBuilder,
    this.onOpenWebUrl,
    this.onRunSourceAction,
  });

  final String paragraphText;
  final ParagraphCommentMarker marker;
  final String? url;
  final String pageTitle;
  final Map<String, String> headers;
  final ParagraphCommentWebViewBuilder? webViewBuilder;
  final Future<void> Function(String url, String title)? onOpenWebUrl;
  final Future<void> Function(ParagraphCommentMarker marker)? onRunSourceAction;

  @override
  State<_ParagraphCommentsWebSheet> createState() =>
      _ParagraphCommentsWebSheetState();
}

class _ParagraphCommentsWebSheetState
    extends State<_ParagraphCommentsWebSheet> {
  final ValueNotifier<int> _reloadSignal = ValueNotifier<int>(0);

  @override
  void dispose() {
    _reloadSignal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = MediaQuery.sizeOf(context);
    final url = widget.url;
    final canEmbed = url != null && url.isNotEmpty && widget.webViewBuilder != null;
    final canOpenExternal =
        widget.onRunSourceAction != null || (url != null && widget.onOpenWebUrl != null);

    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(20));

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      widthFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: size.height * 0.55,
          minHeight: size.height * 0.30,
        ),
        child: ClipRRect(
          borderRadius: sheetRadius,
          child: BackdropFilter(
            enabled: isLiquid,
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Material(
              color: isLiquid
                  ? tokens.cardSurface.withValues(alpha: isDark ? 0.56 : 0.62)
                  : tokens.cardSurface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: sheetRadius,
                side: BorderSide(
                  color: isLiquid
                      ? Colors.white.withValues(alpha: isDark ? 0.28 : 0.68)
                      : tokens.hairlineBorder,
                  width: isLiquid ? 0.9 : 0.6,
                ),
              ),
              child: Column(
            children: <Widget>[
              SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      if (canEmbed)
                        IconButton(
                          tooltip: '刷新',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: tokens.inkSecondary,
                          ),
                          onPressed: () => _reloadSignal.value++,
                        ),
                      if (canOpenExternal)
                        IconButton(
                          tooltip: '全屏打开',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.open_in_new_rounded,
                            size: 17,
                            color: tokens.inkSecondary,
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            if (url != null && widget.onOpenWebUrl != null) {
                              unawaited(widget.onOpenWebUrl!(url, widget.pageTitle));
                            } else if (widget.onRunSourceAction != null) {
                              unawaited(widget.onRunSourceAction!(widget.marker));
                            }
                          },
                        ),
                      IconButton(
                        tooltip: '关闭',
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: tokens.inkSecondary,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
              const HairlineDivider(),
              Expanded(
                child: canEmbed
                    ? widget.webViewBuilder!(
                        context,
                        url,
                        widget.pageTitle,
                        widget.headers,
                        _reloadSignal,
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                widget.onRunSourceAction != null
                                    ? '该段评需通过书源脚本打开原网页'
                                    : '当前段评暂无可打开的网页链接',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: tokens.inkSecondary,
                                  fontSize: 13,
                                ),
                              ),
                              if (widget.onRunSourceAction != null) ...<Widget>[
                                const SizedBox(height: 14),
                                MinimalPill(
                                  label: '打开段评页面',
                                  selected: true,
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    unawaited(
                                      widget.onRunSourceAction!(widget.marker),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}
