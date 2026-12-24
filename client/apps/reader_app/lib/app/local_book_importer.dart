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
    final sourcePath = picked.path;
    if (sourcePath != null && sourcePath.isNotEmpty) {
      return _importFilePath(sourcePath, fileName: picked.name);
    }
    if (picked.bytes != null) {
      return importBytes(picked.bytes!, fileName: picked.name);
    }
    throw StateError('无法读取所选文件内容 (${picked.name})');
  }

  Future<Book> _importFilePath(
    String sourcePath, {
    required String fileName,
  }) async {
    final ext = _validateExtension(fileName);
    final (:docsDir, :imageOutputDir) = await _prepareImageOutputDir(ext);

    final parsed = await _parseFileOffMainIsolate(
      _parserFacade,
      sourcePath,
      fileName: fileName,
      imageOutputDir: imageOutputDir,
    );

    final savedFile = await (_storage ?? BookFileStorage()).saveStream(
      name: fileName,
      id: parsed.book.id,
      chunks: File(sourcePath).openRead(),
    );
    return _persistImportedBook(
      parsed: parsed,
      savedFile: savedFile,
      docsDir: docsDir,
      imageOutputDir: imageOutputDir,
    );
  }

  Future<Book> importBytes(Uint8List bytes, {required String fileName}) async {
    final ext = _validateExtension(fileName);
    final (:docsDir, :imageOutputDir) = await _prepareImageOutputDir(ext);

    final parsed = await _parseBytesOffMainIsolate(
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
    return _persistImportedBook(
      parsed: parsed,
      savedFile: savedFile,
      docsDir: docsDir,
      imageOutputDir: imageOutputDir,
    );
  }

  static String _validateExtension(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    if (ext != '.txt' && ext != '.epub') {
      throw UnsupportedError('仅支持导入 TXT 或 EPUB 文件 ($fileName)');
    }
    return ext;
  }

  static Future<({Directory? docsDir, String? imageOutputDir})>
  _prepareImageOutputDir(String ext) async {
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
    return (docsDir: docsDir, imageOutputDir: imageOutputDir);
  }

  Future<Book> _persistImportedBook({
    required ParsedBook parsed,
    required File savedFile,
    required Directory? docsDir,
    required String? imageOutputDir,
    bool replaceExistingProgress = false,
  }) async {
    final destPath = savedFile.path;
    final existingBook = await _bookRepository.getBookById(parsed.book.id);
    final previousImageDirs = (docsDir != null && existingBook != null)
        ? await _findPreviousEpubImageDirs(
            existingBook: existingBook,
            docsDir: docsDir,
            excludeDir: imageOutputDir,
          )
        : const <String>{};

    var savedBook = parsed.book.copyWith(
      filePath: destPath,
      originUrl: destPath,
    );
    if (existingBook != null && !replaceExistingProgress) {
      savedBook = savedBook.copyWith(
        currentChapterIndex: existingBook.currentChapterIndex,
        currentChapterTitle: existingBook.currentChapterTitle,
        currentPageIndex: existingBook.currentPageIndex,
        progress: existingBook.progress,
        groupId: existingBook.groupId,
        readTimeMs: existingBook.readTimeMs,
      );
    }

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

    var bookUpserted = false;
    try {
      await _bookRepository.upsertBook(savedBook);
      bookUpserted = true;
      await _chapterRepository.replaceChapters(savedBook.id, chapters);
    } catch (_) {
      if (bookUpserted && existingBook == null) {
        try {
          await _bookRepository.removeBook(savedBook.id);
        } catch (_) {}
      }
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

    for (final oldDirPath in previousImageDirs) {
      try {
        final oldDir = Directory(oldDirPath);
        if (await oldDir.exists()) {
          await oldDir.delete(recursive: true);
        }
      } catch (_) {}
    }

    return savedBook;
  }

  Future<Set<String>> _findPreviousEpubImageDirs({
    required Book existingBook,
    required Directory docsDir,
    required String? excludeDir,
  }) async {
    if (existingBook.mediaType != BookMediaType.epub) {
      return const <String>{};
    }
    final imagesRoot = p.canonicalize(p.join(docsDir.path, 'epub_images'));
    final excluded = excludeDir == null ? null : p.canonicalize(excludeDir);
    final dirs = <String>{};

    void recordCandidate(String? path) {
      if (path == null || path.isEmpty) {
        return;
      }
      final canonical = p.canonicalize(path);
      if (!p.isWithin(imagesRoot, canonical)) {
        return;
      }
      final relative = p.relative(canonical, from: imagesRoot);
      final firstSegment = p.split(relative).first;
      if (firstSegment.isEmpty || firstSegment == '.' || firstSegment == '..') {
        return;
      }
      final bucket = p.canonicalize(p.join(imagesRoot, firstSegment));
      if (bucket != excluded) {
        dirs.add(bucket);
      }
    }

    recordCandidate(existingBook.coverUrl);
    if (dirs.isEmpty) {
      final firstChapter = await _chapterRepository.getChapter(
        existingBook.id,
        0,
      );
      final body = firstChapter?.content;
      if (body != null && body.isNotEmpty) {
        final match = RegExp(r'\[IMG:([^\]\r\n]+)\]').firstMatch(body);
        if (match != null) {
          recordCandidate(match.group(1)?.trim());
        }
      }
    }
    return dirs;
  }

  // Keep only the parser and serializable inputs in the closure; the importer
  // itself owns repositories and must stay on the UI isolate.
  static Future<ParsedBook> _parseFileOffMainIsolate(
    LocalBookParserFacade parser,
    String filePath, {
    required String fileName,
    String? imageOutputDir,
  }) => Isolate.run(
    () {
      if (parser.txtParser.canParse(fileName)) {
        return parser.txtParser.parse(filePath, runInline: true);
      }
      return parser.parseFile(filePath, imageOutputDir: imageOutputDir);
    },
    debugName: 'local-book-parser',
  );

  static Future<ParsedBook> _parseBytesOffMainIsolate(
    LocalBookParserFacade parser,
    Uint8List bytes, {
    required String fileName,
    String? imageOutputDir,
  }) => Isolate.run(
    () {
      if (parser.txtParser.canParse(fileName)) {
        return parser.txtParser.parseBytes(
          bytes,
          fileName: fileName,
          runInline: true,
        );
      }
      return parser.parseBytes(
        bytes,
        fileName: fileName,
        imageOutputDir: imageOutputDir,
      );
    },
    debugName: 'local-book-parser',
  );
}
