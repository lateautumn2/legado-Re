import 'dart:convert';

enum AiRole {
  system,
  user,
  assistant,
  tool,
}

class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  final String id;
  final String name;
  final String argumentsJson;

  Map<String, Object?> decodeArguments() {
    final trimmed = argumentsJson.trim();
    if (trimmed.isEmpty) {
      return const <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final result = <String, Object?>{};
        for (final entry in decoded.entries) {
          if (entry.key is String) {
            result[entry.key as String] = entry.value;
          }
        }
        return result;
      }
    } catch (_) {
      // Fall back cleanly if model emitted malformed JSON arguments.
    }
    return const <String, Object?>{};
  }

  Map<String, Object?> toOpenAiJson() => <String, Object?>{
        'id': id,
        'type': 'function',
        'function': <String, Object?>{
          'name': name,
          'arguments': argumentsJson,
        },
      };
}

class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.toolCalls = const <AiToolCall>[],
    this.toolCallId,
    this.toolName,
    this.createdAtMs = 0,
  });

  final String id;
  final AiRole role;
  final String content;
  final List<AiToolCall> toolCalls;
  final String? toolCallId;
  final String? toolName;
  final int createdAtMs;

  AiChatMessage copyWith({
    String? content,
    List<AiToolCall>? toolCalls,
  }) {
    return AiChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      toolCalls: toolCalls ?? this.toolCalls,
      toolCallId: toolCallId,
      toolName: toolName,
      createdAtMs: createdAtMs,
    );
  }

  Map<String, Object?> toOpenAiJson() {
    switch (role) {
      case AiRole.system:
        return <String, Object?>{
          'role': 'system',
          'content': content,
        };
      case AiRole.user:
        return <String, Object?>{
          'role': 'user',
          'content': content,
        };
      case AiRole.assistant:
        final map = <String, Object?>{
          'role': 'assistant',
          'content': content.isEmpty && toolCalls.isNotEmpty ? null : content,
        };
        if (toolCalls.isNotEmpty) {
          map['tool_calls'] = toolCalls
              .map((call) => call.toOpenAiJson())
              .toList(growable: false);
        }
        return map;
      case AiRole.tool:
        return <String, Object?>{
          'role': 'tool',
          if (toolCallId != null) 'tool_call_id': toolCallId,
          if (toolName != null) 'name': toolName,
          'content': content,
        };
    }
  }
}

class AiToolDefinition {
  const AiToolDefinition({
    required this.name,
    required this.description,
    required this.parametersSchema,
    required this.execute,
  });

  final String name;
  final String description;
  final Map<String, Object?> parametersSchema;
  final Future<String> Function(Map<String, Object?> arguments) execute;

  Map<String, Object?> toOpenAiToolJson() => <String, Object?>{
        'type': 'function',
        'function': <String, Object?>{
          'name': name,
          'description': description,
          'parameters': parametersSchema,
        },
      };
}

class AiStreamEvent {
  const AiStreamEvent({
    this.deltaText = '',
    this.toolCalls = const <AiToolCall>[],
    this.statusMessage,
    this.isDone = false,
    this.error,
  });

  final String deltaText;
  final List<AiToolCall> toolCalls;
  final String? statusMessage;
  final bool isDone;
  final String? error;
}
