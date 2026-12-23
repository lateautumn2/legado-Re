import 'package:core_network/core_network.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/webview/webview_cookie_sync.dart';

void main() {
  group('WebViewCookieSync', () {
    test('cookieDomainMatchesHost matches exact and valid parent domains only', () {
      expect(
        WebViewCookieSync.cookieDomainMatchesHost('example.com', 'example.com'),
        isTrue,
      );
      expect(
        WebViewCookieSync.cookieDomainMatchesHost('.example.com', 'm.example.com'),
        isTrue,
      );
      expect(
        WebViewCookieSync.cookieDomainMatchesHost('other.com', 'm.example.com'),
        isFalse,
      );
      expect(
        WebViewCookieSync.cookieDomainMatchesHost('.com', 'm.example.com'),
        isFalse,
      );
      expect(
        WebViewCookieSync.cookieDomainMatchesHost('.com.cn', 'm.example.com.cn'),
        isFalse,
      );
    });

    test('matchCookiesForUrls captures HttpOnly dot-domain cf_clearance', () {
      final snapshot = WebViewCookieSync.matchCookiesForUrls(
        allCookies: <Cookie>[
          Cookie(
            name: 'cf_clearance',
            value: 'ios-clearance-token',
            domain: '.example.com',
            path: '/',
            isHttpOnly: true,
            isSecure: true,
          ),
          Cookie(
            name: 'unrelated',
            value: 'nope',
            domain: '.other.org',
            path: '/',
          ),
        ],
        urls: <String>['https://www.example.com/chapter/1'],
      );

      expect(snapshot.merged['cf_clearance'], 'ios-clearance-token');
      expect(snapshot.merged.containsKey('unrelated'), isFalse);
      expect(snapshot.byHost['www.example.com']?['cf_clearance'], 'ios-clearance-token');
      expect(snapshot.byHost['example.com']?['cf_clearance'], 'ios-clearance-token');
    });

    test('expandUrlsForCookies covers trailing slash and registrable domain', () {
      final urls = WebViewCookieSync.expandUrlsForCookies(
        <String>['https://m.example.com/read/1'],
      );
      expect(urls, contains('https://m.example.com/read/1'));
      expect(urls, contains('https://m.example.com'));
      expect(urls, contains('https://m.example.com/'));
      expect(urls, contains('https://example.com'));
      expect(urls, contains('https://example.com/'));
    });

    test('resolveWebViewUserAgent drops Android fallback UA on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        expect(
          WebViewCookieSync.resolveWebViewUserAgent(DioHttpClient.defaultUserAgent),
          isNull,
        );
        expect(
          WebViewCookieSync.resolveWebViewUserAgent(
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15',
          ),
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15',
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
    test('CloudflareDiagnostics sanitizes origins and summarizes UA without leaking values', () {
      CloudflareDiagnostics.instance.clear();
      expect(
        CloudflareDiagnostics.sanitizeOrigin(
          'https://sub.example.com/secret?token=abc&cf_clearance=123',
        ),
        'https://sub.example.com',
      );
      expect(
        CloudflareDiagnostics.summarizeUserAgent(
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1',
        ),
        'iOS Safari/18.0',
      );
      CloudflareDiagnostics.instance.record('verify_finish', <String, Object?>{
        'origin': CloudflareDiagnostics.sanitizeOrigin('https://example.com/p?k=v'),
        'hasCf': true,
      });
      final report = CloudflareDiagnostics.instance.formatReport(platformLabel: 'ios');
      expect(report, contains('platform=ios'));
      expect(report, contains('origin=https://example.com'));
      expect(report, contains('hasCf=true'));
      expect(report, isNot(contains('k=v')));
    });

    test('VerifiedPageHandoff matches mirror redirect by path+query once and respects TTL', () {
      final handoff = VerifiedPageHandoff(ttl: const Duration(seconds: 30));
      final t0 = DateTime(2026, 12, 23, 12, 38, 32);
      handoff.record(
        requestedUrl: 'https://www.banzhu999999999.net/book/1/2.html?p=1',
        finalUrl: 'https://www.banzhu999999999.net/book/1/2.html?p=1',
        html: '<html><title>第一章</title><body>正文内容</body></html>',
        cookies: const <String, String>{'cf_clearance': 'tok'},
        now: t0,
      );

      // Different chapter path must NOT match.
      expect(
        handoff.consume(
          'https://www.banzhu11111111.net/book/1/3.html?p=1',
          now: t0.add(const Duration(seconds: 2)),
        ),
        isNull,
      );

      // Mirror domain with identical path+query (even differing trailing slash) consumes.
      final hit = handoff.consume(
        'https://www.banzhu11111111.net/book/1/2.html?p=1',
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(hit, isNotNull);
      expect(hit!.html, contains('正文内容'));
      expect(hit.finalUrl, 'https://www.banzhu999999999.net/book/1/2.html?p=1');

      // Back-to-back call for the same URL (e.g. getBookInfo -> getChapterList)
      // still reuses the verified snapshot within the short reuse window.
      final reuseHit = handoff.consume(
        'https://www.banzhu11111111.net/book/1/2.html?p=1',
        now: t0.add(const Duration(seconds: 4)),
      );
      expect(reuseHit, isNotNull);
      expect(reuseHit!.html, contains('正文内容'));

      // After the reuse window elapses, the snapshot expires cleanly.
      expect(
        handoff.consume(
          'https://www.banzhu11111111.net/book/1/2.html?p=1',
          now: t0.add(const Duration(seconds: 13)),
        ),
        isNull,
      );

      // Expired snapshot is discarded.
      handoff.record(
        requestedUrl: 'https://a.example/x',
        finalUrl: 'https://a.example/x',
        html: '<html>ok</html>',
        now: t0,
      );
      expect(
        handoff.consume(
          'https://a.example/x',
          now: t0.add(const Duration(seconds: 31)),
        ),
        isNull,
      );
    });

    test('MirrorRedirectCache learns same-path mirror redirects and ignores Cloudflare/login hops', () {
      final cache = MirrorRedirectCache(ttl: const Duration(minutes: 30));
      final t0 = DateTime(2026, 12, 23, 16, 40, 0);

      // Same path across mirror hosts -> learned.
      expect(
        cache.record(
          'https://www.banzhu11111111.net/book/123.html?p=2',
          'https://www.banzhu999999999.net/book/123.html?p=2',
          now: t0,
        ),
        isTrue,
      );
      expect(
        cache.rewrite(
          'https://www.banzhu11111111.net/book/456.html',
          now: t0.add(const Duration(seconds: 10)),
        ),
        'https://www.banzhu999999999.net/book/456.html',
      );
      expect(
        cache.aliasesFor(<String>['https://www.banzhu999999999.net/']),
        contains('https://www.banzhu11111111.net'),
      );

      // Different path (e.g. redirect to /login) must NOT be learned.
      expect(
        cache.record(
          'https://a.example/book/1',
          'https://b.example/login',
          now: t0,
        ),
        isFalse,
      );

      // Cloudflare challenge hosts must NOT be learned.
      expect(
        cache.record(
          'https://a.example/book/1',
          'https://challenges.cloudflare.com/book/1',
          now: t0,
        ),
        isFalse,
      );

      // Clearing origin removes mapping.
      cache.clearForOrigin('https://www.banzhu11111111.net/book/456.html');
      expect(
        cache.rewrite('https://www.banzhu11111111.net/book/456.html', now: t0),
        isNull,
      );
    });

    test('shouldSkipSeedingCookie protects Cloudflare and Apple WKHTTPCookieStore cookies', () {
      // On Apple: never seed Cloudflare cookies even if absent from snapshot.
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: 'cf_clearance',
          value: 'tok',
          existing: const <String, String>{},
          isApple: true,
        ),
        isTrue,
      );
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: '__cf_bm',
          value: 'bm',
          existing: const <String, String>{},
          isApple: true,
        ),
        isTrue,
      );
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: 'cf_chl_rc_ni',
          value: '1',
          existing: const <String, String>{},
          isApple: true,
        ),
        isTrue,
      );
      // On Apple: never overwrite an existing non-CF cookie either.
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: 'PHPSESSID',
          value: 'stale',
          existing: const <String, String>{'PHPSESSID': 'fresh'},
          isApple: true,
        ),
        isTrue,
      );
      // On Apple: seed genuinely absent non-CF session cookies.
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: 'PHPSESSID',
          value: 'fresh',
          existing: const <String, String>{},
          isApple: true,
        ),
        isFalse,
      );

      // On Android: skip Cloudflare cookies when already present natively,
      // but allow seeding when missing.
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: '__cf_bm',
          value: 'stale',
          existing: const <String, String>{'__cf_bm': 'live'},
          isApple: false,
        ),
        isTrue,
      );
      expect(
        WebViewCookieSync.shouldSkipSeedingCookie(
          name: 'cf_clearance',
          value: 'tok',
          existing: const <String, String>{},
          isApple: false,
        ),
        isFalse,
      );

      // Early-exit avoids unnecessary WKHTTPCookieStore IPC when only CF cookies exist.
      expect(
        WebViewCookieSync.canSkipSeedingEntirely(
          stored: const <String, String>{
            'cf_clearance': 'tok',
            '__cf_bm': 'bm',
          },
          isApple: true,
        ),
        isTrue,
      );
      expect(
        WebViewCookieSync.canSkipSeedingEntirely(
          stored: const <String, String>{
            'cf_clearance': 'tok',
            'PHPSESSID': 'sid',
          },
          isApple: true,
        ),
        isFalse,
      );
      expect(
        WebViewCookieSync.canSkipSeedingEntirely(
          stored: const <String, String>{'cf_clearance': 'tok'},
          isApple: false,
        ),
        isFalse,
      );
    });

    test('HeadlessChallengeCooldown clears mirror source hosts when target host verifies', () {
      final cooldown = HeadlessChallengeCooldown(
        duration: const Duration(seconds: 8),
      );
      final t0 = DateTime(2026, 12, 23, 15, 59, 0);
      const cfResult = WebViewFetchResult(
        html: '<html><title>请稍候</title></html>',
        finalUrl: 'https://www.banzhu999999999.net/book/1.html',
      );
      cooldown.record(
        <String>[
          'https://www.banzhu11111111.net/book/1.html',
          'https://www.banzhu999999999.net/book/1.html',
        ],
        cfResult,
        now: t0,
      );

      expect(
        cooldown.check(
          'https://www.banzhu11111111.net/other.html',
          now: t0.add(const Duration(seconds: 2)),
        ),
        isNotNull,
      );

      // Verifying only the redirected target host must also clear the mirror host.
      cooldown.clearForUrls(<String>['https://www.banzhu999999999.net/']);
      expect(
        cooldown.check(
          'https://www.banzhu11111111.net/other.html',
          now: t0.add(const Duration(seconds: 3)),
        ),
        isNull,
      );

      // Expires naturally after duration.
      cooldown.record(
        <String>['https://www.banzhu11111111.net/book/2.html'],
        cfResult,
        now: t0,
      );
      expect(
        cooldown.check(
          'https://www.banzhu11111111.net/book/2.html',
          now: t0.add(const Duration(seconds: 9)),
        ),
        isNull,
      );
    });
  });
}
