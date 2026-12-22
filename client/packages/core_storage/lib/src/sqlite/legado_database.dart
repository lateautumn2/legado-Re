import 'package:sqlite3/sqlite3.dart';

class LegadoDatabase {
  LegadoDatabase._(this._db);

  static const int schemaVersion = 8;

  final Database _db;

  Database get raw => _db;

  static LegadoDatabase openFile(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('PRAGMA journal_mode = WAL;');
    db.execute('PRAGMA busy_timeout = 5000;');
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
      if (currentVersion < 2) {
        _migrateToV2();
      }
      if (currentVersion < 3) {
        _migrateToV3();
      }
      if (currentVersion < 4) {
        _migrateToV4();
      }
      if (currentVersion < 5) {
        _migrateToV5();
      }
      if (currentVersion < 6) {
        _migrateToV6();
      }
      if (currentVersion < 7) {
        _migrateToV7();
      }
      if (currentVersion < 8) {
        _migrateToV8();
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

  void _migrateToV2() {
    final columns = _db.select('PRAGMA table_info(book_sources);');
    final hasRawJson = columns.any((row) => row['name'] == 'raw_json');
    if (!hasRawJson) {
      _db.execute(
        "ALTER TABLE book_sources ADD COLUMN raw_json TEXT NOT NULL DEFAULT '';",
      );
    }

    _db.execute('''
      CREATE TABLE IF NOT EXISTS cookies (
        host TEXT PRIMARY KEY,
        cookie TEXT NOT NULL
      );
    ''');
  }

  void _migrateToV3() {
    final bookColumns = _db
        .select('PRAGMA table_info(books);')
        .map((row) => row['name'] as String)
        .toSet();
    const additions = <String, String>{
      'intro': "TEXT NOT NULL DEFAULT ''",
      'kind': "TEXT NOT NULL DEFAULT ''",
      'book_url': "TEXT NOT NULL DEFAULT ''",
      'source_url': "TEXT NOT NULL DEFAULT ''",
      'toc_url': "TEXT NOT NULL DEFAULT ''",
      'read_time_ms': 'INTEGER NOT NULL DEFAULT 0',
    };
    for (final entry in additions.entries) {
      if (!bookColumns.contains(entry.key)) {
        _db.execute(
          'ALTER TABLE books ADD COLUMN ${entry.key} ${entry.value};',
        );
      }
    }

    _db.execute('''
      CREATE TABLE IF NOT EXISTS book_groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        show_flag INTEGER NOT NULL DEFAULT 1,
        enable_refresh INTEGER NOT NULL DEFAULT 1,
        book_sort INTEGER NOT NULL DEFAULT -1
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS search_keywords (
        word TEXT PRIMARY KEY,
        usage INTEGER NOT NULL DEFAULT 1,
        last_use_time INTEGER NOT NULL
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS read_records (
        book_id TEXT PRIMARY KEY,
        book_title TEXT NOT NULL,
        author TEXT NOT NULL DEFAULT '',
        cover_url TEXT,
        read_time_ms INTEGER NOT NULL DEFAULT 0,
        last_read_at INTEGER NOT NULL
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS read_record_daily (
        date TEXT PRIMARY KEY,
        read_time_ms INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      );
    ''');
  }

  void _migrateToV4() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS source_variables (
        source_url TEXT PRIMARY KEY,
        value TEXT NOT NULL DEFAULT ''
      );
    ''');
  }

  void _migrateToV5() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS reading_highlights (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        chapter_index INTEGER NOT NULL,
        chapter_title TEXT NOT NULL,
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        selected_text TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        color_index INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_highlights_book
      ON reading_highlights(book_id, chapter_index, created_at DESC);
    ''');
  }

  void _migrateToV6() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS read_sessions (
        id INTEGER PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES read_records(book_id) ON DELETE CASCADE,
        started_at INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL CHECK(duration_ms > 0)
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_read_sessions_book
      ON read_sessions(book_id, started_at DESC, id DESC);
    ''');
  }

  void _migrateToV7() {
    final tables = _db.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='book_sources';",
    );
    if (tables.isEmpty) {
      return;
    }
    final columns = _db.select('PRAGMA table_info(book_sources);');
    final hasImportOrder = columns.any((row) => row['name'] == 'import_order');
    if (!hasImportOrder) {
      _db.execute(
        'ALTER TABLE book_sources ADD COLUMN import_order INTEGER NOT NULL DEFAULT 0;',
      );
      _db.execute(
        'UPDATE book_sources SET import_order = rowid WHERE import_order = 0;',
      );
    }
  }

  void _migrateToV8() {
    final tables = _db.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='books';",
    );
    if (tables.isEmpty) {
      return;
    }
    final columns = _db.select('PRAGMA table_info(books);');
    final hasCustomCover = columns.any(
      (row) => row['name'] == 'custom_cover_url',
    );
    if (!hasCustomCover) {
      _db.execute('ALTER TABLE books ADD COLUMN custom_cover_url TEXT;');
    }
  }

  int _savepointDepth = 0;

  void runInTransaction(void Function() action) {
    if (!_db.autocommit) {
      final sp = 'sp_${_savepointDepth++}';
      _db.execute('SAVEPOINT $sp;');
      try {
        action();
        _db.execute('RELEASE SAVEPOINT $sp;');
      } catch (error) {
        try {
          _db.execute('ROLLBACK TO SAVEPOINT $sp;');
          _db.execute('RELEASE SAVEPOINT $sp;');
        } catch (_) {}
        rethrow;
      }
      return;
    }
    _db.execute('BEGIN TRANSACTION;');
    try {
      action();
      _db.execute('COMMIT;');
    } catch (error) {
      if (!_db.autocommit) {
        try {
          _db.execute('ROLLBACK;');
        } catch (_) {}
      }
      rethrow;
    }
  }

  void dispose() {
    _db.close();
  }
}
