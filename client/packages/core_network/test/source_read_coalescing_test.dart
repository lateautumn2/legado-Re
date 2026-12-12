import 'dart:async';
import 'dart:io';

import 'package:core_network/core_network.dart';
import 'package:test/test.dart';

void main() {
  test('a continuously streaming source read has a total timeout', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final writing = Completer<void>();
    final stop = Completer<void>();
    addTearDown(() {
      if (!stop.isCompleted) stop.complete();
    });
    server.listen((request) async {
      request.response.bufferOutput = false;
      try {
        while (!stop.isCompleted) {
          request.response.write('still streaming\n');
          await request.response.flush();
          if (!writing.isCompleted) writing.complete();
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      } on IOException {
        // Cancellation closes the underlying request.
      } finally {
        await request.response.close().catchError((Object _) {});
      }
    });

    final client = DioHttpClient();
    final response = client.send(
      NetworkRequest(
        url: 'http://127.0.0.1:${server.port}/source',
        timeout: const Duration(milliseconds: 180),
        coalescingScope: 'slow-source',
      ),
    );
    await expectLater(response, throwsA(isA<TimeoutException>()));
    expect(writing.isCompleted, isTrue);
    stop.complete();
  });
  test(
    'coalesces only concurrent GET reads with matching effective session and scope',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}/read';
      final firstArrived = Completer<void>();
      final secondArrived = Completer<void>();
      final release = Completer<void>();
      final received = <(String, String?)>[];
      server.listen((request) async {
        received.add((
          request.method,
          request.headers.value(HttpHeaders.cookieHeader),
        ));
        if (received.length == 1) firstArrived.complete();
        if (received.length == 2) secondArrived.complete();
        await release.future;
        request.response.write(
          request.headers.value(HttpHeaders.cookieHeader) ?? 'plain',
        );
        await request.response.close();
      });

      final cookies = InMemoryCookieStore();
      final client = DioHttpClient(cookieStore: cookies);
      final uri = Uri.parse(url);
      await cookies.saveCookies(uri, {'session': 'first'});
      final first = client.send(
        NetworkRequest(url: url, coalescingScope: 'source-A|var1'),
      );
      await firstArrived.future;
      final same = client.send(
        NetworkRequest(url: url, coalescingScope: 'source-A|var1'),
      );
      await Future<void>.delayed(
        Duration.zero,
      ); // complete the same cookie snapshot
      await cookies.saveCookies(uri, {'session': 'second'});
      final freshSession = client.send(
        NetworkRequest(url: url, coalescingScope: 'source-A|var1'),
      );
      await secondArrived.future;
      expect(received, [('GET', 'session=first'), ('GET', 'session=second')]);
      release.complete();
      expect((await first).body, 'session=first');
      expect((await same).body, 'session=first');
      expect((await freshSession).body, 'session=second');

      await Future.wait([
        client.send(NetworkRequest(url: url, coalescingScope: 'source-A|var1')),
        client.send(NetworkRequest(url: url, coalescingScope: 'source-A|var2')),
        client.send(NetworkRequest(url: url, coalescingScope: 'source-B|var1')),
      ]);
      expect(
        received.length,
        5,
        reason: 'no response cache and no cross-source/variable reuse',
      );

      await Future.wait([
        client.send(
          NetworkRequest(
            url: url,
            method: 'POST',
            body: 'x=1',
            coalescingScope: 'source-A|var1',
          ),
        ),
        client.send(
          NetworkRequest(
            url: url,
            method: 'POST',
            body: 'x=1',
            coalescingScope: 'source-A|var1',
          ),
        ),
      ]);
      expect(received.where((entry) => entry.$1 == 'POST'), hasLength(2));
    },
  );
}
