import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  test(
    'v5 preserves totals without inventing history; v6 persists real visits',
    () async {
      final temp = Directory.systemTemp.createTempSync('re-read-sessions-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final path = temp.path + Platform.pathSeparator + 'reading.db';
      final original = LegadoDatabase.openFile(path);
      original.raw.execute('DROP TABLE read_sessions;');
      original.raw.execute('PRAGMA user_version = 5;');
      original.raw.execute('''
      INSERT INTO read_records (book_id, book_title, author, read_time_ms, last_read_at)
      VALUES ('old', 'Old book', '', 300000, 1762000200000);
    ''');
      original.dispose();

      final migrated = LegadoDatabase.openFile(path);
      final writing = SqliteReadRecordRepository(migrated);
      expect((await writing.listBookRecords()).single.readTimeMs, 300000);
      expect(await writing.listBookSessions('old'), isEmpty);
      const first = 1762000260000;
      const second = 1762000380000;
      await writing.addReadDuration(
        bookId: 'old',
        bookTitle: 'Old book',
        deltaMs: 60000,
        nowEpochMs: first + 60000,
        startedAtEpochMs: first,
      );
      await writing.addReadDuration(
        bookId: 'old',
        bookTitle: 'Old book',
        deltaMs: 90000,
        nowEpochMs: second + 90000,
      );
      await writing.addReadDuration(
        bookId: 'other',
        bookTitle: 'Other book',
        deltaMs: 45000,
        nowEpochMs: second + 45000,
      );
      migrated.dispose();

      final reloaded = LegadoDatabase.openFile(path);
      addTearDown(reloaded.dispose);
      final reading = SqliteReadRecordRepository(reloaded);
      final sessions = await reading.listBookSessions('old');
      expect(sessions.map((s) => (s.startedAtEpochMs, s.durationMs)), [
        (second, 90000),
        (first, 60000),
      ]);
      final heatmap = await reading.listDailyRecords();
      await reading.deleteBookRecord('old');
      expect(await reading.listBookSessions('old'), isEmpty);
      expect(await reading.listBookSessions('other'), hasLength(1));
      expect(
        (await reading.listDailyRecords()).map((d) => d.readTimeMs),
        heatmap.map((d) => d.readTimeMs),
      );
      await reading.clearAll();
      expect(await reading.listBookSessions('other'), isEmpty);
    },
  );
}
