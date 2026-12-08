import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/src/repositories/sync_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:core_storage/src/sqlite/sqlite_book_group_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_book_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_book_source_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_bookmark_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_reading_highlight_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_replace_rule_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_settings_repository.dart';

class WebDavSyncRepository implements SyncRepository {
  WebDavSyncRepository({
    required LegadoDatabase database,
    required HttpClientPort httpClient,
    required AppSettings Function() readSettings,
    Future<void> Function(AppSettings settings)? onSettingsRestored,
  })  : _db = database,
        _httpClient = httpClient,
        _readSettings = readSettings,
        _onSettingsRestored = onSettingsRestored;

  static const String backupFileName = 'legado_flutter_backup.json';

  final LegadoDatabase _db;
  final HttpClientPort _httpClient;
  final AppSettings Function() _readSettings;
  final Future<void> Function(AppSettings settings)? _onSettingsRestored;

  String _normalizeFolderUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Map<String, String> _authHeaders(AppSettings settings) {
    final headers = <String, String>{};
    final account = settings.webDavAccount.trim();
    final password = settings.webDavPassword;
    if (account.isNotEmpty || password.isNotEmpty) {
      final token = base64Encode(utf8.encode('$account:$password'));
      headers['Authorization'] = 'Basic $token';
    }
    return headers;
  }

  Future<bool> testConnection() async {
    final settings = _readSettings();
    final base = _normalizeFolderUrl(settings.webDavUrl);
    if (base.isEmpty) {
      throw ArgumentError('请先填写 WebDAV 服务器地址');
    }
    final response = await _httpClient.send(
      NetworkRequest(
        url: '$base/',
        method: 'PROPFIND',
        headers: <String, String>{
          ..._authHeaders(settings),
          'Depth': '0',
        },
        timeout: const Duration(seconds: 20),
      ),
    );
    return response.statusCode == 200 || response.statusCode == 207;
  }

  Future<String> exportLocalBackupJson() async {
    final bookRepo = SqliteBookRepository(_db);
    final groupRepo = SqliteBookGroupRepository(_db);
    final sourceRepo = SqliteBookSourceRepository(_db);
    final bookmarkRepo = SqliteBookmarkRepository(_db);
    final highlightRepo = SqliteReadingHighlightRepository(_db);
    final replaceRepo = SqliteReplaceRuleRepository(_db);
    final settingsRepo = SqliteSettingsRepository(_db);

    final books = await bookRepo.listBooks();
    final groups = await groupRepo.listGroups();
    final sources = await sourceRepo.listSources();
    final bookmarks = await bookmarkRepo.listAllBookmarks();
    final highlights = await highlightRepo.listAllHighlights();
    final rules = await replaceRepo.listRules();
    final settings = await settingsRepo.load();

    final varRows = _db.raw.select(
      'SELECT source_url, value FROM source_variables;',
    );
    final sourceVars = <String, String>{
      for (final row in varRows)
        row['source_url'] as String: (row['value'] as String?) ?? '',
    };

    final readRecordRows = _db.raw.select('SELECT * FROM read_records;');
    final dailyRows = _db.raw.select('SELECT * FROM read_record_daily;');

    final payload = <String, Object?>{
      'version': 1,
      'exportedAtEpochMs': DateTime.now().millisecondsSinceEpoch,
      'books': books.map(_bookToJson).toList(growable: false),
      'bookGroups': groups.map(_groupToJson).toList(growable: false),
      'bookSources': sources
          .map((s) => <String, Object?>{
                ...s.toLegadoJson(),
                'executionPolicy': s.executionPolicy.name,
              })
          .toList(growable: false),
      'sourceVariables': sourceVars,
      'bookmarks': bookmarks.map(_bookmarkToJson).toList(growable: false),
      'readingHighlights':
          highlights.map((h) => h.toJson()).toList(growable: false),
      'replaceRules': rules.map(_replaceRuleToJson).toList(growable: false),
      'readRecords': readRecordRows
          .map(
            (r) => <String, Object?>{
              'book_id': r['book_id'],
              'book_title': r['book_title'],
              'author': r['author'],
              'cover_url': r['cover_url'],
              'read_time_ms': r['read_time_ms'],
              'last_read_at': r['last_read_at'],
            },
          )
          .toList(growable: false),
      'readRecordDaily': dailyRows
          .map(
            (r) => <String, Object?>{
              'date': r['date'],
              'read_time_ms': r['read_time_ms'],
              'updated_at': r['updated_at'],
            },
          )
          .toList(growable: false),
      'settings': settings.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<SyncSnapshotSummary> importLocalBackupJson(String jsonContent) async {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map) {
      throw const FormatException('备份 JSON 格式无效：根节点必须是 JSON 对象');
    }

    final rawBooks = decoded['books'];
    final rawGroups = decoded['bookGroups'];
    final rawSources = decoded['bookSources'];
    final rawSourceVars = decoded['sourceVariables'];
    final rawBookmarks = decoded['bookmarks'];
    final rawHighlights = decoded['readingHighlights'];
    final rawRules = decoded['replaceRules'];
    final rawRecords = decoded['readRecords'];
    final rawDaily = decoded['readRecordDaily'];
    final rawSettings = decoded['settings'];

    final books = <Book>[];
    if (rawBooks is List) {
      for (final item in rawBooks) {
        final map = _asMap(item);
        if (map != null) {
          final parsed = _bookFromJson(map);
          if (parsed != null) {
            books.add(parsed);
          }
        }
      }
    }

    final groups = <BookGroup>[];
    if (rawGroups is List) {
      for (final item in rawGroups) {
        final map = _asMap(item);
        if (map != null) {
          final parsed = _groupFromJson(map);
          if (parsed != null) {
            groups.add(parsed);
          }
        }
      }
    }

    final sources = <BookSource>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        final map = _asMap(item);
        if (map != null) {
          sources.add(BookSource.fromLegadoJson(map));
        }
      }
    }

