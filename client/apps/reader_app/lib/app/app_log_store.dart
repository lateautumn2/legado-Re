import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:path/path.dart' as p;

enum AppLogLevel { info, warn, error }

class AppLogEntry {
  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.stackTrace,
  });

  final DateTime timestamp;
  final AppLogLevel level;
  final String tag;
  final String message;
  final String? stackTrace;

  /// Compact continuous line for the runtime log stream.
  String formatRuntimeLine() => '[${_formatTimeOnly(timestamp)}] $message';

  /// Detailed line used for persistent `*errorlog.txt` files.
  String formatErrorLine() {
    final ts = _formatTimestamp(timestamp);
    final lvl = level.name.toUpperCase();
    final base = '[$ts] [$lvl] [$tag] $message';
    final trace = stackTrace?.trim();
    if (trace == null || trace.isEmpty) {
      return base;
    }
    return '$base\n$trace';
  }
}

String _formatDateKey(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _formatCompactTimestamp(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y$m$d$hh$mm$ss';
}

String _formatTimeOnly(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$hh:$mm:$ss';
}

String _formatTimestamp(DateTime dt) =>
    '${_formatDateKey(dt)} ${_formatTimeOnly(dt)}';

typedef ErrorLogFileInfo = ({
  String name,
  String path,
  int bytes,
  DateTime modifiedAt,
});

/// Stores today's continuous runtime operation log (auto-cleared every calendar
/// day and persisted to `logs/runtime_log_YYYY-MM-DD.txt`) and persists error
/// logs as timestamped `YYYYMMDDHHmmsserrorlog.txt` files under `logs/`.
class AppLogStore {
  AppLogStore({
    this.maxRuntimeEntries = 1000,
    this.maxErrorFileBytes = 1024 * 1024,
    Directory? logsDirectory,
    DateTime Function()? now,
  }) : _logsDirOverride = logsDirectory,
       _now = now ?? DateTime.now;

  static final AppLogStore instance = AppLogStore();

  final int maxRuntimeEntries;
  final int maxErrorFileBytes;
  final Directory? _logsDirOverride;
  final DateTime Function() _now;

  final List<AppLogEntry> _runtime = <AppLogEntry>[];
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Directory? _logsDir;
  String? _activeDateKey;
  int _runtimeGeneration = 0;
  File? _currentErrorFile;
  String? _currentErrorDateKey;
  bool _hooksInstalled = false;
  bool _notifyScheduled = false;
  Timer? _runtimeFlushTimer;
  final Map<String, StringBuffer> _pendingRuntimeLines =
      <String, StringBuffer>{};
  Future<void> _errorWriteChain = Future<void>.value();
  Future<void> _runtimeWriteChain = Future<void>.value();

  static const Duration _runtimeFlushDelay = Duration(milliseconds: 300);

  static final RegExp _runtimeFilePattern = RegExp(
    r'^runtime_log_(\d{4}-\d{2}-\d{2})\.txt$',
  );

  static final RegExp _errorFilePattern = RegExp(
    r'^(?:\d{14}errorlog\.txt|error_log\.txt)$',
  );

  static final List<RegExp> _sensitivePatterns = <RegExp>[
    RegExp(r'(cookie\s*[:=]\s*)[^\r\n;]+', caseSensitive: false),
    RegExp(r'(authorization\s*[:=]\s*)[^\r\n]+', caseSensitive: false),
    RegExp(r'(password\s*[:=]\s*)[^\s&,\r\n]+', caseSensitive: false),
    RegExp(r'(cf_clearance\s*=\s*)[^\s;&,\r\n]+', caseSensitive: false),
  ];

  static String sanitize(String raw) {
    var out = raw;
    for (final pattern in _sensitivePatterns) {
      out = out.replaceAllMapped(pattern, (m) => '${m.group(1)}[redacted]');
    }
    return out;
  }

  Directory? get _effectiveLogsDir => _logsDirOverride ?? _logsDir;

  File? _runtimeFileFor(String dateKey) {
    final dir = _effectiveLogsDir;
    if (dir == null) return null;
    return File(p.join(dir.path, 'runtime_log_$dateKey.txt'));
  }

  File? _ensureErrorLogFile(DateTime timestamp) {
    final dir = _effectiveLogsDir;
    if (dir == null) return null;
    final dateKey = _formatDateKey(timestamp);
    final existing = _currentErrorFile;
    if (existing != null && _currentErrorDateKey == dateKey) {
      return existing;
    }
    final name = '${_formatCompactTimestamp(timestamp)}errorlog.txt';
    final file = File(p.join(dir.path, name));
    _currentErrorFile = file;
    _currentErrorDateKey = dateKey;
    return file;
  }

  String get currentDateKey {
    final today = _formatDateKey(_now());
    _rotateIfDayChanged(today);
    return today;
  }

  List<AppLogEntry> get entries {
    _rotateIfDayChanged(_formatDateKey(_now()));
    return List<AppLogEntry>.unmodifiable(_runtime);
  }

  void configureDirectory(Directory docsDir) {
    _logsDir = Directory(p.join(docsDir.path, 'logs'));
    _initRuntimeForToday();
  }

  /// Installs global Flutter / async error hooks while chaining any previously
  /// registered handlers so normal debug output is preserved.
  void installErrorHooks({required Directory docsDir}) {
    configureDirectory(docsDir);
    if (_hooksInstalled) return;
    _hooksInstalled = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      error(
        'FlutterError',
        details.exceptionAsString(),
        stackTrace: details.stack,
      );
      if (previousFlutterError != null) {
        previousFlutterError(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object err, StackTrace stack) {
      error('Uncaught', err.toString(), stackTrace: stack);
      if (previousPlatformError != null) {
        return previousPlatformError(err, stack);
      }
      return false;
    };

    event('启动应用');
  }

  void _initRuntimeForToday() {
    final today = _formatDateKey(_now());
    _activeDateKey = today;
    final generation = ++_runtimeGeneration;
    unawaited(_cleanupOldRuntimeFiles(today));
    unawaited(_loadTodayRuntimeLog(today, generation));
  }

  void _rotateIfDayChanged(String today) {
    final previous = _activeDateKey;
    if (previous == null) {
      _activeDateKey = today;
      return;
    }
    if (previous == today) {
      return;
    }
    _activeDateKey = today;
    _runtimeGeneration++;
    _runtime.clear();
    _notify();
    unawaited(_cleanupOldRuntimeFiles(today));
  }

  Future<void> _cleanupOldRuntimeFiles(String today) async {
    final dir = _effectiveLogsDir;
    if (dir == null) return;
    try {
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final match = _runtimeFilePattern.firstMatch(p.basename(entity.path));
        if (match == null) continue;
        if (match.group(1) != today) {
          try {
            await entity.delete();
          } on FileSystemException {
            // Skip files locked by the OS; they will be retried next rollover.
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _loadTodayRuntimeLog(String today, int generation) async {
    final file = _runtimeFileFor(today);
    if (file == null) return;
    try {
      if (!await file.exists()) return;
      final content = await file.readAsString();
      if (_activeDateKey != today || _runtimeGeneration != generation) return;
      final lines = content
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList(growable: false);
      if (lines.isEmpty) return;
      final linePattern = RegExp(r'^\[(\d{2}):(\d{2}):(\d{2})\]\s*(.*)$');
      final now = _now();
      final parsed = <AppLogEntry>[];
      for (final line in lines) {
        final match = linePattern.firstMatch(line);
        if (match != null) {
          final ts = DateTime(
            now.year,
            now.month,
            now.day,
            int.parse(match.group(1)!),
            int.parse(match.group(2)!),
            int.parse(match.group(3)!),
          );
          parsed.add(
            AppLogEntry(
              timestamp: ts,
              level: AppLogLevel.info,
              tag: 'App',
              message: match.group(4) ?? '',
            ),
          );
        } else {
          parsed.add(
            AppLogEntry(
              timestamp: now,
              level: AppLogLevel.info,
              tag: 'App',
              message: line,
            ),
          );
        }
      }
      // Strip any overlapping suffix from loaded lines that was already
      // recorded in memory and flushed before readAsString() ran (e.g. the
      // initial '启动应用' event on startup).
      if (_runtime.isNotEmpty && parsed.isNotEmpty) {
        final existingLines = _runtime
            .map((e) => e.formatRuntimeLine())
            .toList(growable: false);
        final parsedLines = parsed
            .map((e) => e.formatRuntimeLine())
            .toList(growable: false);
        final maxOverlap = existingLines.length < parsedLines.length
            ? existingLines.length
            : parsedLines.length;
        var overlap = 0;
        for (var k = maxOverlap; k >= 1; k--) {
          var matched = true;
          for (var i = 0; i < k; i++) {
            if (parsedLines[parsedLines.length - k + i] != existingLines[i]) {
              matched = false;
              break;
            }
          }
          if (matched) {
            overlap = k;
            break;
          }
        }
        if (overlap > 0) {
          parsed.removeRange(parsed.length - overlap, parsed.length);
        }
      }
      if (parsed.isEmpty) return;
      _runtime.insertAll(0, parsed);
      if (_runtime.length > maxRuntimeEntries) {
        _runtime.removeRange(0, _runtime.length - maxRuntimeEntries);
      }
      _notify();
    } catch (_) {}
  }

  /// Logs a key user or lifecycle milestone to today's continuous runtime log.
  void event(String message) => _record(AppLogLevel.info, 'App', message);

  void info(String tag, String message) =>
      _record(AppLogLevel.info, tag, message);

  void warn(String tag, String message) =>
      _record(AppLogLevel.warn, tag, message);

  void error(String tag, String message, {StackTrace? stackTrace}) =>
      _record(AppLogLevel.error, tag, message, stackTrace: stackTrace);

  void _record(
    AppLogLevel level,
    String tag,
    String message, {
    StackTrace? stackTrace,
  }) {
    final now = _now();
    final today = _formatDateKey(now);
    _rotateIfDayChanged(today);

    final cleanMsg = sanitize(message.trim()).replaceAll(RegExp(r'\s*\r?\n\s*'), ' ');
    if (cleanMsg.isEmpty) return;
    final cleanTrace =
        stackTrace == null ? null : sanitize(stackTrace.toString().trim());
    final entry = AppLogEntry(
      timestamp: now,
      level: level,
      tag: tag.trim().isEmpty ? 'App' : tag.trim(),
      message: cleanMsg,
      stackTrace: (cleanTrace == null || cleanTrace.isEmpty) ? null : cleanTrace,
    );
    _runtime.add(entry);
    if (_runtime.length > maxRuntimeEntries) {
      _runtime.removeRange(0, _runtime.length - maxRuntimeEntries);
    }
    _notify();
    _appendRuntimeToDisk(today, entry);
    if (level == AppLogLevel.error) {
      unawaited(_appendErrorToDisk(entry));
    }
  }

  void _notify() {
    SchedulerBinding? binding;
    try {
      binding = SchedulerBinding.instance;
    } catch (_) {
      binding = null;
    }
    if (binding != null &&
        binding.schedulerPhase != SchedulerPhase.idle &&
        binding.schedulerPhase != SchedulerPhase.postFrameCallbacks) {
      if (_notifyScheduled) return;
      _notifyScheduled = true;
      binding.addPostFrameCallback((_) {
        _notifyScheduled = false;
        revision.value++;
      });
      return;
    }
    revision.value++;
  }

  void _appendRuntimeToDisk(String today, AppLogEntry entry) {
    if (_effectiveLogsDir == null) return;
    _pendingRuntimeLines
        .putIfAbsent(today, StringBuffer.new)
        .writeln(entry.formatRuntimeLine());
    _runtimeFlushTimer ??= Timer(_runtimeFlushDelay, () {
      unawaited(_drainRuntimeBuffer());
    });
  }

  Future<void> _drainRuntimeBuffer() {
    _runtimeFlushTimer?.cancel();
    _runtimeFlushTimer = null;
    if (_pendingRuntimeLines.isEmpty) {
      return _runtimeWriteChain;
    }
    final batch = Map<String, String>.fromEntries(
      _pendingRuntimeLines.entries.map(
        (e) => MapEntry(e.key, e.value.toString()),
      ),
    );
    _pendingRuntimeLines.clear();
    final next = _runtimeWriteChain.then((_) async {
      for (final entry in batch.entries) {
        final file = _runtimeFileFor(entry.key);
        if (file == null || entry.value.isEmpty) continue;
        try {
          final parent = file.parent;
          if (!await parent.exists()) {
            await parent.create(recursive: true);
          }
          await file.writeAsString(
            entry.value,
            mode: FileMode.append,
            flush: true,
          );
        } catch (_) {}
      }
    });
    _runtimeWriteChain = next;
    return next;
  }

  Future<void> _appendErrorToDisk(AppLogEntry entry) {
    final file = _ensureErrorLogFile(entry.timestamp);
    if (file == null) return Future<void>.value();
    final payload = '${entry.formatErrorLine()}\n${'-' * 40}\n';
    final next = _errorWriteChain.then((_) async {
      try {
        final parent = file.parent;
        if (!await parent.exists()) {
          await parent.create(recursive: true);
        }
        await file.writeAsString(payload, mode: FileMode.append, flush: true);
        final length = await file.length();
        if (length > maxErrorFileBytes) {
          final bytes = await file.readAsBytes();
          final keepStart = bytes.length - maxErrorFileBytes;
          final trimmed = utf8.decode(
            bytes.sublist(keepStart),
            allowMalformed: true,
          );
          await file.writeAsString(trimmed, flush: true);
        }
      } catch (_) {
        // Never throw from logging.
      }
    });
    _errorWriteChain = next;
    return next;
  }

  /// Waits for any pending runtime and error log writes to finish.
  Future<void> flush() async {
    await _drainRuntimeBuffer();
    await _errorWriteChain;
  }

  void clearRuntime() {
    final today = _formatDateKey(_now());
    _activeDateKey = today;
    _runtimeGeneration++;
    _runtime.clear();
    _pendingRuntimeLines.remove(today);
    if (_pendingRuntimeLines.isEmpty) {
      _runtimeFlushTimer?.cancel();
      _runtimeFlushTimer = null;
    }
    _notify();
    final file = _runtimeFileFor(today);
    if (file != null) {
      _runtimeWriteChain = _runtimeWriteChain.then((_) async {
        try {
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}
      });
    }
  }

  String formatRuntimeText() {
    _rotateIfDayChanged(_formatDateKey(_now()));
    return _runtime.map((e) => e.formatRuntimeLine()).join('\n');
  }

  /// Lists all non-empty error log `.txt` files sorted newest-first.
  Future<List<ErrorLogFileInfo>> listErrorLogs() async {
    await flush();
    final dir = _effectiveLogsDir;
    if (dir == null) return const <ErrorLogFileInfo>[];
    try {
      if (!await dir.exists()) return const <ErrorLogFileInfo>[];
      final items = <ErrorLogFileInfo>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!_errorFilePattern.hasMatch(name)) continue;
        final stat = await entity.stat();
        if (stat.size <= 0) continue;
        items.add((
          name: name,
          path: entity.path,
          bytes: stat.size,
          modifiedAt: stat.modified,
        ));
      }
      items.sort((a, b) {
        final byName = b.name.compareTo(a.name);
        if (byName != 0) return byName;
        return b.modifiedAt.compareTo(a.modifiedAt);
      });
      return items;
    } catch (_) {
      return const <ErrorLogFileInfo>[];
    }
  }

  Future<bool> _isOwnedErrorFile(String filePath) async {
    final dir = _effectiveLogsDir;
    if (dir == null) return false;
    final name = p.basename(filePath);
    if (!_errorFilePattern.hasMatch(name) ||
        !p.equals(p.normalize(p.dirname(filePath)), p.normalize(dir.path))) {
      return false;
    }
    final type = await FileSystemEntity.type(filePath, followLinks: false);
    return type != FileSystemEntityType.link;
  }

  Future<String> readErrorLogFile(String filePath) async {
    await flush();
    if (!await _isOwnedErrorFile(filePath)) return '';
    try {
      final file = File(filePath);
      if (!await file.exists()) return '';
      return await file.readAsString();
    } catch (_) {
      return '';
    }
  }

  Future<bool> deleteErrorLogFile(String filePath) async {
    await flush();
    if (!await _isOwnedErrorFile(filePath)) return false;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
        if (_currentErrorFile != null &&
            p.equals(_currentErrorFile!.path, filePath)) {
          _currentErrorFile = null;
          _currentErrorDateKey = null;
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<String> exportErrorLogFile(String filePath) async {
    final content = await readErrorLogFile(filePath);
    if (content.trim().isEmpty) {
      return '暂无可导出的错误日志';
    }
    final fileName = p.basename(filePath);
    final bytes = Uint8List.fromList(utf8.encode(content));
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: '导出错误日志',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const <String>['txt'],
      bytes: bytes,
    );
    if (savedPath == null || savedPath.trim().isEmpty) {
      return '已取消导出';
    }
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final outPath = savedPath.toLowerCase().endsWith('.txt')
          ? savedPath
          : '$savedPath.txt';
      await File(outPath).writeAsBytes(bytes, flush: true);
      return '已导出错误日志至: $outPath';
    }
    return '已导出错误日志 ($fileName)';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }
}
