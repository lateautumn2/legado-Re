import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/router.dart';

class LegadoApp extends ConsumerWidget {
  const LegadoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(goRouterProvider);

    return MaterialApp.router(
      title: '阅读 Legado',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(
        settings.themePreset,
        settings.accentPreset,
        platformBrightness: Brightness.light,
      ),
      darkTheme: AppTheme.build(
        settings.themePreset,
        settings.accentPreset,
        platformBrightness: Brightness.dark,
      ),
      routerConfig: router,
    );
  }
}
