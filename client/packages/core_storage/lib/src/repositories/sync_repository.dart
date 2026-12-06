class SyncSnapshotSummary {
  const SyncSnapshotSummary({
    required this.syncedAtEpochMs,
    required this.bookCount,
    required this.sourceCount,
  });

  final int syncedAtEpochMs;
  final int bookCount;
  final int sourceCount;
}

abstract interface class SyncRepository {
  Future<SyncSnapshotSummary?> pushToRemote();
  Future<SyncSnapshotSummary?> pullFromRemote();
}
