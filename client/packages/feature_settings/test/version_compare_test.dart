import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('P2-16: compareReleaseVersions prerelease precedence', () {
    test('prerelease sorts strictly older than stable release of same core', () {
      expect(
        compareReleaseVersions('3.26.121401-beta.1', '3.26.121401'),
        lessThan(0),
      );
      expect(
        compareReleaseVersions('3.26.121401', '3.26.121401-beta.1'),
        greaterThan(0),
      );
      expect(
        hasNewerReleaseVersion('3.26.121401-beta.1', '3.26.121401'),
        isTrue,
      );
      expect(
        hasNewerReleaseVersion('3.26.121401', '3.26.121401-beta.1'),
        isFalse,
      );
    });

    test('compares prerelease identifiers numerically and lexically', () {
      expect(
        compareReleaseVersions('3.26.121401-beta.1', '3.26.121401-beta.2'),
        lessThan(0),
      );
      expect(
        compareReleaseVersions('3.26.121401-beta.2', '3.26.121401-beta.10'),
        lessThan(0),
      );
      expect(
        compareReleaseVersions('3.26.121401-beta.10', '3.26.121401-rc.1'),
        lessThan(0),
      );
      expect(
        compareReleaseVersions('3.26.121401-rc.1', '3.26.121401-rc.1'),
        0,
      );
    });

    test('ignores build metadata after plus sign', () {
      expect(
        compareReleaseVersions('3.26.121401+26121401', '3.26.121401+99999999'),
        0,
      );
    });
  });
}
