class DiscoverSearchBook {
  const DiscoverSearchBook({
    required this.title,
    required this.author,
    required this.bookUrl,
    required this.sourceUrl,
    required this.sourceName,
    this.coverUrl,
    this.latestChapter = '',
    this.intro = '',
    this.kind = '',
    this.wordCount = '',
  });

  final String title;
  final String author;
  final String bookUrl;
  final String sourceUrl;
  final String sourceName;
  final String? coverUrl;
  final String latestChapter;
  final String intro;
  final String kind;
  final String wordCount;
}

class AggregatedSearchBook {
  const AggregatedSearchBook({
    required this.primary,
    required this.candidates,
  });

  final DiscoverSearchBook primary;
  final List<DiscoverSearchBook> candidates;
}
