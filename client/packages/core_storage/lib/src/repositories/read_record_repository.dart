import 'package:core_domain/core_domain.dart';

abstract interface class ReadRecordRepository {
  Future<List<ReadRecord>> listBookRecords();
  Future<List<ReadSession>> listBookSessions(String bookId);
  Future<List<ReadRecordDaily>> listDailyRecords({int days = 90});
  Future<void> addReadDuration({
    required String bookId,
    required String bookTitle,
    String author = '',
    String? coverUrl,
    required int deltaMs,
    int? nowEpochMs,
    int? startedAtEpochMs,
  });

  /// Removes a book from recent reading without changing daily totals or progress.
  Future<void> deleteBookRecord(String bookId);
  Future<void> clearAll();
}

String formatReadRecordDateKey(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class InMemoryReadRecordRepository implements ReadRecordRepository {
  InMemoryReadRecordRepository({
    List<ReadRecord>? initialBookRecords,
    List<ReadRecordDaily>? initialDailyRecords,
  }) : _bookRecords = List<ReadRecord>.from(
         initialBookRecords ?? const <ReadRecord>[],
       ),
       _dailyRecords = List<ReadRecordDaily>.from(
         initialDailyRecords ?? const <ReadRecordDaily>[],
       );

  final List<ReadRecord> _bookRecords;
  final List<ReadRecordDaily> _dailyRecords;
  final _sessions = <String, List<ReadSession>>{};

  @override
  Future<List<ReadSession>> listBookSessions(String bookId) async {
    final sessions = [...?_sessions[bookId]]
      ..sort((a, b) => b.startedAtEpochMs.compareTo(a.startedAtEpochMs));
    return List<ReadSession>.unmodifiable(sessions);
  }

  @override
  Future<List<ReadRecord>> listBookRecords() async {
    final copy = List<ReadRecord>.from(_bookRecords)
      ..sort((a, b) => b.lastReadAtEpochMs.compareTo(a.lastReadAtEpochMs));
    return List<ReadRecord>.unmodifiable(copy);
  }

  @override
  Future<List<ReadRecordDaily>> listDailyRecords({int days = 90}) async {
    final copy = List<ReadRecordDaily>.from(_dailyRecords)
      ..sort((a, b) => b.date.compareTo(a.date));
    if (copy.length > days) {
      return List<ReadRecordDaily>.unmodifiable(copy.sublist(0, days));
    }
    return List<ReadRecordDaily>.unmodifiable(copy);
  }

  @override
  Future<void> addReadDuration({
    required String bookId,
    required String bookTitle,
    String author = '',
    String? coverUrl,
    required int deltaMs,
    int? nowEpochMs,
    int? startedAtEpochMs,
  }) async {
    if (deltaMs <= 0) {
      return;
    }
    final now = nowEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    final dateKey = formatReadRecordDateKey(now);
    _sessions
        .putIfAbsent(bookId, () => <ReadSession>[])
        .add(
          ReadSession(
            startedAtEpochMs: startedAtEpochMs ?? now - deltaMs,
            durationMs: deltaMs,
          ),
        );

    final bookIdx = _bookRecords.indexWhere((r) => r.bookId == bookId);
    if (bookIdx >= 0) {
      final prev = _bookRecords[bookIdx];
      _bookRecords[bookIdx] = ReadRecord(
        bookId: bookId,
        bookTitle: bookTitle,
        author: author,
        coverUrl: coverUrl ?? prev.coverUrl,
        readTimeMs: prev.readTimeMs + deltaMs,
        lastReadAtEpochMs: now,
      );
    } else {
      _bookRecords.add(
        ReadRecord(
          bookId: bookId,
          bookTitle: bookTitle,
          author: author,
          coverUrl: coverUrl,
          readTimeMs: deltaMs,
          lastReadAtEpochMs: now,
        ),
      );
    }

    final dayIdx = _dailyRecords.indexWhere((r) => r.date == dateKey);
    if (dayIdx >= 0) {
      final prev = _dailyRecords[dayIdx];
      _dailyRecords[dayIdx] = ReadRecordDaily(
        date: dateKey,
        readTimeMs: prev.readTimeMs + deltaMs,
        updatedAtEpochMs: now,
      );
    } else {
      _dailyRecords.add(
        ReadRecordDaily(
          date: dateKey,
          readTimeMs: deltaMs,
          updatedAtEpochMs: now,
        ),
      );
    }
  }

  @override
  Future<void> deleteBookRecord(String bookId) async {
    _bookRecords.removeWhere((record) => record.bookId == bookId);
    _sessions.remove(bookId);
  }

  @override
  Future<void> clearAll() async {
    _bookRecords.clear();
    _dailyRecords.clear();
    _sessions.clear();
  }
}
