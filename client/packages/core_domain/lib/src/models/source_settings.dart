class SourceSettings {
  const SourceSettings({
    this.autoUpdate = false,
    this.updateIntervalMinutes = 60,
    this.remoteParsingEnabled = true,
    this.searchConcurrency = 8,
    this.updateConcurrency = 2,
    this.cacheConcurrency = 2,
    this.downloadConcurrency = 2,
    this.switchSourceConcurrency = 4,
    this.lastAutoUpdateAtEpochMs = 0,
  });

  final bool autoUpdate;
  final int updateIntervalMinutes;
  final bool remoteParsingEnabled;
  final int searchConcurrency;
  final int updateConcurrency;
  final int cacheConcurrency;
  final int downloadConcurrency;
  final int switchSourceConcurrency;
  final int lastAutoUpdateAtEpochMs;

  factory SourceSettings.fromJson(Object? raw) {
    final json = raw is Map ? raw : const <String, Object?>{};
    int bounded(String key, int fallback, int min, int max) {
      final value = json[key];
      return value is num && value.isFinite
          ? value.toInt().clamp(min, max)
          : fallback;
    }

    return SourceSettings(
      autoUpdate: json['autoUpdate'] == true,
      updateIntervalMinutes: bounded('updateIntervalMinutes', 60, 15, 1440),
      remoteParsingEnabled: json['remoteParsingEnabled'] != false,
      searchConcurrency: bounded('searchConcurrency', 8, 1, 16),
      updateConcurrency: bounded('updateConcurrency', 2, 1, 16),
      cacheConcurrency: bounded('cacheConcurrency', 2, 1, 8),
      downloadConcurrency: bounded('downloadConcurrency', 2, 1, 8),
      switchSourceConcurrency: bounded('switchSourceConcurrency', 4, 1, 16),
      lastAutoUpdateAtEpochMs: bounded(
        'lastAutoUpdateAtEpochMs',
        0,
        0,
        9007199254740991,
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'autoUpdate': autoUpdate,
    'updateIntervalMinutes': updateIntervalMinutes,
    'remoteParsingEnabled': remoteParsingEnabled,
    'searchConcurrency': searchConcurrency,
    'updateConcurrency': updateConcurrency,
    'cacheConcurrency': cacheConcurrency,
    'downloadConcurrency': downloadConcurrency,
    'switchSourceConcurrency': switchSourceConcurrency,
    'lastAutoUpdateAtEpochMs': lastAutoUpdateAtEpochMs,
  };

  SourceSettings copyWith({
    bool? autoUpdate,
    int? updateIntervalMinutes,
    bool? remoteParsingEnabled,
    int? searchConcurrency,
    int? updateConcurrency,
    int? cacheConcurrency,
    int? downloadConcurrency,
    int? switchSourceConcurrency,
    int? lastAutoUpdateAtEpochMs,
  }) => SourceSettings(
    autoUpdate: autoUpdate ?? this.autoUpdate,
    updateIntervalMinutes: updateIntervalMinutes ?? this.updateIntervalMinutes,
    remoteParsingEnabled: remoteParsingEnabled ?? this.remoteParsingEnabled,
    searchConcurrency: searchConcurrency ?? this.searchConcurrency,
    updateConcurrency: updateConcurrency ?? this.updateConcurrency,
    cacheConcurrency: cacheConcurrency ?? this.cacheConcurrency,
    downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
    switchSourceConcurrency:
        switchSourceConcurrency ?? this.switchSourceConcurrency,
    lastAutoUpdateAtEpochMs:
        lastAutoUpdateAtEpochMs ?? this.lastAutoUpdateAtEpochMs,
  );

  @override
  bool operator ==(Object other) =>
      other is SourceSettings &&
      other.autoUpdate == autoUpdate &&
      other.updateIntervalMinutes == updateIntervalMinutes &&
      other.remoteParsingEnabled == remoteParsingEnabled &&
      other.searchConcurrency == searchConcurrency &&
      other.updateConcurrency == updateConcurrency &&
      other.cacheConcurrency == cacheConcurrency &&
      other.downloadConcurrency == downloadConcurrency &&
      other.switchSourceConcurrency == switchSourceConcurrency &&
      other.lastAutoUpdateAtEpochMs == lastAutoUpdateAtEpochMs;

  @override
  int get hashCode => Object.hash(
    autoUpdate,
    updateIntervalMinutes,
    remoteParsingEnabled,
    searchConcurrency,
    updateConcurrency,
    cacheConcurrency,
    downloadConcurrency,
    switchSourceConcurrency,
    lastAutoUpdateAtEpochMs,
  );
}
