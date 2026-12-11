import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

BookSource _source(String host, String name) => BookSource(
  url: 'https://$host.example',
  name: name,
  searchUrl: '/search?q={{key}}',
  ruleSearch: const BookSearchRule(
    bookList: '.book',
    name: 'a@text',
    author: '.author@text',
    bookUrl: 'a@href',
  ),
  ruleBookInfo: const BookInfoRule(name: 'h1@text', author: '.author@text'),
  ruleToc: const BookTocRule(
    chapterList: 'li a',
    chapterName: 'text',
    chapterUrl: 'href',
  ),
);

class _SourcesHttp implements HttpClientPort {
  final calls = <Uri>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final uri = Uri.parse(request.url);
    calls.add(uri);
    final body = uri.path == '/search'
        ? '<div class="book"><a href="/book">斗破苍穹</a><i class="author">天蚕土豆</i></div>'
              '<div class="book"><a href="/book">斗破苍穹</a><i class="author">天蚕土豆</i></div>'
        : '<h1>斗破苍穹</h1><i class="author">天蚕土豆</i><li><a href="/chapter">起点</a></li>';
    return NetworkResponse(statusCode: 200, finalUrl: request.url, body: body);
  }
}

void main() {
  testWidgets(
    'opening a separate result honors its exact source when another is on shelf',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sources = [_source('a', '练习源一'), _source('b', '练习源二')];
      final client = _SourcesHttp();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            initialSourcesProvider.overrideWithValue(sources),
            bookSourceRepositoryProvider.overrideWithValue(
              InMemoryBookSourceRepository(initialSources: sources),
            ),
            httpClientProvider.overrideWithValue(client),
            initialBooksProvider.overrideWithValue(const [
              Book(
                id: 'shelf-copy',
                title: '斗破苍穹',
                author: '天蚕土豆',
                mediaType: BookMediaType.text,
                sourceUrl: 'https://a.example',
                bookUrl: 'https://a.example/book',
                originName: '练习源一',
              ),
            ]),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '斗破苍穹');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('练习源一'), findsOneWidget);
      expect(find.text('练习源二'), findsOneWidget);
      await tester.tap(find.text('练习源二'));
      await tester.pumpAndSettle();
      final details = tester.widget<BookInfoScreen>(
        find.byType(BookInfoScreen),
      );
      expect(details.initialBook.sourceUrl, 'https://b.example');
      expect(details.initialBook.id, isNot('shelf-copy'));
      expect(client.calls, contains(Uri.parse('https://b.example/book')));
    },
  );
}
