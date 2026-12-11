/// Selects when and what is transferred to the configured WebDAV server.
class WebDavSyncSettings {
  const WebDavSyncSettings({
    this.syncOnOpen = false,
    this.syncOnClose = false,
    this.onlineBooks = true,
    this.localBooks = false,
    this.bookSources = true,
    this.annotations = true,
    this.readRecords = true,
  });
  final bool syncOnOpen;
  final bool syncOnClose;
  final bool onlineBooks;
  final bool localBooks;
  final bool bookSources;
  final bool annotations;
  final bool readRecords;

  bool get hasSelectedContent =>
      onlineBooks || localBooks || bookSources || annotations || readRecords;

  factory WebDavSyncSettings.fromJson(Object? raw) {
    final json = raw is Map ? raw : const <String, Object?>{};
    const defaults = WebDavSyncSettings();
    bool flag(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    return WebDavSyncSettings(
      syncOnOpen: flag('syncOnOpen', defaults.syncOnOpen),
      syncOnClose: flag('syncOnClose', defaults.syncOnClose),
      onlineBooks: flag('onlineBooks', defaults.onlineBooks),
      localBooks: flag('localBooks', defaults.localBooks),
      bookSources: flag('bookSources', defaults.bookSources),
      annotations: flag('annotations', defaults.annotations),
      readRecords: flag('readRecords', defaults.readRecords),
    );
  }

  Map<String, Object?> toJson() => {
    'syncOnOpen': syncOnOpen,
    'syncOnClose': syncOnClose,
    'onlineBooks': onlineBooks,
    'localBooks': localBooks,
    'bookSources': bookSources,
    'annotations': annotations,
    'readRecords': readRecords,
  };

  WebDavSyncSettings copyWith({
    bool? syncOnOpen,
    bool? syncOnClose,
    bool? onlineBooks,
    bool? localBooks,
    bool? bookSources,
    bool? annotations,
    bool? readRecords,
  }) => WebDavSyncSettings(
    syncOnOpen: syncOnOpen ?? this.syncOnOpen,
    syncOnClose: syncOnClose ?? this.syncOnClose,
    onlineBooks: onlineBooks ?? this.onlineBooks,
    localBooks: localBooks ?? this.localBooks,
    bookSources: bookSources ?? this.bookSources,
    annotations: annotations ?? this.annotations,
    readRecords: readRecords ?? this.readRecords,
  );

  @override
  bool operator ==(Object other) =>
      other is WebDavSyncSettings &&
      other.syncOnOpen == syncOnOpen &&
      other.syncOnClose == syncOnClose &&
      other.onlineBooks == onlineBooks &&
      other.localBooks == localBooks &&
      other.bookSources == bookSources &&
      other.annotations == annotations &&
      other.readRecords == readRecords;

  @override
  int get hashCode => Object.hash(
    syncOnOpen,
    syncOnClose,
    onlineBooks,
    localBooks,
    bookSources,
    annotations,
    readRecords,
  );
}
