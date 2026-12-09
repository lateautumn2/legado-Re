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

class DiscoverActionFeedback {
  const DiscoverActionFeedback({
    this.updatedVariable,
    this.updatedUiData,
    this.refreshUi = false,
    this.refreshExplore = false,
    this.toasts = const <String>[],
    this.message,
  });

  final String? updatedVariable;
  final Map<String, String>? updatedUiData;
  final bool refreshUi;
  final bool refreshExplore;
  final List<String> toasts;
  final String? message;
}
