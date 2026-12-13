import 'dart:convert';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reader_app/app/book_file_storage.dart';

final bookDownloadServiceProvider = Provider((ref) => BookDownloadService());

typedef BookDownloadProgress = ({int completed, int total});

class BookDownloadCancelled implements Exception {
  const BookDownloadCancelled();
}

class BookDownloadException implements Exception {
  const BookDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Writes UTF-8 fiction TXT. No incomplete file becomes visible at its final
/// path, and a failed replacement never deliberately removes the previous file.
class BookDownloadService {
  final _activeBooks = <String>{};

  Future<File> download({
    required Book book,
    required BookFileStorage storage,
    required Future<List<BookChapter>> Function() loadChapters,
    required Future<String> Function(BookChapter chapter) loadContent,
    required void Function(BookDownloadProgress progress) onProgress,
    required bool Function() isCancelled,
    bool selectedSubset = false,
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

      Stream<List<int>> encodeChapters() async* {
        if (book.author.trim().isNotEmpty) {
          yield utf8.encode('${book.title}\n作者：${book.author}\n\n');
        }

        for (var i = 0; i < total; i++) {
          checkCancelled();
          final chapter = chapters[i];
          final String content;
          try {
            content = (await loadContent(chapter)).trim();
            if (content.isEmpty) throw const FormatException('空正文');
          } catch (_) {
            checkCancelled();
            throw BookDownloadException(
              '第 ${i + 1}/$total 章「${chapter.title}」下载失败，未生成新文件',
            );
          }
          checkCancelled();
          final title = chapter.title.replaceAll(RegExp(r'\s+'), ' ').trim();
          final cleanTitle = title.replaceFirst(
            RegExp(r'^第\s*[\d〇零一二三四五六七八九十百千万两]+\s*[章节回卷话部集篇]\s*'),
            '',
          );
          final header =
              '第${selectedSubset ? chapter.index + 1 : i + 1}章${cleanTitle.isEmpty ? '' : ' $cleanTitle'}';
          yield utf8.encode('$header\n$content\n\n');
          checkCancelled();
          onProgress((completed: i + 1, total: total));
        }
      }

      // Different sets can be downloaded independently without overwriting
      // either the full-book export or a previous selection.
      final fileKey = selectedSubset
          ? sha256
                .convert(
                  utf8.encode(
                    jsonEncode([
                      key,
                      for (final chapter in chapters)
                        [chapter.index, chapter.id, chapter.url],
                    ]),
                  ),
                )
                .toString()
                .substring(0, 24)
          : key;
      final suffix = selectedSubset ? '（选 $total 章）' : '';
      return await storage.saveStream(
        name: '${book.title}$suffix.txt',
        id: 'download-$fileKey',
        chunks: encodeChapters(),
      );
    } finally {
      _activeBooks.remove(key);
    }
  }
}
