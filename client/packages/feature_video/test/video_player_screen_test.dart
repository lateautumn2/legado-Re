import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_video/feature_video.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const videoBook = Book(
    id: 'video-1',
    title: '测试视频',
    author: 'UP主',
    originUrl: 'https://video.example/1',
    mediaType: BookMediaType.video,
  );

  const chapters = <BookChapter>[
    BookChapter(
      id: 'v0',
      bookId: 'video-1',
      index: 0,
      title: '第1集',
      url: 'https://video.example/1/ep1',
    ),
  ];

  testWidgets(
    'P2-15: VideoPlayerScreen unlocks orientations on fullscreen exit and dispose',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final orientationCalls = <List<Object?>>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientationCalls.add((call.arguments as List<Object?>).toList());
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      var toggledShelf = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: VideoPlayerScreen(
            book: videoBook,
            chapters: chapters,
            loadVideoUrl: (_) async => null,
            onToggleShelf: () => toggledShelf = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter fullscreen via the fullscreen icon button.
      final fullscreenButton = find.byIcon(Icons.fullscreen_rounded);
      expect(fullscreenButton, findsOneWidget);
      await tester.tap(fullscreenButton);
      await tester.pumpAndSettle();

      expect(orientationCalls, isNotEmpty);
      expect(
        orientationCalls.last,
        contains('DeviceOrientation.landscapeLeft'),
      );

      // Dispose while fullscreen: must unlock orientations (empty list), NOT lock portrait.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      expect(orientationCalls.last, isEmpty);
      expect(toggledShelf, isFalse);
    },
  );
}
