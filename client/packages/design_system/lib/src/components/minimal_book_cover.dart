import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

import 'book_cover_images.dart';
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
    this.decodeWidth,
    this.allowUnifiedCover = true,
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
  final int? decodeWidth;
  final bool allowUnifiedCover;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    // A book is not a button. Keep its aspect and the cover art corners intact.
    final borderRadius = BorderRadius.circular(
      this.borderRadius ??
          switch (finish.style) {
            AppStyle.editorial => 2.0,
            _ => compact ? 6.0 : 9.0,
          },
    );
    final hasOuterBorder =
        this.borderRadius != 0 && finish.style == AppStyle.classic;
    final cache = BookCoverImageScope.maybeOf(context);
    final ownUrl = coverUrl?.trim() ?? '';
    final ownValid = hasAnyBookCover(ownUrl);
    final unifiedUrl = allowUnifiedCover
        ? (cache?.defaultCoverUrl?.trim() ?? '')
        : '';
    final resolvedUrl = ownValid
        ? ownUrl
        : (hasAnyBookCover(unifiedUrl) ? unifiedUrl : '');
    final hasCover = resolvedUrl.isNotEmpty;
    final hasNetworkCover = hasRemoteBookCover(resolvedUrl);
    final fallback = ClothBookCover(
      title: title,
      author: author,
      borderRadius: borderRadius,
      showTitle: showEditorialText,
      mediaLabel: showMediaBadge ? mediaLabel.trim() : null,
    );

    Widget body = fallback;
    if (hasCover) {
      body = ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            fallback,
            if (cache != null)
              _StoredCoverImage(
                key: ValueKey(resolvedUrl),
                cache: cache,
                url: resolvedUrl,
                decodeWidth: decodeWidth,
              )
            else if (hasNetworkCover)
              Image.network(
                resolvedUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            if (hasOuterBorder && !local)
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
}

class _StoredCoverImage extends StatefulWidget {
  const _StoredCoverImage({
    super.key,
    required this.cache,
    required this.url,
    this.decodeWidth,
  });

  final BookCoverImages cache;
  final String url;
  final int? decodeWidth;

  @override
  State<_StoredCoverImage> createState() => _StoredCoverImageState();
}

class _StoredCoverImageState extends State<_StoredCoverImage> {
  BookCoverImages? _source;
  int? _revision;
  Uint8List? _syncBytes;
  Future<Uint8List?>? _bytes;

  Widget _buildDecodedImage(Uint8List bytes) {
    final fixedWidth = widget.decodeWidth;
    if (fixedWidth != null) {
      return Image.memory(
        bytes,
        cacheWidth: fixedWidth,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final pixels =
            constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
        final bucket = pixels <= 96
            ? 96
            : pixels <= 192
            ? 192
            : pixels <= 384
            ? 384
            : 720;
        return Image.memory(
          bytes,
          cacheWidth: bucket,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final revision = widget.cache.revisionFor(widget.url);
    if (!identical(widget.cache, _source) || _revision != revision) {
      _source = widget.cache;
      _revision = revision;
      _syncBytes = widget.cache.peek(widget.url);
      _bytes = _syncBytes == null ? widget.cache.load(widget.url) : null;
    }
    final syncBytes = _syncBytes;
    if (syncBytes != null) {
      return _buildDecodedImage(syncBytes);
    }
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return const SizedBox.shrink();
        return _buildDecodedImage(bytes);
      },
    );
  }
}
