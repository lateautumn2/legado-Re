import 'package:core_domain/core_domain.dart';

abstract interface class BookSourceRepository {
  Future<List<BookSource>> listSources();
  Future<BookSource?> getSourceByUrl(String url);
  Future<void> upsertSource(BookSource source);
  Future<void> upsertSources(List<BookSource> sources);
  Future<void> setEnabled(String url, {required bool enabled});
  Future<void> removeSource(String url);
  Future<String> getSourceVariable(String url);
  Future<void> setSourceVariable(String url, String value);
}

class InMemoryBookSourceRepository implements BookSourceRepository {
  InMemoryBookSourceRepository({List<BookSource>? initialSources})
      : _sources = List<BookSource>.from(initialSources ?? const <BookSource>[]);

  final List<BookSource> _sources;
  final Map<String, String> _variables = <String, String>{};

  List<BookSource> get snapshot => List<BookSource>.unmodifiable(_sources);

  @override
  Future<List<BookSource>> listSources() async =>
      List<BookSource>.unmodifiable(_sources);

  @override
  Future<BookSource?> getSourceByUrl(String url) async {
    for (final source in _sources) {
      if (source.url == url) return source;
    }
    return null;
  }

  @override
  Future<void> upsertSource(BookSource source) =>
      upsertSources(<BookSource>[source]);

  @override
  Future<void> upsertSources(List<BookSource> sources) async {
    for (final source in sources) {
      final index = _sources.indexWhere((item) => item.url == source.url);
      if (index >= 0) {
        _sources[index] = source;
      } else {
        _sources.insert(0, source);
      }
    }
  }

  @override
  Future<void> setEnabled(String url, {required bool enabled}) async {
    final index = _sources.indexWhere((item) => item.url == url);
    if (index >= 0) {
      _sources[index] = _sources[index].copyWith(enabled: enabled);
    }
  }

  @override
  Future<void> removeSource(String url) async {
    _sources.removeWhere((item) => item.url == url);
  }

  @override
  Future<String> getSourceVariable(String url) async => _variables[url] ?? '';

  @override
  Future<void> setSourceVariable(String url, String value) async {
    _variables[url] = value;
    final idx = _sources.indexWhere((s) => s.url == url);
    if (idx >= 0) {
      _sources[idx] = _sources[idx].copyWith(variable: value);
    }
  }
}
