import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_ai/src/ai_models.dart';

class AiMcpClient {
  AiMcpClient({required HttpClientPort httpClient})
      : _httpClient = httpClient;

  final HttpClientPort _httpClient;
  final Map<String, String> _sessionIds = <String, String>{};
  int _nextId = 1;

  Future<bool> initialize(AiMcpServerConfig server) async {
    final result = await _rpc(
      server: server,
      method: 'initialize',
      params: const <String, Object?>{
        'protocolVersion': '2024-11-05',
        'capabilities': <String, Object?>{},
        'clientInfo': <String, Object?>{
          'name': 'legado_flutter',
          'version': '0.1.0',
        },
      },
    );
    return result != null;
  }

  Future<List<AiToolDefinition>> listTools(AiMcpServerConfig server) async {
    if (!server.enabled || server.endpoint.trim().isEmpty) {
      return const <AiToolDefinition>[];
    }
    if (!_sessionIds.containsKey(server.id)) {
      await initialize(server);
    }
    final result = await _rpc(
      server: server,
      method: 'tools/list',
      params: const <String, Object?>{},
    );
    if (result == null) {
      return const <AiToolDefinition>[];
    }
    final rawTools = result['tools'];
    if (rawTools is! List) {
      return const <AiToolDefinition>[];
    }
    final tools = <AiToolDefinition>[];
    for (final item in rawTools) {
      if (item is! Map) {
        continue;
      }
      final name = item['name']?.toString().trim() ?? '';
      if (name.isEmpty) {
        continue;
      }
      final description =
          item['description']?.toString().trim() ?? 'MCP 工具 ($name)';
      final schema = _asStringKeyMap(item['inputSchema']) ??
          const <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{},
          };
      tools.add(
        AiToolDefinition(
          name: 'mcp_${_sanitizeToolName(name)}',
          description: '[MCP:${server.name}] $description',
          parametersSchema: schema,
          execute: (args) => callTool(server, name, args),
        ),
      );
    }
    return tools;
  }

  Future<String> callTool(
    AiMcpServerConfig server,
    String toolName,
    Map<String, Object?> arguments,
  ) async {
    if (!_sessionIds.containsKey(server.id)) {
      await initialize(server);
    }
    final result = await _rpc(
      server: server,
      method: 'tools/call',
      params: <String, Object?>{
        'name': toolName,
        'arguments': arguments,
      },
    );
    if (result == null) {
      return 'MCP 工具未返回有效结果。';
    }
    final content = result['content'];
    if (content is List) {
      final parts = <String>[];
      for (final block in content) {
        if (block is Map) {
          final text = block['text']?.toString();
          if (text != null && text.isNotEmpty) {
            parts.add(text);
          } else {
            parts.add(jsonEncode(block));
          }
        } else if (block != null) {
          parts.add(block.toString());
        }
      }
      if (parts.isNotEmpty) {
        return parts.join('\n');
      }
    }
    return jsonEncode(result);
  }

  Future<Map<String, Object?>?> _rpc({
    required AiMcpServerConfig server,
    required String method,
    required Map<String, Object?> params,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json, text/event-stream',
    };
    final auth = server.authHeader.trim();
    if (auth.isNotEmpty) {
      headers['Authorization'] = auth;
    }
    final sessionId = _sessionIds[server.id];
    if (sessionId != null && sessionId.isNotEmpty) {
      headers['mcp-session-id'] = sessionId;
    }

    final reqBody = jsonEncode(<String, Object?>{
      'jsonrpc': '2.0',
      'id': _nextId++,
      'method': method,
      'params': params,
    });

    final response = await _httpClient.send(
      NetworkRequest(
        url: server.endpoint.trim(),
        method: 'POST',
        headers: headers,
        body: reqBody,
        timeout: const Duration(seconds: 25),
      ),
    );

    final returnedSid = response.headers['mcp-session-id'];
    if (returnedSid != null && returnedSid.trim().isNotEmpty) {
      _sessionIds[server.id] = returnedSid.trim();
    }

    if (!response.isSuccessful) {
      throw StateError(
        'MCP 请求失败 (${response.statusCode}): ${response.body}',
      );
    }

    final payload = _extractJsonPayload(response.body);
    if (payload == null) {
      return null;
    }
    if (payload['error'] != null) {
      throw StateError('MCP 服务端错误: ${jsonEncode(payload['error'])}');
    }
    return _asStringKeyMap(payload['result']);
  }

  Map<String, Object?>? _extractJsonPayload(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        return decoded is Map ? _asStringKeyMap(decoded) : null;
      } catch (_) {
        return null;
      }
    }
    // Streamable HTTP SSE format: scan data lines.
    Map<String, Object?>? lastPayload;
    for (final line in trimmed.split(RegExp(r'\r?\n'))) {
      final clean = line.trim();
      if (!clean.startsWith('data:')) {
        continue;
      }
      final jsonStr = clean.substring(5).trim();
      if (jsonStr.isEmpty || jsonStr == '[DONE]') {
        continue;
      }
      try {
        final decoded = jsonDecode(jsonStr);
        final map = _asStringKeyMap(decoded);
        if (map != null) {
          lastPayload = map;
        }
      } catch (_) {
        // Skip partial/malformed SSE comment or ping.
      }
    }
    return lastPayload;
  }

  Map<String, Object?>? _asStringKeyMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key != null) {
        result[entry.key.toString()] = entry.value;
      }
    }
    return result;
  }

  String _sanitizeToolName(String raw) =>
      raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