    final sourceRepo = SqliteBookSourceRepository(_db);
    final bookRepo = SqliteBookRepository(_db);
    final groupRepo = SqliteBookGroupRepository(_db);
    final bookmarkRepo = SqliteBookmarkRepository(_db);
    final highlightRepo = SqliteReadingHighlightRepository(_db);
    final replaceRepo = SqliteReplaceRuleRepository(_db);
    final settingsRepo = SqliteSettingsRepository(_db);

    for (final group in groups) {
      await groupRepo.upsertGroup(group);
    }

    final bookIds = <String>{};
    for (final book in books) {
      bookIds.add(book.id);
      await bookRepo.upsertBook(book);
    }

    if (sources.isNotEmpty) {
      await sourceRepo.upsertSources(sources);
    }

    if (rawSourceVars is Map) {
      for (final entry in rawSourceVars.entries) {
        final key = entry.key?.toString() ?? '';
        final val = entry.value?.toString() ?? '';
        if (key.isNotEmpty) {
          await sourceRepo.setSourceVariable(key, val);
        }
      }
    }

    if (rawBookmarks is List || rawHighlights is List) {
      final existingBookIds = _db.raw
          .select('SELECT id FROM books;')
          .map((r) => r['id'] as String)
          .toSet();
      existingBookIds.addAll(bookIds);
      if (rawBookmarks is List) {
        for (final item in rawBookmarks) {
          final map = _asMap(item);
          if (map != null) {
            final bm = _bookmarkFromJson(map);
            if (bm != null && existingBookIds.contains(bm.bookId)) {
              await bookmarkRepo.addBookmark(bm);
            }
          }
        }
      }
      if (rawHighlights is List) {
        for (final item in rawHighlights) {
          final map = _asMap(item);
          if (map != null) {
            final hl = ReadingHighlight.fromJson(map);
            if (hl.id.isNotEmpty && existingBookIds.contains(hl.bookId)) {
              await highlightRepo.upsertHighlight(hl);
            }
          }
        }
      }
    }

    if (rawRules is List) {
      for (final item in rawRules) {
        final map = _asMap(item);
        if (map != null) {
          final rule = _replaceRuleFromJson(map);
          if (rule != null) {
            await replaceRepo.upsertRule(rule);
          }
        }
      }
    }

    if (rawRecords is List) {
      final stmt = _db.raw.prepare('''
        INSERT INTO read_records (
          book_id, book_title, author, cover_url, read_time_ms, last_read_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(book_id) DO UPDATE SET
          book_title = excluded.book_title,
          author = excluded.author,
          cover_url = excluded.cover_url,
          read_time_ms = MAX(read_records.read_time_ms, excluded.read_time_ms),
          last_read_at = MAX(read_records.last_read_at, excluded.last_read_at);
      ''');
      try {
        for (final item in rawRecords) {
          final map = _asMap(item);
          final bookId = map?['book_id']?.toString() ?? '';
          final title = map?['book_title']?.toString() ?? '';
          if (bookId.isEmpty || title.isEmpty) {
            continue;
          }
          stmt.execute(<Object?>[
            bookId,
            title,
            map?['author']?.toString() ?? '',
            map?['cover_url']?.toString(),
            (map?['read_time_ms'] as num?)?.toInt() ?? 0,
            (map?['last_read_at'] as num?)?.toInt() ?? 0,
          ]);
        }
      } finally {
        stmt.close();
      }
    }

