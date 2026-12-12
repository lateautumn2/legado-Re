import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

class _StubDav implements HttpClientPort {
  _StubDav(this.reply);
  final NetworkResponse Function(NetworkRequest) reply;
  final requests = <NetworkRequest>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    requests.add(request);
    return reply(request);
  }
}

void main() {
  late LegadoDatabase db;
  const base = 'https://dav.example/reading';
  const fileName = WebDavSyncRepository.backupFileName;

  WebDavSyncRepository repository(HttpClientPort client, {String url = base}) =>
      WebDavSyncRepository(
        database: db,
        httpClient: client,
        readSettings: () => AppSettings(
          webDavUrl: url,
          webDavAccount: 'test-user',
          webDavPassword: 'test-password',
        ),
      );

  Matcher failure(String hint) =>
      isA<StateError>().having((e) => e.message, 'message', contains(hint));

  setUp(() => db = LegadoDatabase.openInMemory());
  tearDown(() => db.dispose());

  test(
    'real DAV restores UTF-8 across same-origin redirects without writes',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final seen = <(String, String, String?, String?)>[];
      final backup = jsonEncode({
        'version': 2,
        'books': [
          {'id': 'sync-book', 'title': '测试阅读'},
        ],
      });
      server.listen((request) {
        seen.add((
          request.method,
          request.uri.path,
          request.headers.value('authorization'),
          request.headers.value('depth'),
        ));
        final response = request.response;
        if (!request.uri.path.startsWith('/canonical/')) {
          response.statusCode = 308;
          response.headers.set('location', '/canonical${request.uri.path}');
        } else if (request.method == 'PROPFIND') {
          response.statusCode = 207;
          response.write('<D:multistatus xmlns:D="DAV:"/>');
        } else {
          response.headers.set(
            'content-type',
            'text/plain; charset=iso-8859-1',
          );
          response.add([0xef, 0xbb, 0xbf, ...utf8.encode(backup)]);
        }
        unawaited(response.close());
      });
      final repo = repository(
        DioHttpClient(),
        url: 'http://127.0.0.1:${server.port}/reading',
      );

      expect(await repo.testConnection(), isTrue);
      expect((await repo.pullFromRemote())?.bookCount, 1);
      expect((await SqliteBookRepository(db).listBooks()).single.title, '测试阅读');
      final auth =
          'Basic ${base64Encode(utf8.encode('test-user:test-password'))}';
      expect(seen, [
        ('PROPFIND', '/reading/', auth, '0'),
        ('PROPFIND', '/canonical/reading/', auth, '0'),
        ('GET', '/reading/$fileName', auth, null),
        ('GET', '/canonical/reading/$fileName', auth, null),
      ]);
    },
  );

  test('Re writes and restores its own backup through real DAV HTTP', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <(String, String)>[];
    List<int>? saved;
    String? uploadedContentType;
    server.listen((request) async {
      seen.add((request.method, request.uri.path));
      final response = request.response;
      switch (request.method) {
        case 'PUT':
          uploadedContentType = request.headers.value('content-type');
          saved = await request.fold<List<int>>(
            <int>[],
            (all, chunk) => all..addAll(chunk),
          );
          response.statusCode = 201;
        case 'GET' when saved != null:
          response.headers.set('content-type', 'text/plain; charset=gbk');
          response.add([0xef, 0xbb, 0xbf, ...saved!]);
        case 'GET':
          response.statusCode = 404;
        case 'MKCOL':
          response.statusCode = 405; // Directory already exists.
        default:
          response.statusCode = 400;
      }
      await response.close();
    });
    const title = '中文、emoji 📚、引号"和斜杠\\';
    await SqliteBookRepository(db).upsertBook(
      const Book(
        id: 'roundtrip',
        title: title,
        author: '测试',
        mediaType: BookMediaType.text,
      ),
    );
    final url = 'http://127.0.0.1:${server.port}/reading';
    expect(
      (await repository(DioHttpClient(), url: url).pushToRemote())?.bookCount,
      1,
    );
    expect(uploadedContentType, 'application/json; charset=utf-8');
    expect(
      (jsonDecode(utf8.decode(saved!))['books'] as List).single['title'],
      title,
    );

    final target = LegadoDatabase.openInMemory();
    addTearDown(target.dispose);
    final restored = WebDavSyncRepository(
      database: target,
      httpClient: DioHttpClient(),
      readSettings: () => AppSettings(webDavUrl: url),
    );
    expect((await restored.pullFromRemote())?.bookCount, 1);
    expect(
      (await SqliteBookRepository(target).listBooks()).single.title,
      title,
    );
    expect(seen, [
      ('GET', '/reading/$fileName'),
      ('MKCOL', '/reading/'),
      ('PUT', '/reading/$fileName'),
      ('GET', '/reading/$fileName'),
    ]);
  });

  test(
    'rejects truncated JSON, empty files and partial HTTP downloads',
    () async {
      for (final (status, body, hint) in [
        (200, '{"books":[', 'JSON 不完整'),
        (200, '', '空文件'),
        (206, '{"version":2}', '只返回了部分'),
      ]) {
        final stub = _StubDav(
          (_) => NetworkResponse(statusCode: status, body: body),
        );
        await expectLater(
          repository(stub).pullFromRemote(),
          throwsA(failure(hint)),
        );
        expect(await SqliteBookRepository(db).listBooks(), isEmpty);
      }
    },
  );

  for (final destination in [
    'https://other.example/redirected',
    'http://dav.example/redirected',
    'https://dav.example:444/redirected',
    'https://test-user@dav.example/redirected',
  ]) {
    test('does not forward credentials to $destination', () async {
      final client = _StubDav(
        (_) => NetworkResponse(
          statusCode: 302,
          body: '',
          headers: {'Location': destination},
        ),
      );
      await expectLater(
        repository(client).pullFromRemote(),
        throwsA(failure('跳转到其他地址')),
      );
      expect(client.requests, hasLength(1));
      expect(client.requests.single.followRedirects, isFalse);
    });
  }

  test('limits redirection loops', () async {
    var number = 0;
    final client = _StubDav(
      (_) => NetworkResponse(
        statusCode: 301,
        body: '',
        headers: {'location': '/loop/${number++}'},
      ),
    );
    await expectLater(
      repository(client).pullFromRemote(),
      throwsA(failure('重定向循环')),
    );
    expect(client.requests, hasLength(4));
  });

  test(
    'distinguishes authorization failures and does not expose a server body',
    () async {
      for (final code in [401, 403, 405, 500]) {
        final client = _StubDav(
          (_) => NetworkResponse(statusCode: code, body: 'private'),
        );
        await expectLater(
          repository(client).pullFromRemote(),
          throwsA(
            allOf(
              failure('HTTP $code'),
              isA<StateError>().having(
                (e) => e.message,
                'message',
                isNot(contains('private')),
              ),
            ),
          ),
        );
      }
    },
  );

  for (final response in [
    '<html>private login</html>',
    '{"error":"private login"}',
  ]) {
    test(
      'rejects an unrelated success response without uploading: $response',
      () async {
        final client = _StubDav(
          (_) => NetworkResponse(statusCode: 200, body: response),
        );
        final repo = repository(client);
        await expectLater(
          repo.pullFromRemote(),
          throwsA(failure(response.startsWith('<') ? '网页或 XML' : '不是阅读 Re 备份')),
        );
        await expectLater(
          repo.pushToRemote(),
          throwsA(failure(response.startsWith('<') ? '网页或 XML' : '不是阅读 Re 备份')),
        );
        expect(client.requests.map((request) => request.method), [
          'GET',
          'GET',
        ]);
        expect(await SqliteBookRepository(db).listBooks(), isEmpty);
      },
    );
  }

  test(
    'returns no backup for a file 404 and rejects HTML connection success',
    () async {
      final repo = repository(
        _StubDav(
          (r) => r.method == 'PROPFIND'
              ? const NetworkResponse(
                  statusCode: 200,
                  body: '<html>login</html>',
                )
              : const NetworkResponse(statusCode: 404, body: ''),
        ),
      );
      expect(await repo.pullFromRemote(), isNull);
      await expectLater(
        repo.testConnection(),
        throwsA(failure('未返回 WebDAV 目录信息')),
      );
    },
  );
}
