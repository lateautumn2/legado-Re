import 'package:sqlite3/sqlite3.dart';

class LegadoDatabase {
  LegadoDatabase._(this._db);

  static const int schemaVersion = 1;

  final Database _db;

  Database get raw => _db;

  static LegadoDatabase openFile(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('PRAGMA journal_mode = WAL;');
    final instance = LegadoDatabase._(db);
    instance._migrate();
    return instance;
  }

  static LegadoDatabase openInMemory() {
    final db = sqlite3.openInMemory();
    db.execute('PRAGMA foreign_keys = ON;');
    final instance = LegadoDatabase._(db);
    instance._migrate();
    return instance;
  }

  void _migrate() {
    final rows = _db.select('PRAGMA user_version;');
    final currentVersion = (rows.first['user_version'] as int?) ?? 0;
    if (currentVersion >= schemaVersion) {
      return;
    }

    _db.execute('BEGIN TRANSACTION;');
    try {
      if (currentVersion < 1) {
        _createV1Schema();
      }
      _db.execute('PRAGMA user_version = $schemaVersion;');
      _db.execute('COMMIT;');
    } catch (error) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _createV1Schema() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS books (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        media_type TEXT NOT NULL,
        cover_url TEXT,
        origin_url TEXT NOT NULL,
        origin_name TEXT NOT NULL,
        file_path TEXT,
        charset TEXT NOT NULL,
        group_id TEXT NOT NULL,
        latest_chapter_title TEXT NOT NULL,
        current_chapter_index INTEGER NOT NULL,
        current_chapter_title TEXT NOT NULL,
        current_page_index INTEGER NOT NULL,
        total_chapters INTEGER NOT NULL,
        progress REAL NOT NULL,
        last_read_at INTEGER NOT NULL,
        word_count INTEGER NOT NULL,
        is_local INTEGER NOT NULL
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS book_chapters (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        chapter_index INTEGER NOT NULL,
        title TEXT NOT NULL,
        url TEXT NOT NULL,
        start_offset INTEGER,
        end_offset INTEGER,
        is_volume INTEGER NOT NULL,
        content TEXT
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_chapters_book_idx
      ON book_chapters(book_id, chapter_index);
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS bookmarks (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        chapter_index INTEGER NOT NULL,
        chapter_title TEXT NOT NULL,
        excerpt TEXT NOT NULL,
        note TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_bookmarks_book
      ON bookmarks(book_id, created_at DESC);
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS book_sources (
        url TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        group_name TEXT NOT NULL,
        source_type TEXT NOT NULL,
        enabled INTEGER NOT NULL,
        enabled_explore INTEGER NOT NULL,
        execution_policy TEXT NOT NULL,
        weight INTEGER NOT NULL,
        comment TEXT NOT NULL
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS replace_rules (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        pattern TEXT NOT NULL,
        replacement TEXT NOT NULL,
        is_regex INTEGER NOT NULL,
        enabled INTEGER NOT NULL,
        scope TEXT NOT NULL
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS app_kv (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');
  }

  void runInTransaction(void Function() action) {
    _db.execute('BEGIN TRANSACTION;');
    try {
      action();
      _db.execute('COMMIT;');
    } catch (error) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void dispose() {
    _db.close();
  }
}
