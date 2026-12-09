import 'dart:convert';
import 'dart:io';

import 'package:core_network/core_network.dart';
import 'package:test/test.dart';

void main() {
  group('HostUserAgentStore & InMemoryCookieStore', () {
    test('isIpOrLocalhost guards IP/localhost domains against parent leakage', () async {
      expect(HostUserAgentStore.isIpOrLocalhost('127.0.0.1'), isTrue);
      expect(HostUserAgentStore.isIpOrLocalhost('localhost'), isTrue);
      expect(HostUserAgentStore.isIpOrLocalhost('::1'), isTrue);
      expect(HostUserAgentStore.isIpOrLocalhost('192.168.1.5'), isTrue);
      expect(HostUserAgentStore.isIpOrLocalhost('sub.example.com'), isFalse);

      final store = InMemoryCookieStore();
      await store.saveCookies(
        Uri.parse('http://127.0.0.1:8080/login'),
        const <String, String>{'cf_clearance': 'local-token'},
      );
      await store.saveCookies(
        Uri.parse('https://sub.example.com/a'),
        const <String, String>{'site': 'rootval'},
      );

      expect(
        await store.loadCookies(Uri.parse('http://127.0.0.1:8080/chap')),
        const <String, String>{'cf_clearance': 'local-token'},
      );
      // Localhost/IP cookies must not leak onto unrelated public domains.
      expect(
        await store.loadCookies(Uri.parse('https://other.com/')),
        isEmpty,
      );
      expect(
        await store.loadCookies(Uri.parse('https://other.sub.example.com/')),
        const <String, String>{'site': 'rootval'},
      );
    });

    test('HostUserAgentStore tracks verification, parent domain match, and JSON serialization', () {
      Map<String, Object?>? savedPayload;
      final store = HostUserAgentStore(
        onChanged: (data) => savedPayload = data,
      );

      final uri = Uri.parse('https://m.cf-novel.example/book/1');
      store.markVerified(uri, 'CustomWebViewUA/126.0');

      expect(store.getForUri(uri), 'CustomWebViewUA/126.0');
      expect(
        store.getForUri(Uri.parse('https://api.cf-novel.example/v1')),
        'CustomWebViewUA/126.0',
      );
      expect(store.isRecentlyVerified(uri), isTrue);
      expect(savedPayload, isNotNull);

      final encoded = jsonEncode(store.toJson());
      final restored = HostUserAgentStore();
      restored.loadFromJson(
        Map<String, Object?>.from(jsonDecode(encoded) as Map),
      );
      expect(restored.getForUri(uri), 'CustomWebViewUA/126.0');
      expect(restored.isRecentlyVerified(uri), isTrue);
    });
  });

  group('DioHttpClient', () {
    late HttpServer server;
    String? lastMethod;
    String? lastRequestBody;
    int? lastContentLength;
    String? lastUserAgent;
    String? lastCookieHeader;

    setUp(() async {
      lastMethod = null;
      lastRequestBody = null;
      lastContentLength = null;
      lastUserAgent = null;
      lastCookieHeader = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest request) async {
        lastMethod = request.method;
        lastContentLength = request.contentLength;
        lastRequestBody = await utf8.decoder.bind(request).join();
        lastUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        lastCookieHeader = request.headers.value(HttpHeaders.cookieHeader);

        if (request.uri.path == '/challenge') {
          request.response.statusCode = 503;
          request.response.headers.set('cf-mitigated', 'challenge');
          request.response.headers.add(
            HttpHeaders.setCookieHeader,
            'cf_clearance=verified_xyz; Path=/; HttpOnly',
          );
          request.response.write('<html><title>Just a moment...</title></html>');
        } else {
          request.response.statusCode = 200;
          request.response.write('ok');
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('prefers verified UA case-insensitively, merges cookies, persists Set-Cookie, and accepts 503', () async {
      final cookieStore = InMemoryCookieStore();
      final uaStore = HostUserAgentStore();
      final client = DioHttpClient(
        cookieStore: cookieStore,
        userAgentStore: uaStore,
      );

      final baseUri = Uri.parse('http://127.0.0.1:${server.port}');
      uaStore.markVerified(baseUri, 'VerifiedMobileUA/99.0');
      await cookieStore.saveCookies(
        baseUri,
        const <String, String>{'session': 'fresh', 'extra': '1'},
      );

      final challengeRes = await client.send(
        NetworkRequest(
          url: '$baseUri/challenge',
          headers: const <String, String>{
            'user-agent': 'StaleStaticUA/1.0',
            'cookie': 'session=stale; staticOnly=yes',
          },
        ),
      );

      expect(challengeRes.statusCode, 503);
      expect(lastUserAgent, 'VerifiedMobileUA/99.0');
      expect(lastCookieHeader, contains('session=fresh'));
      expect(lastCookieHeader, contains('extra=1'));
      expect(lastCookieHeader, contains('staticOnly=yes'));

      final persisted = await cookieStore.loadCookies(baseUri);
      expect(persisted['cf_clearance'], 'verified_xyz');

      await client.send(NetworkRequest(url: '$baseUri/book'));
      expect(lastCookieHeader, contains('cf_clearance=verified_xyz'));
    });

    test('strips non-empty request body on GET and HEAD requests', () async {
      final client = DioHttpClient();
      final baseUri = Uri.parse('http://127.0.0.1:${server.port}');

      final getRes = await client.send(
        NetworkRequest(
          url: '$baseUri/search?q=test',
          method: 'GET',
          body: '{}',
        ),
      );
      expect(getRes.statusCode, 200);
      expect(lastMethod, 'GET');
      expect(lastRequestBody, isEmpty);
      expect(lastContentLength ?? 0, lessThanOrEqualTo(0));

      final headRes = await client.send(
        NetworkRequest(
          url: '$baseUri/ping',
          method: 'HEAD',
          body: '{"unused":true}',
        ),
      );
      expect(headRes.statusCode, 200);
      expect(lastMethod, 'HEAD');
      expect(lastRequestBody, isEmpty);
    });
  });
}
