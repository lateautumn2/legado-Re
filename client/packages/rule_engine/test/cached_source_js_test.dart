import 'dart:async';

import 'package:js_interpreter/js_interpreter.dart';
import 'package:rule_engine/src/cached_source_js.dart';
import 'package:test/test.dart';

void main() {
  test('code is compiled once without sharing runtime state', () {
    final cache = SourceJsCompilationCache();
    const boot = 'globalThis.config = {runs: 0};';
    const run = 'config.runs += 1; [config.runs, chapter]';
    final first = CachedSourceJsEngine(cache: cache);
    final second = CachedSourceJsEngine(cache: cache);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    first.setGlobal('chapter', 3);
    second.setGlobal('chapter', 8);
    first.eval(boot);
    second.eval(boot);
    expect(first.evalToDart(run), [1, 3]);
    expect(first.evalToDart(run), [2, 3]);
    expect(second.evalToDart(run), [1, 8]);
    expect(cache.compilationCount, 2);
  });

  test(
    'pending async calls use the current VM bridge and get cleaned up',
    () async {
      final cache = SourceJsCompilationCache();
      final before = JSInterpreter.channelFunctionsRegistered.keys.toSet();
      final first = CachedSourceJsEngine(cache: cache);
      final second = CachedSourceJsEngine(cache: cache);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final release = Completer<void>();
      const code = "(async () => await sendMessageAsync('lookup', 42))()";
      first.onMessage('lookup', (args) async {
        await release.future;
        return 'first';
      });
      second.onMessage('lookup', (args) async => 'second');
      final firstResult = first.evalAsyncToDart(code);
      expect(await second.evalAsyncToDart(code), 'second');
      release.complete();
      expect(await firstResult, 'first');
      expect(cache.compilationCount, 1);
      first.dispose();
      second.dispose();
      expect(JSInterpreter.channelFunctionsRegistered.keys.toSet(), before);
    },
  );

  test('cache respects entry and source limits', () {
    final cache = SourceJsCompilationCache(maxEntries: 2, maxSourceUnits: 15);
    final engine = CachedSourceJsEngine(cache: cache);
    addTearDown(engine.dispose);
    engine.eval('1+1');
    engine.eval('2+2');
    engine.eval('1+1');
    engine.eval('3+3');
    expect(cache.length, 2);
    engine.eval('1+1');
    expect(cache.compilationCount, 3);
    engine.eval('2+2');
    expect(cache.compilationCount, 4);
    engine.eval('1 + 1 + 1 + 1 + 1 + 1');
    expect(cache.length, 2);
  });
}
