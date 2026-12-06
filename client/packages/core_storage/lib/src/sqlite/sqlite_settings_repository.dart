import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/settings_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';

class SqliteSettingsRepository implements SettingsRepository {
  const SqliteSettingsRepository(this._database);

  static const String _settingsKey = 'app_settings';

  final LegadoDatabase _database;

  @override
  Future<AppSettings> load() async {
    final rows = _database.raw.select(
      'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
      <Object?>[_settingsKey],
    );
    if (rows.isEmpty) {
      return const AppSettings();
    }
    final rawJson = rows.first['value'] as String?;
    if (rawJson == null || rawJson.isEmpty) {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        final typed = <String, Object?>{};
        for (final entry in decoded.entries) {
          if (entry.key is String) {
            typed[entry.key as String] = entry.value;
          }
        }
        return AppSettings.fromJson(typed);
      }
    } catch (_) {
      // Fallback to clean defaults on corrupt JSON.
    }
    return const AppSettings();
  }

  @override
  Future<void> save(AppSettings settings) async {
    final encoded = jsonEncode(settings.toJson());
    final stmt = _database.raw.prepare('''
      INSERT INTO app_kv (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value;
    ''');
    try {
      stmt.execute(<Object?>[_settingsKey, encoded]);
    } finally {
      stmt.close();
    }
  }
}
