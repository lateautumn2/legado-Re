import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:js_interpreter/js_interpreter.dart';
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';

class LegadoJsRuntime {
  LegadoJsRuntime({
    HttpClientPort? httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    void Function(String message)? onLog,
  })  : _httpClient = httpClient,
        _cookieStore = cookieStore,
        _webViewBridge = webViewBridge,
        _onLog = onLog;

  final HttpClientPort? _httpClient;
  final CookieStorePort? _cookieStore;
  final WebViewBridgePort? _webViewBridge;
  final void Function(String message)? _onLog;
  final Map<String, String> _cacheStore = <String, String>{};
  final Map<String, String> _contextStore = <String, String>{};
  final Map<String, String> _runtimeVariables = <String, String>{};

  static final RegExp _jvmOnlyPattern = RegExp(
    r'\b(?:java\.lang\.Thread|java\.lang\.Runtime|java\.lang\.Process|java\.io\.File|javax\.crypto|android\.|dalvik\.)\b',
  );
  static final RegExp _asyncJavaCallPattern = RegExp(
    r'(?<!await\s+)\bjava\.(ajax|get|post|connect|webView|webViewGetSource|webViewGetOverrideUrl|startBrowser|startBrowserAwait)\s*\(',
  );
  static final RegExp _jsBlockTagPattern = RegExp(
    r'<js>([\s\S]*?)</js>',
    caseSensitive: false,
  );
  static final RegExp _atJsPattern = RegExp(
    r'@js:',
    caseSensitive: false,
  );
  static final RegExp _placeholderPattern = RegExp(r'\{\{([^}]+)\}\}');

  static bool containsJs(String? text) {
    if (text == null || text.isEmpty) {
      return false;
    }
    return _atJsPattern.hasMatch(text) || _jsBlockTagPattern.hasMatch(text);
  }

