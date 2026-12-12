// js_interpreter's public eval API recompiles every time. Localize the
// version-specific bytecode API calls here.
// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:js_interpreter/js_interpreter.dart';
import 'package:js_interpreter/src/bytecode/bytecode.dart'
    show FunctionBytecode;
import 'package:js_interpreter/src/bytecode/compiler.dart'
    show BytecodeCompiler;
import 'package:js_interpreter/src/bytecode/vm.dart' show BytecodeVM;
import 'package:js_interpreter/src/runtime/runtime_bootstrap.dart'
    show RuntimeBootstrap;

abstract interface class SourceJsEngine {
  void setGlobal(String name, dynamic value);
  dynamic getGlobal(String name);
  void onMessage(String channel, dynamic Function(dynamic) callback);
  JSValue eval(String code);
  dynamic evalToDart(String code);
  Future<dynamic> evalAsyncToDart(String code);
  void dispose();
}

final class StandardSourceJsEngine implements SourceJsEngine {
  final _engine = JSInterpreter();

  @override
  void setGlobal(String name, dynamic value) => _engine.setGlobal(name, value);
  @override
  dynamic getGlobal(String name) => _engine.getGlobal(name);
  @override
  void onMessage(String channel, dynamic Function(dynamic) callback) =>
      _engine.onMessage(channel, callback);
  @override
  JSValue eval(String code) => _engine.eval(code);
  @override
  dynamic evalToDart(String code) => _engine.evalToDart(code);
  @override
  Future<dynamic> evalAsyncToDart(String code) async =>
      await _engine.evalAsyncToDart(code);
  @override
  void dispose() {
    JSInterpreter.channelFunctionsRegistered
        .remove(_engine.getInterpreterInstanceId())
        ?.clear();
  }
}

typedef _Compiled = ({Program program, FunctionBytecode bytecode});

/// Globals, prototypes, and bridge callbacks are never stored in this cache.
final class SourceJsCompilationCache {
  SourceJsCompilationCache({
    this.maxEntries = 24,
    this.maxSourceUnits = 512 * 1024,
  }) : assert(maxEntries > 0),
       assert(maxSourceUnits > 0);

  final int maxEntries;
  final int maxSourceUnits;
  final _entries = <(String, bool), _Compiled>{};
  int _sourceUnits = 0;
  int _compilations = 0;

  int get compilationCount => _compilations;
  int get length => _entries.length;

  _Compiled _get(String code, bool allowAwait) {
    final key = (code, allowAwait);
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    final program = JSParser.parseString(code, allowTopLevelAwait: allowAwait);
    final bytecode = BytecodeCompiler().compile(program);
    _compilations++;
    final compiled = (program: program, bytecode: bytecode);
    if (code.length > maxSourceUnits) return compiled;
    while (_entries.length >= maxEntries ||
        _sourceUnits + code.length > maxSourceUnits) {
      final oldest = _entries.keys.first;
      _entries.remove(oldest);
      _sourceUnits -= oldest.$1.length;
    }
    _entries[key] = compiled;
    _sourceUnits += code.length;
    return compiled;
  }
}

final class CachedSourceJsEngine implements SourceJsEngine {
  CachedSourceJsEngine({required SourceJsCompilationCache cache})
    : _cache = cache,
      _id = 'compiled-source-' + (_nextId++).toString() {
    RuntimeBootstrap.populateGlobals(
      _vm.globals,
      getInterpreterInstanceId: () => _id,
    );
  }

  static int _nextId = 0;
  final String _id;
  final SourceJsCompilationCache _cache;
  final _vm = BytecodeVM();
  bool _disposed = false;

  @override
  void setGlobal(String name, dynamic value) {
    final jsValue = value is JSException
        ? value.toJSValue()
        : JSValueFactory.fromDart(value);
    _vm.globals[name] = jsValue;
    final global = _vm.globals['globalThis'];
    if (global is JSObject) global.setProperty(name, jsValue);
  }

  @override
  dynamic getGlobal(String name) =>
      (_vm.globals[name] ?? JSUndefined.instance).primitiveValue;

  @override
  void onMessage(String channel, dynamic Function(dynamic) callback) =>
      MessageSystem(_id).onMessage(channel, callback);

  @override
  JSValue eval(String code) => _execute(code, allowAwait: false);

  @override
  dynamic evalToDart(String code) {
    try {
      return _toDart(eval(code));
    } on JSObject catch (error) {
      throw (error.toMap()['stack'] ?? error.toString()) as Object;
    }
  }

  @override
  Future<dynamic> evalAsyncToDart(String code) async {
    try {
      return _toDart(await _evalAsync(code));
    } on JSObject catch (error) {
      throw (error.toMap()['stack'] ?? error.toString()) as Object;
    }
  }

  Future<JSValue> _evalAsync(String code) async {
    final result = _execute(code, allowAwait: true);
    _vm.runPendingTasks();
    if (result is! JSPromise) return result;
    if (result.state == PromiseState.fulfilled) {
      return result.value ?? JSUndefined.instance;
    }
    if (result.state == PromiseState.rejected) {
      throw result.reason ?? JSValueFactory.string('Promise rejected');
    }

    final callback = Completer<JSValue>();
    JSNativeFunction handler(bool rejecting) => JSNativeFunction(
      functionName: rejecting ? 'asyncReject' : 'asyncResolve',
      nativeImpl: (args) {
        final value = args.isEmpty ? JSUndefined.instance : args.first;
        if (!callback.isCompleted) {
          if (rejecting) {
            callback.completeError(value);
          } else {
            callback.complete(value);
          }
        }
        return JSUndefined.instance;
      },
    );
    final then = result.getProperty('then');
    if (then is JSFunction) {
      _vm.callFunction(then, [handler(false), handler(true)], result);
    }
    _vm.runPendingTasks();
    return callback.future;
  }

  JSValue _execute(String code, {required bool allowAwait}) {
    if (_disposed) throw StateError('JavaScript engine is closed');
    try {
      final compiled = _cache._get(code, allowAwait);
      // Declaration validation checks the current VM, even on cache hits.
      _vm.validateGlobalScriptDeclarations(compiled.program);
      return _vm.execute(compiled.bytecode);
    } on JSException catch (error) {
      final value = error.value;
      if (value is JSObject && value.hasInternalSlot('ExposeAsDartError')) {
        switch (value.getInternalSlot('HostErrorName')) {
          case 'TypeError':
            throw JSTypeError(error.message);
          case 'ReferenceError':
            throw JSReferenceError(error.message);
          case 'SyntaxError':
            throw JSSyntaxError(error.message);
          case 'RangeError':
            throw JSRangeError(error.message);
          case 'URIError':
            throw JSURIError(error.message);
        }
      }
      rethrow;
    } catch (error) {
      if (error is JSError || error is JSObject) rethrow;
      if (error.toString().contains('ParseError')) {
        throw JSSyntaxError(
          error.toString().replaceFirst('ParseError at', 'Unexpected token at'),
        );
      }
      if (error is Exception) rethrow;
      throw JSError('Evaluation error: $error');
    }
  }

  static dynamic _toDart(JSValue value) => switch (value) {
    JSBoolean v => v.toBoolean(),
    JSArray v => v.toList(),
    JSNumber v => v.toNumber(),
    JSString v => v.toString(),
    JSNull() || JSUndefined() => null,
    JSObject v => v.toMap(),
    _ => value.primitiveValue,
  };

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    JSInterpreter.channelFunctionsRegistered.remove(_id)?.clear();
  }
}
