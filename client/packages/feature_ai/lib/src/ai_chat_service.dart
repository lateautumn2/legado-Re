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
  final Map<String, AiAttachmentWireMode> _preferredAttachmentModes =
      <String, AiAttachmentWireMode>{};

  static const int maxToolOutputChars = 12000;
  static const Utf8Decoder _safeUtf8Decoder = Utf8Decoder(allowMalformed: true);

  void dispose() {
    _streamDio?.close(force: true);
  }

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
    void Function(void Function() abort)? onAbortReady,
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

    final hasAttachments = conversation.any((m) => m.attachments.isNotEmpty);
    final targetKey = '$base|${model.trim()}';
    var attachmentMode =
        _preferredAttachmentModes[targetKey] ?? AiAttachmentWireMode.filePart;
    for (var round = 0; round < maxToolRounds; round++) {
      final assistantBuffer = StringBuffer();
      final pendingCalls = <int, _ToolCallAccumulator>{};
      var holdBuffer =
          hasAttachments && attachmentMode != AiAttachmentWireMode.inlineText;
      var retryNextAttachmentMode = false;

      final requestPayload = <String, Object?>{
        'model': model.trim().isEmpty ? 'gpt-4o-mini' : model.trim(),
        'messages': conversation
            .map((m) => m.toOpenAiJson(attachmentMode: attachmentMode))
            .toList(growable: false),
        'stream': true,
        if (tools.isNotEmpty)
          'tools': tools
              .map((tool) => tool.toOpenAiToolJson())
              .toList(growable: false),
      };

      String? finishReason;
      var sawValidEvent = false;
      final cancelToken = _streamDio != null ? CancelToken() : null;
      if (cancelToken != null && onAbortReady != null) {
        onAbortReady(() {
          if (!cancelToken.isCancelled) {
            cancelToken.cancel('cancelled_by_user');
          }
        });
      }
      try {
        await for (final chunk in _performCompletionRound(
          url: '$base/chat/completions',
          apiKey: apiKey,
          payload: requestPayload,
          cancelToken: cancelToken,
        )) {
          final parsed = _parseSseOrJsonPayload(chunk);
          if (parsed == null) {
            continue;
          }
          sawValidEvent = true;
          if (parsed.errorMessage != null) {
            final nextMode = _nextAttachmentFallbackMode(
              conversation,
              attachmentMode,
              parsed.errorMessage!,
            );
            if ((assistantBuffer.isEmpty || holdBuffer) && nextMode != null) {
              _preferredAttachmentModes[targetKey] = nextMode;
              attachmentMode = nextMode;
              retryNextAttachmentMode = true;
              round--;
              break;
            }
            if (holdBuffer && assistantBuffer.isNotEmpty) {
              yield AiStreamEvent(deltaText: assistantBuffer.toString());
              holdBuffer = false;
            }
            yield AiStreamEvent(error: parsed.errorMessage, isDone: true);
            return;
          }
          if (parsed.finishReason != null) {
            finishReason = parsed.finishReason;
          }
          if (parsed.deltaText.isNotEmpty) {
            assistantBuffer.write(parsed.deltaText);
            if (holdBuffer) {
              final snapshot = assistantBuffer.toString();
              if (snapshot.length > 200 &&
                  !_looksLikeAttachmentInability(snapshot, attachmentMode)) {
                yield AiStreamEvent(deltaText: snapshot);
                holdBuffer = false;
              }
            } else {
              yield AiStreamEvent(deltaText: parsed.deltaText);
            }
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
          if (holdBuffer && pendingCalls.isNotEmpty) {
            if (assistantBuffer.isNotEmpty) {
              yield AiStreamEvent(deltaText: assistantBuffer.toString());
            }
            holdBuffer = false;
          }
        }
      } catch (error) {
        if (error is DioException && CancelToken.isCancel(error)) {
          yield const AiStreamEvent(isDone: true);
          return;
        }
        final errorText = '$error';
        final nextMode = _nextAttachmentFallbackMode(
          conversation,
          attachmentMode,
          errorText,
        );
        if ((assistantBuffer.isEmpty || holdBuffer) && nextMode != null) {
          _preferredAttachmentModes[targetKey] = nextMode;
          attachmentMode = nextMode;
          round--;
          continue;
        }
        if (holdBuffer && assistantBuffer.isNotEmpty) {
          yield AiStreamEvent(deltaText: assistantBuffer.toString());
          holdBuffer = false;
        }
        yield AiStreamEvent(error: errorText, isDone: true);
        return;
      }

      if (retryNextAttachmentMode) {
        continue;
      }

      if (pendingCalls.isEmpty) {
        if (holdBuffer) {
          final collected = assistantBuffer.toString();
          if (collected.trim().isEmpty ||
              _looksLikeAttachmentInability(collected, attachmentMode)) {
            final nextMode = _nextAttachmentStep(attachmentMode);
            if (nextMode != null) {
              _preferredAttachmentModes[targetKey] = nextMode;
              attachmentMode = nextMode;
              round--;
              continue;
            }
          }
          if (collected.isNotEmpty) {
            yield AiStreamEvent(deltaText: collected);
          }
          holdBuffer = false;
        }
        if (assistantBuffer.isEmpty && finishReason != null) {
          final normalized = finishReason.toLowerCase();
          if (normalized.contains('filter') ||
              normalized.contains('safety') ||
              normalized.contains('prohibited') ||
              normalized.contains('block')) {
            yield AiStreamEvent(
              error: '上游模型触发内容安全策略拦截 ($finishReason)',
              isDone: true,
            );
            return;
          }
        }
        if (!sawValidEvent && assistantBuffer.isEmpty && finishReason == null) {
          yield const AiStreamEvent(
            error: '上游服务未返回有效的 OpenAI 流式或 JSON 响应，请检查 Base URL',
            isDone: true,
          );
          return;
        }
        yield const AiStreamEvent(isDone: true);
        return;
      }

      final sortedKeys = pendingCalls.keys.toList()..sort();
      final resolvedCalls = sortedKeys
          .map((idx) => pendingCalls[idx]!.build('call_$idx'))
          .where((call) => call.name.isNotEmpty)
          .toList(growable: false);

      if (resolvedCalls.isEmpty) {
        if (!sawValidEvent && assistantBuffer.isEmpty && finishReason == null) {
          yield const AiStreamEvent(
            error: '上游服务未返回有效的 OpenAI 流式或 JSON 响应，请检查 Base URL',
            isDone: true,
          );
          return;
        }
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
            if (toolOutput.length > maxToolOutputChars) {
              toolOutput =
                  '${toolOutput.substring(0, maxToolOutputChars)}\n...(工具输出过长已截断)';
            }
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
    CancelToken? cancelToken,
  }) async* {
    final dio = _streamDio;
    final encoded = jsonEncode(payload);
    final headers = _buildHeaders(apiKey);

    if (dio != null) {
      final response = await dio.post<ResponseBody>(
        url,
        data: encoded,
        cancelToken: cancelToken,
        options: Options(
          headers: <String, String>{
            ...headers,
            'Accept': 'text/event-stream, application/json',
          },
          responseType: ResponseType.stream,
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 120),
          validateStatus: (code) => code != null,
        ),
      );
      final status = response.statusCode ?? 500;
      final body = response.data;
      if (body == null) {
        throw StateError('AI 接口返回空响应 ($status)');
      }
      if (status < 200 || status >= 300) {
        final rawError = await _safeUtf8Decoder.bind(body.stream).join();
        throw StateError('AI 接口错误 ($status): $rawError');
      }

      final lineBuffer = StringBuffer();
      await for (final chunk in _safeUtf8Decoder.bind(body.stream)) {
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
      final rawError = decoded['error'];
      if (rawError != null) {
        final msg = rawError is Map
            ? (rawError['message']?.toString() ?? jsonEncode(rawError))
            : rawError.toString();
        return _ParsedChunk(
          deltaText: '',
          toolCallDeltas: const <_ToolCallDelta>[],
          errorMessage: 'AI 接口错误: $msg',
        );
      }
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) {
        return null;
      }
      final first = choices.first;
      if (first is! Map) {
        return null;
      }
      final finishReason = first['finish_reason']?.toString();
      final deltaOrMessage = (first['delta'] is Map)
          ? first['delta'] as Map
          : (first['message'] is Map ? first['message'] as Map : null);
      if (deltaOrMessage == null) {
        if (finishReason != null && finishReason.isNotEmpty) {
          return _ParsedChunk(
            deltaText: '',
            toolCallDeltas: const <_ToolCallDelta>[],
            finishReason: finishReason,
          );
        }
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
        finishReason: finishReason,
      );
    } catch (_) {
      return null;
    }
  }

  AiAttachmentWireMode? _nextAttachmentStep(AiAttachmentWireMode currentMode) {
    switch (currentMode) {
      case AiAttachmentWireMode.filePart:
        return AiAttachmentWireMode.inlineText;
      case AiAttachmentWireMode.inlineText:
        return null;
    }
  }

  bool _looksLikeAttachmentInability(
    String text,
    AiAttachmentWireMode currentMode,
  ) {
    if (currentMode != AiAttachmentWireMode.filePart) {
      return false;
    }
    final lower = text.toLowerCase();
    return lower.contains('[attachment text/plain]') ||
        lower.contains('无法在当前环境下读取本地附件') ||
        lower.contains('未包含具体的文本内容') ||
        lower.contains('无法读取附件');
  }

  AiAttachmentWireMode? _nextAttachmentFallbackMode(
    List<AiChatMessage> conversation,
    AiAttachmentWireMode currentMode,
    String errorText,
  ) {
    final next = _nextAttachmentStep(currentMode);
    if (next == null || !conversation.any((m) => m.attachments.isNotEmpty)) {
      return null;
    }
    final lower = errorText.toLowerCase();
    if (lower.contains('safety') ||
        lower.contains('prohibited') ||
        lower.contains('policy') ||
        lower.contains('filter') ||
        lower.contains('api key') ||
        lower.contains('unauthorized') ||
        lower.contains('authentication') ||
        lower.contains('model not found') ||
        lower.contains('does not exist') ||
        lower.contains('rate limit') ||
        lower.contains('quota') ||
        lower.contains('(401)') ||
        lower.contains('(403)') ||
        lower.contains('(404)') ||
        lower.contains('(429)')) {
      return null;
    }
    final looksLikeFormatOrServerSchemaError =
        lower.contains('file_data') ||
        lower.contains('file part') ||
        lower.contains('type: file') ||
        lower.contains('content part') ||
        lower.contains('multimodal') ||
        lower.contains('unsupported content') ||
        lower.contains('converting file') ||
        (lower.contains('file') &&
            (lower.contains('unsupported') ||
                lower.contains('invalid') ||
                lower.contains('unknown') ||
                lower.contains('error')));
    return looksLikeFormatOrServerSchemaError ? next : null;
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
    this.errorMessage,
    this.finishReason,
  });

  final String deltaText;
  final List<_ToolCallDelta> toolCallDeltas;
  final String? errorMessage;
  final String? finishReason;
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
