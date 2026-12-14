import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Installed by the app shell; the design system does not own storage or HTTP.
abstract class BookCoverImages extends ChangeNotifier {
  /// Returns already-cached cover bytes synchronously when hot in memory.
  Uint8List? peek(String url) => null;

  Future<Uint8List?> load(String url);

  /// Changes only after a replacement image has been saved successfully.
  int revisionFor(String url);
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
