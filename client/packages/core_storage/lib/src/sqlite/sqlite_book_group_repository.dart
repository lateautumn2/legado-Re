import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/book_group_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteBookGroupRepository implements BookGroupRepository {
  const SqliteBookGroupRepository(this._database);

  final LegadoDatabase _database;

  static BookGroup _fromRow(Row row) {
    return BookGroup(
      id: row['id'] as String,
      name: row['name'] as String,
      order: row['sort_order'] as int,
      show: (row['show_flag'] as int) == 1,
      enableRefresh: (row['enable_refresh'] as int) == 1,
      bookSort: row['book_sort'] as int,
    );
  }

  @override
  Future<List<BookGroup>> listGroups() async {
    final rows = _database.raw.select(
      'SELECT * FROM book_groups ORDER BY sort_order ASC, name ASC;',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> upsertGroup(BookGroup group) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO book_groups (
        id, name, sort_order, show_flag, enable_refresh, book_sort
      ) VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        sort_order = excluded.sort_order,
        show_flag = excluded.show_flag,
        enable_refresh = excluded.enable_refresh,
        book_sort = excluded.book_sort;
    ''');
    try {
      stmt.execute(<Object?>[
        group.id,
        group.name,
        group.order,
        group.show ? 1 : 0,
        group.enableRefresh ? 1 : 0,
        group.bookSort,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeGroup(String id) async {
    final stmt = _database.raw.prepare('DELETE FROM book_groups WHERE id = ?;');
    try {
      stmt.execute(<Object?>[id]);
    } finally {
      stmt.close();
    }
  }
}
