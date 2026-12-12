enum TocRefreshFailure {
  sourceMissing,
  ruleMissing,
  emptyDirectory,
  verification,
  timeout,
  http,
  unsupportedRule,
  skipped,
  unexpected,
}

class TocRefreshIssue implements Exception {
  const TocRefreshIssue(this.kind, {this.httpStatus});

  final TocRefreshFailure kind;
  final int? httpStatus;
}

class TocRefreshReport {
  const TocRefreshReport({this.succeeded = 0, this.issues = const {}});

  final int succeeded;
  final Map<String, TocRefreshIssue> issues;
}