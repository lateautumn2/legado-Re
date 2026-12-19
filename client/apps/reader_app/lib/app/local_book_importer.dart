import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:book_parser/book_parser.dart';
import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/book_file_storage.dart';

class LocalBookImporter {
  const LocalBookImporter({
    required BookRepository bookRepository,
    required ChapterRepository chapterRepository,
    BookFileStorage? storage,
    LocalBookParserFacade parserFacade = const LocalBookParserFacade(),
  }) : _bookRepository = bookRepository,
       _chapterRepository = chapterRepository,
       _parserFacade = parserFacade,
       _storage = storage;

  final BookRepository _bookRepository;
  final ChapterRepository _chapterRepository;
  final LocalBookParserFacade _parserFacade;
  final BookFileStorage? _storage;

  Future<Book?> pickAndImport({Future<void> Function()? onSelected}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['txt', 'epub'],
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final picked = result.files.first;
    await onSelected?.call();
    return _importPickedFile(picked);
  }

  Future<({List<Book> imported, List<String> errors})> pickAndImportMultiple({
    Future<void> Function(int count)? onSelected,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowMultiple: true,
      allowedExtensions: const <String>['txt', 'epub'],
    );
    if (result == null || result.files.isEmpty) {
      return (imported: const <Book>[], errors: const <String>[]);
    }
    await onSelected?.call(result.files.length);
    final imported = <Book>[];
    final errors = <String>[];
    for (final picked in result.files) {
      try {
        imported.add(await _importPickedFile(picked));
      } catch (error) {
        errors.add('${picked.name}: $error');
      }
    }
    return (imported: imported, errors: errors);
  }

  Future<Book> _importPickedFile(PlatformFile picked) async {
    final Uint8List bytes;
    if (picked.path != null && picked.path!.isNotEmpty) {
      bytes = await File(picked.path!).readAsBytes();
    } else if (picked.bytes != null) {
      bytes = picked.bytes!;
    } else {
      throw StateError('无法读取所选文件内容 (${picked.name})');
    }

    return importBytes(bytes, fileName: picked.name);
  }

  Future<Book> importBytes(Uint8List bytes, {required String fileName}) async {
    final ext = p.extension(fileName).toLowerCase();
    if (ext != '.txt' && ext != '.epub') {
      throw UnsupportedError('仅支持导入 TXT 或 EPUB 文件 ($fileName)');
    }

    Directory? docsDir;
    String? imageOutputDir;
    try {
      docsDir = await getApplicationDocumentsDirectory();
      if (ext == '.epub') {
        imageOutputDir = p.join(
          docsDir.path,
          'epub_images',
          '${DateTime.now().microsecondsSinceEpoch}',
        );
      }
    } catch (_) {
      docsDir = null;
    }

    final parsed = await _parseOffMainIsolate(
      _parserFacade,
      bytes,
      fileName: fileName,
      imageOutputDir: imageOutputDir,
    );

    final savedFile = await (_storage ?? BookFileStorage()).save(
      name: fileName,
      id: parsed.book.id,
      bytes: bytes,
    );
    final destPath = savedFile.path;

    final savedBook = parsed.book.copyWith(
      filePath: destPath,
      originUrl: destPath,
    );
    final chapters = parsed.chapters
        .map(
          (chapter) => BookChapter(
            id: '${savedBook.id}:${chapter.index}',
            bookId: savedBook.id,
            index: chapter.index,
            title: chapter.title,
            url: 'local://${savedBook.id}/${chapter.index}',
            startOffset: chapter.startOffset,
            endOffset: chapter.endOffset,
            content: chapter.content,
          ),
        )
        .toList(growable: false);

    try {
      await _bookRepository.upsertBook(savedBook);
      await _chapterRepository.replaceChapters(savedBook.id, chapters);
      return savedBook;
    } catch (_) {
      try {
        if (await savedFile.exists()) {
          await savedFile.delete();
        }
      } catch (_) {}
      if (imageOutputDir != null) {
        try {
          final imgDir = Directory(imageOutputDir);
          if (await imgDir.exists()) {
            await imgDir.delete(recursive: true);
          }
        } catch (_) {}
      }
      rethrow;
    }
  }

  // Keep only the parser and serializable inputs in the closure; the importer
  // itself owns repositories and must stay on the UI isolate.
  static Future<ParsedBook> _parseOffMainIsolate(
    LocalBookParserFacade parser,
    Uint8List bytes, {
    required String fileName,
    String? imageOutputDir,
  }) => Isolate.run(
    () => parser.parseBytes(
      bytes,
      fileName: fileName,
      imageOutputDir: imageOutputDir,
    ),
    debugName: 'local-book-parser',
  );
}
