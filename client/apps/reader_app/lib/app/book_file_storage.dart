import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The local book-file destination, shared by imports and future downloads.
class BookFileStorage {
  BookFileStorage({
    this.customPath,
    Future<Directory> Function()? documentsDirectory,
  }) : _documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory;

  final String? customPath;
  final Future<Directory> Function() _documentsDirectory;

  Future<Directory> directory() async {
    final custom = customPath;
    if (custom != null) return Directory(custom);
    final documents = await _documentsDirectory();
    return Directory(p.join(documents.path, 'books'));
  }

  /// Test actual write access, not just whether a file picker returns a path.
  /// Do not recreate a disappeared custom directory (e.g. an ejected disk).
  static Future<String> validateSelection(String path) async {
    if (!p.isAbsolute(path)) throw const FileSystemException('无效的目录');
    final folder = Directory(path);
    final resolved = await folder.resolveSymbolicLinks();
    final probe = await Directory(resolved).createTemp('.reading-re-check-');
    try {
      await File(p.join(probe.path, 'write')).writeAsBytes(const [0]);
    } finally {
      await probe.delete(recursive: true);
    }
    return resolved;
  }

  Future<File> save({
    required String name,
    required String id,
    required List<int> bytes,
  }) => saveStream(name: name, id: id, chunks: Stream.value(bytes));

  Future<File> saveStream({
    required String name,
    required String id,
    required Stream<List<int>> chunks,
  }) async {
    final folder = await directory();
    if (customPath == null) {
      await folder.create(recursive: true);
    } else if (!await folder.exists()) {
      throw const FileSystemException('书籍存储目录不可用，请到阅读设置重新选择');
    }

    final basename = p
        .basenameWithoutExtension(name)
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
        .replaceFirst(RegExp(r'[ .]+$'), '')
        .trimLeft();
    final visibleName = basename.isEmpty
        ? '书籍'
        : String.fromCharCodes(basename.runes.take(40));
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', '无效的书籍标识');
    }
    final extension = p.extension(name).toLowerCase();
    // The stable ID disambiguates books with the same original filename.
    final target = File(p.join(folder.path, '$visibleName-$id$extension'));
    try {
      final staging = await folder.createTemp('.reading-re-import-');
      try {
        final file = File(p.join(staging.path, 'book'));
        final output = await file.open(mode: FileMode.write);
        try {
          await for (final chunk in chunks) {
            await output.writeFrom(chunk);
          }
          await output.flush();
        } finally {
          await output.close();
        }
        return await file.rename(target.path);
      } finally {
        try {
          await staging.delete(recursive: true);
        } catch (_) {
          // Do not mask the primary write/rename error on Windows locked files.
        }
      }
    } on FileSystemException {
      if (customPath == null) rethrow;
      throw const FileSystemException('无法写入书籍存储目录，请到阅读设置重新选择');
    }
  }
}
