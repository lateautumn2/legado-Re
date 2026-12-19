import 'package:core_domain/src/models/book.dart';

enum LibraryMediaType { novels, manga, video, audio }

class LibraryReadingSettings {
  const LibraryReadingSettings({
    this.mediaMask = 15,
    this.openAnimation = true,
    this.resumeOnLaunch = false,
    this.showContinueReading = true,
    this.heatmapFirst = true,
  });

  final int mediaMask;
  final bool openAnimation;
  final bool resumeOnLaunch;
  final bool showContinueReading;
  final bool heatmapFirst;

  bool shows(LibraryMediaType type) => (mediaMask & (1 << type.index)) != 0;

  bool showsBook(BookMediaType type) => shows(switch (type) {
    BookMediaType.text || BookMediaType.epub => LibraryMediaType.novels,
    BookMediaType.manga => LibraryMediaType.manga,
    BookMediaType.video => LibraryMediaType.video,
    BookMediaType.audio => LibraryMediaType.audio,
  });

  LibraryReadingSettings withMedia(LibraryMediaType type, bool show) {
    final bit = 1 << type.index;
    return copyWith(mediaMask: show ? mediaMask | bit : mediaMask & ~bit);
  }

  LibraryReadingSettings copyWith({
    int? mediaMask,
    bool? openAnimation,
    bool? resumeOnLaunch,
    bool? showContinueReading,
    bool? heatmapFirst,
  }) => LibraryReadingSettings(
    mediaMask: mediaMask ?? this.mediaMask,
    openAnimation: openAnimation ?? this.openAnimation,
    resumeOnLaunch: resumeOnLaunch ?? this.resumeOnLaunch,
    showContinueReading: showContinueReading ?? this.showContinueReading,
    heatmapFirst: heatmapFirst ?? this.heatmapFirst,
  );

  factory LibraryReadingSettings.fromJson(Object? json) {
    if (json is! Map) return const LibraryReadingSettings();
    final mask = json['mediaMask'];
    return LibraryReadingSettings(
      mediaMask: mask is int && mask >= 0 && mask <= 15 ? mask : 15,
      openAnimation: json['openAnimation'] != false,
      resumeOnLaunch: json['resumeOnLaunch'] == true,
      showContinueReading: json['showContinueReading'] != false,
      heatmapFirst: json['heatmapFirst'] != false,
    );
  }

  Map<String, Object?> toJson() => {
    'mediaMask': mediaMask,
    'openAnimation': openAnimation,
    'resumeOnLaunch': resumeOnLaunch,
    'showContinueReading': showContinueReading,
    'heatmapFirst': heatmapFirst,
  };

  @override
  bool operator ==(Object other) =>
      other is LibraryReadingSettings &&
      other.mediaMask == mediaMask &&
      other.openAnimation == openAnimation &&
      other.resumeOnLaunch == resumeOnLaunch &&
      other.showContinueReading == showContinueReading &&
      other.heatmapFirst == heatmapFirst;

  @override
  int get hashCode => Object.hash(
    mediaMask,
    openAnimation,
    resumeOnLaunch,
    showContinueReading,
    heatmapFirst,
  );
}
