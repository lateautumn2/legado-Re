import 'package:core_domain/src/models/book.dart';

enum LibraryMediaType { novels, manga, video, audio }

class LibraryReadingSettings {
  const LibraryReadingSettings({
    this.mediaMask = 15,
    this.openAnimation = true,
    this.resumeOnLaunch = false,
  });

  final int mediaMask;
  final bool openAnimation;
  final bool resumeOnLaunch;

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
  }) => LibraryReadingSettings(
    mediaMask: mediaMask ?? this.mediaMask,
    openAnimation: openAnimation ?? this.openAnimation,
    resumeOnLaunch: resumeOnLaunch ?? this.resumeOnLaunch,
  );

  factory LibraryReadingSettings.fromJson(Object? json) {
    if (json is! Map) return const LibraryReadingSettings();
    final mask = json['mediaMask'];
    return LibraryReadingSettings(
      mediaMask: mask is int && mask >= 0 && mask <= 15 ? mask : 15,
      openAnimation: json['openAnimation'] != false,
      resumeOnLaunch: json['resumeOnLaunch'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'mediaMask': mediaMask,
    'openAnimation': openAnimation,
    'resumeOnLaunch': resumeOnLaunch,
  };

  @override
  bool operator ==(Object other) =>
      other is LibraryReadingSettings &&
      other.mediaMask == mediaMask &&
      other.openAnimation == openAnimation &&
      other.resumeOnLaunch == resumeOnLaunch;

  @override
  int get hashCode => Object.hash(mediaMask, openAnimation, resumeOnLaunch);
}
