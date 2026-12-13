import 'package:feature_ai/src/ai_models.dart';

class AiConversation {
  const AiConversation({
    required this.id,
    required this.updatedAtMs,
    required this.messages,
  });

  final String id;
  final int updatedAtMs;
  final List<AiChatMessage> messages;

  String get title => messages
      .firstWhere((message) => message.role == AiRole.user)
      .content
      .replaceAll(RegExp(r'\s+'), ' ');

  Map<String, Object?> toJson() => {
    'id': id,
    'updatedAtMs': updatedAtMs,
    'messages': [
      for (final message in messages)
        {
          'id': message.id,
          'role': message.role.name,
          'content': message.content,
          'createdAtMs': message.createdAtMs,
        },
    ],
  };

  static AiConversation? fromJson(Object? json) {
    if (json is! Map ||
        json['id'] is! String ||
        json['updatedAtMs'] is! int ||
        json['messages'] is! List) {
      return null;
    }

    final messages = <AiChatMessage>[];
    for (final item in json['messages'] as List) {
      if (item is! Map || item['id'] is! String || item['content'] is! String) {
        continue;
      }
      final role = switch (item['role']) {
        'user' => AiRole.user,
        'assistant' => AiRole.assistant,
        _ => null,
      };
      if (role == null || (item['content'] as String).trim().isEmpty) continue;
      messages.add(
        AiChatMessage(
          id: item['id'] as String,
          role: role,
          content: item['content'] as String,
          createdAtMs: (item['createdAtMs'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    if (!messages.any((message) => message.role == AiRole.user)) return null;

    return AiConversation(
      id: json['id'] as String,
      updatedAtMs: json['updatedAtMs'] as int,
      messages: List.unmodifiable(messages),
    );
  }
}

abstract interface class AiConversationHistory {
  List<AiConversation> readAll();
  void write(AiConversation conversation);
  void delete(String id);
}

class InMemoryAiConversationHistory implements AiConversationHistory {
  final Map<String, AiConversation> _data = {};

  @override
  List<AiConversation> readAll() =>
      _data.values.toList()
        ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));

  @override
  void write(AiConversation conversation) {
    _data[conversation.id] = conversation;
  }

  @override
  void delete(String id) {
    _data.remove(id);
  }
}
