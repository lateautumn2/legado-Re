import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  test('old boolean wake settings migrate to system or always', () {
    expect(ReaderSettings.fromJson({}).screenWakeMode,
        ReaderScreenWakeMode.system);
    expect(ReaderSettings.fromJson({'keepScreenOn': false}).screenWakeMode,
        ReaderScreenWakeMode.system);
    expect(ReaderSettings.fromJson({'keepScreenOn': true}).screenWakeMode,
        ReaderScreenWakeMode.always);
    expect(
      ReaderSettings.fromJson({
        'keepScreenOn': true,
        'screenWakeMode': 'system',
      }).screenWakeMode,
      ReaderScreenWakeMode.system,
    );
  });

  test('every wake duration survives settings copies and JSON', () {
    for (final mode in ReaderScreenWakeMode.values) {
      final settings = const ReaderSettings().copyWith(screenWakeMode: mode);
      expect(ReaderSettings.fromJson(settings.toJson()), settings);
      expect(settings.copyWith(showProgress: false).screenWakeMode, mode);
    }
    expect(
      ReaderScreenWakeMode.values.map((mode) => mode.duration?.inMinutes),
      [null, 1, 2, 5, 10, null],
    );
  });
}
