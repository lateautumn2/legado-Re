import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';

void main() {
  group('P1-1: InteractiveWebViewScreen.resolveCompletionState', () {
    test('returns false when user cancels with stale unchanged cf_clearance', () {
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: false,
          initialCfClearance: 'old-expired-token',
          currentCfClearance: 'old-expired-token',
        ),
        isFalse,
      );
    });

    test('returns true when cf_clearance changed to a new non-empty value', () {
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: false,
          initialCfClearance: 'old-expired-token',
          currentCfClearance: 'fresh-new-token',
        ),
        isTrue,
      );
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: false,
          initialCfClearance: null,
          currentCfClearance: 'fresh-new-token',
        ),
        isTrue,
      );
    });

    test('returns false when cancelled without cf_clearance', () {
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: false,
          initialCfClearance: null,
          currentCfClearance: null,
        ),
        isFalse,
      );
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: false,
          initialCfClearance: 'old-token',
          currentCfClearance: '',
        ),
        isFalse,
      );
    });

    test('returns true when explicitly marked completed', () {
      expect(
        InteractiveWebViewScreen.resolveCompletionState(
          markCompleted: true,
          initialCfClearance: 'same',
          currentCfClearance: 'same',
        ),
        isTrue,
      );
    });
  });

  test('P1-3: legadoJsRuntimeProvider persists cache and login info to app_kv', () async {
    final db = LegadoDatabase.openInMemory();
    addTearDown(db.dispose);

    const sourceA = BookSource(
      url: 'https://source-a.example',
      name: 'Source A',
    );
    const sourceB = BookSource(
      url: 'https://source-b.example',
      name: 'Source B',
    );

    final container1 = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    final runtime1 = container1.read(legadoJsRuntimeProvider);
    await runtime1.evaluateScript(
      script:
          'cache.put("token", "alpha"); source.putLoginInfo(JSON.stringify({user: "alice"}));',
      result: '',
      source: sourceA,
      baseUrl: sourceA.url,
    );
    await runtime1.evaluateScript(
      script: 'cache.put("token", "beta");',
      result: '',
      source: sourceB,
      baseUrl: sourceB.url,
    );
    container1.dispose();

    // New container simulating app restart reads persisted cache & login info from app_kv.
    final container2 = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container2.dispose);
    final runtime2 = container2.read(legadoJsRuntimeProvider);

    final tokenA = await runtime2.evaluateScript(
      script: 'cache.get("token")',
      result: '',
      source: sourceA,
      baseUrl: sourceA.url,
    );
    final tokenB = await runtime2.evaluateScript(
      script: 'cache.get("token")',
      result: '',
      source: sourceB,
      baseUrl: sourceB.url,
    );
    final loginA = await runtime2.evaluateScript(
      script: 'source.getLoginInfo()',
      result: '',
      source: sourceA,
      baseUrl: sourceA.url,
    );

    expect(tokenA, 'alpha');
    expect(tokenB, 'beta');
    expect(loginA, '{"user":"alice"}');
  });
}