  Future<dynamic> evaluateScript({
    required String script,
    dynamic result,
    BookSource? source,
    Book? book,
    BookChapter? chapter,
    String baseUrl = '',
    String? keyword,
    int page = 1,
    void Function(String variable)? onVariableChanged,
  }) async {
    final trimmed = script.trim();
    if (trimmed.isEmpty) {
      return result;
    }
    if (_jvmOnlyPattern.hasMatch(trimmed)) {
      throw const UnsupportedRuleException(
        'JVM-only Java class invocation requires remote proxy',
      );
    }

    final cachedWebViewUa = _webViewBridge != null
        ? await _webViewBridge.getDefaultUserAgent()
        : DioHttpClient.defaultUserAgent;

    final interpreter = JSInterpreter();
    final domRegistry = <dom.Element>[];
    var currentContent = result;
    var currentSourceVar = source?.variable ?? '';

    int registerDomElement(dom.Element element) {
      final id = domRegistry.length;
      domRegistry.add(element);
      return id;
    }

    dom.Element? resolveDomElement(Object? rawId) {
      final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
      if (id == null || id < 0 || id >= domRegistry.length) {
        return null;
      }
      return domRegistry[id];
    }

    interpreter.onMessage('__http__', (dynamic args) async {
      final list = args is List ? args : <dynamic>[args];
      final op = list.isNotEmpty ? list[0]?.toString() ?? 'ajax' : 'ajax';
      final rawUrl = list.length > 1 ? list[1]?.toString() ?? '' : '';
      final client = _httpClient;
      if (client == null) {
        throw const UnsupportedRuleException(
          'HttpClientPort is not configured for JS network calls',
        );
      }
      final targetUrl = LegadoRuleAnalyzer.resolveUrl(
        baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
        rawUrl,
      );
      final safeHeaderJson = containsJs(source?.header) ? null : source?.header;
      if (op == 'post') {
        final body = list.length > 2 ? list[2] : '';
        final headers = _toStringMap(list.length > 3 ? list[3] : null);
        final res = await client.send(
          NetworkRequest(
            url: targetUrl,
            method: 'POST',
            headers: headers,
            body: body is Map ? jsonEncode(body) : body?.toString() ?? '',
            timeout: const Duration(seconds: 10),
          ),
        );
        return res.body;
      }
      if (op == 'get') {
        final headers = _toStringMap(list.length > 2 ? list[2] : null);
        final res = await client.send(
          NetworkRequest(
            url: targetUrl,
            method: 'GET',
            headers: headers,
            timeout: const Duration(seconds: 10),
          ),
        );
        return res.body;
      }
      final req = LegadoRuleAnalyzer.parseRequestUrl(
        targetUrl,
        baseUrl: baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
        sourceHeaderJson: safeHeaderJson,
      );
      final res = await client.send(
        NetworkRequest(
          url: req.url,
          method: req.method,
          headers: req.headers,
          body: req.body,
          charset: req.charset,
          timeout: const Duration(seconds: 10),
        ),
      );
      return res.body;
    });

    interpreter.onMessage('__webview__', (dynamic args) async {
      final bridge = _webViewBridge;
      if (bridge == null) {
        return '';
      }
      final list = args is List ? args : <dynamic>[args];
      final op = list.isNotEmpty ? (list[0]?.toString() ?? 'webView') : 'webView';
      final htmlArg = list.length > 1 ? list[1]?.toString() : null;
      final urlArg = list.length > 2 ? list[2]?.toString() ?? '' : '';
      final ruleArg = list.length > 3 ? list[3]?.toString() : null;
      final targetUrl = LegadoRuleAnalyzer.resolveUrl(
        baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
        urlArg,
      );
      if (op == 'webViewGetSource') {
        final res = await bridge.fetchWithHeadlessWebView(
          url: targetUrl,
          html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
          sourceRegex: (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
        );
        return res.matchedResource ?? res.html;
      }
      if (op == 'webViewGetOverrideUrl') {
        final res = await bridge.fetchWithHeadlessWebView(
          url: targetUrl,
          html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
          overrideUrlRegex:
              (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
        );
        return res.matchedResource ?? res.html;
      }
      final res = await bridge.fetchWithHeadlessWebView(
        url: targetUrl,
        html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
        js: (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
      );
      return res.html;
    });

    interpreter.onMessage('__browser__', (dynamic args) async {
      final bridge = _webViewBridge;
      if (bridge == null) {
        return '';
      }
      final list = args is List ? args : <dynamic>[args];
      final rawUrl = list.isNotEmpty ? (list[0]?.toString() ?? '') : '';
      final title = list.length > 1 && (list[1]?.toString().isNotEmpty ?? false)
          ? list[1]!.toString()
          : '浏览器验证';
      final targetUrl = LegadoRuleAnalyzer.resolveUrl(
        baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
        rawUrl,
      );
      final res = await bridge.openInteractiveBrowser(
        url: targetUrl,
        title: title,
      );
      return res.html;
    });

    interpreter.setGlobal('__dom_parse', ([Object? html]) {
      final doc = html_parser.parse(html?.toString() ?? '');
      final root = doc.body ?? doc.documentElement;
      if (root == null) {
        return -1;
      }
      return registerDomElement(root);
    });

    interpreter.setGlobal('__dom_select', ([Object? rawId, Object? selector]) {
      final elem = resolveDomElement(rawId);
      final rule = selector?.toString().trim() ?? '';
      if (elem == null || rule.isEmpty) {
        return <int>[];
      }
      final matched = containsJs(rule)
          ? <dynamic>[]
          : LegadoRuleAnalyzer.selectElements(elem, rule);
      final ids = <int>[];
      for (final node in matched) {
        if (node is dom.Element) {
          ids.add(registerDomElement(node));
        }
      }
      if (ids.isEmpty && !rule.startsWith('@')) {
        try {
          for (final node in elem.querySelectorAll(rule)) {
            ids.add(registerDomElement(node));
          }
        } catch (_) {}
      }
      return ids;
    });

    interpreter.setGlobal('__dom_attr', ([Object? rawId, Object? attr]) {
      final elem = resolveDomElement(rawId);
      final name = attr?.toString() ?? '';
      if (elem == null || name.isEmpty) {
        return '';
      }
      final val = elem.attributes[name] ?? '';
      if ((name == 'href' || name == 'src') &&
          val.isNotEmpty &&
          baseUrl.isNotEmpty &&
          !val.startsWith('http://') &&
          !val.startsWith('https://')) {
        return val;
      }
      return val;
    });

    interpreter.setGlobal('__dom_text', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      return elem?.text ?? '';
    });

    interpreter.setGlobal('__dom_ownText', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      if (elem == null) {
        return '';
      }
      final buf = StringBuffer();
      for (final node in elem.nodes) {
        if (node.nodeType == dom.Node.TEXT_NODE) {
          buf.write(node.text ?? '');
        }
      }
      return buf.toString();
    });

    interpreter.setGlobal('__dom_html', ([Object? rawId]) {
      return resolveDomElement(rawId)?.innerHtml ?? '';
    });

    interpreter.setGlobal('__dom_outerHtml', ([Object? rawId]) {
      return resolveDomElement(rawId)?.outerHtml ?? '';
    });

    interpreter.setGlobal('__dom_children', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      if (elem == null) {
        return <int>[];
      }
      return elem.children.map(registerDomElement).toList(growable: false);
    });

    interpreter.setGlobal('__dom_tagName', ([Object? rawId]) {
      return resolveDomElement(rawId)?.localName ?? '';
    });

    interpreter.setGlobal('__dom_getElements', ([Object? rule]) {
      final ruleText = rule?.toString() ?? '';
      final selected = containsJs(ruleText)
          ? <dynamic>[]
          : LegadoRuleAnalyzer.selectElements(currentContent, ruleText);
      if (selected.isEmpty) {
        return <String, Object?>{'domIds': <int>[]};
      }
      if (selected.every((e) => e is dom.Element)) {
        final ids = selected
            .cast<dom.Element>()
            .map(registerDomElement)
            .toList(growable: false);
        return <String, Object?>{'domIds': ids};
      }
      return selected.map(_stringifyDynamic).toList(growable: false);
    });

    interpreter.setGlobal('baseUrl', baseUrl);
    interpreter.setGlobal('key', keyword ?? '');
    interpreter.setGlobal('page', page);

    interpreter.setGlobal('source', <String, Object?>{
      'getKey': () => source?.url ?? '',
      'getVariable': () => currentSourceVar,
      'setVariable': ([Object? val]) {
        currentSourceVar = val?.toString() ?? '';
        onVariableChanged?.call(currentSourceVar);
        return currentSourceVar;
      },
      'putLoginInfo': ([Object? val]) {
        currentSourceVar = val?.toString() ?? '';
        onVariableChanged?.call(currentSourceVar);
        return currentSourceVar;
      },
      'getLoginHeader': () => source?.header ?? '',
      'get': ([Object? k]) =>
          _runtimeVariables['${source?.url ?? ''}:${k ?? ''}'] ?? '',
      'put': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _runtimeVariables['${source?.url ?? ''}:${k ?? ''}'] = val;
        return val;
      },
    });

