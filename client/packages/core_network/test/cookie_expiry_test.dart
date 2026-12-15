import 'dart:io';

import 'package:core_network/core_network.dart';
import 'package:test/test.dart';

void main() {
  test(
    'P2-14: DioHttpClient deletes expired and Max-Age<=0 cookies from CookieStorePort',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((HttpRequest req) {
        if (req.uri.path == '/login') {
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            'sid=active123; Path=/',
          );
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            'token=live456; Path=/',
          );
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            'keep=stay; Path=/',
          );
          req.response
            ..statusCode = 200
            ..write('logged-in');
        } else if (req.uri.path == '/logout') {
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            'sid=; Max-Age=0; Path=/',
          );
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            'token=deleted; Expires=Thu, 01-Jan-1970 00:00:00 GMT; Path=/',
          );
          req.response
            ..statusCode = 200
            ..write('logged-out');
        } else {
          req.response
            ..statusCode = 404
            ..write('not-found');
        }
        req.response.close();
      });

      final store = InMemoryCookieStore();
      final client = DioHttpClient(cookieStore: store);
      final base = 'http://127.0.0.1:${server.port}';

      await client.send(NetworkRequest(url: '$base/login'));
      final afterLogin = await store.loadCookies(Uri.parse(base));
      expect(afterLogin['sid'], 'active123');
      expect(afterLogin['token'], 'live456');
      expect(afterLogin['keep'], 'stay');

      await client.send(NetworkRequest(url: '$base/logout'));
      final afterLogout = await store.loadCookies(Uri.parse(base));
      expect(afterLogout.containsKey('sid'), isFalse);
      expect(afterLogout.containsKey('token'), isFalse);
      expect(afterLogout['keep'], 'stay');
    },
  );
}
