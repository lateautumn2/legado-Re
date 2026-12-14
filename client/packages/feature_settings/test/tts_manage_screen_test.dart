import 'package:core_domain/core_domain.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'TtsManageScreen renders minimalist list, built-in role picker, edit preview & batch select',
    (tester) async {
      var settings = const TtsSettings();
      final spoken = <(TtsEngineType, ReadAloudMode, String)>[];

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return TtsManageScreen(
                settings: settings,
                onUpdateTtsSettings: (next) => setState(() => settings = next),
                onLoadSystemVoices: () async => const [
                  (name: 'zh-CN-local', locale: 'zh-CN'),
                ],
                onTestSpeak: (preview, sample) async {
                  spoken.add((preview.engine, preview.readAloudMode, sample));
                },
                onStopTestSpeak: () async {},
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default list displays 大声朗读-晓晓(女声) & 原生-系统语音 concisely.
      expect(find.text('大声朗读-晓晓(女声)'), findsOneWidget);
      expect(find.text('原生-系统语音'), findsOneWidget);
      expect(find.text('全选 (0/2)'), findsOneWidget);

      // Tapping row activates 大声朗读-晓晓(女声) directly.
      await tester.tap(find.text('大声朗读-晓晓(女声)'));
      await tester.pumpAndSettle();
      expect(settings.engine, TtsEngineType.readAloud);
      expect(settings.readAloudMode, ReadAloudMode.edgeWebSocket);
      expect(settings.edgeVoice, 'zh-CN-XiaoxiaoNeural');

      // Open 内置引擎 bottom sheet: confirm only 大声朗读/MiMo/原生 (no 本地/HTTP).
      await tester.tap(find.byTooltip('添加内置引擎'));
      await tester.pumpAndSettle();
      expect(find.text('内置引擎'), findsOneWidget);
      expect(find.text('本地 / HTTP 服务'), findsNothing);
      await tester.tap(find.text('大声朗读'));
      await tester.pumpAndSettle();
      expect(find.text('大声朗读 · 中文角色'), findsOneWidget);
      expect(find.text('可一键批量导入，剩余未添加：10 个'), findsOneWidget);
      expect(find.text('已添加'), findsOneWidget);

      await tester.tap(find.text('晓伊 (女声)'));
      await tester.pumpAndSettle();
      expect(
        settings.effectiveProfiles.any((p) => p.name == '大声朗读-晓伊(女声)'),
        isTrue,
      );

      // Close sheet and open edit sheet for 晓伊 to preview.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('大声朗读-晓伊(女声)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_outlined).last);
      await tester.pumpAndSettle();
      expect(find.text('编辑 TTS 引擎'), findsOneWidget);
      await tester.tap(find.text('试听'));
      await tester.pumpAndSettle();
      expect(spoken, hasLength(1));
      expect(spoken.single.$1, TtsEngineType.readAloud);
      expect(spoken.single.$2, ReadAloudMode.edgeWebSocket);

      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      // Batch selection toggle works cleanly.
      await tester.tap(find.text('全选 (0/3)'));
      await tester.pumpAndSettle();
      expect(find.text('全选 (3/3)'), findsOneWidget);

      // Import standard Legado online TTS JSON rule from top more menu.
      await tester.tap(find.byTooltip('更多选项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('导入在线 TTS 规则'));
      await tester.pumpAndSettle();
      expect(find.text('导入在线 TTS 规则'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        '[{"id": 1001, "name": "测试在线TTS", "url": "https://tts.example.com/speak?text={{java.encodeURI(speakText)}}", "contentType": "audio/mpeg"}]',
      );
      await tester.tap(find.text('解析并导入'));
      await tester.pumpAndSettle();
      expect(find.text('测试在线TTS'), findsOneWidget);
      expect(settings.engine, TtsEngineType.readAloud);
      expect(settings.readAloudMode, ReadAloudMode.httpTemplate);
      expect(settings.httpContentType, 'audio/mpeg');
    },
  );
}
