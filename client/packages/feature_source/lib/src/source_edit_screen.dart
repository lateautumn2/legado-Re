import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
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
  // Base fields
  late final TextEditingController _nameC;
  late final TextEditingController _urlC;
  late final TextEditingController _groupC;
  late final TextEditingController _weightC;
  late final TextEditingController _commentC;
  late final TextEditingController _headerC;
  late final TextEditingController _jsLibC;
  late final TextEditingController _loginUrlC;
  late final TextEditingController _loginUiC;

  // Search fields
  late final TextEditingController _searchUrlC;
  late final TextEditingController _sBookListC;
  late final TextEditingController _sNameC;
  late final TextEditingController _sAuthorC;
  late final TextEditingController _sKindC;
  late final TextEditingController _sIntroC;
  late final TextEditingController _sLastChapterC;
  late final TextEditingController _sBookUrlC;
  late final TextEditingController _sCoverUrlC;

  // Explore fields
  late final TextEditingController _exploreUrlC;
  late final TextEditingController _eBookListC;
  late final TextEditingController _eNameC;
  late final TextEditingController _eAuthorC;
  late final TextEditingController _eKindC;
  late final TextEditingController _eLastChapterC;
  late final TextEditingController _eBookUrlC;
  late final TextEditingController _eCoverUrlC;

  // BookInfo fields
  late final TextEditingController _iInitC;
  late final TextEditingController _iNameC;
  late final TextEditingController _iAuthorC;
  late final TextEditingController _iIntroC;
  late final TextEditingController _iKindC;
  late final TextEditingController _iLastChapterC;
  late final TextEditingController _iCoverUrlC;
  late final TextEditingController _iTocUrlC;

  // Toc fields
  late final TextEditingController _tChapterListC;
  late final TextEditingController _tChapterNameC;
  late final TextEditingController _tChapterUrlC;
  late final TextEditingController _tIsVolumeC;
  late final TextEditingController _tNextTocUrlC;

  // Content fields
  late final TextEditingController _cContentC;
  late final TextEditingController _cNextContentUrlC;
  late final TextEditingController _cReplaceRegexC;

  // Raw JSON tab
  late final TextEditingController _rawJsonC;

  late BookSourceType _type;
  late bool _enabled;
  late bool _enabledExplore;
  bool _saving = false;
  bool _jsonTabDirty = false;
  bool _suppressJsonDirty = false;

  @override
  void initState() {
    super.initState();
    final s = widget.initialSource ??
        const BookSource(url: '', name: '', group: '默认');
    _type = s.type;
    _enabled = s.enabled;
    _enabledExplore = s.enabledExplore;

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

    _rawJsonC = TextEditingController();
    _rawJsonC.addListener(() {
      if (!_suppressJsonDirty && !_jsonTabDirty) {
        _jsonTabDirty = true;
      }
    });
    _populateFromSource(s);
  }

  void _populateFromSource(BookSource source) {
    var s = source;
    if (s.isQysg &&
        (s.qysgHtml?.trim().isNotEmpty ?? false) &&
        s.ruleSearch == null &&
        s.ruleExplore == null &&
        s.ruleBookInfo == null &&
        s.ruleToc == null &&
        s.ruleContent == null) {
      final reparsed = BookSource.fromQysgHtml(
        s.qysgHtml!,
        sourceUrlHint: s.url,
        fallbackName: s.name,
        groupOverride: s.group,
      );
      s = reparsed.copyWith(
        url: s.url,
        name: s.name,
        group: s.group,
        type: s.type,
        enabled: s.enabled,
        enabledExplore: s.enabledExplore,
        weight: s.weight,
        variable: s.variable,
        comment: s.comment.trim().isNotEmpty && s.comment != '轻悦时光 WebView 书源'
            ? s.comment
            : reparsed.comment,
        header: s.header ?? reparsed.header,
        jsLib: s.jsLib ?? reparsed.jsLib,
        loginUrl: s.loginUrl ?? reparsed.loginUrl,
        loginUi: s.loginUi ?? reparsed.loginUi,
      );
    }
    _type = s.type;
    _enabled = s.enabled;
    _enabledExplore = s.enabledExplore;

    _nameC.text = s.name;
    _urlC.text = s.url;
    _groupC.text = s.group;
    _weightC.text = '${s.weight}';
    _commentC.text = s.comment;
    _headerC.text = s.header ?? '';
    _jsLibC.text = s.jsLib ?? '';
    _loginUrlC.text = s.loginUrl ?? '';
    _loginUiC.text = s.loginUi ?? '';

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
      _rawJsonC.text = s.isQysg && (s.qysgHtml?.isNotEmpty ?? false)
          ? s.qysgHtml!
          : const JsonEncoder.withIndent('  ').convert(s.toLegadoJson());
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

  String _mergeRawJson(BookSource base, String? previousRawJson) {
    final updated = base.toLegadoJson();
    if (previousRawJson != null && previousRawJson.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(previousRawJson);
        if (decoded is Map) {
          final merged = <String, Object?>{
            for (final entry in decoded.entries)
              entry.key.toString(): entry.value,
          };
          merged.addAll(updated);
          return jsonEncode(merged);
        }
      } catch (_) {}
    }
    return jsonEncode(updated);
  }

  BookSource _collectSource() {
    final rawText = _rawJsonC.text.trim();
    if (_jsonTabDirty && rawText.isNotEmpty && !BookSource.looksLikeQysgHtml(rawText)) {
      final parsed = BookSource.parseSources(rawText);
      if (parsed.isNotEmpty) {
        return parsed.first;
      }
      throw const FormatException('JSON 源码页有未应用的无效内容，请修正或点击应用');
    }
    if (BookSource.looksLikeQysgHtml(rawText)) {
      final parsedQysg = BookSource.fromQysgHtml(
        rawText,
        sourceUrlHint: _urlC.text.trim().isEmpty ? null : _urlC.text.trim(),
        fallbackName: _nameC.text.trim().isEmpty ? null : _nameC.text.trim(),
        groupOverride: _groupC.text.trim().isEmpty ? null : _groupC.text.trim(),
      ).copyWith(
        url: _opt(_urlC),
        name: _opt(_nameC),
        group: _opt(_groupC),
        type: _type,
        enabled: _enabled,
        enabledExplore: _enabledExplore,
        weight: int.tryParse(_weightC.text.trim()) ?? 0,
        comment: _commentC.text.trim(),
        header: _opt(_headerC),
        jsLib: _opt(_jsLibC),
        loginUrl: _opt(_loginUrlC),
        loginUi: _opt(_loginUiC),
        searchUrl: _opt(_searchUrlC),
        exploreUrl: _opt(_exploreUrlC),
        ruleSearch: _buildSearchRule(),
        ruleExplore: _buildExploreRule(),
        ruleBookInfo: _buildInfoRule(),
        ruleToc: _buildTocRule(),
        ruleContent: _buildContentRule(),
        variable: widget.initialSource?.variable ?? '',
      );
      return parsedQysg.copyWith(rawJson: _mergeRawJson(parsedQysg, widget.initialSource?.rawJson));
    }

    final initial = widget.initialSource;
    final base = BookSource(
      url: _urlC.text.trim(),
      name: _nameC.text.trim().isEmpty ? _urlC.text.trim() : _nameC.text.trim(),
      group: _groupC.text.trim().isEmpty ? '默认' : _groupC.text.trim(),
      type: _type,
      format: initial?.format ?? BookSourceFormat.legado,
      executionPolicy: initial?.executionPolicy ??
          SourceExecutionPolicy.preferLocalFallbackRemote,
      qysgHtml: initial?.qysgHtml,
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

  Future<void> _save() async {
    final BookSource source;
    try {
      source = _collectSource();
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('保存失败：$error'),
        ),
      );
      return;
    }
    if (source.url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('请填写书源域名 URL (bookSourceUrl)'),
        ),
      );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('保存书源失败：$error'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _applyJsonText() {
    try {
      final parsed = BookSource.parseSources(_rawJsonC.text);
      if (parsed.isEmpty) {
        throw const FormatException('未找到有效的 bookSourceUrl 或轻悦时光脚本');
      }
      setState(() => _populateFromSource(parsed.first));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('已同步源码到各规则表单'),
        ),
      );
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('格式错误: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return DefaultTabController(
      length: 7,
      child: Scaffold(
        backgroundColor: tokens.canvasBg,
        appBar: AppBar(
          title: Text(widget.initialSource == null ? '新建书源' : '编辑书源'),
          actions: <Widget>[
            if (widget.onOpenDebug != null)
              IconButton(
                tooltip: '调试书源',
                onPressed: () => widget.onOpenDebug!(_collectSource()),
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
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: CapsuleMaterialTabBar(
                isScrollable: true,
                labels: <String>[
                  '基本',
                  '搜索',
                  '发现',
                  '详情',
                  '目录',
                  '正文',
                  (widget.initialSource?.isQysg == true ||
                          BookSource.looksLikeQysgHtml(_rawJsonC.text))
                      ? '源码'
                      : 'JSON',
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _buildBaseTab(),
            _buildFieldList(<({String label, TextEditingController controller, int maxLines})>[
              (label: '搜索地址 (searchUrl)', controller: _searchUrlC, maxLines: 3),
              (label: '书籍列表 (bookList)', controller: _sBookListC, maxLines: 2),
              (label: '书名 (name)', controller: _sNameC, maxLines: 2),
              (label: '作者 (author)', controller: _sAuthorC, maxLines: 2),
              (label: '分类标签 (kind)', controller: _sKindC, maxLines: 2),
              (label: '简介 (intro)', controller: _sIntroC, maxLines: 2),
              (label: '最新章节 (lastChapter)', controller: _sLastChapterC, maxLines: 2),
              (label: '详情链接 (bookUrl)', controller: _sBookUrlC, maxLines: 2),
              (label: '封面链接 (coverUrl)', controller: _sCoverUrlC, maxLines: 2),
            ]),
            _buildFieldList(<({String label, TextEditingController controller, int maxLines})>[
              (label: '发现地址规则 (exploreUrl)', controller: _exploreUrlC, maxLines: 5),
              (label: '发现列表 (bookList)', controller: _eBookListC, maxLines: 2),
              (label: '书名 (name)', controller: _eNameC, maxLines: 2),
              (label: '作者 (author)', controller: _eAuthorC, maxLines: 2),
              (label: '分类标签 (kind)', controller: _eKindC, maxLines: 2),
              (label: '最新章节 (lastChapter)', controller: _eLastChapterC, maxLines: 2),
              (label: '详情链接 (bookUrl)', controller: _eBookUrlC, maxLines: 2),
              (label: '封面链接 (coverUrl)', controller: _eCoverUrlC, maxLines: 2),
            ]),
            _buildFieldList(<({String label, TextEditingController controller, int maxLines})>[
              (label: '预处理 (init)', controller: _iInitC, maxLines: 2),
              (label: '书名 (name)', controller: _iNameC, maxLines: 2),
              (label: '作者 (author)', controller: _iAuthorC, maxLines: 2),
              (label: '简介 (intro)', controller: _iIntroC, maxLines: 2),
              (label: '分类标签 (kind)', controller: _iKindC, maxLines: 2),
              (label: '最新章节 (lastChapter)', controller: _iLastChapterC, maxLines: 2),
              (label: '封面链接 (coverUrl)', controller: _iCoverUrlC, maxLines: 2),
              (label: '目录地址 (tocUrl)', controller: _iTocUrlC, maxLines: 2),
            ]),
            _buildFieldList(<({String label, TextEditingController controller, int maxLines})>[
              (label: '章节列表 (chapterList)', controller: _tChapterListC, maxLines: 2),
              (label: '章节名称 (chapterName)', controller: _tChapterNameC, maxLines: 2),
              (label: '章节链接 (chapterUrl)', controller: _tChapterUrlC, maxLines: 2),
              (label: '卷名标识 (isVolume)', controller: _tIsVolumeC, maxLines: 1),
              (label: '目录下一页 (nextTocUrl)', controller: _tNextTocUrlC, maxLines: 2),
            ]),
            _buildFieldList(<({String label, TextEditingController controller, int maxLines})>[
              (label: '正文内容 (content)', controller: _cContentC, maxLines: 4),
              (label: '正文下一页 (nextContentUrl)', controller: _cNextContentUrlC, maxLines: 2),
              (label: '净化正则 (replaceRegex)', controller: _cReplaceRegexC, maxLines: 2),
            ]),
            _buildJsonTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildBaseTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: <Widget>[
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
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
              Text('书源类型', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: BookSourceType.values.map((t) {
                  final label = switch (t) {
                    BookSourceType.text => '文本 (0)',
                    BookSourceType.audio => '音频 (1)',
                    BookSourceType.manga => '漫画 (2)',
                    BookSourceType.video => '视频 (4)',
                  };
                  return MinimalPill(
                    label: label,
                    selected: _type == t,
                    onTap: () => setState(() => _type = t),
                  );
                }).toList(growable: false),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: Column(
            children: <Widget>[
              _RuleField(label: '书源名称 (bookSourceName)', controller: _nameC),
              _RuleField(label: '书源域名 (bookSourceUrl)', controller: _urlC),
              _RuleField(label: '分组 (bookSourceGroup)', controller: _groupC),
              _RuleField(label: '权重 (weight)', controller: _weightC),
              _RuleField(label: '备注 (bookSourceComment)', controller: _commentC, maxLines: 3),
              _RuleField(label: '请求头 JSON (header)', controller: _headerC, maxLines: 3),
              _RuleField(label: 'JS 扩展库 (jsLib)', controller: _jsLibC, maxLines: 4),
              _RuleField(label: '登录地址 (loginUrl)', controller: _loginUrlC, maxLines: 2),
              _RuleField(label: '自定义 UI (loginUi)', controller: _loginUiC, maxLines: 4),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFieldList(
    List<({String label, TextEditingController controller, int maxLines})> fields,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: <Widget>[
        FloatingCard(
          child: Column(
            children: fields
                .map(
                  (f) => _RuleField(
                    label: f.label,
                    controller: f.controller,
                    maxLines: f.maxLines,
                  ),
                )
                .toList(growable: false),
          ),
        ),
      ],
    );
  }

  Widget _buildJsonTab() {
    final tokens = context.tokens;
    final isQysgSource = BookSource.looksLikeQysgHtml(_rawJsonC.text);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            if (!isQysgSource) ...<Widget>[
              MinimalPill(
                label: '从表单刷新 JSON',
                onTap: () {
                  final src = _collectSource();
                  setState(() {
                    _rawJsonC.text = const JsonEncoder.withIndent('  ')
                        .convert(src.toLegadoJson());
                  });
                },
              ),
              const SizedBox(width: 8),
            ],
            MinimalPill(
              label: isQysgSource ? '重新解析源码到表单' : '应用 JSON 到表单',
              selected: true,
              onTap: _applyJsonText,
            ),
          ],
        ),
        const SizedBox(height: 12),
        FloatingCard(
          child: TextField(
            controller: _rawJsonC,
            maxLines: 22,
            minLines: 14,
            decoration: const InputDecoration(border: InputBorder.none),
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ],
    );
  }
}

class _RuleField extends StatelessWidget {
  const _RuleField({
    required this.label,
    required this.controller,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.cardSurfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: tokens.hairlineBorder,
                width: tokens.hairlineWidth,
              ),
            ),
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              minLines: 1,
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
              ),
              style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
