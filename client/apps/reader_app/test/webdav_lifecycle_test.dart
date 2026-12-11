import 'dart:ui' show AppExitResponse;

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

class _WebDavClient implements HttpClientPort {
  final methods = <String>[];
  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    methods.add(request.method);
    if (request.method == 'GET') {
      return const NetworkResponse(statusCode: 200, body: '{"version":2}');
    }
    return const NetworkResponse(statusCode: 201, body: '');
  }
}

void main() {
  testWidgets('launch downloads once and a cooperative close uploads once', (
    tester,
  ) async {
    final db = LegadoDatabase.openInMemory();
    addTearDown(db.dispose);
    final http = _WebDavClient();
    const settings = AppSettings(
      webDavUrl: 'https://dav.example',
      webDavSync: WebDavSyncSettings(syncOnOpen: true, syncOnClose: true),
    );
    final repo = WebDavSyncRepository(
      database: db,
      httpClient: http,
      readSettings: () => settings,
    );
    final container = ProviderContainer(overrides: [
      initialSettingsProvider.overrideWithValue(settings),
      webDavSyncRepositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const LegadoApp(),
    ));
    await tester.pumpAndSettle();
    await container.read(startupWebDavSyncProvider.future);
    await container.read(startupWebDavSyncProvider.future);
    expect(http.methods, ['GET']);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(http.methods, ['GET', 'GET', 'PUT']);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(http.methods, ['GET', 'GET', 'PUT']);
  });
}
