import 'package:core_domain/core_domain.dart';

abstract interface class BookSourceRepository {
  Future<List<BookSource>> listSources();
  Future<void> upsertSource(BookSource source);
  Future<void> setEnabled(String url, {required bool enabled});
}

class InMemoryBookSourceRepository implements BookSourceRepository {
  InMemoryBookSourceRepository({List<BookSource>? initialSources})
      : _sources = List<BookSource>.from(initialSources ?? defaultSeedSources);

  final List<BookSource> _sources;

  List<BookSource> get snapshot => List<BookSource>.unmodifiable(_sources);

  static const List<BookSource> defaultSeedSources = <BookSource>[
    BookSource(
      url: 'https://source.demo/qidian-mirror',
      name: '精选书源 A',
      group: '小说 / 常用',
      type: BookSourceType.text,
      executionPolicy: SourceExecutionPolicy.localOnly,
      weight: 100,
      comment: '标准 CSS + XPath 规则，纯本地解析',
    ),
    BookSource(
      url: 'https://source.demo/js-complex',
      name: '复杂脚本书源 B',
      group: '小说 / 备用',
      type: BookSourceType.text,
      executionPolicy: SourceExecutionPolicy.preferLocalFallbackRemote,
      weight: 80,
      comment: '优先 QuickJS 本地执行，不支持规则时自动回退远端解析代理',
    ),
    BookSource(
      url: 'https://source.demo/manga-hub',
      name: '漫画图源',
      group: '漫画',
      type: BookSourceType.manga,
      executionPolicy: SourceExecutionPolicy.localOnly,
      weight: 90,
      comment: '支持章节图集分段加载',
    ),
    BookSource(
      url: 'https://source.demo/audio-fm',
      name: '听书源',
      group: '有声',
      type: BookSourceType.audio,
      executionPolicy: SourceExecutionPolicy.localOnly,
      weight: 70,
    ),
    BookSource(
      url: 'https://source.demo/video-clean',
      name: '纯净视频源',
      group: '视频',
      type: BookSourceType.video,
      executionPolicy: SourceExecutionPolicy.remoteOnly,
      weight: 60,
      comment: '示例远端解析代理源 (已移除弹幕依赖)',
    ),
  ];

  @override
  Future<List<BookSource>> listSources() async =>
      List<BookSource>.unmodifiable(_sources);

  @override
  Future<void> upsertSource(BookSource source) async {
    final index = _sources.indexWhere((item) => item.url == source.url);
    if (index >= 0) {
      _sources[index] = source;
    } else {
      _sources.add(source);
    }
  }

  @override
  Future<void> setEnabled(String url, {required bool enabled}) async {
    final index = _sources.indexWhere((item) => item.url == url);
    if (index >= 0) {
      _sources[index] = _sources[index].copyWith(enabled: enabled);
    }
  }
}
