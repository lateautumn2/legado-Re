import 'dart:io';
import 'dart:typed_data';

import 'package:book_parser/book_parser.dart';
import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalBookImporter {
  const LocalBookImporter({
    required BookRepository bookRepository,
    required ChapterRepository chapterRepository,
    LocalBookParserFacade parserFacade = const LocalBookParserFacade(),
  })  : _bookRepository = bookRepository,
        _chapterRepository = chapterRepository,
        _parserFacade = parserFacade;

  final BookRepository _bookRepository;
  final ChapterRepository _chapterRepository;
  final LocalBookParserFacade _parserFacade;

  Future<Book?> pickAndImport() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['txt', 'epub'],
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final picked = result.files.first;
    final fileName = picked.name;
    final ext = p.extension(fileName).toLowerCase();
    if (ext != '.txt' && ext != '.epub') {
      throw UnsupportedError('仅支持导入 TXT 或 EPUB 文件 ($fileName)');
    }

    final Uint8List bytes;
    if (picked.path != null && picked.path!.isNotEmpty) {
      bytes = await File(picked.path!).readAsBytes();
    } else if (picked.bytes != null) {
      bytes = picked.bytes!;
    } else {
      throw StateError('无法读取所选文件内容 ($fileName)');
    }

    Directory? docsDir;
    String? imageOutputDir;
    try {
      docsDir = await getApplicationDocumentsDirectory();
      if (ext == '.epub') {
        imageOutputDir = p.join(
          docsDir.path,
          'epub_images',
          '${DateTime.now().millisecondsSinceEpoch}',
        );
      }
    } catch (_) {
      docsDir = null;
    }

    final parsed = await _parserFacade.parseBytes(
      bytes,
      fileName: fileName,
      imageOutputDir: imageOutputDir,
    );

    final targetRoot = docsDir ?? Directory.systemTemp;
    final booksDir = Directory(p.join(targetRoot.path, 'books'));
    if (!booksDir.existsSync()) {
      await booksDir.create(recursive: true);
    }

    final destPath = p.join(booksDir.path, '${parsed.book.id}$ext');
    await File(destPath).writeAsBytes(bytes, flush: true);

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

    await _bookRepository.upsertBook(savedBook);
    await _chapterRepository.replaceChapters(savedBook.id, chapters);
    return savedBook;
  }
}
