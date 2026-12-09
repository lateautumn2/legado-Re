import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/src/legado_js_runtime.dart';
import 'package:rule_engine/src/local_rule_executor.dart';
import 'package:rule_engine/src/qysg_executor_port.dart';

class SourceDebugEvent {
  SourceDebugEvent({
    required this.stepIndex,
    required this.message,
    this.isError = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  final int stepIndex;
  final String message;
  final bool isError;
  final DateTime timestamp;
}

class SourceDebugger {
  const SourceDebugger({
    required HttpClientPort httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    QysgSourceExecutorPort? qysgExecutor,
    HostUserAgentStore? userAgentStore,
  })  : _httpClient = httpClient,
        _cookieStore = cookieStore,
        _webViewBridge = webViewBridge,
        _qysgExecutor = qysgExecutor,
        _userAgentStore = userAgentStore;

  final HttpClientPort _httpClient;
  final CookieStorePort? _cookieStore;
  final WebViewBridgePort? _webViewBridge;
  final QysgSourceExecutorPort? _qysgExecutor;
  final HostUserAgentStore? _userAgentStore;

  Future<void> debug(
    BookSource source,
    String keyOrExploreUrl, {
    required void Function(SourceDebugEvent event) onEvent,
  }) async {
    var step = 1;
    void emit(String msg, {bool isError = false}) {
      onEvent(SourceDebugEvent(stepIndex: step, message: msg, isError: isError));
    }

    final executor = LocalRuleExecutor(
      httpClient: _httpClient,
      cookieStore: _cookieStore,
      webViewBridge: _webViewBridge,
      qysgExecutor: _qysgExecutor,
      userAgentStore: _userAgentStore,
      jsRuntime: LegadoJsRuntime(
        httpClient: _httpClient,
        cookieStore: _cookieStore,
        webViewBridge: _webViewBridge,
        onLog: (log) => emit('[java.log] $log'),
      ),
    );

    final input = keyOrExploreUrl.trim();
    final isExploreInput = input.contains('::') ||
        input.startsWith('http://') ||
        input.startsWith('https://') ||
        input.startsWith('/');
    final hasSearch =
        source.searchUrl != null && source.searchUrl!.trim().isNotEmpty;

    try {
      emit('开始调试书源「${source.name}」(${source.url})');
      final List<dynamic> list;
      if (isExploreInput) {
        final targetUrl = input.contains('::')
            ? input.substring(input.indexOf('::') + 2).trim()
            : input;
        emit('发现分类地址: $targetUrl');
        step = 10;
        list = await executor.explore(source, targetUrl);
      } else if (!hasSearch && source.hasExplore) {
        emit('该书源未配置 searchUrl，自动拉取发现分类...');
        final kinds = await executor.resolveExploreKinds(source);
        final firstExplore = kinds.cast<ExploreKind?>().firstWhere(
              (k) => k != null && k.isContentCategory && k.hasUrl,
              orElse: () => null,
            );
        if (firstExplore == null) {
          emit('未找到可用的发现分类链接，结束调试', isError: true);
          return;
        }
        emit('发现分类「${firstExplore.title}」: ${firstExplore.url}');
        step = 10;
        list = await executor.explore(source, firstExplore.url!);
      } else {
        final searchKey = input.isEmpty ? '我的' : input;
        emit('搜索关键词: $searchKey');
        step = 10;
        list = await executor.search(source, searchKey);
      }

      emit('列表解析完成，共 ${list.length} 条记录');
      if (list.isEmpty) {
        emit('列表为空，结束调试', isError: true);
        return;
      }

      final first = list.first;
      emit('首条结果: 《${first.title}》 / ${first.author} (${first.bookUrl})');

      step = 20;
      final info = await executor.getBookInfo(source, first.bookUrl as String);
      emit(
        '详情解析完成: 《${info.title}》 tocUrl=${info.tocUrl} 简介长度=${info.intro.length}',
      );

      step = 30;
      final chapters = await executor.getChapterList(source, info);
      emit('目录解析完成: 共 ${chapters.length} 章');
      if (chapters.isEmpty) {
        emit('目录章节为空，结束调试', isError: true);
        return;
      }
      emit('首章: ${chapters.first.title} (${chapters.first.url})');

      step = 40;
      final content = await executor.getContent(source, info, chapters.first);
      final preview =
          content.length > 120 ? '${content.substring(0, 120)}...' : content;
      emit('正文解析完成 (长度 ${content.length} 字):\n$preview');
      step = 1000;
      emit('调试流程全部通过');
    } catch (error) {
      emit('调试异常: $error', isError: true);
    }
  }
}
