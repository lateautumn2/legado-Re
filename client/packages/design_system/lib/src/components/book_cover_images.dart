import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Installed by the app shell; the design system does not own storage or HTTP.
abstract class BookCoverImages extends ChangeNotifier {
  /// Returns already-cached cover bytes synchronously when hot in memory.
  Uint8List? peek(String url) => null;

  Future<Uint8List?> load(String url);

  /// Changes only after a replacement image has been saved successfully.
  int revisionFor(String url);

  /// Optional unified fallback cover (local path or remote URL) applied only
  /// to books that have neither a custom cover nor a native cover.
  String? get defaultCoverUrl => null;

  /// Whether [defaultCoverUrl] should also apply to discover results and books
  /// that have not been added to the bookshelf.
  bool get applyUnifiedCoverToUnadded => false;
}

class BookCoverImageScope extends InheritedNotifier<BookCoverImages> {
  const BookCoverImageScope({
    super.key,
    required BookCoverImages images,
    required super.child,
  }) : super(notifier: images);

  static BookCoverImages? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BookCoverImageScope>()
      ?.notifier;
}

bool hasRemoteBookCover(String? value) {
  final uri = Uri.tryParse(value?.trim() ?? '');
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

bool hasLocalBookCover(String? value) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty || hasRemoteBookCover(raw)) return false;
  if (raw.startsWith('file://')) {
    final uri = Uri.tryParse(raw);
    return uri != null && uri.scheme == 'file' && uri.path.isNotEmpty;
  }
  // POSIX absolute path (/...) or Windows drive path (C:\... or C:/...).
  return raw.startsWith('/') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(raw);
}

bool hasAnyBookCover(String? value) =>
    hasRemoteBookCover(value) || hasLocalBookCover(value);

/// Lightweight metadata describing one user-uploaded cover image in the app's
/// managed cover library.
@immutable
class BookCoverAsset {
  const BookCoverAsset({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
  });

  final String path;
  final String fileName;
  final int sizeBytes;

  String get formattedSize {
    if (sizeBytes < 1024) return '${sizeBytes}B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(sizeBytes < 10 * 1024 ? 1 : 0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