    if (rawDaily is List) {
      final stmt = _db.raw.prepare('''
        INSERT INTO read_record_daily (date, read_time_ms, updated_at)
        VALUES (?, ?, ?)
        ON CONFLICT(date) DO UPDATE SET
          read_time_ms = MAX(read_record_daily.read_time_ms, excluded.read_time_ms),
          updated_at = MAX(read_record_daily.updated_at, excluded.updated_at);
      ''');
      try {
        for (final item in rawDaily) {
          final map = _asMap(item);
          final date = map?['date']?.toString() ?? '';
          if (date.isEmpty) {
            continue;
          }
          stmt.execute(<Object?>[
            date,
            (map?['read_time_ms'] as num?)?.toInt() ?? 0,
            (map?['updated_at'] as num?)?.toInt() ?? 0,
          ]);
        }
      } finally {
        stmt.close();
      }
    }

    final settingsMap = _asMap(rawSettings);
    if (settingsMap != null) {
      final restoredSettings = AppSettings.fromJson(settingsMap);
      await settingsRepo.save(restoredSettings);
      await _onSettingsRestored?.call(restoredSettings);
    }

    final totalBooks = await bookRepo.listBooks();
    final totalSources = await sourceRepo.listSources();
    return SyncSnapshotSummary(
      syncedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      bookCount: totalBooks.length,
      sourceCount: totalSources.length,
    );
  }

  @override
  Future<SyncSnapshotSummary?> pushToRemote() async {
    final settings = _readSettings();
    final base = _normalizeFolderUrl(settings.webDavUrl);
    if (base.isEmpty) {
      throw ArgumentError('请先填写 WebDAV 服务器地址');
    }

    final headers = _authHeaders(settings);
    // Ensure directory exists on WebDAV servers that require explicit MKCOL.
    await _httpClient.send(
      NetworkRequest(
        url: '$base/',
        method: 'MKCOL',
        headers: headers,
        timeout: const Duration(seconds: 15),
      ),
    );

    final jsonPayload = await exportLocalBackupJson();
    final putResponse = await _httpClient.send(
      NetworkRequest(
        url: '$base/$backupFileName',
        method: 'PUT',
        headers: <String, String>{
          ...headers,
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonPayload,
        timeout: const Duration(seconds: 40),
      ),
    );
    if (!putResponse.isSuccessful) {
      throw StateError(
        'WebDAV 上传失败 (${putResponse.statusCode}): ${putResponse.body}',
      );
    }

    final books = await SqliteBookRepository(_db).listBooks();
    final sources = await SqliteBookSourceRepository(_db).listSources();
    return SyncSnapshotSummary(
      syncedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      bookCount: books.length,
      sourceCount: sources.length,
    );
  }

  @override
  Future<SyncSnapshotSummary?> pullFromRemote() async {
    final settings = _readSettings();
    final base = _normalizeFolderUrl(settings.webDavUrl);
    if (base.isEmpty) {
      throw ArgumentError('请先填写 WebDAV 服务器地址');
    }
    final getResponse = await _httpClient.send(
      NetworkRequest(
        url: '$base/$backupFileName',
        method: 'GET',
        headers: _authHeaders(settings),
        timeout: const Duration(seconds: 40),
      ),
    );
    if (!getResponse.isSuccessful) {
      throw StateError(
        'WebDAV 拉取失败 (${getResponse.statusCode}): ${getResponse.body}',
      );
    }
    return importLocalBackupJson(getResponse.body);
  }

  Map<String, Object?>? _asMap(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final map = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is String) {
        map[entry.key as String] = entry.value;
      }
    }
    return map;
  }

  Map<String, Object?> _bookToJson(Book b) => <String, Object?>{
        'id': b.id,
        'title': b.title,
        'author': b.author,
        'mediaType': b.mediaType.name,
        'coverUrl': b.coverUrl,
        'originUrl': b.originUrl,
        'originName': b.originName,
        'filePath': b.filePath,
        'charset': b.charset,
        'groupId': b.groupId,
        'latestChapterTitle': b.latestChapterTitle,
        'currentChapterIndex': b.currentChapterIndex,
        'currentChapterTitle': b.currentChapterTitle,
        'currentPageIndex': b.currentPageIndex,
        'totalChapters': b.totalChapters,
        'progress': b.progress,
        'lastReadAtEpochMs': b.lastReadAtEpochMs,
        'wordCount': b.wordCount,
        'isLocal': b.isLocal,
        'intro': b.intro,
        'kind': b.kind,
        'bookUrl': b.bookUrl,
        'sourceUrl': b.sourceUrl,
        'tocUrl': b.tocUrl,
        'readTimeMs': b.readTimeMs,
      };

  Book? _bookFromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final title = (json['title'] as String?)?.trim() ?? '';
    if (id.isEmpty || title.isEmpty) {
      return null;
    }
    final rawType = json['mediaType'] as String?;
    var mediaType = BookMediaType.text;
    for (final t in BookMediaType.values) {
      if (t.name == rawType) {
        mediaType = t;
        break;
      }
    }
    return Book(
      id: id,
      title: title,
      author: (json['author'] as String?) ?? '',
      mediaType: mediaType,
      coverUrl: json['coverUrl'] as String?,
      originUrl: (json['originUrl'] as String?) ?? '',
      originName: (json['originName'] as String?) ?? '',
      filePath: json['filePath'] as String?,
      charset: (json['charset'] as String?) ?? 'utf-8',
      groupId: (json['groupId'] as String?) ?? 'all',
      latestChapterTitle: (json['latestChapterTitle'] as String?) ?? '',
      currentChapterIndex: (json['currentChapterIndex'] as num?)?.toInt() ?? 0,
      currentChapterTitle: (json['currentChapterTitle'] as String?) ?? '',
      currentPageIndex: (json['currentPageIndex'] as num?)?.toInt() ?? 0,
      totalChapters: (json['totalChapters'] as num?)?.toInt() ?? 0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      lastReadAtEpochMs: (json['lastReadAtEpochMs'] as num?)?.toInt() ?? 0,
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      isLocal: (json['isLocal'] as bool?) ?? false,
      intro: (json['intro'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? '',
      bookUrl: (json['bookUrl'] as String?) ?? '',
      sourceUrl: (json['sourceUrl'] as String?) ?? '',
      tocUrl: (json['tocUrl'] as String?) ?? '',
      readTimeMs: (json['readTimeMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> _groupToJson(BookGroup g) => <String, Object?>{
        'id': g.id,
        'name': g.name,
        'order': g.order,
        'show': g.show,
        'enableRefresh': g.enableRefresh,
        'bookSort': g.bookSort,
      };

  BookGroup? _groupFromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? '';
    if (id.isEmpty || name.isEmpty) {
      return null;
    }
    return BookGroup(
      id: id,
      name: name,
      order: (json['order'] as num?)?.toInt() ?? 0,
      show: (json['show'] as bool?) ?? true,
      enableRefresh: (json['enableRefresh'] as bool?) ?? true,
      bookSort: (json['bookSort'] as num?)?.toInt() ?? -1,
    );
  }

  Map<String, Object?> _bookmarkToJson(Bookmark b) => <String, Object?>{
        'id': b.id,
        'bookId': b.bookId,
        'chapterIndex': b.chapterIndex,
        'chapterTitle': b.chapterTitle,
        'excerpt': b.excerpt,
        'note': b.note,
        'createdAtEpochMs': b.createdAtEpochMs,
      };

  Bookmark? _bookmarkFromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final bookId = (json['bookId'] as String?)?.trim() ?? '';
    if (id.isEmpty || bookId.isEmpty) {
      return null;
    }
    return Bookmark(
      id: id,
      bookId: bookId,
      chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
      chapterTitle: (json['chapterTitle'] as String?) ?? '',
      excerpt: (json['excerpt'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      createdAtEpochMs: (json['createdAtEpochMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> _replaceRuleToJson(ReplaceRule r) => <String, Object?>{
        'id': r.id,
        'name': r.name,
        'pattern': r.pattern,
        'replacement': r.replacement,
        'isRegex': r.isRegex,
        'enabled': r.enabled,
        'scope': r.scope,
      };

  ReplaceRule? _replaceRuleFromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final pattern = (json['pattern'] as String?) ?? '';
    if (id.isEmpty || pattern.isEmpty) {
      return null;
    }
    return ReplaceRule(
      id: id,
      name: (json['name'] as String?) ?? '导入规则',
      pattern: pattern,
      replacement: (json['replacement'] as String?) ?? '',
      isRegex: (json['isRegex'] as bool?) ?? true,
      enabled: (json['enabled'] as bool?) ?? true,
      scope: (json['scope'] as String?) ?? '',
    );
  }
}
