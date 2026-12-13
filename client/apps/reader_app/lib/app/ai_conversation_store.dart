import 'dart:convert';

import 'package:core_storage/core_storage.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reader_app/app/providers.dart';

final aiConversationHistoryProvider = Provider<AiConversationHistory>((ref) {
  final db = ref.watch(databaseProvider);
  return db == null
      ? InMemoryAiConversationHistory()
      : SqliteAiConversationHistory(db);
});

class SqliteAiConversationHistory implements AiConversationHistory {
  SqliteAiConversationHistory(this._database);

  static const _keyPrefix = 'ai_conversation:';
  final LegadoDatabase _database;

  @override
  List<AiConversation> readAll() {
    final rows = _database.raw.select(
      'SELECT value FROM app_kv WHERE key GLOB ?',
      <Object?>['$_keyPrefix*'],
    );
    final conversations = <AiConversation>[];
    for (final row in rows) {
      final value = row['value'];
      if (value is! String) continue;
      try {
        final decoded = AiConversation.fromJson(jsonDecode(value));
        if (decoded != null) conversations.add(decoded);
      } on FormatException {
        // Ignore malformed records without blocking the rest of the history.
      } on TypeError {
        // Ignore malformed persisted data.
      }
    }
    return conversations..sort((a, b) {
      final byUpdated = b.updatedAtMs.compareTo(a.updatedAtMs);
      return byUpdated == 0 ? b.id.compareTo(a.id) : byUpdated;
    });
  }

  @override
  void write(AiConversation conversation) {
    _database.raw.execute(
      'INSERT OR REPLACE INTO app_kv (key, value) VALUES (?, ?)',
      <Object?>[
        '$_keyPrefix${conversation.id}',
        jsonEncode(conversation.toJson()),
      ],
    );
  }

  @override
  void delete(String id) {
    _database.raw.execute('DELETE FROM app_kv WHERE key = ?', <Object?>[
      '$_keyPrefix$id',
    ]);
  }
}
