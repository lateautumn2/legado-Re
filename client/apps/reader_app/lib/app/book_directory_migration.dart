import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/book_file_storage.dart';

class BookDirectoryMigrationException implements Exception {
  const BookDirectoryMigrationException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef BookDirectoryMove = ({int moved, int oldCopiesKept});

/// Keeps import/download writes and directory switches from overlapping.
class BookDirectoryMigration {
  int _fileOperations = 0;
  bool _moving = false;

  Future<T> withFiles<T>(Future<T> Function() operation) async {
    if (_moving) {
      throw const BookDirectoryMigrationException('正在迁移书籍，请稍后再试');
    }
    _fileOperations++;
    try {
      return await operation();
    } finally {
      _fileOperations--;
    }
  }

  Future<BookDirectoryMove> move({
    required BookFileStorage previous,
    required String selectedPath,
    required Iterable<String> Function() localBookPaths,
    required void Function(String newPath, Map<String, String> files) commit,
  }) async {
    if (_moving || _fileOperations > 0) {
      throw const BookDirectoryMigrationException('请等待导入或下载结束后再切换目录');
    }
    _moving = true;
    final created = <File>[];
    var committed = false;
    try {
      final newPath = await BookFileStorage.validateSelection(selectedPath);
      final old = await previous.directory();
      final oldExists = await old.exists();
      if (!oldExists && previous.customPath != null) {
        throw const BookDirectoryMigrationException('旧目录不可访问，未切换存储位置');
      }
      final oldPath = oldExists
          ? await old.resolveSymbolicLinks()
          : p.normalize(old.absolute.path);
      if (p.equals(oldPath, newPath)) {
        commit(newPath, const {});
        committed = true;
        return (moved: 0, oldCopiesKept: 0);
      }

      final sources = <String, String>{};
      final aliases = <String, String>{};
      for (final path in localBookPaths()) {
        if (!p.isAbsolute(path) ||
            !(p.equals(p.dirname(path), old.path) ||
                p.equals(p.dirname(path), oldPath))) {
          continue;
        }
        final source = p.join(oldPath, p.basename(path));
        aliases[path] = sources.putIfAbsent(
          p.canonicalize(source),
          () => source,
        );
      }

      if (oldExists) {
        final exportName = RegExp(
          r'-download-[0-9a-f]{24}\.txt$',
          caseSensitive: false,
        );
        await for (final entity in Directory(
          oldPath,
        ).list(followLinks: false)) {
          if (entity is File && exportName.hasMatch(p.basename(entity.path))) {
            sources.putIfAbsent(p.canonicalize(entity.path), () => entity.path);
          }
        }
      }

      final copies = <String, ({File target, Digest digest})>{};
      for (final path in sources.values) {
        if (await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw BookDirectoryMigrationException(
            '旧目录中的「${p.basename(path)}」无法访问，未切换存储位置',
          );
        }
        final source = File(path);
        copies[path] = await _copyWithDigest(source, newPath, created);
      }
      // Verify the written target matches the inline copy digest; source
      // deletion below re-checks source digest before unlinking.
      for (final entry in copies.entries) {
        if (await _digest(entry.value.target) != entry.value.digest) {
          throw const BookDirectoryMigrationException('文件在迁移时发生变化，未切换存储位置');
        }
      }
      commit(newPath, {
        for (final link in aliases.entries)
          link.key: copies[link.value]!.target.path,
      });
      committed = true;
      var kept = 0;
      // Remove old copies only after the DB transaction commits. A cleanup
      // failure leaves a harmless extra copy, not an invalid DB reference.
      for (final entry in copies.entries) {
        final source = File(entry.key);
        try {
          if (await FileSystemEntity.type(source.path, followLinks: false) !=
                  FileSystemEntityType.file ||
              await _digest(source) != entry.value.digest) {
            kept++;
            continue;
          }
          await source.delete();
        } on FileSystemException {
          kept++;
        }
      }
      return (moved: copies.length, oldCopiesKept: kept);
    } finally {
      if (!committed) {
        for (final file in created.reversed) {
          try {
            await file.delete();
          } on FileSystemException {
            // Preserve the old files and database even if cleanup is denied.
          }
        }
      }
      _moving = false;
    }
  }

  Future<({File target, Digest digest})> _copyWithDigest(
    File source,
    String directory,
    List<File> created,
  ) async {
    final name = p.basename(source.path);
    final split = RegExp(
      r'(-download-[0-9a-f]{24}\.txt)$',
      caseSensitive: false,
    ).firstMatch(name);
    final tail = split?.group(0) ?? p.extension(name);
    final stem = name.substring(0, name.length - tail.length);
    for (var suffix = 0; ; suffix++) {
      final target = File(
        p.join(directory, suffix == 0 ? name : '$stem (${suffix + 1})$tail'),
      );
      final kind = await FileSystemEntity.type(target.path, followLinks: false);
      if (kind == FileSystemEntityType.file) {
        final srcDigest = await _digest(source);
        if (await _digest(target) == srcDigest) {
          return (target: target, digest: srcDigest);
        }
        continue;
      }
      if (kind != FileSystemEntityType.notFound) continue;
      await target.create(exclusive: true);
      created.add(target);
      final digestCompleter = Completer<Digest>();
      final digestSink = sha256.startChunkedConversion(
        _SingleDigestSink(digestCompleter),
      );
      final sink = target.openWrite();
      try {
        await for (final chunk in source.openRead()) {
          digestSink.add(chunk);
          sink.add(chunk);
        }
        digestSink.close();
        await sink.flush();
      } finally {
        await sink.close();
      }
      final computed = await digestCompleter.future;
      return (target: target, digest: computed);
    }
  }

  Future<Digest> _digest(File file) => sha256.bind(file.openRead()).first;
}

class _SingleDigestSink implements Sink<Digest> {
  _SingleDigestSink(this._completer);
  final Completer<Digest> _completer;

  @override
  void add(Digest data) {
    if (!_completer.isCompleted) _completer.complete(data);
  }

  @override
  void close() {}
}
