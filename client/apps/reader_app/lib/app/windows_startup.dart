import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the brand only while real Windows startup work is outstanding.
class WindowsStartup extends StatelessWidget {
  const WindowsStartup({super.key, required this.application});

  final Future<Widget> application;

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
    future: application,
    builder: (context, snapshot) {
      if (snapshot.hasData) return snapshot.requireData;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        darkTheme: AppTheme.build(ThemePreset.inkDark, AccentPreset.slateTeal),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ReadingReLogo(size: 160),
                  const SizedBox(height: 14),
                  Text('阅读 Re', style: Theme.of(context).textTheme.titleLarge),
                  if (snapshot.hasError) ...[
                    const SizedBox(height: 12),
                    const Text('初始化失败，请关闭应用后重试。'),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
