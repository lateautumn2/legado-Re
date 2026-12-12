import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _LongToc implements HttpClientPort {
  _LongToc(this.onEvent);

  final void Function() onEvent;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final chapters = List<String>.generate(
      6000,
      (i) => '<li><a href="/chapter/$i">Chapter $i</a></li>',
    ).join();
    Timer.run(onEvent);
    return NetworkResponse(
      statusCode: 200,
      finalUrl: request.url,
      body: '<ul id="chapters">$chapters</ul>',
    );
  }
}

void main() {
  const source = BookSource(
    url: 'https://toc.example',
    name: 'Local fixture',
    ruleToc: BookTocRule(
      chapterList: '#chapters li a',
      chapterName: 'text',
      chapterUrl: 'href',
    ),
  );
  const book = Book(
    id: 'fixture',
    title: 'Long directory',
    author: 'Fixture',
    mediaType: BookMediaType.text,
    tocUrl: 'https://toc.example/toc',
  );

  test('a large TOC lets the event queue run before finishing', () async {
    var eventRan = false;
    final executor = LocalRuleExecutor(
      httpClient: _LongToc(() => eventRan = true),
    );
    final chapters = await executor.getChapterList(source, book);
    expect(eventRan, isTrue);
    expect(chapters, hasLength(6000));
    expect(chapters.last.url, 'https://toc.example/chapter/5999');
  });

  test('a large obsolete TOC observes cancellation before finishing', () async {
    var current = true;
    final executor = LocalRuleExecutor(
      httpClient: _LongToc(() => current = false),
    );
    final deadline = SourceRequestDeadline(
      const Duration(seconds: 30),
      canContinue: () => current,
    );
    await expectLater(
      deadline.run(() => executor.getChapterList(source, book)),
      throwsA(isA<SourceRequestDiscardedException>()),
    );
  });
}
