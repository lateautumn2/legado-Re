import 'dart:async';
import 'dart:convert';

import 'package:core_network/core_network.dart';
import 'package:dio/dio.dart';
import 'package:feature_ai/src/ai_models.dart';

class AiChatService {
  AiChatService({
    required HttpClientPort httpClient,
    Dio? streamDio,
  })  : _httpClient = httpClient,
        _streamDio = streamDio;

  factory AiChatService.streaming({required HttpClientPort httpClient}) =>
      AiChatService(httpClient: httpClient, streamDio: Dio());

  final HttpClientPort _httpClient;
  final Dio? _streamDio;

  String normalizeBaseUrl(String raw) {
    var clean = raw.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.endsWith('/chat/completions')) {
      clean = clean.substring(0, clean.length - '/chat/completions'.length);
    }
    return clean;
  }

  Future<List<String>> fetchModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    final base = normalizeBaseUrl(baseUrl);
    if (base.isEmpty) {
      throw ArgumentError('请先填写 Base URL');
    }
    final response = await _httpClient.send(
      NetworkRequest(
        url: '$base/models',
        method: 'GET',
        headers: _buildHeaders(apiKey),
        timeout: const Duration(seconds: 20),
      ),
    );
    if (!response.isSuccessful) {
      throw StateError('获取模型列表失败 (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      return const <String>[];
    }
    final rawData = decoded['data'];
    if (rawData is! List) {
      return const <String>[];
    }
    final models = <String>[];
    for (final item in rawData) {
      if (item is Map && item['id'] is String) {
        final id = (item['id'] as String).trim();
        if (id.isNotEmpty) {
          models.add(id);
        }
      }
    }
    models.sort();
    return models;
  }

  Stream<AiStreamEvent> streamChat({
    required String baseUrl,
    required String apiKey,
    required String model,
    required List<AiChatMessage> history,
    String? systemPrompt,
    List<AiToolDefinition> tools = const <AiToolDefinition>[],
    int maxToolRounds = 5,
  }) async* {
    final base = normalizeBaseUrl(baseUrl);
    if (base.isEmpty) {
      yield const AiStreamEvent(
        error: '请先在设置中填写 OpenAI 兼容 Base URL',
        isDone: true,
      );
      return;
    }

    final conversation = <AiChatMessage>[
      if (systemPrompt != null && systemPrompt.trim().isNotEmpty)
        AiChatMessage(
          id: 'sys',
          role: AiRole.system,
          content: systemPrompt.trim(),
        ),
      ...history.where((m) => m.role != AiRole.system),
    ];

    for (var round = 0; round < maxToolRounds; round++) {
      final assistantBuffer = StringBuffer();
      final pendingCalls = <int, _ToolCallAccumulator>{};

      final requestPayload = <String, Object?>{
        'model': model.trim().isEmpty ? 'gpt-4o-mini' : model.trim(),
        'messages': conversation
            .map((m) => m.toOpenAiJson())
            .toList(growable: false),
        'stream': true,
        if (tools.isNotEmpty)
          'tools': tools
              .map((tool) => tool.toOpenAiToolJson())
              .toList(growable: false),
      };

      try {
        await for (final chunk in _performCompletionRound(
          url: '$base/chat/completions',
          apiKey: apiKey,
          payload: requestPayload,
        )) {
          final parsed = _parseSseOrJsonPayload(chunk);
          if (parsed == null) {
            continue;
          }
          if (parsed.deltaText.isNotEmpty) {
            assistantBuffer.write(parsed.deltaText);
            yield AiStreamEvent(deltaText: parsed.deltaText);
          }
          for (final partialCall in parsed.toolCallDeltas) {
            final acc = pendingCalls.putIfAbsent(
              partialCall.index,
              () => _ToolCallAccumulator(),
            );
            acc.merge(
              id: partialCall.id,
              name: partialCall.name,
              argumentsPart: partialCall.argumentsPart,
            );
          }
        }
      } catch (error) {
        yield AiStreamEvent(error: '$error', isDone: true);
        return;
      }

      if (pendingCalls.isEmpty) {
        yield const AiStreamEvent(isDone: true);
        return;
      }

      final sortedKeys = pendingCalls.keys.toList()..sort();
      final resolvedCalls = sortedKeys
          .map((idx) => pendingCalls[idx]!.build('call_$idx'))
          .where((call) => call.name.isNotEmpty)
          .toList(growable: false);

      if (resolvedCalls.isEmpty) {
        yield const AiStreamEvent(isDone: true);
        return;
      }

      conversation.add(
        AiChatMessage(
          id: 'assistant_round_$round',
          role: AiRole.assistant,
          content: assistantBuffer.toString(),
          toolCalls: resolvedCalls,
        ),
      );

      for (final call in resolvedCalls) {
        yield AiStreamEvent(
          toolCalls: <AiToolCall>[call],
          statusMessage: '正在调用工具: ${call.name}',
        );
        final tool = _findTool(tools, call.name);
        String toolOutput;
        if (tool == null) {
          toolOutput = '错误: 未注册工具 "${call.name}"';
        } else {
          try {
            toolOutput = await tool.execute(call.decodeArguments());
          } catch (error) {
            toolOutput = '工具 "${call.name}" 执行失败: $error';
          }
        }
        conversation.add(
          AiChatMessage(
            id: 'tool_${call.id}_$round',
            role: AiRole.tool,
            toolCallId: call.id,
            toolName: call.name,
            content: toolOutput,
          ),
        );
      }
    }

    yield const AiStreamEvent(
      deltaText: '\n\n(已达到最大工具调用轮数上限)',
      isDone: true,
    );
  }

  Stream<String> _performCompletionRound({
    required String url,
    required String apiKey,
    required Map<String, Object?> payload,
  }) async* {
    final dio = _streamDio;
    final encoded = jsonEncode(payload);
    final headers = _buildHeaders(apiKey);

    if (dio != null) {
      final response = await dio.post<ResponseBody>(
        url,
        data: encoded,
        options: Options(
          headers: <String, String>{
            ...headers,
            'Accept': 'text/event-stream, application/json',
          },
          responseType: ResponseType.stream,
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 120),
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      final status = response.statusCode ?? 500;
      final body = response.data;
      if (body == null) {
        throw StateError('AI 接口返回空响应 ($status)');
      }
      if (status < 200 || status >= 300) {
        final rawError = await utf8.decoder.bind(body.stream).join();
        throw StateError('AI 接口错误 ($status): $rawError');
      }

      final lineBuffer = StringBuffer();
      await for (final chunk in utf8.decoder.bind(body.stream)) {
        lineBuffer.write(chunk);
        final current = lineBuffer.toString();
        final lines = current.split('\n');
        lineBuffer
          ..clear()
          ..write(lines.last);
        for (var i = 0; i < lines.length - 1; i++) {
          final line = lines[i].trim();
          if (line.isNotEmpty) {
            yield line;
          }
        }
      }
      final tail = lineBuffer.toString().trim();
      if (tail.isNotEmpty) {
        yield tail;
      }
      return;
    }

    final response = await _httpClient.send(
      NetworkRequest(
        url: url,
        method: 'POST',
        headers: headers,
        body: encoded,
        timeout: const Duration(seconds: 90),
      ),
    );
    if (!response.isSuccessful) {
      throw StateError('AI 接口错误 (${response.statusCode}): ${response.body}');
    }
    final trimmed = response.body.trim();
    if (trimmed.startsWith('{')) {
      yield trimmed;
      return;
    }
    for (final rawLine in trimmed.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isNotEmpty) {
        yield line;
      }
    }
  }

  _ParsedChunk? _parseSseOrJsonPayload(String rawLine) {
    var payloadStr = rawLine.trim();
    if (payloadStr.isEmpty || payloadStr.startsWith(':')) {
      return null;
    }
    if (payloadStr.startsWith('data:')) {
      payloadStr = payloadStr.substring(5).trim();
    }
    if (payloadStr.isEmpty || payloadStr == '[DONE]') {
      return null;
    }
    if (!payloadStr.startsWith('{')) {
      return null;
    }
    try {
      final decoded = jsonDecode(payloadStr);
      if (decoded is! Map) {
        return null;
      }
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) {
        return null;
      }
      final first = choices.first;
      if (first is! Map) {
        return null;
      }
      final deltaOrMessage = (first['delta'] is Map)
          ? first['delta'] as Map
          : (first['message'] is Map ? first['message'] as Map : null);
      if (deltaOrMessage == null) {
        return null;
      }

      final text = deltaOrMessage['content']?.toString() ?? '';
      final toolCallDeltas = <_ToolCallDelta>[];
      final rawCalls = deltaOrMessage['tool_calls'];
      if (rawCalls is List) {
        for (var i = 0; i < rawCalls.length; i++) {
          final item = rawCalls[i];
          if (item is! Map) {
            continue;
          }
          final idx = (item['index'] as num?)?.toInt() ?? i;
          final fn = item['function'] is Map ? item['function'] as Map : null;
          toolCallDeltas.add(
            _ToolCallDelta(
              index: idx,
              id: item['id']?.toString(),
              name: fn?['name']?.toString(),
              argumentsPart: fn?['arguments']?.toString(),
            ),
          );
        }
      }
      return _ParsedChunk(
        deltaText: text,
        toolCallDeltas: toolCallDeltas,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _buildHeaders(String apiKey) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isNotEmpty) {
      headers['Authorization'] = 'Bearer $trimmedKey';
    }
    return headers;
  }

  AiToolDefinition? _findTool(List<AiToolDefinition> tools, String name) {
    for (final tool in tools) {
      if (tool.name == name) {
        return tool;
      }
    }
    return null;
  }
}

class _ToolCallDelta {
  const _ToolCallDelta({
    required this.index,
    this.id,
    this.name,
    this.argumentsPart,
  });

  final int index;
  final String? id;
  final String? name;
  final String? argumentsPart;
}

class _ParsedChunk {
  const _ParsedChunk({
    required this.deltaText,
    required this.toolCallDeltas,
  });

  final String deltaText;
  final List<_ToolCallDelta> toolCallDeltas;
}

class _ToolCallAccumulator {
  String id = '';
  String name = '';
  final StringBuffer arguments = StringBuffer();

  void merge({String? id, String? name, String? argumentsPart}) {
    if (id != null && id.isNotEmpty) {
      this.id = id;
    }
    if (name != null && name.isNotEmpty) {
      this.name = name;
    }
    if (argumentsPart != null && argumentsPart.isNotEmpty) {
      arguments.write(argumentsPart);
    }
  }

  AiToolCall build(String fallbackId) {
    return AiToolCall(
      id: id.isEmpty ? fallbackId : id,
      name: name,
      argumentsJson: arguments.toString(),
    );
  }
}
