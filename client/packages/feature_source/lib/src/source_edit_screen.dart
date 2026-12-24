import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class BookSourceEditScreen extends StatefulWidget {
  const BookSourceEditScreen({
    super.key,
    this.initialSource,
    required this.onSave,
    this.onOpenDebug,
  });

  final BookSource? initialSource;
  final Future<void> Function(BookSource source) onSave;
  final ValueChanged<BookSource>? onOpenDebug;

  @override
  State<BookSourceEditScreen> createState() => _BookSourceEditScreenState();
}

class _BookSourceEditScreenState extends State<BookSourceEditScreen> {
  // Shared metadata
  late final TextEditingController _nameC;
  late final TextEditingController _urlC;
  late final TextEditingController _groupC;
  late final TextEditingController _weightC;

  // Legado-only base fields
  late final TextEditingController _commentC;
  late final TextEditingController _headerC;
  late final TextEditingController _jsLibC;
  late final TextEditingController _loginUrlC;
  late final TextEditingController _loginUiC;

  // Legado search fields
  late final TextEditingController _searchUrlC;
  late final TextEditingController _sBookListC;
  late final TextEditingController _sNameC;
  late final TextEditingController _sAuthorC;
  late final TextEditingController _sKindC;
  late final TextEditingController _sIntroC;
  late final TextEditingController _sLastChapterC;
  late final TextEditingController _sBookUrlC;
  late final TextEditingController _sCoverUrlC;

  // Legado explore fields
  late final TextEditingController _exploreUrlC;
  late final TextEditingController _eBookListC;
  late final TextEditingController _eNameC;
  late final TextEditingController _eAuthorC;
  late final TextEditingController _eKindC;
  late final TextEditingController _eLastChapterC;
  late final TextEditingController _eBookUrlC;
  late final TextEditingController _eCoverUrlC;

  // Legado bookInfo fields
  late final TextEditingController _iInitC;
  late final TextEditingController _iNameC;
  late final TextEditingController _iAuthorC;
  late final TextEditingController _iIntroC;
  late final TextEditingController _iKindC;
  late final TextEditingController _iLastChapterC;
  late final TextEditingController _iCoverUrlC;
  late final TextEditingController _iTocUrlC;

  // Legado toc fields
  late final TextEditingController _tChapterListC;
  late final TextEditingController _tChapterNameC;
  late final TextEditingController _tChapterUrlC;
  late final TextEditingController _tIsVolumeC;
  late final TextEditingController _tNextTocUrlC;

  // Legado content fields
  late final TextEditingController _cContentC;
  late final TextEditingController _cNextContentUrlC;
  late final TextEditingController _cReplaceRegexC;

  // QYSG-only fields
  late final TextEditingController _qysgAuthorC;
  late final TextEditingController _qysgHtmlC;

  // Legado raw JSON tab
  late final TextEditingController _rawJsonC;

  late BookSourceFormat _format;
  late BookSourceType _type;
  late bool _enabled;
  late bool _enabledExplore;

  // QYSG-only flags
  bool _qysgLogin = false;
  bool _qysgHelp = false;
  bool _qysgCustomButton = false;
  bool _qysgEventListener = false;

  bool _saving = false;
  bool _jsonTabDirty = false;
  bool _suppressJsonDirty = false;

  bool get _isEditing => widget.initialSource != null;
  bool get _isQysg => _format == BookSourceFormat.qysg;

  @override
  void initState() {
    super.initState();
    final s = widget.initialSource ??
        const BookSource(url: '', name: '', group: '默认');

    _nameC = TextEditingController();
    _urlC = TextEditingController();
    _groupC = TextEditingController();
    _weightC = TextEditingController();
    _commentC = TextEditingController();
    _headerC = TextEditingController();
    _jsLibC = TextEditingController();
    _loginUrlC = TextEditingController();
    _loginUiC = TextEditingController();

    _searchUrlC = TextEditingController();
    _sBookListC = TextEditingController();
    _sNameC = TextEditingController();
    _sAuthorC = TextEditingController();
    _sKindC = TextEditingController();
    _sIntroC = TextEditingController();
    _sLastChapterC = TextEditingController();
    _sBookUrlC = TextEditingController();
    _sCoverUrlC = TextEditingController();

    _exploreUrlC = TextEditingController();
    _eBookListC = TextEditingController();
    _eNameC = TextEditingController();
    _eAuthorC = TextEditingController();
    _eKindC = TextEditingController();
    _eLastChapterC = TextEditingController();
    _eBookUrlC = TextEditingController();
    _eCoverUrlC = TextEditingController();

    _iInitC = TextEditingController();
    _iNameC = TextEditingController();
    _iAuthorC = TextEditingController();
    _iIntroC = TextEditingController();
    _iKindC = TextEditingController();
    _iLastChapterC = TextEditingController();
    _iCoverUrlC = TextEditingController();
    _iTocUrlC = TextEditingController();

    _tChapterListC = TextEditingController();
    _tChapterNameC = TextEditingController();
    _tChapterUrlC = TextEditingController();
    _tIsVolumeC = TextEditingController();
    _tNextTocUrlC = TextEditingController();

    _cContentC = TextEditingController();
    _cNextContentUrlC = TextEditingController();
    _cReplaceRegexC = TextEditingController();

    _qysgAuthorC = TextEditingController();
    _qysgHtmlC = TextEditingController();
    _qysgHtmlC.addListener(() {
      if (mounted && _isQysg) {
        setState(() {});
      }
    });

    _rawJsonC = TextEditingController();
    _rawJsonC.addListener(() {
      if (!_suppressJsonDirty && !_jsonTabDirty) {
        _jsonTabDirty = true;
      }
    });

    _populateFromSource(s);
  }

