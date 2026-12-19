import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:reader_app/app/online_book_service.dart';

Future<List<AiToolDefinition>> buildAppAiTools({
  required BookRepository bookRepo,
  required ReadRecordRepository readRecordRepo,
  required BookSourceRepository sourceRepo,
  required OnlineBookService onlineService,
  required AiMcpClient mcpClient,
  required AppSettings settings,
}) async {
  final tools = <AiToolDefinition>[
    AiToolDefinition(
      name: 'list_bookshelf',
      description: '读取用户当前书架中的书籍列表、作者、阅读进度与当前章节。',
      parametersSchema: const <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{},
      },
      execute: (_) async {
        final books = await bookRepo.listBooks();
        if (books.isEmpty) {
          return '当前书架为空。';
        }
        final summary = books.take(30).map((b) {
          final pct = (b.progress * 100).toStringAsFixed(1);
          return <String, Object?>{
            'title': b.title,
            'author': b.author,
            'mediaType': b.mediaType.name,
            'progress': '$pct%',
            'currentChapter': b.currentChapterTitle,
            'source': b.originName,
          };
        }).toList(growable: false);
        return jsonEncode(summary);
      },
    ),
    AiToolDefinition(
      name: 'get_reading_stats',
      description: '查询用户累计阅读时长、书籍统计与近期每日阅读分钟数。',
      parametersSchema: const <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{},
      },
      execute: (_) async {
        final bookRecords = await readRecordRepo.listBookRecords();
        final dailyRecords = await readRecordRepo.listDailyRecords();
        final totalMs = bookRecords.fold<int>(
          0,
          (sum, item) => sum + item.readTimeMs,
        );
        return jsonEncode(<String, Object?>{
          'totalReadMinutes': (totalMs / 60000).round(),
          'trackedBookCount': bookRecords.length,
          'recentBooks': bookRecords
              .take(8)
              .map(
                (r) => <String, Object?>{
                  'title': r.bookTitle,
                  'minutes': (r.readTimeMs / 60000).round(),
                },
              )
              .toList(growable: false),
          'recentDays': dailyRecords
              .take(7)
              .map(
                (d) => <String, Object?>{
                  'date': d.date,
                  'minutes': (d.readTimeMs / 60000).round(),
                },
              )
              .toList(growable: false),
        });
      },
    ),
    AiToolDefinition(
      name: 'list_book_sources',
      description: '列出当前已导入并启用的 Legado 书源名称、分组及类型。',
      parametersSchema: const <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{},
      },
      execute: (_) async {
        final sources = await sourceRepo.listSources();
        final enabled = sources.where((s) => s.enabled).toList(growable: false);
        return jsonEncode(<String, Object?>{
          'total': sources.length,
          'enabled': enabled.length,
          'sources': enabled
              .take(30)
              .map(
                (s) => <String, Object?>{
                  'name': s.name,
                  'group': s.group,
                  'type': s.type.name,
                  'hasExplore': s.hasExplore,
                },
              )
              .toList(growable: false),
        });
      },
    ),
    AiToolDefinition(
      name: 'search_books_online',
      description: '使用当前启用的 Legado 书源按关键词在线搜书并返回匹配结果。',
      parametersSchema: const <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'keyword': <String, Object?>{
            'type': 'string',
            'description': '书名或作者关键词',
          },
        },
        'required': <String>['keyword'],
      },
      execute: (args) async {
        final keyword = (args['keyword']?.toString() ?? '').trim();
        if (keyword.isEmpty) {
          return '请提供有效的搜索关键词。';
        }
        final hits = await onlineService.searchAcrossEnabledSources(keyword);
        if (hits.isEmpty) {
          return '未搜索到与「$keyword」相关的书籍。';
        }
        final top = hits.take(8).map((agg) {
          final p = agg.primary;
          return <String, Object?>{
            'title': p.title,
            'author': p.author,
            'latestChapter': p.latestChapter,
            'sourceCount': agg.candidates.length,
            'primarySource': p.sourceName,
          };
        }).toList(growable: false);
        return jsonEncode(top);
      },
    ),
  ];

  final activeServers = settings.mcpServers
      .where((s) => s.enabled && s.endpoint.trim().isNotEmpty)
      .toList(growable: false);
  if (activeServers.isNotEmpty) {
    final results = await Future.wait(
      activeServers.map((server) async {
        try {
          return await mcpClient
              .listTools(server)
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          // Skip unreachable MCP servers without failing AI chat.
          return const <AiToolDefinition>[];
        }
      }),
    );
    for (final remoteTools in results) {
      tools.addAll(remoteTools);
    }
  }

  return tools;
}
