import 'dart:convert';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:feature_tts/src/tts_audio_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHttpClient implements HttpClientPort {
  _FakeHttpClient(this.handler);

  final Future<NetworkResponse> Function(NetworkRequest request) handler;
  final List<NetworkRequest> requests = <NetworkRequest>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) {
    requests.add(request);
    return handler(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReadAloudEdgeEngine', () {
    test('generateSecMsGec aligns 5-minute window and outputs v2 CS64-SHA256', () {
      final t1 = DateTime.utc(2026, 12, 14, 10, 0, 10);
      final t2 = DateTime.utc(2026, 12, 14, 10, 4, 59);
      final t3 = DateTime.utc(2026, 12, 14, 10, 5, 0);

      final g1 = ReadAloudEdgeEngine.generateSecMsGec(t1);
      final g2 = ReadAloudEdgeEngine.generateSecMsGec(t2);
      final g3 = ReadAloudEdgeEngine.generateSecMsGec(t3);

      expect(g1, matches(RegExp(r'^[0-9A-F]{16}-[0-9A-F]{64}$')));
      expect(g1, equals(g2));
      expect(g3, isNot(equals(g1)));
    });

    test('buildSsml escapes XML and formats rate percentage', () {
      final ssml = ReadAloudEdgeEngine.buildSsml(
        text: 'A & B <test>',
        voice: 'zh-CN-YunxiNeural',
        rate: 1.5,
        pitch: '+5Hz',
      );
      expect(ssml, contains("voice name='zh-CN-YunxiNeural'"));
      expect(ssml, contains("rate='+50%'"));
      expect(ssml, contains("pitch='+5Hz'"));
      expect(ssml, contains('A &amp; B &lt;test&gt;'));
    });

    test('extractAudioFromBinaryFrame extracts payload only for Path:audio', () {
      final header = utf8.encode('X-RequestId:abc\r\nPath:audio\r\n');
      final payload = <int>[1, 2, 3, 4, 5];
      final frame = <int>[
        (header.length >> 8) & 0xff,
        header.length & 0xff,
        ...header,
        ...payload,
      ];
      expect(
        ReadAloudEdgeEngine.extractAudioFromBinaryFrame(frame),
        orderedEquals(payload),
      );

      final nonAudioHeader = utf8.encode('Path:audio.metadata\r\n');
      final nonAudioFrame = <int>[
        0,
        nonAudioHeader.length,
        ...nonAudioHeader,
        9,
        9,
      ];
      expect(
        ReadAloudEdgeEngine.extractAudioFromBinaryFrame(nonAudioFrame),
        isEmpty,
      );
    });
  });

  group('MimoTtsEngine', () {
    test('builds chat/completions TTS request and decodes base64 audio', () async {
      final expectedBytes = Uint8List.fromList(<int>[0x49, 0x44, 0x33, 0x04]);
      final client = _FakeHttpClient((req) async {
        return NetworkResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'message': <String, Object?>{
                  'audio': <String, Object?>{
                    'data': base64Encode(expectedBytes),
                  },
                },
              },
            ],
          }),
        );
      });

      final engine = MimoTtsEngine(
        apiKey: 'sk-mimo-secret',
        model: 'mimo-v2.5-tts',
        voice: '冰糖',
        stylePrompt: '轻快自然',
        audioFormat: 'mp3',
        httpClient: client,
      );

      final audio = await engine.synthesize('你好世界');
      expect(audio, orderedEquals(expectedBytes));
      expect(client.requests, hasLength(1));
      final sent = client.requests.single;
      expect(sent.url, 'https://api.xiaomimimo.com/v1/chat/completions');
      expect(sent.method, 'POST');
      expect(sent.headers['Authorization'], 'Bearer sk-mimo-secret');
      final body = jsonDecode(sent.body as String) as Map<String, dynamic>;
      expect(body['model'], 'mimo-v2.5-tts');
      expect(body['audio'], <String, Object?>{
        'format': 'mp3',
        'voice': '冰糖',
      });
      final messages = body['messages'] as List<dynamic>;
      expect(messages, <Object?>[
        <String, String>{'role': 'user', 'content': '轻快自然'},
        <String, String>{'role': 'assistant', 'content': '你好世界'},
      ]);
    });

    test('rejects empty API key and surfaces API error', () async {
      final missingKey = MimoTtsEngine(apiKey: '');
      expect(() => missingKey.synthesize('测试'), throwsStateError);

      final client = _FakeHttpClient(
        (_) async => NetworkResponse(
          statusCode: 401,
          body: jsonEncode(<String, Object?>{
            'error': <String, Object?>{'message': 'Invalid API Key'},
          }),
        ),
      );
      final badKey = MimoTtsEngine(apiKey: 'bad', httpClient: client);
      await expectLater(
        () => badKey.synthesize('测试'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Invalid API Key'),
          ),
        ),
      );
    });
  });

  group('HttpTtsEngine & factory', () {
    test('preserves rawBytes in template mode and posts OpenAI audio/speech', () async {
      final mp3Bytes = <int>[0xFF, 0xFB, 0x90, 0x64, 0x00, 0x80];
      final client = _FakeHttpClient(
        (_) async => NetworkResponse(
          statusCode: 200,
          body: 'corrupted-utf8',
          rawBytes: mp3Bytes,
        ),
      );

      final templateEngine = HttpTtsEngine(
        urlTemplate: 'http://127.0.0.1:5000/tts?text={{speakText}}&spd={{speakSpeed}}',
        httpClient: client,
      );
      final rawOut = await templateEngine.synthesize('测试文本', rate: 1.5);
      expect(rawOut, orderedEquals(mp3Bytes));
      expect(client.requests.last.url, contains('spd=15'));

      final legadoPostEngine = HttpTtsEngine(
        urlTemplate:
            'https://tts.example.com/synth,{"method":"POST","headers":{"X-Token":"abc"},"body":{"text":"{{speakText}}","rate":"{{(speakSpeed - 10) * 5}}%"}}',
        httpClient: client,
      );
      await legadoPostEngine.synthesize('引号"测试', rate: 1.5);
      final legadoReq = client.requests.last;
      expect(legadoReq.url, 'https://tts.example.com/synth');
      expect(legadoReq.method, 'POST');
      expect(legadoReq.headers['X-Token'], 'abc');
      final legadoBody = jsonDecode(legadoReq.body as String) as Map<String, dynamic>;
      expect(legadoBody['text'], '引号"测试');
      expect(legadoBody['rate'], '25%');

      final legadoGetEncoded = HttpTtsEngine(
        urlTemplate:
            'https://tts.example.com/get?t={{java.encodeURI(speakText)}}&s={{speakSpeed}}',
        httpClient: client,
      );
      await legadoGetEncoded.synthesize('中文 测试', rate: 1.2);
      expect(
        client.requests.last.url,
        'https://tts.example.com/get?t=%E4%B8%AD%E6%96%87%20%E6%B5%8B%E8%AF%95&s=12',
      );

      final openAiEngine = createTtsEngine(
        const TtsSettings(
          engine: TtsEngineType.readAloud,
          readAloudMode: ReadAloudMode.openAiSpeech,
          openAiBaseUrl: 'http://192.168.1.50:8880/v1',
          openAiModel: 'kokoro',
          openAiVoice: 'zf_xiaoxiao',
        ),
        httpClient: client,
      ) as HttpTtsEngine;
      final openAiOut = await openAiEngine.synthesize('本地模型测试', rate: 1.2);
      expect(openAiOut, orderedEquals(mp3Bytes));
      final sent = client.requests.last;
      expect(sent.url, 'http://192.168.1.50:8880/v1/audio/speech');
      expect(sent.method, 'POST');
      final body = jsonDecode(sent.body as String) as Map<String, dynamic>;
      expect(body['model'], 'kokoro');
      expect(body['voice'], 'zf_xiaoxiao');
      expect(body['input'], '本地模型测试');
    });

    test('createTtsEngine maps all engine types', () {
      expect(
        createTtsEngine(const TtsSettings(engine: TtsEngineType.system)).kind,
        TtsEngineKind.systemTts,
      );
      expect(
        createTtsEngine(
          const TtsSettings(
            engine: TtsEngineType.readAloud,
            readAloudMode: ReadAloudMode.edgeWebSocket,
          ),
        ).kind,
        TtsEngineKind.readAloudEdge,
      );
      expect(
        createTtsEngine(
          const TtsSettings(
            engine: TtsEngineType.readAloud,
            readAloudMode: ReadAloudMode.httpTemplate,
          ),
        ).kind,
        TtsEngineKind.httpTts,
      );
      expect(
        createTtsEngine(const TtsSettings(engine: TtsEngineType.mimo)).kind,
        TtsEngineKind.mimoTts,
      );
    });

    test('skips blank, invisible, and punctuation-only text in synthesize and speak', () async {
      final client = _FakeHttpClient((_) async {
        fail('Should not send network request for unspeakable text');
      });

      final httpEngine = HttpTtsEngine(
        urlTemplate: 'http://127.0.0.1:5000/tts?text={{speakText}}',
        httpClient: client,
      );
      final mimoEngine = MimoTtsEngine(
        apiKey: 'sk-test',
        httpClient: client,
      );
      final edgeEngine = ReadAloudEdgeEngine(
        synthesizer: (_, _) async {
          fail('Should not synthesize unspeakable text');
        },
      );

      for (final raw in const <String>[
        '',
        '     \t\r\n   ',
        '\u3000\u00A0\u200B\u2800\u3164\uFEFF',
        '……  ——  ”  ！？',
      ]) {
        expect(hasSpeakableTtsText(raw), isFalse);
        expect(await httpEngine.synthesize(raw), isEmpty);
        expect(await mimoEngine.synthesize(raw), isEmpty);
        expect(await edgeEngine.synthesize(raw), isEmpty);

        var completed = false;
        httpEngine.setCompletionHandler(() => completed = true);
        await httpEngine.speak(raw);
        await Future<void>.delayed(Duration.zero);
        expect(completed, isTrue);
      }

      expect(
        normalizeTtsText('  果然如此！\u200B   \u3000   \u2800 '),
        '果然如此！',
      );
      expect(client.requests, isEmpty);
    });
  });
}
