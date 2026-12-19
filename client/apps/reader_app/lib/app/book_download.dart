import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:book_parser/book_parser.dart';
import 'package:core_domain/core_domain.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reader_app/app/book_file_storage.dart';

final bookDownloadServiceProvider = Provider((ref) => BookDownloadService());

typedef BookDownloadProgress = ({int completed, int total});

enum BookDownloadFormat { txt, epub }

class BookDownloadCancelled implements Exception {
  const BookDownloadCancelled();
}

class BookDownloadException implements Exception {
  const BookDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Writes UTF-8 fiction TXT or standards-compliant EPUB. No incomplete file
/// becomes visible at its final path, and a failed replacement never
/// deliberately removes the previous file.
class BookDownloadService {
  final _activeBooks = <String>{};

  static final RegExp _chapterPrefixPattern = RegExp(
    r'^第\s*[\d〇零一二三四五六七八九十百千万两]+\s*[章节回卷话部集篇]\s*',
  );
  static final RegExp _whitespacePattern = RegExp(r'\s+');

  Future<File> download({
    required Book book,
    required BookFileStorage storage,
    required Future<List<BookChapter>> Function() loadChapters,
    required Future<String> Function(BookChapter chapter) loadContent,
    required void Function(BookDownloadProgress progress) onProgress,
    required bool Function() isCancelled,
    bool selectedSubset = false,
    BookDownloadFormat format = BookDownloadFormat.txt,
    int concurrency = 1,
    int maxRetries = 0,
    String Function(String content)? transformContent,
    Uint8List? coverBytes,
  }) async {
    if (book.isLocal || book.mediaType != BookMediaType.text) {
      throw const BookDownloadException('目前只支持下载在线小说');
    }
    final key = sha256
        .convert(
          utf8.encode(jsonEncode([book.id, book.sourceUrl, book.bookUrl])),
        )
        .toString()
        .substring(0, 24);
    if (!_activeBooks.add(key)) {
      throw const BookDownloadException('这本书正在下载');
    }

    void checkCancelled() {
      if (isCancelled()) throw const BookDownloadCancelled();
    }

    final effectiveConcurrency = concurrency.clamp(1, 6);
    final effectiveRetries = maxRetries.clamp(0, 4);

    String formatHeader(BookChapter chapter, int orderIndex) {
      final title = chapter.title.replaceAll(_whitespacePattern, ' ').trim();
      final cleanTitle = title.replaceFirst(_chapterPrefixPattern, '');
      return '第${selectedSubset ? chapter.index + 1 : orderIndex + 1}章${cleanTitle.isEmpty ? '' : ' $cleanTitle'}';
    }

    Future<String> fetchWithRetry(BookChapter chapter, int index, int total) async {
      Object? lastError;
      for (var attempt = 0; attempt <= effectiveRetries; attempt++) {
        checkCancelled();
        try {
          var content = (await loadContent(chapter)).trim();
          if (transformContent != null && content.isNotEmpty) {
            content = transformContent(content).trim();
          }
          if (content.isEmpty) {
            throw const FormatException('空正文');
          }
          return content;
        } catch (error) {
          checkCancelled();
          lastError = error;
          if (attempt < effectiveRetries) {
            await Future<void>.delayed(
              Duration(milliseconds: 250 * (attempt + 1)),
            );
          }
        }
      }
      throw BookDownloadException(
        '第 ${index + 1}/$total 章「${chapter.title}」下载失败，未生成新文件 ($lastError)',
      );
    }

    Future<List<String>> fetchAllConcurrently(List<BookChapter> chapters) async {
      final total = chapters.length;
      final results = List<String>.filled(total, '');
      var nextIndex = 0;
      var completed = 0;
      Object? firstError;

      Future<void> worker() async {
        while (firstError == null) {
          if (isCancelled()) {
            firstError ??= const BookDownloadCancelled();
            return;
          }
          final i = nextIndex++;
          if (i >= total) return;
          try {
            final content = await fetchWithRetry(chapters[i], i, total);
            results[i] = content;
            completed++;
            if (!isCancelled()) {
              onProgress((completed: completed, total: total));
            }
          } catch (error) {
            firstError ??= error;
            return;
          }
        }
      }

      final workers = effectiveConcurrency < total
          ? effectiveConcurrency
          : total;
      await Future.wait(List.generate(workers, (_) => worker()));
      checkCancelled();
      if (firstError != null) {
        throw firstError!;
      }
      return results;
    }

    try {
      checkCancelled();
      final List<BookChapter> chapters;
      try {
        chapters = [
          for (final chapter in await loadChapters())
            if (!chapter.isVolume) chapter,
        ]..sort((a, b) => a.index.compareTo(b.index));
      } catch (_) {
        checkCancelled();
        throw const BookDownloadException('获取目录失败，请刷新目录后重试');
      }
      checkCancelled();
      if (chapters.isEmpty) {
        throw const BookDownloadException('目录中没有可下载的章节');
      }

      final total = chapters.length;
      onProgress((completed: 0, total: total));

      // Different sets can be downloaded independently without overwriting
      // either the full-book export or a previous selection.
      final fileKey = selectedSubset
          ? sha256
                .convert(
                  utf8.encode(
                    jsonEncode([
                      key,
                      format.name,
                      for (final chapter in chapters)
                        [chapter.index, chapter.id, chapter.url],
                    ]),
                  ),
                )
                .toString()
                .substring(0, 24)
          : format == BookDownloadFormat.txt
              ? key
              : '$key-epub';
      final suffix = selectedSubset ? '（选 $total 章）' : '';
      final ext = format == BookDownloadFormat.epub ? 'epub' : 'txt';

      if (format == BookDownloadFormat.epub) {
        final bodies = await fetchAllConcurrently(chapters);
        checkCancelled();
        final epubBytes = const EpubExporter().export(
          book: book,
          chapters: [
            for (var i = 0; i < total; i++)
              (title: formatHeader(chapters[i], i), content: bodies[i]),
          ],
          coverBytes: coverBytes,
        );
        return await storage.saveStream(
          name: '${book.title}$suffix.$ext',
          id: 'download-$fileKey',
          chunks: Stream<List<int>>.value(epubBytes),
        );
      }

      if (effectiveConcurrency > 1) {
        final bodies = await fetchAllConcurrently(chapters);
        checkCancelled();
        Stream<List<int>> encodeBuffered() async* {
          if (book.author.trim().isNotEmpty) {
            yield utf8.encode('${book.title}\n作者：${book.author}\n\n');
          }
          for (var i = 0; i < total; i++) {
            final header = formatHeader(chapters[i], i);
            yield utf8.encode('$header\n${bodies[i]}\n\n');
          }
        }

        return await storage.saveStream(
          name: '${book.title}$suffix.$ext',
          id: 'download-$fileKey',
          chunks: encodeBuffered(),
        );
      }

      Stream<List<int>> encodeChapters() async* {
        if (book.author.trim().isNotEmpty) {
          yield utf8.encode('${book.title}\n作者：${book.author}\n\n');
        }

        for (var i = 0; i < total; i++) {
          checkCancelled();
          final chapter = chapters[i];
          final content = await fetchWithRetry(chapter, i, total);
          checkCancelled();
          final header = formatHeader(chapter, i);
          yield utf8.encode('$header\n$content\n\n');
          checkCancelled();
          onProgress((completed: i + 1, total: total));
        }
      }

      return await storage.saveStream(
        name: '${book.title}$suffix.$ext',
        id: 'download-$fileKey',
        chunks: encodeChapters(),
      );
    } finally {
      _activeBooks.remove(key);
    }
  }
}