    interpreter.setGlobal('book', <String, Object?>{
      'name': book?.title ?? '',
      'author': book?.author ?? '',
      'bookUrl': book?.bookUrl ?? '',
      'tocUrl': book?.tocUrl ?? '',
      'origin': book?.sourceUrl ?? source?.url ?? '',
      'getVariable': ([Object? k]) =>
          _runtimeVariables['book:${book?.id ?? ''}:${k ?? 'var'}'] ?? '',
      'putVariable': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _runtimeVariables['book:${book?.id ?? ''}:${k ?? 'var'}'] = val;
        return val;
      },
    });

    interpreter.setGlobal('chapter', <String, Object?>{
      'title': chapter?.title ?? '',
      'url': chapter?.url ?? '',
      'index': chapter?.index ?? 0,
    });

    interpreter.setGlobal('cookie', <String, Object?>{
      'getCookie': ([Object? url]) {
        return _runtimeVariables['cookie:${url ?? ''}'] ?? '';
      },
      'setCookie': ([Object? url, Object? value]) {
        final str = value?.toString() ?? '';
        _runtimeVariables['cookie:${url ?? ''}'] = str;
        if (_cookieStore != null && url != null) {
          final uri = Uri.tryParse(url.toString());
          if (uri != null) {
            final map = <String, String>{};
            for (final part in str.split(';')) {
              final eq = part.indexOf('=');
              if (eq > 0) {
                map[part.substring(0, eq).trim()] =
                    part.substring(eq + 1).trim();
              }
            }
            if (map.isNotEmpty) {
              _cookieStore.saveCookies(uri, map);
            }
          }
        }
        return str;
      },
    });

    interpreter.setGlobal('cache', <String, Object?>{
      'get': ([Object? k]) => _cacheStore[k?.toString() ?? ''] ?? '',
      'put': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _cacheStore[k?.toString() ?? ''] = val;
        return val;
      },
    });

    interpreter.setGlobal('java', <String, Object?>{
      'base64Encode': ([Object? s]) =>
          base64Encode(utf8.encode(s?.toString() ?? '')),
      'base64Decode': ([Object? s]) {
        try {
          return utf8.decode(base64Decode((s?.toString() ?? '').trim()));
        } catch (_) {
          return '';
        }
      },
      'strToBytes': ([Object? s]) => utf8.encode(s?.toString() ?? ''),
      'bytesToStr': ([Object? raw]) {
        if (raw is List) {
          final bytes = raw
              .map((e) => e is num ? e.toInt() & 0xFF : 0)
              .toList(growable: false);
          return utf8.decode(bytes, allowMalformed: true);
        }
        return raw?.toString() ?? '';
      },
      'hexEncodeToString': ([Object? s]) => utf8
          .encode(s?.toString() ?? '')
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      'hexDecodeToString': ([Object? hex]) =>
          _hexDecode(hex?.toString() ?? ''),
      'md5Encode': ([Object? s]) =>
          md5.convert(utf8.encode(s?.toString() ?? '')).toString(),
      'md5Encode16': ([Object? s]) {
        final hash = md5.convert(utf8.encode(s?.toString() ?? '')).toString();
        return hash.length >= 24 ? hash.substring(8, 24) : hash;
      },
      'encodeURI': ([Object? s]) => Uri.encodeComponent(s?.toString() ?? ''),
      'decodeURI': ([Object? s]) {
        try {
          return Uri.decodeComponent(s?.toString() ?? '');
        } catch (_) {
          return s?.toString() ?? '';
        }
      },
      'timeFormat': ([Object? ms]) {
        final val = ms is num ? ms.toInt() : int.tryParse('$ms') ?? 0;
        return DateTime.fromMillisecondsSinceEpoch(val).toIso8601String();
      },
      'put': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _contextStore[k?.toString() ?? ''] = val;
        return val;
      },
      'get': ([Object? k]) => _contextStore[k?.toString() ?? ''] ?? '',
      'log': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call(text);
        return text;
      },
      'toast': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call('[toast] $text');
        return text;
      },
      'longToast': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call('[toast] $text');
        return text;
      },
      'getWebViewUA': () => cachedWebViewUa,
      'refreshTocUrl': () => '',
      'setContent': ([Object? content]) {
        currentContent = content;
        return _sanitizeForJs(content);
      },
      'getString': ([Object? rule]) => LegadoRuleAnalyzer.selectString(
        currentContent,
        rule?.toString(),
        baseUrl: baseUrl,
      ),
      'getStringList': ([Object? rule]) => LegadoRuleAnalyzer.selectElements(
        currentContent,
        rule?.toString(),
      ).map(_stringifyDynamic).toList(growable: false),
      'getElements': ([Object? rule]) => LegadoRuleAnalyzer.selectElements(
        currentContent,
        rule?.toString(),
      )
          .map((e) => e is dom.Element ? e.outerHtml : e.toString())
          .toList(growable: false),
    });

    interpreter.eval(_bootstrapJsShims);

    if (result is dom.Element) {
      final rootId = registerDomElement(result);
      interpreter.eval('var result = new __JsoupElement($rootId); var src = result;');
    } else if (result is dom.Document) {
      final root = result.body ?? result.documentElement;
      if (root != null) {
        final rootId = registerDomElement(root);
        interpreter.eval(
          'var result = new __JsoupElement($rootId); var src = result;',
        );
      } else {
        interpreter.setGlobal('result', '');
        interpreter.setGlobal('src', '');
      }
    } else {
      final sanitized = _sanitizeForJs(result);
      interpreter.setGlobal('result', sanitized);
      interpreter.setGlobal('src', sanitized);
    }

    final jsLib = source?.jsLib?.trim() ?? '';
    if (jsLib.isNotEmpty && !jsLib.startsWith('{') && !jsLib.startsWith('[')) {
      try {
        interpreter.eval(jsLib);
      } catch (_) {
        // Ignore broken optional jsLib blocks safely.
      }
    }

    final needsAsync = _asyncJavaCallPattern.hasMatch(trimmed) ||
        trimmed.contains('await ');

    try {
      dynamic out;
      if (needsAsync) {
        final rewritten = _rewriteAsyncJs(trimmed);
        final wrapped = _wrapAsyncBody(
          rewritten,
          hasTopLevelReturn: _hasTopLevelReturn(rewritten),
        );
        out = await interpreter.evalAsyncToDart(wrapped);
      } else if (_hasTopLevelReturn(trimmed)) {
        out = interpreter.evalToDart('(function() {\n$trimmed\n})();');
      } else {
        out = interpreter.evalToDart(trimmed);
      }

      if (out == null) {
        out = interpreter.getGlobal('result');
      }
      return _unwrapJsReturn(out, domRegistry);
    } catch (error) {
      throw UnsupportedRuleException('JS rule execution failed: $error');
    }
  }

  static const String _bootstrapJsShims = r'''
    java.ajax = function(u) { return sendMessageAsync('__http__', 'ajax', String(u == null ? '' : u)); };
    java.get = function(u, h) { return sendMessageAsync('__http__', 'get', String(u == null ? '' : u), h || {}); };
    java.post = function(u, b, h) { return sendMessageAsync('__http__', 'post', String(u == null ? '' : u), b == null ? '' : b, h || {}); };
    java.connect = function(u) { return sendMessageAsync('__http__', 'connect', String(u == null ? '' : u)); };
    java.webView = function(html, url, js) { return sendMessageAsync('__webview__', 'webView', html == null ? '' : String(html), url == null ? '' : String(url), js == null ? '' : String(js)); };
    java.webViewGetSource = function(html, url, regex) { return sendMessageAsync('__webview__', 'webViewGetSource', html == null ? '' : String(html), url == null ? '' : String(url), regex == null ? '' : String(regex)); };
    java.webViewGetOverrideUrl = function(html, url, regex) { return sendMessageAsync('__webview__', 'webViewGetOverrideUrl', html == null ? '' : String(html), url == null ? '' : String(url), regex == null ? '' : String(regex)); };
    java.startBrowser = function(url, title) { return sendMessageAsync('__browser__', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.startBrowserAwait = function(url, title) { return sendMessageAsync('__browser__', url == null ? '' : String(url), title == null ? '' : String(title)); };

    function __JavaArrayList(init) {
      this.__legadoArrayList = true;
      this._items = Array.isArray(init) ? init.slice() : [];
    }
    __JavaArrayList.prototype.add = function(item) { this._items.push(item); return true; };
    __JavaArrayList.prototype.addAll = function(other) {
      var list = other && other._items ? other._items : (Array.isArray(other) ? other : []);
      for (var i = 0; i < list.length; i++) this._items.push(list[i]);
      return true;
    };
    __JavaArrayList.prototype.get = function(i) { return this._items[i]; };
    __JavaArrayList.prototype.set = function(i, v) { var old = this._items[i]; this._items[i] = v; return old; };
    __JavaArrayList.prototype.size = function() { return this._items.length; };
    __JavaArrayList.prototype.isEmpty = function() { return this._items.length === 0; };
    __JavaArrayList.prototype.contains = function(v) { return this._items.indexOf(v) >= 0; };
    __JavaArrayList.prototype.indexOf = function(v) { return this._items.indexOf(v); };
    __JavaArrayList.prototype.clear = function() { this._items = []; };
    __JavaArrayList.prototype.toArray = function() { return this._items.slice(); };

    function __JavaHashMap(initObj) {
      this._map = {};
      if (initObj && typeof initObj === 'object') {
        var ks = Object.keys(initObj);
        for (var i = 0; i < ks.length; i++) this._map[ks[i]] = initObj[ks[i]];
      }
    }
    __JavaHashMap.prototype.put = function(k, v) { this._map[String(k)] = v; return v; };
    __JavaHashMap.prototype.get = function(k) { return this._map[String(k)]; };
    __JavaHashMap.prototype.containsKey = function(k) { return Object.prototype.hasOwnProperty.call(this._map, String(k)); };
    __JavaHashMap.prototype.keySet = function() {
      var keys = Object.keys(this._map);
      return {
        iterator: function() {
          var idx = 0;
          return {
            hasNext: function() { return idx < keys.length; },
            next: function() { return keys[idx++]; }
          };
        }
      };
    };

    source.getLoginInfoMap = function() {
      var raw = String(source.getVariable() || '');
      var parsed = {};
      try {
        var obj = JSON.parse(raw);
        if (obj && typeof obj === 'object') parsed = obj;
      } catch (e) {}
      return new __JavaHashMap(parsed);
    };

    function __JsoupElement(id) {
      this.__legadoDomId = Number(id);
    }
    __JsoupElement.prototype.select = function(css) {
      return new __JsoupElements(__dom_select(this.__legadoDomId, String(css == null ? '' : css)));
    };
    __JsoupElement.prototype.attr = function(name) {
      return __dom_attr(this.__legadoDomId, String(name == null ? '' : name));
    };
    __JsoupElement.prototype.text = function() {
      return __dom_text(this.__legadoDomId);
    };
    __JsoupElement.prototype.ownText = function() {
      return __dom_ownText(this.__legadoDomId);
    };
    __JsoupElement.prototype.html = function() {
      return __dom_html(this.__legadoDomId);
    };
    __JsoupElement.prototype.outerHtml = function() {
      return __dom_outerHtml(this.__legadoDomId);
    };
    __JsoupElement.prototype.children = function() {
      return new __JsoupElements(__dom_children(this.__legadoDomId));
    };
    __JsoupElement.prototype.tagName = function() {
      return __dom_tagName(this.__legadoDomId);
    };
    __JsoupElement.prototype.toString = function() {
      return __dom_outerHtml(this.__legadoDomId);
    };

    function __JsoupElements(ids) {
      this.__legadoDomIds = Array.isArray(ids) ? ids : [];
      this.length = this.__legadoDomIds.length;
    }
    __JsoupElements.prototype.size = function() { return this.__legadoDomIds.length; };
    __JsoupElements.prototype.isEmpty = function() { return this.__legadoDomIds.length === 0; };
    __JsoupElements.prototype.get = function(i) {
      if (i < 0 || i >= this.__legadoDomIds.length) return null;
      return new __JsoupElement(this.__legadoDomIds[i]);
    };
    __JsoupElements.prototype.first = function() {
      return this.__legadoDomIds.length > 0 ? new __JsoupElement(this.__legadoDomIds[0]) : null;
    };
    __JsoupElements.prototype.last = function() {
      return this.__legadoDomIds.length > 0 ? new __JsoupElement(this.__legadoDomIds[this.__legadoDomIds.length - 1]) : null;
    };
    __JsoupElements.prototype.select = function(css) {
      var merged = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) {
        var sub = __dom_select(this.__legadoDomIds[i], String(css == null ? '' : css));
        for (var j = 0; j < sub.length; j++) merged.push(sub[j]);
      }
      return new __JsoupElements(merged);
    };
    __JsoupElements.prototype.attr = function(name) {
      return this.__legadoDomIds.length > 0 ? __dom_attr(this.__legadoDomIds[0], String(name == null ? '' : name)) : '';
    };
    __JsoupElements.prototype.text = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) {
        var t = __dom_text(this.__legadoDomIds[i]);
        if (t) parts.push(t);
      }
      return parts.join('\n');
    };
    __JsoupElements.prototype.html = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) parts.push(__dom_html(this.__legadoDomIds[i]));
      return parts.join('\n');
    };
    __JsoupElements.prototype.outerHtml = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) parts.push(__dom_outerHtml(this.__legadoDomIds[i]));
      return parts.join('\n');
    };
    __JsoupElements.prototype.eachText = function() {
      var list = new __JavaArrayList();
      for (var i = 0; i < this.__legadoDomIds.length; i++) list.add(__dom_text(this.__legadoDomIds[i]));
      return list;
    };
    __JsoupElements.prototype.toString = function() { return this.outerHtml(); };

    java.getElements = function(rule) {
      var res = __dom_getElements(String(rule == null ? '' : rule));
      if (res && Array.isArray(res.domIds)) {
        return new __JsoupElements(res.domIds);
      }
      return Array.isArray(res) ? res : [];
    };

    var Packages = {
      java: {
        util: {
          ArrayList: __JavaArrayList,
          HashMap: __JavaHashMap,
          LinkedHashMap: __JavaHashMap
        },
        lang: { String: String },
        net: {
          URLEncoder: { encode: function(s) { return encodeURIComponent(String(s == null ? '' : s)); } },
          URLDecoder: { decode: function(s) { return decodeURIComponent(String(s == null ? '' : s)); } }
        }
      },
      org: {
        jsoup: {
          Jsoup: {
            parse: function(h) { return new __JsoupElement(__dom_parse(String(h == null ? '' : h))); }
          }
        }
      }
    };
    var org = Packages.org;
    java.util = Packages.java.util;
  ''';

  static dynamic _unwrapJsReturn(dynamic raw, List<dom.Element> domRegistry) {
    if (raw is Map) {
      if (raw['__legadoArrayList'] == true && raw['_items'] is List) {
        final items = raw['_items'] as List;
        return items
            .map((e) => _unwrapJsReturn(e, domRegistry))
            .toList(growable: false);
      }
      final domIds = raw['__legadoDomIds'];
      if (domIds is List) {
        final resolved = <dom.Element>[];
        for (final item in domIds) {
          final id = item is num ? item.toInt() : int.tryParse('$item');
          if (id != null && id >= 0 && id < domRegistry.length) {
            resolved.add(domRegistry[id]);
          }
        }
        return resolved;
      }
      final singleId = raw['__legadoDomId'];
      if (singleId is num) {
        final id = singleId.toInt();
        if (id >= 0 && id < domRegistry.length) {
          return domRegistry[id];
        }
      }
      return raw;
    }
    if (raw is List) {
      return raw
          .map((e) => _unwrapJsReturn(e, domRegistry))
          .toList(growable: false);
    }
    return raw;
  }

  static bool _hasTopLevelReturn(String code) {
    var braceDepth = 0;
    var i = 0;
    while (i < code.length) {
      final ch = code.codeUnitAt(i);
      if (ch == 0x2F && i + 1 < code.length) {
        final next = code.codeUnitAt(i + 1);
        if (next == 0x2F) {
          i = code.indexOf('\n', i + 2);
          if (i < 0) {
            break;
          }
          i++;
          continue;
        }
        if (next == 0x2A) {
          final end = code.indexOf('*/', i + 2);
          if (end < 0) {
            break;
          }
          i = end + 2;
          continue;
        }
      }
      if (ch == 0x27 || ch == 0x22 || ch == 0x60) {
        i = _skipQuoted(code, i, ch);
        continue;
      }
      if (ch == 0x7B) {
        braceDepth++;
        i++;
        continue;
      }
      if (ch == 0x7D) {
        if (braceDepth > 0) {
          braceDepth--;
        }
        i++;
        continue;
      }
      if (braceDepth == 0 && _matchesWordAt(code, i, 'return')) {
        return true;
      }
      i++;
    }
    return false;
  }

  static int _skipQuoted(String code, int start, int quoteUnit) {
    var i = start + 1;
    while (i < code.length) {
      final c = code.codeUnitAt(i);
      if (c == 0x5C) {
        i += 2;
        continue;
      }
      if (c == quoteUnit) {
        return i + 1;
      }
      i++;
    }
    return code.length;
  }

  static bool _matchesWordAt(String text, int index, String word) {
    if (index + word.length > text.length) {
      return false;
    }
    if (!text.startsWith(word, index)) {
      return false;
    }
    if (index > 0 && _isIdentChar(text.codeUnitAt(index - 1))) {
      return false;
    }
    final after = index + word.length;
    if (after < text.length && _isIdentChar(text.codeUnitAt(after))) {
      return false;
    }
    return true;
  }

  static bool _isIdentChar(int c) {
    return (c >= 0x30 && c <= 0x39) ||
        (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x61 && c <= 0x7A) ||
        c == 0x5F ||
        c == 0x24;
  }

  static String _rewriteAsyncJs(String code) {
    var rewritten = code.replaceAllMapped(
      _asyncJavaCallPattern,
      (m) => 'await java.${m.group(1)}(',
    );
    final fnDeclPattern = RegExp(
      r'(?<!async\s+)\bfunction\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*\(',
    );
    final asyncFnNames = <String>{};
    final edits = <({int start, int end, String replacement})>[];
    for (final match in fnDeclPattern.allMatches(rewritten)) {
      final name = match.group(1)!;
      final bodyOpen = rewritten.indexOf('{', match.end);
      if (bodyOpen < 0) {
        continue;
      }
      final bodyClose = _findMatchingBrace(rewritten, bodyOpen);
      if (bodyClose < 0) {
        continue;
      }
      final body = rewritten.substring(bodyOpen, bodyClose + 1);
      if (RegExp(r'\bawait\b').hasMatch(body)) {
        asyncFnNames.add(name);
        edits.add(
          (
            start: match.start,
            end: match.start + 'function'.length,
            replacement: 'async function',
          ),
        );
      }
    }
    for (var i = edits.length - 1; i >= 0; i--) {
      final e = edits[i];
      rewritten = rewritten.replaceRange(e.start, e.end, e.replacement);
    }
    for (final fnName in asyncFnNames) {
      final callPattern = RegExp(
        '(?<!function\\s)(?<!await\\s)(?<!\\.)\\b${RegExp.escape(fnName)}\\s*\\(',
      );
      rewritten = rewritten.replaceAllMapped(
        callPattern,
        (m) => 'await $fnName(',
      );
    }
    return rewritten;
  }

  static int _findMatchingBrace(String code, int openIndex) {
    var depth = 0;
    var i = openIndex;
    while (i < code.length) {
      final ch = code.codeUnitAt(i);
      if (ch == 0x27 || ch == 0x22 || ch == 0x60) {
        i = _skipQuoted(code, i, ch);
        continue;
      }
      if (ch == 0x7B) {
        depth++;
      } else if (ch == 0x7D) {
        depth--;
        if (depth == 0) {
          return i;
        }
      }
      i++;
    }
    return -1;
  }

  String _wrapAsyncBody(String code, {required bool hasTopLevelReturn}) {
    if (hasTopLevelReturn) {
      return '(async function() {\n$code\n})();';
    }
    final lines = code
        .split('\n')
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty && !l.trim().startsWith('//'))
        .toList();
    if (lines.isEmpty) {
      return '(async function() { return result; })();';
    }
    final last = lines.last.trim();
    final startsStatement = RegExp(
      r'^(?:var|let|const|if|else|for|while|do|switch|try|catch|finally|function|async|class|throw|break|continue|return)\b',
    ).hasMatch(last);
    if (!startsStatement && !last.endsWith('}') && !last.endsWith('{')) {
      final cleanExpr =
          last.endsWith(';') ? last.substring(0, last.length - 1).trim() : last;
      lines[lines.length - 1] = 'return ($cleanExpr);';
    } else {
      lines.add('return typeof result !== "undefined" ? result : undefined;');
    }
    return '(async function() {\n${lines.join('\n')}\n})();';
  }

  Future<String> resolveJsPlaceholders({
    required String template,
    required BookSource source,
    String? keyword,
    int page = 1,
  }) async {
    var result = template.trim();
    if (result.isEmpty) {
      return '';
    }

    if (containsJs(result)) {
      final evaluated = await evaluateRuleChain(
        rule: result,
        initialInput: keyword ?? '',
        source: source,
        baseUrl: source.url,
        keyword: keyword,
        page: page,
      );
      result = _stringifyDynamic(evaluated);
    }

    if (!result.contains('{{')) {
      return result;
    }

    final matches = _placeholderPattern.allMatches(result).toList();
    final buffer = StringBuffer();
    var cursor = 0;
    for (final match in matches) {
      buffer.write(result.substring(cursor, match.start));
      final expr = (match.group(1) ?? '').trim();
      if (expr == 'key' || expr == 'page') {
        buffer.write(match.group(0));
      } else {
        final evaluated = await evaluateScript(
          script: expr,
          result: keyword ?? '',
          source: source,
          baseUrl: source.url,
          keyword: keyword,
          page: page,
        );
        buffer.write(_stringifyDynamic(evaluated));
      }
      cursor = match.end;
    }
    buffer.write(result.substring(cursor));
    return buffer.toString();
  }

  Future<dynamic> evaluateRuleChain({
    required String rule,
    required dynamic initialInput,
    BookSource? source,
    Book? book,
    BookChapter? chapter,
    String baseUrl = '',
    String? keyword,
    int page = 1,
    bool expectElements = false,
  }) async {
    final trimmed = rule.trim();
    if (trimmed.isEmpty) {
      return initialInput;
    }

    var current = initialInput;
    final rest = trimmed;

    final firstJsTag = _jsBlockTagPattern.firstMatch(rest);
    if (firstJsTag != null) {
      final before = rest.substring(0, firstJsTag.start).trim();
      if (before.isNotEmpty) {
        current = expectElements
            ? LegadoRuleAnalyzer.selectElements(current, before)
            : LegadoRuleAnalyzer.selectString(
                current,
                before,
                baseUrl: baseUrl,
              );
      }

      var cursor = firstJsTag.start;
      for (final m in _jsBlockTagPattern.allMatches(rest)) {
        final gap = rest.substring(cursor, m.start).trim();
        if (gap.isNotEmpty) {
          current = _applyNonJsGap(
            gap,
            current,
            baseUrl: baseUrl,
            expectElements: expectElements,
          );
        }
        current = await evaluateScript(
          script: m.group(1) ?? '',
          result: current,
          source: source,
          book: book,
          chapter: chapter,
          baseUrl: baseUrl,
          keyword: keyword,
          page: page,
        );
        cursor = m.end;
      }

      final tail = rest.substring(cursor).trim();
      if (tail.isNotEmpty) {
        if (_atJsPattern.hasMatch(tail)) {
          return evaluateRuleChain(
            rule: tail,
            initialInput: current,
            source: source,
            book: book,
            chapter: chapter,
            baseUrl: baseUrl,
            keyword: keyword,
            page: page,
            expectElements: expectElements,
          );
        }
        return _applyNonJsGap(
          tail,
          current,
          baseUrl: baseUrl,
          expectElements: expectElements,
        );
      }
      return current;
    }

    final atJsMatch = _atJsPattern.firstMatch(rest);
    if (atJsMatch != null) {
      final selectorPart = rest.substring(0, atJsMatch.start).trim();
      final jsCode = rest.substring(atJsMatch.end).trim();
      if (selectorPart.isNotEmpty) {
        current = expectElements
            ? LegadoRuleAnalyzer.selectElements(current, selectorPart)
            : LegadoRuleAnalyzer.selectString(
                current,
                selectorPart,
                baseUrl: baseUrl,
              );
      }
      return evaluateScript(
        script: jsCode,
        result: current,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
    }

    return expectElements
        ? LegadoRuleAnalyzer.selectElements(current, trimmed)
        : LegadoRuleAnalyzer.selectString(current, trimmed, baseUrl: baseUrl);
  }

  dynamic _applyNonJsGap(
    String gap,
    dynamic input, {
    required String baseUrl,
    required bool expectElements,
  }) {
    final normalized = gap.startsWith('@') ? gap.substring(1).trim() : gap;
    if (normalized.isEmpty) {
      return input;
    }
    return expectElements
        ? LegadoRuleAnalyzer.selectElements(input, normalized)
        : LegadoRuleAnalyzer.selectString(input, normalized, baseUrl: baseUrl);
  }

  static dynamic _sanitizeForJs(dynamic value) {
    if (value is dom.Element) {
      return value.outerHtml;
    }
    if (value is dom.Document) {
      return value.outerHtml;
    }
    if (value is List) {
      return value.map(_sanitizeForJs).toList(growable: false);
    }
    return value;
  }

  static String _stringifyDynamic(dynamic value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    if (value is dom.Element) {
      return value.text.trim();
    }
    if (value is List || value is Map) {
      try {
        return jsonEncode(value);
      } catch (_) {
        return value.toString();
      }
    }
    return value.toString();
  }

  static Map<String, String> _toStringMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, String>{};
    }
    final map = <String, String>{};
    for (final entry in raw.entries) {
      if (entry.key != null && entry.value != null) {
        map[entry.key.toString()] = entry.value.toString();
      }
    }
    return map;
  }

  static String _hexDecode(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty || clean.length.isOdd) {
      return '';
    }
    try {
      final bytes = <int>[];
      for (var i = 0; i < clean.length; i += 2) {
        bytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }
}