  Map<String, Object?> _decodeRawMap(String? rawJson) {
    if (rawJson == null || !rawJson.trim().startsWith('{')) {
      return const <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        return <String, Object?>{
          for (final entry in decoded.entries)
            entry.key.toString(): entry.value,
        };
      }
    } catch (_) {}
    return const <String, Object?>{};
  }

  static bool _asBool(Object? value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final norm = value.trim().toLowerCase();
      if (norm == 'true' || norm == '1' || norm == 'yes') return true;
      if (norm == 'false' || norm == '0' || norm == 'no') return false;
    }
    return fallback;
  }

  void _populateFromSource(BookSource source) {
    final s = source;
    final rawMap = _decodeRawMap(s.rawJson);

    _format = s.isQysg ? BookSourceFormat.qysg : BookSourceFormat.legado;
    _type = s.type;
    _enabled = s.enabled;
    _enabledExplore = s.enabledExplore;

    _nameC.text = s.name;
    _urlC.text = s.url;
    _groupC.text = s.group == '默认' && s.isQysg && rawMap.containsKey('bookSourceGroup')
        ? (rawMap['bookSourceGroup']?.toString() ?? '')
        : s.group;
    _weightC.text = '${s.weight}';
    _commentC.text = s.comment;
    _headerC.text = s.header ?? '';
    _jsLibC.text = s.jsLib ?? '';
    _loginUrlC.text = s.loginUrl ?? '';
    _loginUiC.text = s.loginUi ?? '';

    _qysgLogin = _asBool(
      rawMap['login'],
      fallback: (s.loginUrl?.trim().isNotEmpty ?? false) ||
          (s.loginUi?.trim().isNotEmpty ?? false),
    );
    _qysgHelp = _asBool(rawMap['help'], fallback: false);
    _qysgCustomButton = _asBool(rawMap['customButton'], fallback: false);
    _qysgEventListener = _asBool(rawMap['eventListener'], fallback: false);

    final rawAuthor = rawMap['author']?.toString().trim() ?? '';
    if (rawAuthor.isNotEmpty) {
      _qysgAuthorC.text = rawAuthor;
    } else {
      final firstLine = s.comment.split('\n').first.trim();
      final match = RegExp(r'^作者\s*[:：]\s*(.+)$').firstMatch(firstLine);
      _qysgAuthorC.text = match?.group(1)?.trim() ?? '';
    }
    _qysgHtmlC.text = s.qysgHtml ?? '';

    _searchUrlC.text = s.searchUrl ?? '';
    _sBookListC.text = s.ruleSearch?.bookList ?? '';
    _sNameC.text = s.ruleSearch?.name ?? '';
    _sAuthorC.text = s.ruleSearch?.author ?? '';
    _sKindC.text = s.ruleSearch?.kind ?? '';
    _sIntroC.text = s.ruleSearch?.intro ?? '';
    _sLastChapterC.text = s.ruleSearch?.lastChapter ?? '';
    _sBookUrlC.text = s.ruleSearch?.bookUrl ?? '';
    _sCoverUrlC.text = s.ruleSearch?.coverUrl ?? '';

    _exploreUrlC.text = s.exploreUrl ?? '';
    _eBookListC.text = s.ruleExplore?.bookList ?? '';
    _eNameC.text = s.ruleExplore?.name ?? '';
    _eAuthorC.text = s.ruleExplore?.author ?? '';
    _eKindC.text = s.ruleExplore?.kind ?? '';
    _eLastChapterC.text = s.ruleExplore?.lastChapter ?? '';
    _eBookUrlC.text = s.ruleExplore?.bookUrl ?? '';
    _eCoverUrlC.text = s.ruleExplore?.coverUrl ?? '';

    _iInitC.text = s.ruleBookInfo?.init ?? '';
    _iNameC.text = s.ruleBookInfo?.name ?? '';
    _iAuthorC.text = s.ruleBookInfo?.author ?? '';
    _iIntroC.text = s.ruleBookInfo?.intro ?? '';
    _iKindC.text = s.ruleBookInfo?.kind ?? '';
    _iLastChapterC.text = s.ruleBookInfo?.lastChapter ?? '';
    _iCoverUrlC.text = s.ruleBookInfo?.coverUrl ?? '';
    _iTocUrlC.text = s.ruleBookInfo?.tocUrl ?? '';

    _tChapterListC.text = s.ruleToc?.chapterList ?? '';
    _tChapterNameC.text = s.ruleToc?.chapterName ?? '';
    _tChapterUrlC.text = s.ruleToc?.chapterUrl ?? '';
    _tIsVolumeC.text = s.ruleToc?.isVolume ?? '';
    _tNextTocUrlC.text = s.ruleToc?.nextTocUrl ?? '';

    _cContentC.text = s.ruleContent?.content ?? '';
    _cNextContentUrlC.text = s.ruleContent?.nextContentUrl ?? '';
    _cReplaceRegexC.text = s.ruleContent?.replaceRegex ?? '';

    _suppressJsonDirty = true;
    try {
      _rawJsonC.text = const JsonEncoder.withIndent('  ')
          .convert(s.toLegadoJson());
    } finally {
      _suppressJsonDirty = false;
      _jsonTabDirty = false;
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _nameC,
      _urlC,
      _groupC,
      _weightC,
      _commentC,
      _headerC,
      _jsLibC,
      _loginUrlC,
      _loginUiC,
      _searchUrlC,
      _sBookListC,
      _sNameC,
      _sAuthorC,
      _sKindC,
      _sIntroC,
      _sLastChapterC,
      _sBookUrlC,
      _sCoverUrlC,
      _exploreUrlC,
      _eBookListC,
      _eNameC,
      _eAuthorC,
      _eKindC,
      _eLastChapterC,
      _eBookUrlC,
      _eCoverUrlC,
      _iInitC,
      _iNameC,
      _iAuthorC,
      _iIntroC,
      _iKindC,
      _iLastChapterC,
      _iCoverUrlC,
      _iTocUrlC,
      _tChapterListC,
      _tChapterNameC,
      _tChapterUrlC,
      _tIsVolumeC,
      _tNextTocUrlC,
      _cContentC,
      _cNextContentUrlC,
      _cReplaceRegexC,
      _qysgAuthorC,
      _qysgHtmlC,
      _rawJsonC,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  BookSearchRule? _buildSearchRule() {
    final prev = widget.initialSource?.ruleSearch;
    final r = BookSearchRule(
      bookList: _opt(_sBookListC),
      name: _opt(_sNameC),
      author: _opt(_sAuthorC),
      kind: _opt(_sKindC),
      wordCount: prev?.wordCount,
      intro: _opt(_sIntroC),
      lastChapter: _opt(_sLastChapterC),
      bookUrl: _opt(_sBookUrlC),
      coverUrl: _opt(_sCoverUrlC),
    );
    return r.toJson().isEmpty ? null : r;
  }

  BookSearchRule? _buildExploreRule() {
    final prev = widget.initialSource?.ruleExplore;
    final r = BookSearchRule(
      bookList: _opt(_eBookListC),
      name: _opt(_eNameC),
      author: _opt(_eAuthorC),
      kind: _opt(_eKindC),
      wordCount: prev?.wordCount,
      intro: prev?.intro,
      lastChapter: _opt(_eLastChapterC),
      bookUrl: _opt(_eBookUrlC),
      coverUrl: _opt(_eCoverUrlC),
    );
    return r.toJson().isEmpty ? null : r;
  }

  BookInfoRule? _buildInfoRule() {
    final prev = widget.initialSource?.ruleBookInfo;
    final r = BookInfoRule(
      init: _opt(_iInitC),
      name: _opt(_iNameC),
      author: _opt(_iAuthorC),
      intro: _opt(_iIntroC),
      kind: _opt(_iKindC),
      wordCount: prev?.wordCount,
      lastChapter: _opt(_iLastChapterC),
      coverUrl: _opt(_iCoverUrlC),
      tocUrl: _opt(_iTocUrlC),
      canReName: prev?.canReName,
    );
    return r.toJson().isEmpty ? null : r;
  }

  BookTocRule? _buildTocRule() {
    final prev = widget.initialSource?.ruleToc;
    final r = BookTocRule(
      preUpdateJs: prev?.preUpdateJs,
      chapterList: _opt(_tChapterListC),
      chapterName: _opt(_tChapterNameC),
      chapterUrl: _opt(_tChapterUrlC),
      isVolume: _opt(_tIsVolumeC),
      formatJs: prev?.formatJs,
      nextTocUrl: _opt(_tNextTocUrlC),
    );
    return r.toJson().isEmpty ? null : r;
  }

  BookContentRule? _buildContentRule() {
    final prev = widget.initialSource?.ruleContent;
    final r = BookContentRule(
      content: _opt(_cContentC),
      nextContentUrl: _opt(_cNextContentUrlC),
      webJs: prev?.webJs,
      sourceRegex: prev?.sourceRegex,
      replaceRegex: _opt(_cReplaceRegexC),
      title: prev?.title,
    );
    return r.toJson().isEmpty ? null : r;
  }

  String _mergeRawJson(
    BookSource base,
    String? previousRawJson, {
    Map<String, Object?> extra = const <String, Object?>{},
  }) {
    final merged = <String, Object?>{
      ..._decodeRawMap(previousRawJson),
      ...base.toLegadoJson(),
      ...extra,
    };
    return jsonEncode(merged);
  }

  BookSource _collectQysgSource() {
    final initial = widget.initialSource;
    final html = _qysgHtmlC.text.trim();
    final isRemote = BookSource.looksLikeQysgRemoteHtmlUrl(html);
    final urlText = _urlC.text.trim();
    final nameText = _nameC.text.trim();
    final groupText = _groupC.text.trim();
    final authorText = _qysgAuthorC.text.trim();
    final weightVal = int.tryParse(_weightC.text.trim()) ?? initial?.weight ?? 0;

    BookSource base;
    if (html.isNotEmpty && !isRemote && BookSource.looksLikeQysgHtml(html)) {
      final parsed = BookSource.fromQysgHtml(
        html,
        sourceUrlHint: urlText.isEmpty ? initial?.url : urlText,
        fallbackName: nameText.isEmpty ? initial?.name : nameText,
        groupOverride: groupText.isEmpty ? null : groupText,
      );
      base = parsed.copyWith(
        url: urlText.isEmpty ? parsed.url : urlText,
        name: nameText.isEmpty ? parsed.name : nameText,
        group: groupText.isEmpty ? '默认' : groupText,
        type: _type,
        format: BookSourceFormat.qysg,
        qysgHtml: html,
        enabled: _enabled,
        enabledExplore: _enabledExplore,
        weight: weightVal,
        comment: authorText.isNotEmpty ? '作者: $authorText' : parsed.comment,
        searchUrl: parsed.searchUrl ?? 'qysg://search',
        exploreUrl: _enabledExplore ? (parsed.exploreUrl ?? 'qysg://explore') : null,
        loginUrl: _qysgLogin ? (parsed.loginUrl ?? 'qysg://login') : null,
        variable: initial?.variable ?? '',
      );
    } else {
      base = BookSource(
        url: urlText,
        name: nameText.isEmpty ? urlText : nameText,
        group: groupText.isEmpty ? '默认' : groupText,
        type: _type,
        format: BookSourceFormat.qysg,
        executionPolicy: initial?.executionPolicy ??
            SourceExecutionPolicy.preferLocalFallbackRemote,
        qysgHtml: html,
        enabled: _enabled,
        enabledExplore: _enabledExplore,
        weight: weightVal,
        comment: authorText.isNotEmpty
            ? '作者: $authorText'
            : (initial?.comment ?? ''),
        searchUrl: 'qysg://search',
        exploreUrl: _enabledExplore ? 'qysg://explore' : null,
        loginUrl: _qysgLogin ? (initial?.loginUrl ?? 'qysg://login') : null,
        header: initial?.header,
        jsLib: initial?.jsLib,
        loginUi: initial?.loginUi,
        variable: initial?.variable ?? '',
      );
    }

    final extra = <String, Object?>{
      'bookSourceUrl': base.url,
      'bookSourceName': base.name,
      'bookSourceGroup': groupText,
      'enabled': _enabled,
      'enabledExplore': _enabledExplore,
      'author': authorText,
      'help': _qysgHelp,
      'login': _qysgLogin,
      'customButton': _qysgCustomButton,
      'eventListener': _qysgEventListener,
      'html': html,
      'qysgHtml': html,
      'sourceFormat': 'qysg',
    };
    return base.copyWith(
      rawJson: _mergeRawJson(base, initial?.rawJson, extra: extra),
    );
  }

  BookSource _collectLegadoSource() {
    final rawText = _rawJsonC.text.trim();
    if (_jsonTabDirty && rawText.isNotEmpty) {
      final parsed = BookSource.parseSources(rawText);
      if (parsed.isNotEmpty) {
        return parsed.first;
      }
      throw const FormatException('JSON 源码页有未应用的无效内容，请修正或点击应用');
    }

    final initial = widget.initialSource;
    final base = BookSource(
      url: _urlC.text.trim(),
      name: _nameC.text.trim().isEmpty ? _urlC.text.trim() : _nameC.text.trim(),
      group: _groupC.text.trim().isEmpty ? '默认' : _groupC.text.trim(),
      type: _type,
      format: BookSourceFormat.legado,
      executionPolicy: initial?.executionPolicy ??
          SourceExecutionPolicy.preferLocalFallbackRemote,
      enabled: _enabled,
      enabledExplore: _enabledExplore,
      weight: int.tryParse(_weightC.text.trim()) ?? 0,
      comment: _commentC.text.trim(),
      searchUrl: _opt(_searchUrlC),
      exploreUrl: _opt(_exploreUrlC),
      header: _opt(_headerC),
      jsLib: _opt(_jsLibC),
      loginUrl: _opt(_loginUrlC),
      loginUi: _opt(_loginUiC),
      variable: initial?.variable ?? '',
      ruleSearch: _buildSearchRule(),
      ruleExplore: _buildExploreRule(),
      ruleBookInfo: _buildInfoRule(),
      ruleToc: _buildTocRule(),
      ruleContent: _buildContentRule(),
    );
    return base.copyWith(rawJson: _mergeRawJson(base, initial?.rawJson));
  }

  BookSource _collectSource() =>
      _isQysg ? _collectQysgSource() : _collectLegadoSource();

  Future<void> _save() async {
    final BookSource source;
    try {
      source = _collectSource();
    } catch (error) {
      _showToast('保存失败：$error');
      return;
    }
    if (source.url.trim().isEmpty) {
      _showToast(_isQysg ? '请填写书源 URL' : '请填写书源域名 URL (bookSourceUrl)');
      return;
    }
    if (_isQysg && _qysgHtmlC.text.trim().isEmpty) {
      _showToast('请填写 html 代码或远程网址');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(source);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        _showToast('保存书源失败：$error');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message),
      ),
    );
  }

  void _switchFormat(BookSourceFormat next) {
    if (_format == next) return;
    setState(() => _format = next);
  }

  void _reparseQysgHtml() {
    final html = _qysgHtmlC.text.trim();
    if (html.isEmpty) {
      _showToast('请先填写 HTML 脚本内容');
      return;
    }
    if (BookSource.looksLikeQysgRemoteHtmlUrl(html)) {
      _showToast('当前为远程网址模式，将在运行时自动拉取脚本');
      return;
    }
    if (!BookSource.looksLikeQysgHtml(html)) {
      _showToast('未检测到有效的轻悦时光 HTML 脚本特征');
      return;
    }
    final parsed = BookSource.fromQysgHtml(
      html,
      sourceUrlHint: _opt(_urlC),
      fallbackName: _opt(_nameC),
      groupOverride: _opt(_groupC),
    );
    setState(() {
      if (parsed.name.isNotEmpty) _nameC.text = parsed.name;
      if (parsed.url.isNotEmpty) _urlC.text = parsed.url;
      _type = parsed.type;
      _enabledExplore = parsed.exploreUrl != null;
      _qysgLogin = parsed.loginUrl != null || parsed.loginUi != null;
    });
    _showToast('已从 HTML 同步书源名称、域名和类型');
  }

  void _applyJsonText() {
    try {
      final parsed = BookSource.parseSources(_rawJsonC.text);
      if (parsed.isEmpty) {
        throw const FormatException('未找到有效的 bookSourceUrl 或轻悦时光脚本');
      }
      setState(() => _populateFromSource(parsed.first));
      _showToast('已同步源码到表单');
    } catch (error) {
      _showToast('格式错误: $error');
    }
  }

  void _refreshJsonFromForm() {
    try {
      _jsonTabDirty = false;
      final src = _collectLegadoSource();
      _suppressJsonDirty = true;
      try {
        _rawJsonC.text = const JsonEncoder.withIndent('  ')
            .convert(src.toLegadoJson());
      } finally {
        _suppressJsonDirty = false;
      }
      setState(() {});
    } catch (error) {
      _showToast('刷新 JSON 失败: $error');
    }
  }

  void _formatJsonText() {
    try {
      final decoded = jsonDecode(_rawJsonC.text);
      _rawJsonC.text = const JsonEncoder.withIndent('  ').convert(decoded);
      _showToast('已完成 JSON 格式化');
    } catch (error) {
      _showToast('JSON 格式有误: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final titleText = _isEditing ? '编辑书源' : '新建书源';

    final appBarActions = <Widget>[
      if (widget.onOpenDebug != null)
        IconButton(
          tooltip: '调试书源',
          onPressed: () {
            try {
              widget.onOpenDebug!(_collectSource());
            } catch (error) {
              _showToast('$error');
            }
          },
          icon: const Icon(Icons.bug_report_outlined),
        ),
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: MinimalPill(
          label: _saving ? '保存中...' : '保存',
          selected: true,
          onTap: _saving ? null : _save,
        ),
      ),
    ];

    if (_isQysg) {
      return DefaultTabController(
        key: const ValueKey('source-edit-qysg-tabs'),
        length: 2,
        child: Scaffold(
          backgroundColor: tokens.canvasBg,
          appBar: AppBar(
            title: _EditorTitleBar(
              title: titleText,
              formatLabel: BookSource.looksLikeQysgRemoteHtmlUrl(_qysgHtmlC.text)
                  ? '轻悦时光 · 远程'
                  : '轻悦时光',
            ),
            actions: appBarActions,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(48),
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: CapsuleMaterialTabBar(
                  labels: <String>['基本配置', 'HTML / 网址'],
                ),
              ),
            ),
          ),
          body: TabBarView(
            children: <Widget>[
              _buildQysgBaseTab(),
              _buildQysgHtmlTab(),
            ],
          ),
        ),
      );
    }

    return DefaultTabController(
      key: const ValueKey('source-edit-legado-tabs'),
      length: 7,
      child: Scaffold(
        backgroundColor: tokens.canvasBg,
        appBar: AppBar(
          title: _EditorTitleBar(title: titleText, formatLabel: '阅读'),
          actions: appBarActions,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: CapsuleMaterialTabBar(
                isScrollable: true,
                labels: <String>[
                  '基本',
                  '搜索',
                  '发现',
                  '详情',
                  '目录',
                  '正文',
                  'JSON',
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _buildLegadoBaseTab(),
            _buildLegadoSectionsTab(<_RuleSection>[
              _RuleSection(
                title: '搜索入口',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('搜索地址 (searchUrl)', _searchUrlC, maxLines: 3, hint: '支持 {{key}}、{{page}} 与 <js>'),
                ],
              ),
              _RuleSection(
                title: '列表与字段',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('书籍列表 (bookList)', _sBookListC, maxLines: 2),
                  _RuleFieldSpec('书名 (name)', _sNameC, maxLines: 2),
                  _RuleFieldSpec('作者 (author)', _sAuthorC, maxLines: 2),
                  _RuleFieldSpec('分类标签 (kind)', _sKindC, maxLines: 2),
                  _RuleFieldSpec('简介 (intro)', _sIntroC, maxLines: 2),
                  _RuleFieldSpec('最新章节 (lastChapter)', _sLastChapterC, maxLines: 2),
                  _RuleFieldSpec('详情链接 (bookUrl)', _sBookUrlC, maxLines: 2),
                  _RuleFieldSpec('封面链接 (coverUrl)', _sCoverUrlC, maxLines: 2),
                ],
              ),
            ]),
            _buildLegadoSectionsTab(<_RuleSection>[
              _RuleSection(
                title: '发现入口',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('发现地址规则 (exploreUrl)', _exploreUrlC, maxLines: 5, hint: '支持分组、JSON 数组或 <js> 动态生成'),
                ],
              ),
              _RuleSection(
                title: '列表与字段（留空时复用搜索规则）',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('发现列表 (bookList)', _eBookListC, maxLines: 2),
                  _RuleFieldSpec('书名 (name)', _eNameC, maxLines: 2),
                  _RuleFieldSpec('作者 (author)', _eAuthorC, maxLines: 2),
                  _RuleFieldSpec('分类标签 (kind)', _eKindC, maxLines: 2),
                  _RuleFieldSpec('最新章节 (lastChapter)', _eLastChapterC, maxLines: 2),
                  _RuleFieldSpec('详情链接 (bookUrl)', _eBookUrlC, maxLines: 2),
                  _RuleFieldSpec('封面链接 (coverUrl)', _eCoverUrlC, maxLines: 2),
                ],
              ),
            ]),
            _buildLegadoSectionsTab(<_RuleSection>[
              _RuleSection(
                title: '预处理',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('预处理 (init)', _iInitC, maxLines: 3),
                ],
              ),
              _RuleSection(
                title: '书籍信息',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('书名 (name)', _iNameC, maxLines: 2),
                  _RuleFieldSpec('作者 (author)', _iAuthorC, maxLines: 2),
                  _RuleFieldSpec('简介 (intro)', _iIntroC, maxLines: 2),
                  _RuleFieldSpec('分类标签 (kind)', _iKindC, maxLines: 2),
                  _RuleFieldSpec('最新章节 (lastChapter)', _iLastChapterC, maxLines: 2),
                  _RuleFieldSpec('封面链接 (coverUrl)', _iCoverUrlC, maxLines: 2),
                  _RuleFieldSpec('目录地址 (tocUrl)', _iTocUrlC, maxLines: 2),
                ],
              ),
            ]),
            _buildLegadoSectionsTab(<_RuleSection>[
              _RuleSection(
                title: '目录解析',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('章节列表 (chapterList)', _tChapterListC, maxLines: 3),
                  _RuleFieldSpec('章节名称 (chapterName)', _tChapterNameC, maxLines: 2),
                  _RuleFieldSpec('章节链接 (chapterUrl)', _tChapterUrlC, maxLines: 2),
                  _RuleFieldSpec('卷名标识 (isVolume)', _tIsVolumeC),
                  _RuleFieldSpec('目录下一页 (nextTocUrl)', _tNextTocUrlC, maxLines: 2),
                ],
              ),
            ]),
            _buildLegadoSectionsTab(<_RuleSection>[
              _RuleSection(
                title: '正文解析',
                fields: <_RuleFieldSpec>[
                  _RuleFieldSpec('正文内容 (content)', _cContentC, maxLines: 5),
                  _RuleFieldSpec('正文下一页 (nextContentUrl)', _cNextContentUrlC, maxLines: 2),
                  _RuleFieldSpec('净化正则 (replaceRegex)', _cReplaceRegexC, maxLines: 3),
                ],
              ),
            ]),
            _buildJsonTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatSwitcherCard() {
    if (_isEditing) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FloatingCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _SectionHeader(title: '书源格式'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                MinimalPill(
                  key: const ValueKey('source-format-legado'),
                  label: '阅读 (Legado)',
                  icon: Icons.article_outlined,
                  selected: !_isQysg,
                  onTap: () => _switchFormat(BookSourceFormat.legado),
                ),
                MinimalPill(
                  key: const ValueKey('source-format-qysg'),
                  label: '轻悦时光 (QYSG)',
                  icon: Icons.code_rounded,
                  selected: _isQysg,
                  onTap: () => _switchFormat(BookSourceFormat.qysg),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeSelector() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: BookSourceType.values.map((t) {
        final label = switch (t) {
          BookSourceType.text => '文本',
          BookSourceType.audio => '音频',
          BookSourceType.manga => '漫画',
          BookSourceType.video => '视频',
        };
        return MinimalPill(
          label: label,
          selected: _type == t,
          onTap: () => setState(() => _type = t),
        );
      }).toList(growable: false),
    );
  }

  Widget _buildQysgBaseTab() {
    final tokens = context.tokens;

    return _CenteredEditorList(
      children: <Widget>[
        _buildFormatSwitcherCard(),
        FloatingCard(
          child: Column(
            children: <Widget>[
              MinimalSettingRow(
                title: '需要登录',
                trailing: Switch.adaptive(
                  value: _qysgLogin,
                  onChanged: (v) => setState(() => _qysgLogin = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '启用帮助',
                trailing: Switch.adaptive(
                  value: _qysgHelp,
                  onChanged: (v) => setState(() => _qysgHelp = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '启用书源',
                trailing: Switch.adaptive(
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '启用发现',
                trailing: Switch.adaptive(
                  value: _enabledExplore,
                  onChanged: (v) => setState(() => _enabledExplore = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '定制按钮',
                trailing: Switch.adaptive(
                  value: _qysgCustomButton,
                  onChanged: (v) => setState(() => _qysgCustomButton = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '事件监听',
                trailing: Switch.adaptive(
                  value: _qysgEventListener,
                  onChanged: (v) => setState(() => _qysgEventListener = v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _SectionHeader(title: '基础信息'),
              const SizedBox(height: 12),
              _RuleField(
                label: '书源名称',
                hint: '请输入书源名称',
                controller: _nameC,
              ),
              _RuleField(
                label: '书源 URL（必须为 http 开头的正常网址）',
                hint: 'https://example.com#',
                controller: _urlC,
                monospace: true,
                keyboardType: TextInputType.url,
              ),
              _RuleField(
                label: '作者',
                hint: '请输入作者名称',
                controller: _qysgAuthorC,
              ),
              _RuleField(
                label: '书源分类',
                hint: '请输入书源分类',
                controller: _groupC,
              ),
              _RuleField(
                label: '权重',
                hint: '0',
                controller: _weightC,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 4),
              Text(
                '媒体类型',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              const SizedBox(height: 8),
              _buildTypeSelector(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQysgHtmlTab() {
    final tokens = context.tokens;
    final htmlText = _qysgHtmlC.text.trim();
    final isRemoteUrl = BookSource.looksLikeQysgRemoteHtmlUrl(htmlText);

    return _CenteredEditorList(
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              htmlText.isEmpty
                  ? '尚未填写内容'
                  : (isRemoteUrl
                        ? '远程脚本 URL（运行时自动拉取）'
                        : '内联 HTML 脚本 · ${htmlText.length} 字符'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.inkSecondary,
                  ),
            ),
            Wrap(
              spacing: 8,
              children: <Widget>[
                MinimalPill(
                  label: '复制',
                  icon: Icons.copy_rounded,
                  onTap: htmlText.isEmpty
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: _qysgHtmlC.text));
                          _showToast('已复制源码');
                        },
                ),
                if (!isRemoteUrl)
                  MinimalPill(
                    label: '解析到表单',
                    selected: true,
                    onTap: _reparseQysgHtml,
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: TextField(
            controller: _qysgHtmlC,
            maxLines: 24,
            minLines: 14,
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            enableSuggestions:
                defaultTargetPlatform == TargetPlatform.android,
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: '粘贴 https://.../qreadSource 网址或完整轻悦时光 HTML 代码',
            ),
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 12.5,
              height: 1.45,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLegadoBaseTab() {
    return _CenteredEditorList(
      children: <Widget>[
        _buildFormatSwitcherCard(),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _SectionHeader(title: '开关与类型'),
              const SizedBox(height: 4),
              MinimalSettingRow(
                title: '启用书源',
                trailing: Switch.adaptive(
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                title: '启用发现',
                trailing: Switch.adaptive(
                  value: _enabledExplore,
                  onChanged: (v) => setState(() => _enabledExplore = v),
                ),
              ),
              const HairlineDivider(),
              const SizedBox(height: 10),
              _buildTypeSelector(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _SectionHeader(title: '身份信息'),
              const SizedBox(height: 12),
              _RuleField(label: '书源名称 (bookSourceName)', controller: _nameC),
              _RuleField(
                label: '书源域名 (bookSourceUrl)',
                controller: _urlC,
                monospace: true,
                keyboardType: TextInputType.url,
              ),
              _RuleField(label: '分组 (bookSourceGroup)', controller: _groupC),
              _RuleField(
                label: '权重 (weight)',
                controller: _weightC,
                keyboardType: TextInputType.number,
              ),
              _RuleField(
                label: '备注 (bookSourceComment)',
                controller: _commentC,
                maxLines: 3,
                bottomPadding: 0,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _SectionHeader(title: '网络与脚本'),
              const SizedBox(height: 12),
              _RuleField(
                label: '请求头 JSON (header)',
                controller: _headerC,
                maxLines: 3,
                monospace: true,
              ),
              _RuleField(
                label: 'JS 扩展库 (jsLib)',
                controller: _jsLibC,
                maxLines: 5,
                monospace: true,
                bottomPadding: 0,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _SectionHeader(title: '登录配置'),
              const SizedBox(height: 12),
              _RuleField(
                label: '登录地址 (loginUrl)',
                controller: _loginUrlC,
                maxLines: 2,
                monospace: true,
              ),
              _RuleField(
                label: '自定义 UI (loginUi)',
                controller: _loginUiC,
                maxLines: 4,
                monospace: true,
                bottomPadding: 0,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLegadoSectionsTab(List<_RuleSection> sections) {
    return _CenteredEditorList(
      children: <Widget>[
        for (var i = 0; i < sections.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 12),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SectionHeader(title: sections[i].title),
                const SizedBox(height: 12),
                for (var j = 0; j < sections[i].fields.length; j++)
                  _RuleField(
                    label: sections[i].fields[j].label,
                    hint: sections[i].fields[j].hint,
                    controller: sections[i].fields[j].controller,
                    maxLines: sections[i].fields[j].maxLines,
                    monospace: true,
                    bottomPadding:
                        j == sections[i].fields.length - 1 ? 0 : 12,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildJsonTab() {
    final tokens = context.tokens;
    return _CenteredEditorList(
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: <Widget>[
            MinimalPill(
              label: '格式化',
              icon: Icons.auto_fix_normal_rounded,
              onTap: _formatJsonText,
            ),
            MinimalPill(
              label: '从表单刷新',
              icon: Icons.refresh_rounded,
              onTap: _refreshJsonFromForm,
            ),
            MinimalPill(
              label: '应用到表单',
              icon: Icons.check_rounded,
              selected: true,
              onTap: _applyJsonText,
            ),
          ],
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: TextField(
            controller: _rawJsonC,
            maxLines: 24,
            minLines: 14,
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            enableSuggestions:
                defaultTargetPlatform == TargetPlatform.android,
            decoration: const InputDecoration(border: InputBorder.none),
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 12,
              height: 1.45,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }
}

class _EditorTitleBar extends StatelessWidget {
  const _EditorTitleBar({
    required this.title,
    required this.formatLabel,
  });

  final String title;
  final String formatLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: tokens.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            formatLabel,
            style: TextStyle(
              color: tokens.accent,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _CenteredEditorList extends StatelessWidget {
  const _CenteredEditorList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: children,
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: tokens.inkPrimary,
            fontWeight: FontWeight.w600,
          ),
    );
  }
}

class _RuleSection {
  const _RuleSection({required this.title, required this.fields});

  final String title;
  final List<_RuleFieldSpec> fields;
}

class _RuleFieldSpec {
  const _RuleFieldSpec(
    this.label,
    this.controller, {
    this.maxLines = 1,
    this.hint,
  });

  final String label;
  final TextEditingController controller;
  final int maxLines;
  final String? hint;
}

class _RuleField extends StatelessWidget {
  const _RuleField({
    required this.label,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.monospace = false,
    this.keyboardType,
    this.bottomPadding = 12,
  });

  final String label;
  final String? hint;
  final TextEditingController controller;
  final int maxLines;
  final bool monospace;
  final TextInputType? keyboardType;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final resolvedKeyboard = keyboardType ??
        (maxLines > 1 ? TextInputType.multiline : TextInputType.text);
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.inkSecondary,
                  fontWeight: FontWeight.w500,
                ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.cardSurfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: tokens.hairlineBorder,
                width: tokens.hairlineWidth,
              ),
            ),
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              minLines: 1,
              keyboardType: resolvedKeyboard,
              autocorrect: !monospace,
              enableSuggestions:
                  defaultTargetPlatform == TargetPlatform.android || !monospace,
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                hintText: hint,
                hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
              ),
              style: TextStyle(
                color: tokens.inkPrimary,
                fontSize: monospace ? 12.5 : 13.5,
                fontFamily: monospace ? 'monospace' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
