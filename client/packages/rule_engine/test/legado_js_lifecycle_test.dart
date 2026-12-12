import 'package:js_interpreter/js_interpreter.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

void main() {
  test('source script releases its bridge on success and failure', () async {
    final runtime = LegadoJsRuntime();
    final previous = JSInterpreter.channelFunctionsRegistered.keys.toSet();
    for (var i = 0; i < 5; i++) {
      final output = await runtime.evaluateScript(
        script: 'result + " updated"',
        result: 'Title $i',
      );
      expect(output, 'Title $i updated');
      expect(JSInterpreter.channelFunctionsRegistered.keys.toSet(), previous);
    }
    await expectLater(
      runtime.evaluateScript(script: 'throw new Error("fixture")'),
      throwsA(isA<UnsupportedRuleException>()),
    );
    expect(JSInterpreter.channelFunctionsRegistered.keys.toSet(), previous);
  });
}
