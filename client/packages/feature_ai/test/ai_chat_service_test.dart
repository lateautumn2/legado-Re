import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:test/test.dart';

class _FakeHttpClient implements HttpClientPort {
  _FakeHttpClient(this.handler);

  final Future<NetworkResponse> Function(NetworkRequest request) handler;
  final List<NetworkRequest> recorded = <NetworkRequest>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    recorded.add(request);
    return handler(request);
  }
}

void main() {
  group('AiChatService', () {
    test('fetchModels parses and sorts OpenAI models response', () async {
      final client = _FakeHttpClient((request) async {
        expect(request.url, 'https://api.example.com/v1/models');
        expect(request.headers['Authorization'], 'Bearer sk-123');
        return const NetworkResponse(
          statusCode: 200,
          body: '{"data":[{"id":"gpt-4o"},{"id":"deepseek-chat"},{"id":"claude-3"}]}',
        );
      });

      final service = AiChatService(httpClient: client);
      final models = await service.fetchModels(
        baseUrl: 'https://api.example.com/v1/',
        apiKey: 'sk-123',
      );
      expect(models, <String>['claude-3', 'deepseek-chat', 'gpt-4o']);
    });

    test('streamChat parses SSE deltas and executes multi-round tool calls', () async {
      var round = 0;
      final client = _FakeHttpClient((request) async {
        round++;
        final bodyMap = jsonDecode(request.body as String) as Map;
        if (round == 1) {
          expect(bodyMap['tools'], isA<List<Object?>>());
          return const NetworkResponse(
            statusCode: 200,
            body: '''data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"lookup_shelf","arguments":"{\\"q\\":"}}]}}]}

data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\\"三体\\"}"}}]}}]}

data: [DONE]
''',
          );
        }

        final msgs = bodyMap['messages'] as List;
        final toolMsg = msgs.last as Map;
        expect(toolMsg['role'], 'tool');
        expect(toolMsg['tool_call_id'], 'call_1');
        expect(toolMsg['content'], contains('三体第3章'));

        return const NetworkResponse(
          statusCode: 200,
          body: '''data: {"choices":[{"delta":{"content":"你在书架里有"}}]}

data: {"choices":[{"delta":{"content":"《三体》第3章。"}}]}

data: [DONE]
''',
        );
      });

      final service = AiChatService(httpClient: client);
      final tool = AiToolDefinition(
        name: 'lookup_shelf',
        description: '查询书架',
        parametersSchema: const <String, Object?>{
          'type': 'object',
          'properties': <String, Object?>{},
        },
        execute: (args) async => '找到《${args['q']}》：三体第3章',
      );

      final text = StringBuffer();
      final statuses = <String>[];
      var sawDone = false;

      await for (final event in service.streamChat(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'sk-test',
        model: 'gpt-4o-mini',
        history: const <AiChatMessage>[
          AiChatMessage(id: 'u1', role: AiRole.user, content: '帮我查一下三体看到哪了'),
        ],
        tools: <AiToolDefinition>[tool],
      )) {
        text.write(event.deltaText);
        if (event.statusMessage != null) {
          statuses.add(event.statusMessage!);
        }
        if (event.isDone) {
          sawDone = true;
        }
      }

      expect(statuses, <String>['正在调用工具: lookup_shelf']);
      expect(text.toString(), '你在书架里有《三体》第3章。');
      expect(sawDone, isTrue);
      expect(round, 2);
    });
  });

  group('AiMcpClient', () {
    test('initializes session, lists tools, and calls tool over Streamable HTTP', () async {
      final client = _FakeHttpClient((request) async {
        final rpc = jsonDecode(request.body as String) as Map;
        final method = rpc['method'] as String;
        if (method == 'initialize') {
          return const NetworkResponse(
            statusCode: 200,
            headers: <String, String>{'mcp-session-id': 'sess-42'},
            body: '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05"}}',
          );
        }
        if (method == 'tools/list') {
          expect(request.headers['mcp-session-id'], 'sess-42');
          return const NetworkResponse(
            statusCode: 200,
            body: 'event: message\ndata: {"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"search_wiki","description":"检索资料","inputSchema":{"type":"object","properties":{"term":{"type":"string"}}}}]}}\n\n',
          );
        }
        if (method == 'tools/call') {
          expect(request.headers['Authorization'], 'Bearer tok');
          final params = rpc['params'] as Map;
          expect(params['name'], 'search_wiki');
          return const NetworkResponse(
            statusCode: 200,
            body: '{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"MCP结果: 量子力学"}]}}',
          );
        }
        return const NetworkResponse(statusCode: 404, body: '{}');
      });

      final mcp = AiMcpClient(httpClient: client);
      const server = AiMcpServerConfig(
        id: 'srv-1',
        name: '百科MCP',
        endpoint: 'https://mcp.example.com/rpc',
        authHeader: 'Bearer tok',
      );

      final tools = await mcp.listTools(server);
      expect(tools, hasLength(1));
      expect(tools.single.name, 'mcp_search_wiki');
      final output = await tools.single.execute(const <String, Object?>{'term': '物理'});
      expect(output, 'MCP结果: 量子力学');
    });

    test('streamChat falls back directly from filePart to inlineText on 500 schema error and remembers working mode', () async {
      var attempt = 0;
      final client = _FakeHttpClient((request) async {
        attempt++;
        final bodyMap = jsonDecode(request.body as String) as Map;
        final msgs = bodyMap['messages'] as List;
        final userMsg = msgs.last as Map;
        if (attempt == 1) {
          final contentList = userMsg['content'] as List;
          expect((contentList[0] as Map)['type'], 'text');
          expect((contentList[1] as Map)['type'], 'file');
          final fileObj = (contentList[1] as Map)['file'] as Map;
          expect(fileObj['filename'], 'chap.txt');
          expect(
            fileObj['file_data'],
            startsWith('data:text/plain;base64,'),
          );
          return const NetworkResponse(
            statusCode: 500,
            body: '{"error":{"message":"internal error converting file part"}}',
          );
        }
        expect(userMsg['content'], isA<String>());
        expect(userMsg['content'], contains('章节正文内容'));
        return const NetworkResponse(
          statusCode: 200,
          body: 'data: {"choices":[{"delta":{"content":"总结完成"}}]}\n\ndata: [DONE]\n',
        );
      });

      final service = AiChatService(httpClient: client);
      const attachmentMsg = AiChatMessage(
        id: 'u1',
        role: AiRole.user,
        content: '请总结',
        attachments: <AiTextAttachment>[
          AiTextAttachment(filename: 'chap.txt', content: '章节正文内容'),
        ],
      );
      final events = await service
          .streamChat(
            baseUrl: 'https://api.example.com/v1',
            apiKey: 'sk-test',
            model: 'test-model',
            systemPrompt: 'pure agent',
            history: const <AiChatMessage>[attachmentMsg],
          )
          .toList();

      expect(attempt, 2);
      expect(events.where((e) => e.deltaText == '总结完成'), hasLength(1));
      expect(events.last.isDone, isTrue);
      expect(events.any((e) => e.error != null), isFalse);

      // Next request to the same baseUrl+model goes straight to inlineText.
      final secondEvents = await service
          .streamChat(
            baseUrl: 'https://api.example.com/v1',
            apiKey: 'sk-test',
            model: 'test-model',
            systemPrompt: 'pure agent',
            history: const <AiChatMessage>[attachmentMsg],
          )
          .toList();
      expect(attempt, 3);
      expect(secondEvents.where((e) => e.deltaText == '总结完成'), hasLength(1));
    });
  });
}
