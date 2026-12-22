import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/src/repositories/sync_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:core_storage/src/sqlite/sqlite_book_group_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_book_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_book_source_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_bookmark_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_chapter_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_reading_highlight_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_replace_rule_repository.dart';
import 'package:core_storage/src/sqlite/sqlite_settings_repository.dart';

class WebDavSyncRepository implements SyncRepository {
  WebDavSyncRepository({
    required LegadoDatabase database,
    required HttpClientPort httpClient,
    required AppSettings Function() readSettings,
    Future<void> Function(AppSettings settings)? onSettingsRestored,
    Future<void> Function()? onDataRestored,
  }) : _db = database,
       _httpClient = httpClient,
       _readSettings = readSettings,
       _onSettingsRestored = onSettingsRestored,
       _onDataRestored = onDataRestored;

  static const String backupFileName = 'legado_flutter_backup.json';

  final LegadoDatabase _db;
  final HttpClientPort _httpClient;
  final AppSettings Function() _readSettings;
  final Future<void> Function(AppSettings settings)? _onSettingsRestored;
  final Future<void> Function()? _onDataRestored;
  Future<void> _pendingSync = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _pendingSync.then((_) => action());
    _pendingSync = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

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
    final base = _requiredBase(settings);
    final response = await _sendRead(Uri.parse('$base/'), 'PROPFIND', {
      ..._authHeaders(settings),
      'Depth': '0',
    });
    if (!response.isSuccessful) {
      throw _responseError('连接测试', response.statusCode);
    }
    if (response.statusCode == 207 ||
        (response.statusCode == 200 &&
            RegExp(
              r'<(?:[\w.-]+:)?multistatus\b',
              caseSensitive: false,
            ).hasMatch(response.body))) {
      return true;
    }
    throw StateError('服务器未返回 WebDAV 目录信息，请检查是否填了网页地址');
  }

  Future<String> exportLocalBackupJson() async =>
      const JsonEncoder.withIndent('  ').convert(await _exportSnapshot());

  Future<Map<String, Object?>> _exportSnapshot({
    bool includeLocalChapters = false,
  }) async {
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
      if (includeLocalChapters)
        'localChapters': _db.raw
            .select('''SELECT c.* FROM book_chapters c
             JOIN books b ON c.book_id = b.id
             WHERE b.is_local = 1 ORDER BY c.book_id, c.chapter_index;''')
            .map((row) {
              final data = Map<String, Object?>.from(row);
              final content = data['content'];
              if (content is String) {
                data['content'] = content.replaceAllMapped(
                  RegExp(r'\[IMG:[^\]\r\n]+\]'),
                  (match) => '［图片］'.padRight(match[0]!.length),
                );
              }
              return data;
            })
            .toList(growable: false),
      'bookGroups': groups.map(_groupToJson).toList(growable: false),
      'bookSources': sources
          .map(
            (s) => <String, Object?>{
              ...s.toLegadoJson(),
              'executionPolicy': s.executionPolicy.name,
            },
          )
          .toList(growable: false),
      'sourceVariables': sourceVars,
      'bookmarks': bookmarks.map(_bookmarkToJson).toList(growable: false),
      'readingHighlights': highlights
          .map((h) => h.toJson())
          .toList(growable: false),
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
      'settings': _sanitizeSettingsForBackup(settings.toJson()),
    };
    return payload;
  }

  static Map<String, Object?> _sanitizeSettingsForBackup(
    Map<String, Object?> raw,
  ) {
    final copy = Map<String, Object?>.from(raw);
    copy.remove('webDavPassword');
    copy.remove('aiApiKey');
    // Device-local cover image paths are meaningless on another device.
    copy.remove('unifiedCoverPath');
    copy['useUnifiedCover'] = false;
    final rawProviders = copy['aiProviders'];
    if (rawProviders is List) {
      copy['aiProviders'] = <Object?>[
        for (final item in rawProviders)
          if (item is Map)
            (<String, Object?>{
              for (final e in item.entries) e.key.toString(): e.value,
            }..remove('apiKey'))
          else
            item,
      ];
    }
    final rawMcp = copy['mcpServers'];
    if (rawMcp is List) {
      copy['mcpServers'] = <Object?>[
        for (final item in rawMcp)
          if (item is Map)
            (<String, Object?>{
              for (final e in item.entries) e.key.toString(): e.value,
            }..remove('authHeader'))
          else
            item,
      ];
    }
    final rawTts = copy['tts'];
    if (rawTts is Map) {
      final ttsCopy = <String, Object?>{
        for (final e in rawTts.entries) e.key.toString(): e.value,
      };
      ttsCopy.remove('mimoApiKey');
      ttsCopy.remove('openAiApiKey');
      final rawProfiles = ttsCopy['profiles'];
      if (rawProfiles is List) {
        ttsCopy['profiles'] = <Object?>[
          for (final item in rawProfiles)
            if (item is Map)
              (<String, Object?>{
                for (final e in item.entries) e.key.toString(): e.value,
              }
                ..remove('apiKey')
                ..remove('mimoApiKey')
                ..remove('openAiApiKey'))
            else
              item,
        ];
      }
      copy['tts'] = ttsCopy;
    }
    return copy;
  }

  Future<SyncSnapshotSummary> importLocalBackupJson(String jsonContent) =>
      _restoreSnapshot(_decodeSnapshot(jsonContent));

  Map<String, Object?> _decodeSnapshot(String content) {
    final snapshot = _asMap(jsonDecode(content));
    if (snapshot == null) throw const FormatException('备份 JSON 格式无效');
    return snapshot;
  }

  Future<SyncSnapshotSummary> _restoreSnapshot(
    Map<String, Object?> decoded, {
    bool cloud = false,
    bool preserveLocalDefinitions = false,
    bool includeReadingRecord = true,
  }) async {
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

    final existingGroups = preserveLocalDefinitions
        ? (await groupRepo.listGroups()).map((group) => group.id).toSet()
        : const <String>{};
    for (final group in groups) {
      if (!existingGroups.contains(group.id)) {
        await groupRepo.upsertGroup(group);
      }
    }

    final bookIds = <String>{};
    final chapterRepo = SqliteChapterRepository(_db);
    final localChapters = <String, List<BookChapter>>{};
    for (final item in _list(decoded['localChapters'])) {
      final row = _asMap(item);
      final id = row?['id'];
      final bookId = row?['book_id'];
      final index = row?['chapter_index'];
      if (row == null ||
          id is! String ||
          id.isEmpty ||
          bookId is! String ||
          bookId.isEmpty ||
          index is! int ||
          index < 0) {
        continue;
      }
      (localChapters[bookId] ??= []).add(
        BookChapter(
          id: id,
          bookId: bookId,
          index: index,
          title: row['title'] is String ? row['title']! as String : '',
          url: 'local://$bookId/$index',
          startOffset: row['start_offset'] is int
              ? row['start_offset'] as int?
              : null,
          endOffset: row['end_offset'] is int
              ? row['end_offset'] as int?
              : null,
          isVolume: row['is_volume'] == 1,
          content: row['content'] is String ? row['content'] as String? : null,
        ),
      );
    }
    for (var book in books) {
      final existing = cloud ? await bookRepo.getBookById(book.id) : null;
      if (existing != null && existing.isLocal != book.isLocal) continue;
      final chapters = localChapters[book.id];
      if (existing == null &&
          cloud &&
          book.isLocal &&
          (chapters == null || chapters.isEmpty)) {
        // Old WebDAV snapshots contained no readable local chapters.
        continue;
      }
      bookIds.add(book.id);
      if (existing != null) {
        if (book.isLocal) {
          book = book.copyWith(
            filePath: existing.filePath,
            originUrl: existing.originUrl,
            coverUrl: existing.coverUrl,
          );
        }
        // Preserve this device's individually assigned local cover override.
        if (!book.hasCustomCover && existing.hasCustomCover) {
          book = book.copyWith(customCoverUrl: existing.customCoverUrl);
        }
        if (existing.lastReadAtEpochMs >= book.lastReadAtEpochMs) {
          book = book.copyWith(
            currentChapterIndex: existing.currentChapterIndex,
            currentChapterTitle: existing.currentChapterTitle,
            currentPageIndex: existing.currentPageIndex,
            progress: existing.progress,
            lastReadAtEpochMs: existing.lastReadAtEpochMs,
          );
        }
        if (!includeReadingRecord || existing.readTimeMs > book.readTimeMs) {
          book = book.copyWith(readTimeMs: existing.readTimeMs);
        }
      }
      await bookRepo.upsertBook(book);
      if (book.isLocal &&
          chapters != null &&
          chapters.isNotEmpty &&
          _db.raw
              .select(
                'SELECT 1 FROM book_chapters WHERE book_id = ? LIMIT 1;',
                <Object?>[book.id],
              )
              .isEmpty) {
        await chapterRepo.replaceChapters(book.id, chapters);
      }
    }

    final existingSources = preserveLocalDefinitions
        ? (await sourceRepo.listSources()).map((source) => source.url).toSet()
        : const <String>{};
    if (sources.isNotEmpty) {
      await sourceRepo.upsertSources(
        sources
            .where((source) => !existingSources.contains(source.url))
            .toList(),
      );
    }

    if (rawSourceVars is Map) {
      for (final entry in rawSourceVars.entries) {
        final key = entry.key?.toString() ?? '';
        final val = entry.value?.toString() ?? '';
        if (key.isNotEmpty && !existingSources.contains(key)) {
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
      final localBookmarkIds = preserveLocalDefinitions
          ? (await bookmarkRepo.listAllBookmarks())
                .map((bookmark) => bookmark.id)
                .toSet()
          : const <String>{};
      final localHighlightTimes = preserveLocalDefinitions
          ? {
              for (final note in await highlightRepo.listAllHighlights())
                note.id: note.updatedAtEpochMs,
            }
          : const <String, int>{};
      if (rawBookmarks is List) {
        for (final item in rawBookmarks) {
          final map = _asMap(item);
          if (map != null) {
            final bm = _bookmarkFromJson(map);
            if (bm != null &&
                !localBookmarkIds.contains(bm.id) &&
                existingBookIds.contains(bm.bookId)) {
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
            if (hl.id.isNotEmpty &&
                existingBookIds.contains(hl.bookId) &&
                hl.updatedAtEpochMs > (localHighlightTimes[hl.id] ?? -1)) {
              await highlightRepo.upsertHighlight(hl);
            }
          }
        }
      }
    }

    if (rawRules is List && (!preserveLocalDefinitions || true)) {
      final existingRuleIds = preserveLocalDefinitions
          ? (await replaceRepo.listRules()).map((r) => r.id).toSet()
          : const <String>{};
      for (final item in rawRules) {
        final map = _asMap(item);
        if (map != null) {
          final rule = _replaceRuleFromJson(map);
          if (rule != null &&
              (!preserveLocalDefinitions ||
                  !existingRuleIds.contains(rule.id))) {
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
          book_title = CASE
            WHEN excluded.last_read_at >= read_records.last_read_at
            THEN excluded.book_title
            ELSE read_records.book_title
          END,
          author = CASE
            WHEN excluded.last_read_at >= read_records.last_read_at
            THEN excluded.author
            ELSE read_records.author
          END,
          cover_url = CASE
            WHEN excluded.last_read_at >= read_records.last_read_at
            THEN COALESCE(NULLIF(excluded.cover_url, ''), read_records.cover_url)
            ELSE COALESCE(NULLIF(read_records.cover_url, ''), excluded.cover_url)
          END,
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

    await _onDataRestored?.call();

    final totalBooks = await bookRepo.listBooks();
    final totalSources = await sourceRepo.listSources();
    return SyncSnapshotSummary(
      syncedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      bookCount: totalBooks.length,
      sourceCount: totalSources.length,
    );
  }

  String _requiredBase(AppSettings settings) {
    final base = _normalizeFolderUrl(settings.webDavUrl);
    final uri = Uri.tryParse(base);
    if (uri == null ||
        !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw ArgumentError('请填写有效的 WebDAV 文件夹地址（HTTP 或 HTTPS）');
    }
    return base;
  }

  Future<NetworkResponse> _sendRead(
    Uri uri,
    String method,
    Map<String, String> headers, {
    bool allowRedirects = true,
  }) async {
    final allowedRedirects = method == 'GET'
        ? const {301, 302, 303, 307, 308}
        : const {301, 302, 307, 308};
    for (var redirects = 0; redirects <= 3; redirects++) {
      final NetworkResponse response;
      try {
        response = await _httpClient.send(
          NetworkRequest(
            url: uri.toString(),
            method: method,
            headers: headers,
            timeout: const Duration(seconds: 20),
            followRedirects: false,
          ),
        );
      } catch (_) {
        throw StateError('无法连接 WebDAV，请检查网络、地址和服务器证书');
      }
      if (!allowedRedirects.contains(response.statusCode)) return response;

      if (!allowRedirects) {
        throw StateError('WebDAV 地址需要跳转，请填写最终的 WebDAV 目录后再上传');
      }
      final location = _header(response, 'location')?.trim();
      final reference = location == null || location.isEmpty
          ? null
          : Uri.tryParse(location);
      final target = reference == null ? null : uri.resolveUri(reference);
      if (target == null ||
          target.scheme != uri.scheme ||
          target.host != uri.host ||
          target.port != uri.port ||
          target.userInfo.isNotEmpty ||
          target.hasFragment) {
        throw StateError('WebDAV 跳转到其他地址，请直接填写最终的 WebDAV 目录');
      }
      if (target == uri || redirects == 3) {
        throw StateError('WebDAV 重定向循环，请检查服务器目录地址');
      }
      uri = target;
    }
    throw StateError('WebDAV 重定向次数过多');
  }

  String? _header(NetworkResponse response, String name) {
    for (final entry in response.headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  StateError _responseError(String action, int status) {
    final reason = switch (status) {
      401 => '账号或应用密码不正确',
      403 => '没有访问该目录的权限',
      404 => '未找到 WebDAV 目录，请检查地址',
      405 => '服务器不支持此操作，请检查是否填写了 WebDAV 地址',
      429 => '请求过于频繁，请稍后重试',
      >= 300 && < 400 => '地址需要跳转，请直接填写最终的 WebDAV 目录',
      >= 500 => '服务器暂时不可用',
      _ => '服务器未返回成功状态',
    };
    return StateError('WebDAV $action失败（HTTP $status）：$reason');
  }

  Map<String, Object?> _decodeCloudSnapshot(NetworkResponse response) {
    if (response.statusCode == 206) {
      throw StateError('WebDAV 只返回了部分备份，未恢复任何数据，请重试');
    }
    final String body;
    try {
      // Re writes UTF-8 JSON, regardless of what charset the server advertises.
      body = response.rawBytes.isEmpty
          ? response.body
          : utf8.decode(response.rawBytes);
    } on FormatException {
      throw StateError('WebDAV 返回的文件不是有效的 UTF-8 备份');
    }
    final trimmed = body.trimLeft();
    final content = trimmed.startsWith('\uFEFF')
        ? trimmed.substring(1).trimLeft()
        : trimmed;
    if (content.isEmpty) {
      throw StateError('WebDAV 返回了空文件，请检查云端备份');
    }
    if (content.startsWith('<')) {
      throw StateError('WebDAV 返回了网页或 XML，而不是备份文件，请检查服务器目录和登录配置');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (error) {
      // Never display the response itself: it may include credentials or books.
      final position = error.offset;
      final at = position == null ? '' : '（字符 ${position + 1}）';
      throw StateError('WebDAV 备份的 JSON 不完整或已损坏$at，请保留原文件');
    }
    final snapshot = _asMap(decoded);
    if (snapshot != null) {
      final emptyVersionedBackup =
          (snapshot['version'] == 1 || snapshot['version'] == 2) &&
          snapshot.keys.every(
            (key) => key == 'version' || key == 'exportedAtEpochMs',
          );
      if (emptyVersionedBackup ||
          [
            'books',
            'bookGroups',
            'localChapters',
            ..._sourceFields,
            ..._annotationFields,
            ..._recordFields,
          ].any((key) => snapshot[key] is List)) {
        return snapshot;
      }
    }
    throw StateError('服务器返回的 JSON 不是阅读 Re 备份');
  }

  Future<NetworkResponse> _get(String base, Map<String, String> headers) =>
      _sendRead(Uri.parse('$base/$backupFileName'), 'GET', headers);

  bool _isLocalBook(Object? row) => _asMap(row)?['isLocal'] == true;

  List<Object?> _list(Object? raw) => raw is List ? raw : const [];

  Map<String, Object?> _cloudBook(Object? raw, WebDavSyncSettings scope) {
    final book = _asMap(raw) ?? <String, Object?>{};
    if (_isLocalBook(book)) {
      book.remove('filePath');
      book['originUrl'] = '';
      final cover = book['coverUrl'];
      final uri = cover is String ? Uri.tryParse(cover) : null;
      if (uri == null || !['https', 'http'].contains(uri.scheme)) {
        book.remove('coverUrl');
      }
    }
    if (!scope.readRecords) book.remove('readTimeMs');
    return book;
  }

  Map<Object, Map<String, Object?>> _indexed(Object? rows, String key) => {
    for (final raw in _list(rows))
      if (_asMap(raw) case final row?)
        if (row[key] case final Object id) id: row,
  };

  int _number(Object? raw) => raw is num ? raw.toInt() : 0;

  Map<String, Object?> _mergeBook(
    Map<String, Object?> local,
    Map<String, Object?>? remote,
    WebDavSyncSettings scope,
  ) {
    final result = _cloudBook(local, scope);
    if (remote == null) return result;
    if (_number(remote['lastReadAtEpochMs']) >
        _number(local['lastReadAtEpochMs'])) {
      for (final key in [
        'lastReadAtEpochMs',
        'progress',
        'currentChapterIndex',
        'currentChapterTitle',
        'currentPageIndex',
      ]) {
        if (remote.containsKey(key)) result[key] = remote[key];
      }
    }
    if (scope.readRecords) {
      if (_number(remote['readTimeMs']) > _number(result['readTimeMs'])) {
        result['readTimeMs'] = remote['readTimeMs'];
      }
    } else if (remote.containsKey('readTimeMs')) {
      result['readTimeMs'] = remote['readTimeMs'];
    }
    return result;
  }

  Object? _mergeSection(String key, Object? local, Object? remote) {
    if (local == null) return remote;
    if (remote == null) return local;

    if (key == 'localChapters') {
      final localBooks = _list(
        local,
      ).map((row) => _asMap(row)?['book_id']).toSet();
      return [
        ..._list(
          remote,
        ).where((row) => !localBooks.contains(_asMap(row)?['book_id'])),
        ..._list(local),
      ];
    }
    final id = switch (key) {
      'bookSources' => 'bookSourceUrl',
      'readRecords' => 'book_id',
      'readRecordDaily' => 'date',
      _ => 'id',
    };
    final saved = _indexed(remote, id);
    for (final entry in _indexed(local, id).entries) {
      final incoming = entry.value;
      final existing = saved[entry.key];
      if (existing != null) {
        if (key == 'readingHighlights' &&
            _number(existing['updatedAtEpochMs']) >
                _number(incoming['updatedAtEpochMs'])) {
          continue;
        }
        if (key == 'readRecords' || key == 'readRecordDaily') {
          final time = key == 'readRecords' ? 'last_read_at' : 'updated_at';
          final existingNewer = _number(existing[time]) > _number(incoming[time]);
          final merged = Map<String, Object?>.from(
            existingNewer ? existing : incoming,
          );
          merged[time] = existingNewer ? existing[time] : incoming[time];
          if (_number(existing['read_time_ms']) >
              _number(incoming['read_time_ms'])) {
            merged['read_time_ms'] = existing['read_time_ms'];
          } else {
            merged['read_time_ms'] = incoming['read_time_ms'];
          }
          saved[entry.key] = merged;
          continue;
        }
      }
      saved[entry.key] = incoming;
    }
    return saved.values.toList(growable: false);
  }

  static const _sourceFields = ['bookSources'];
  static const _annotationFields = ['bookmarks', 'readingHighlights'];
  static const _recordFields = ['readRecords', 'readRecordDaily'];

  Map<String, Object?> _scopedSnapshot(
    Map<String, Object?> local,
    WebDavSyncSettings scope, {
    Map<String, Object?> remote = const {},
  }) {
    final chosen = <String, Object?>{
      // Preserve legacy remote variables in place without importing them or
      // putting this device's runtime state/credentials into a cloud backup.
      if (remote.containsKey('sourceVariables'))
        'sourceVariables': remote['sourceVariables'],
    };
    for (final key in [
      ..._sourceFields,
      ..._annotationFields,
      ..._recordFields,
      'localChapters',
      'bookGroups',
    ]) {
      final enabled = switch (key) {
        'localChapters' => scope.localBooks,
        'bookGroups' => scope.onlineBooks || scope.localBooks,
        _ when _sourceFields.contains(key) => scope.bookSources,
        _ when _annotationFields.contains(key) => scope.annotations,
        _ => scope.readRecords,
      };
      final data = enabled
          ? _mergeSection(key, local[key], remote[key])
          : remote[key];
      if (data != null) chosen[key] = data;
    }
    final books = <Object?>[];
    final remoteBooks = _indexed(remote['books'], 'id');
    final localBooks = _indexed(local['books'], 'id');
    for (final entry in remoteBooks.entries) {
      final row = entry.value;
      final enabled = _isLocalBook(row) ? scope.localBooks : scope.onlineBooks;
      if (!enabled || !localBooks.containsKey(entry.key)) books.add(row);
    }
    for (final entry in localBooks.entries) {
      final row = entry.value;
      final enabled = _isLocalBook(row) ? scope.localBooks : scope.onlineBooks;
      if (enabled) books.add(_mergeBook(row, remoteBooks[entry.key], scope));
    }
    if (books.isNotEmpty ||
        scope.onlineBooks ||
        scope.localBooks ||
        remote.containsKey('books')) {
      chosen['books'] = books;
    }
    return chosen;
  }

  @override
  Future<SyncSnapshotSummary?> pushToRemote() => _serialized(_push);

  Future<SyncSnapshotSummary?> _push() async {
    final settings = _readSettings();
    final scope = settings.webDavSync;
    if (!scope.hasSelectedContent) return null;
    final base = _requiredBase(settings);
    final headers = _authHeaders(settings);
    final existing = await _sendRead(
      Uri.parse('$base/$backupFileName'),
      'GET',
      headers,
      allowRedirects: false,
    );
    if (!existing.isSuccessful && existing.statusCode != 404) {
      throw _responseError('读取备份', existing.statusCode);
    }
    final remote = existing.isSuccessful
        ? _decodeCloudSnapshot(existing)
        : <String, Object?>{};
    if (existing.statusCode == 404) {
      await _httpClient.send(
        NetworkRequest(
          url: '$base/',
          method: 'MKCOL',
          headers: headers,
          timeout: const Duration(seconds: 8),
          followRedirects: false,
        ),
      );
    }
    final local = await _exportSnapshot(includeLocalChapters: scope.localBooks);
    final chosen = _scopedSnapshot(local, scope, remote: remote);
    final now = DateTime.now().millisecondsSinceEpoch;
    final etag = existing.headers['etag'] ?? existing.headers['ETag'];
    final result = await _httpClient.send(
      NetworkRequest(
        url: '$base/$backupFileName',
        method: 'PUT',
        headers: {
          ...headers,
          'Content-Type': 'application/json; charset=utf-8',
          if (existing.statusCode == 404) 'If-None-Match': '*',
          if (etag != null && etag.isNotEmpty && !etag.startsWith('W/'))
            'If-Match': etag,
        },
        body: jsonEncode({'version': 2, 'exportedAtEpochMs': now, ...chosen}),
        timeout: const Duration(seconds: 30),
        followRedirects: false,
      ),
    );
    if (result.statusCode == 412) throw StateError('云端备份刚刚发生变化，请重新同步');
    if (!result.isSuccessful) {
      throw _responseError('上传', result.statusCode);
    }
    return SyncSnapshotSummary(
      syncedAtEpochMs: now,
      bookCount: _list(local['books'])
          .where(
            (book) => _isLocalBook(book) ? scope.localBooks : scope.onlineBooks,
          )
          .length,
      sourceCount: scope.bookSources ? _list(local['bookSources']).length : 0,
    );
  }

  @override
  Future<SyncSnapshotSummary?> pullFromRemote({
    bool preserveLocalDefinitions = false,
  }) => _serialized(() => _pull(preserveLocalDefinitions));

  Future<SyncSnapshotSummary?> _pull(bool preserveLocalDefinitions) async {
    final settings = _readSettings();
    final scope = settings.webDavSync;
    if (!scope.hasSelectedContent) return null;
    final response = await _get(
      _requiredBase(settings),
      _authHeaders(settings),
    );
    if (response.statusCode == 404) return null;
    if (!response.isSuccessful) {
      throw _responseError('恢复', response.statusCode);
    }
    final snapshot = _scopedSnapshot(_decodeCloudSnapshot(response), scope);
    return _restoreSnapshot(
      snapshot,
      cloud: true,
      preserveLocalDefinitions: preserveLocalDefinitions,
      includeReadingRecord: scope.readRecords,
    );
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
