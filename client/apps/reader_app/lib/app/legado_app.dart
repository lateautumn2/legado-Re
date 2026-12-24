import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/router.dart';

class LegadoApp extends ConsumerStatefulWidget {
  const LegadoApp({super.key});

  @override
  ConsumerState<LegadoApp> createState() => _LegadoAppState();
}

class _LegadoAppState extends ConsumerState<LegadoApp> {
  late final AppLifecycleListener _lifecycle;
  Future<void>? _suspendedSync;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () {
        if (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) {
          unawaited(_syncAtSuspend());
        }
      },
      onResume: () => _suspendedSync = null,
      onExitRequested: () async {
        await _syncAtSuspend().timeout(
          const Duration(seconds: 8),
          onTimeout: () {},
        );
        return AppExitResponse.exit;
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(startupWebDavSyncProvider.future));
    });
    final settings = ref.read(appSettingsProvider);
    ref.read(bookCoverCacheProvider).setUnifiedCoverConfig(
          path: settings.activeUnifiedCoverPath,
          applyToUnadded: settings.unifiedCoverApplyToUnadded,
          notify: false,
        );
  }

  Future<void> _syncAtSuspend() => _suspendedSync ??= _uploadOnClose();

  Future<void> _uploadOnClose() async {
    final settings = ref.read(appSettingsProvider);
    final sync = settings.webDavSync;
    if (settings.webDavUrl.trim().isEmpty ||
        !sync.hasSelectedContent ||
        !sync.syncOnClose) {
      return;
    }
    try {
      final repo = ref.read(webDavSyncRepositoryProvider);
      await repo.pushToRemote();
    } catch (_) {
      // Never block opening or closing, and never log credentials or payloads.
      debugPrint('Legado: automatic WebDAV sync failed.');
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeCfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          s.themePreset,
          s.accentPreset,
          s.activeAccentRgb,
          s.appStyle,
        ),
      ),
    );
    final router = ref.watch(goRouterProvider);
    final coverCache = ref.watch(bookCoverCacheProvider);
    ref.listen<(String?, bool)>(
      appSettingsProvider.select(
        (s) => (s.activeUnifiedCoverPath, s.unifiedCoverApplyToUnadded),
      ),
      (_, next) => coverCache.setUnifiedCoverConfig(
        path: next.$1,
        applyToUnadded: next.$2,
      ),
    );

    final reduceMotion = AppMotion.reduced(context);
    return MaterialApp.router(
      title: '阅读 Re',
      debugShowCheckedModeBanner: false,
      // Instant underlying theme swap so ThemeRevealHost's expanding circular
      // wipe reveals crisp final colors without double crossfading.
      themeAnimationDuration: Duration.zero,
      theme: AppTheme.build(
        themeCfg.$1,
        themeCfg.$2,
        customAccentRgb: themeCfg.$3,
        appStyle: themeCfg.$4,
        platformBrightness: Brightness.light,
      ),
      darkTheme: AppTheme.build(
        themeCfg.$1,
        themeCfg.$2,
        customAccentRgb: themeCfg.$3,
        appStyle: themeCfg.$4,
        platformBrightness: Brightness.dark,
      ),
      routerConfig: router,
      builder: (context, child) {
        final theme = Theme.of(context);
        final tokens = theme.extension<AppTokens>();
        final overlayStyle = AppTheme.systemOverlayStyleFor(theme.brightness);
        // Key by resolved visual theme rather than raw ThemePreset so switching
        // between "follow system" and the matching preset (e.g. paperLight on a
        // light OS) does not sweep a phantom ring across an unchanged screen.
        final themeKey = (
          themeCfg.$4,
          theme.brightness,
          theme.scaffoldBackgroundColor.toARGB32(),
          theme.colorScheme.primary.toARGB32(),
          theme.colorScheme.surface.toARGB32(),
          theme.colorScheme.onSurface.toARGB32(),
          tokens?.canvasBg.toARGB32(),
          tokens?.cardSurface.toARGB32(),
          tokens?.cardSurfaceSubtle.toARGB32(),
          tokens?.accent.toARGB32(),
          tokens?.accentSoft.toARGB32(),
          tokens?.hairlineBorder.toARGB32(),
        );
        return ThemeRevealHost(
          themeKey: themeKey,
          ringColor: theme.colorScheme.primary,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: Theme(
              data: reduceMotion
                  ? theme.copyWith(
                      pageTransitionsTheme: AppTheme.reducedMotionTransitions,
                      splashFactory: NoSplash.splashFactory,
                    )
                  : theme,
              child: BookCoverImageScope(
                images: coverCache,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
