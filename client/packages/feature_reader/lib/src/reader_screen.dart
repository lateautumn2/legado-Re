import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/src/chinese_converter.dart';
import 'package:feature_reader/src/paragraph_comments_sheet.dart';
import 'package:feature_reader/src/reader_dictionary_sheet.dart';
import 'package:feature_reader/src/reader_overlays.dart';
import 'package:feature_reader/src/reader_platform_controller.dart';
import 'package:feature_reader/src/reader_sheets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

typedef ReaderProgressCallback = void Function({
  required int chapterIndex,
  required String chapterTitle,
  required int pageIndex,
  required double progress,
});

typedef ReaderAiContext = ({
  String bookTitle,
  String chapterTitle,
  String chapterContent,
});

typedef ReaderTtsOverlayBuilder = Widget Function(
  BuildContext context,
  VoidCallback onClose,
  String chapterTitle,
  String chapterText,
  VoidCallback? onNextChapter,
  String? initialStartText,
  int? initialCharOffset,
  ValueChanged<bool> onPlayingChanged,
  List<int> pageBreaks,
  ValueChanged<int> onSpeechOffset,
);

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.book,
    required this.chapters,
    required this.loadChapterContent,
    required this.readerSettings,
    required this.themePreset,
    required this.accentPreset,
    this.customAccentRgb,
    required this.onUpdateReaderSettings,
    required this.onSelectThemePreset,
    this.hasAppStyle = false,
    this.initialChapterIndex,
    this.initialHighlight,
    this.externalChapterJump,
    this.matchedSource,
    this.sourceHeaders = const <String, String>{},
    this.bookmarks = const <Bookmark>[],
    this.highlights = const <ReadingHighlight>[],
    this.onAddBookmark,
    this.onRemoveBookmark,
    this.onUpsertHighlight,
    this.onRemoveHighlight,
    this.onProgressChanged,
    this.onSearchInBook,
    this.onOpenChangeSource,
    this.onOpenBookInfo,
    this.onOpenChapterDownload,
    this.onOpenReplaceRules,
    this.onAddReplaceRule,
    this.onSaveSourceVariable,
    this.onOpenBrowserUrl,
    this.onVerifyInWebView,
    this.onResolveLoginUi,
    this.onResolveLoginWebUrl,
    this.onExecuteLoginAction,
    this.paragraphCommentWebViewBuilder,
    this.onRunParagraphCommentAction,
    this.dictRules = DictionaryRule.defaults,
    this.onLookupDictionary,
    this.onManageDictionaries,
    this.aiSheetBuilder,
    this.ttsOverlayBuilder,
    this.ttsSettings,
    this.onUpdateTtsSettings,
  });

  final Book book;
  final List<BookChapter> chapters;
  final Future<String> Function(BookChapter chapter, {bool forceRefresh})
      loadChapterContent;
  final ReaderSettings readerSettings;
  final ThemePreset themePreset;
  final bool hasAppStyle;
  final AccentPreset accentPreset;
  final int? customAccentRgb;
  final ValueChanged<ReaderSettings> onUpdateReaderSettings;
  final ValueChanged<ThemePreset> onSelectThemePreset;
  final int? initialChapterIndex;
  final ReadingHighlight? initialHighlight;
  final ({int token, int chapterIndex})? externalChapterJump;
  final BookSource? matchedSource;
  final Map<String, String> sourceHeaders;
  final List<Bookmark> bookmarks;
  final List<ReadingHighlight> highlights;
  final FutureOr<void> Function(Bookmark bookmark)? onAddBookmark;
  final FutureOr<void> Function(String bookmarkId)? onRemoveBookmark;
  final FutureOr<void> Function(ReadingHighlight highlight)? onUpsertHighlight;
  final FutureOr<void> Function(String highlightId)? onRemoveHighlight;
  final ReaderProgressCallback? onProgressChanged;
  final Future<List<ReaderSearchMatch>> Function(String query)? onSearchInBook;
  final Future<void> Function()? onOpenChangeSource;
  final Future<void> Function()? onOpenBookInfo;
  final VoidCallback? onOpenChapterDownload;
  final Future<void> Function()? onOpenReplaceRules;
  final Future<void> Function(ReplaceRule rule)? onAddReplaceRule;
  final Future<void> Function(String sourceUrl, String variableJson)?
      onSaveSourceVariable;
  final Future<void> Function(
    String url, {
    String title,
    Map<String, String> headers,
  })? onOpenBrowserUrl;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onVerifyInWebView;
  final Future<List<RowUiItem>> Function(BookSource source)? onResolveLoginUi;
  final Future<String?> Function(BookSource source)? onResolveLoginWebUrl;
  final Future<ReaderLoginActionFeedback> Function(
    BookSource source,
    String action,
    Map<String, String> formValues,
  )? onExecuteLoginAction;
  final ParagraphCommentWebViewBuilder? paragraphCommentWebViewBuilder;
  final Future<void> Function(
    BookSource source,
    ParagraphCommentMarker marker,
  )? onRunParagraphCommentAction;
  final List<DictionaryRule> dictRules;
  final Future<String> Function(DictionaryRule rule, String word)? onLookupDictionary;
  final VoidCallback? onManageDictionaries;
  final Widget Function(BuildContext context, ReaderAiContext aiContext)?
      aiSheetBuilder;
  final ReaderTtsOverlayBuilder? ttsOverlayBuilder;
  final TtsSettings? ttsSettings;
  final ValueChanged<TtsSettings>? onUpdateTtsSettings;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const TextPaginator _paginator = TextPaginator();

  late final ReaderPlatformController _platformController;

  bool _showOverlay = false;
  final _canvasKey = GlobalKey<MinimalReaderCanvasState>();
  bool _showTtsBar = false;
  bool _ttsPlaying = false;
  String? _ttsInitialStartText;
  int? _ttsInitialCharOffset;

  bool _loadingChapter = true;
  bool _refreshingChapter = false;
  bool _verifyingWebView = false;
  bool _isScreenLocked = false;
  int _modalSheetDepth = 0;
  bool get _isModalSheetOpen => _modalSheetDepth > 0;
  bool _isCurrentReaderRoute = true;
  Animation<double>? _routeAnimation;
  bool _routeOpenSettled = true;
  bool _didInitialPlatformSync = false;
  bool _hasPendingProgressEmit = false;
  bool _hasPaginatedCurrentChapter = false;
  String? _loadError;
  Future<void> Function(bool allowAutoVerify)? _retryFailedLoad;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};

  late int _chapterIndex;
  late int _pageIndex;
  int _turnDirection = 1;
  int _pageRevision = 0;
  String _chapterTitle = '';
  String _chapterContent = '';
  String _normalizedChapterBody = '';
  int _loadToken = 0;
  int _contentVersion = 0;
  int _lastPaginatedContentVersion = -1;
  int _preparedContentVersion = -1;
  bool _preparedTraditional = false;
  String _preparedDisplayTitle = '';
  String _preparedDisplayContent = '';
  bool _cachedTitleTraditional = false;
  List<BookChapter>? _cachedTitleChapters;
  final Map<int, String> _convertedTitleCache = <int, String>{};

  Timer? _autoTurnTimer;
  Ticker? _autoTurnTicker;
  final ValueNotifier<double> _autoTurnSweepProgress = ValueNotifier(0.0);
  bool _isAutoTurnActive = false;
  int get _autoTurnSeconds => widget.readerSettings.effectiveAutoTurnSeconds;
  int? _autoTurnSweepCommitRevision;
  int _sweepPageRevision = -1;
  Duration _sweepLastTick = Duration.zero;
  Duration _sweepElapsed = Duration.zero;

  bool get _usesAutoTurnSweep =>
      widget.readerSettings.autoTurnMode == ReaderAutoTurnMode.sweep &&
      widget.readerSettings.pageTurnMode != PageTurnMode.scroll;

  late ThemePreset _lastLightThemePreset;

  Size? _lastViewportSize;
  ReaderSettings? _lastPaginatedSettings;
  int _lastPaginatedChapter = -1;
  List<TextPageData> _pages = const <TextPageData>[];
  List<TextPageParagraph> _scrollParagraphs = const <TextPageParagraph>[];

  ReaderSelectionInfo? _activeSelection;
  int _clearSelectionNonce = 0;
  ReadingHighlight? _highlightAfterPagination;
  String? _flashingHighlightId;
  Timer? _flashTimer;

  static bool _isLightPreset(ThemePreset preset) =>
      preset != ThemePreset.inkDark && preset != ThemePreset.system;

  @override
  void initState() {
    super.initState();
    _platformController = ReaderPlatformController(
      onVolumeKeyTurn: _handleVolumeKeyTurn,
    );
    _lastLightThemePreset = _isLightPreset(widget.themePreset)
        ? widget.themePreset
        : ThemePreset.paperLight;
    final highlight = widget.initialHighlight;
    final requestedChapter = highlight?.chapterIndex ?? widget.initialChapterIndex;
    final targetChapter = requestedChapter != null &&
            requestedChapter >= 0 &&
            requestedChapter < widget.chapters.length
        ? requestedChapter
        : null;
    _chapterIndex = _clampChapterIndex(targetChapter ?? widget.book.currentChapterIndex);
    _pageIndex = targetChapter != null ? 0 : math.max(0, widget.book.currentPageIndex);
    unawaited(_loadChapter(
      _chapterIndex,
      initialPageIndex: _pageIndex,
      highlightToLocate: targetChapter == null ? null : highlight,
    ));
  }

  bool _currentChapterChanged(
    List<BookChapter> oldChapters,
    List<BookChapter> newChapters,
  ) {
    if (identical(oldChapters, newChapters)) {
      return false;
    }
    if (oldChapters.isEmpty && newChapters.isEmpty) {
      return false;
    }
    if (oldChapters.isEmpty != newChapters.isEmpty) {
      return true;
    }
    if (_chapterIndex < 0 ||
        _chapterIndex >= oldChapters.length ||
        _chapterIndex >= newChapters.length) {
      return true;
    }
    final oldCh = oldChapters[_chapterIndex];
    final newCh = newChapters[_chapterIndex];
    return oldCh.id != newCh.id || oldCh.url != newCh.url;
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) {
      return;
    }
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    if (_routeOpenSettled) {
      return;
    }
    _routeOpenSettled = true;
    _syncPlatformCapabilities();
    if (_hasPendingProgressEmit) {
      _hasPendingProgressEmit = false;
      _emitProgress();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final nextAnimation = route?.animation;
    if (!identical(nextAnimation, _routeAnimation)) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = nextAnimation;
      if (nextAnimation != null && !nextAnimation.isCompleted) {
        _routeOpenSettled = false;
        nextAnimation.addStatusListener(_handleRouteAnimationStatus);
      } else {
        _routeOpenSettled = true;
      }
    }
    final current = route?.isCurrent ?? true;
    final shouldSync =
        !_didInitialPlatformSync || current != _isCurrentReaderRoute;
    _didInitialPlatformSync = true;
    _isCurrentReaderRoute = current;
    if (shouldSync) {
      _syncPlatformCapabilities();
    }
  }

  @override
  void didUpdateWidget(covariant ReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isLightPreset(widget.themePreset)) {
      _lastLightThemePreset = widget.themePreset;
    }

    final bookChanged = oldWidget.book.id != widget.book.id ||
        oldWidget.book.sourceUrl != widget.book.sourceUrl ||
        oldWidget.book.bookUrl != widget.book.bookUrl ||
        oldWidget.book.originUrl != widget.book.originUrl;

    final incomingJump = widget.externalChapterJump;
    final previousJump = oldWidget.externalChapterJump;
    final hasExternalJump = incomingJump != null &&
        incomingJump.token != previousJump?.token;

    if (hasExternalJump) {
      _chapterIndex = _clampChapterIndex(incomingJump.chapterIndex);
      _pageIndex = 0;
      unawaited(_loadChapter(_chapterIndex, initialPageIndex: 0));
    } else if (bookChanged ||
        _currentChapterChanged(oldWidget.chapters, widget.chapters)) {
      _chapterIndex = _clampChapterIndex(
        bookChanged ? widget.book.currentChapterIndex : _chapterIndex,
      );
      unawaited(
        _loadChapter(
          _chapterIndex,
          initialPageIndex: bookChanged ? widget.book.currentPageIndex : 0,
        ),
      );
    }

    if (oldWidget.readerSettings != widget.readerSettings) {
      _syncPlatformCapabilities();
      if (_isAutoTurnActive &&
          (oldWidget.readerSettings.effectiveAutoTurnSeconds != _autoTurnSeconds ||
              oldWidget.readerSettings.autoTurnMode !=
              widget.readerSettings.autoTurnMode ||
              oldWidget.readerSettings.pageTurnMode !=
                  widget.readerSettings.pageTurnMode)) {
        _restartAutoTurnClock();
      }
    }
  }

  @override
  void dispose() {
    if (_hasPendingProgressEmit) {
      _hasPendingProgressEmit = false;
      _emitProgress(force: true);
    }
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _autoTurnTimer?.cancel();
    _autoTurnTicker?.dispose();
    _autoTurnSweepProgress.dispose();
    _flashTimer?.cancel();
    _platformController.dispose();
    super.dispose();
  }

  void _syncPlatformCapabilities() {
    if (!_routeOpenSettled) {
      return;
    }
    unawaited(
      _platformController.setHideStatusBar(
        _isCurrentReaderRoute && widget.readerSettings.hideStatusBar,
      ),
    );
    _platformController.setScreenWakeMode(
      _isCurrentReaderRoute
          ? widget.readerSettings.screenWakeMode
          : ReaderScreenWakeMode.system,
    );
    final allowVolumeKeys = _isCurrentReaderRoute &&
        widget.readerSettings.volumeKeyPageTurn &&
        !_isScreenLocked &&
        !_isModalSheetOpen &&
        !(_showTtsBar && _ttsPlaying);
    unawaited(_platformController.setVolumeKeyIntercept(allowVolumeKeys));
  }

  void _handleVolumeKeyTurn(int direction) {
    if (!mounted ||
        !_isCurrentReaderRoute ||
        _isScreenLocked ||
        _isModalSheetOpen ||
        (_showTtsBar && _ttsPlaying) ||
        !widget.readerSettings.volumeKeyPageTurn) {
      return;
    }
    _platformController.noteReaderInteraction();
    final fallbackWidth =
        (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal)
            .clamp(160.0, 4000.0);
    final width = _lastViewportSize?.width ?? fallbackWidth;
    if (direction < 0) {
      _previousPage(width);
    } else {
      _nextPage(width);
    }
  }

  void _showToast(String message) {
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: _isScreenLocked
              ? EdgeInsets.fromLTRB(16, 0, 16, 94 + bottomInset)
              : null,
          duration: const Duration(seconds: 2),
          content: Text(message),
        ),
      );
  }

  void _setAutoTurnActive(bool active) {
    if (_isAutoTurnActive == active) return;
    setState(() => _isAutoTurnActive = active);
    _restartAutoTurnClock();
  }

  void _restartAutoTurnClock() {
    _autoTurnTimer?.cancel();
    _autoTurnTimer = null;
    _autoTurnTicker?.dispose();
    _autoTurnTicker = null;
    _sweepLastTick = Duration.zero;
    _resetAutoTurnSweep();
    if (!_isAutoTurnActive) {
      return;
    }
    if (_usesAutoTurnSweep) {
      _autoTurnTicker = Ticker(_tickAutoTurnSweep)..start();
    } else {
      _autoTurnTimer = Timer.periodic(Duration(seconds: _autoTurnSeconds), (_) {
        if (_canAutoTurn) {
          _advanceAutoTurn();
        }
      });
    }
  }

  void _resetAutoTurnSweep() {
    _sweepPageRevision = _pageRevision;
    _sweepElapsed = Duration.zero;
    _autoTurnSweepProgress.value = 0;
  }

  final Set<int> _readerPointers = <int>{};

  bool get _canAutoTurn {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        ModalRoute.isCurrentOf(context) != false &&
        !_loadingChapter &&
        _loadError == null &&
        !_refreshingChapter &&
        !(_showTtsBar && _ttsPlaying && _followSpeech) &&
        !_showOverlay &&
        !_isScreenLocked &&
        !_isModalSheetOpen &&
        _readerPointers.isEmpty &&
        _activeSelection == null;
  }

  void _tickAutoTurnSweep(Duration elapsed) {
    final tickDelta = elapsed - _sweepLastTick;
    _sweepLastTick = elapsed;
    if (_sweepPageRevision != _pageRevision) {
      _resetAutoTurnSweep();
      return;
    }
    if (!_canAutoTurn) {
      return;
    }
    // Some platforms suspend all frames in the background. Don't catch up
    // those missing frames as soon as the reader becomes visible again.
    if (tickDelta > const Duration(milliseconds: 250)) {
      return;
    }
    _sweepElapsed += tickDelta;
    final interval = Duration(seconds: _autoTurnSeconds);
    if (_sweepElapsed >= interval) {
      _advanceAutoTurn(swept: true);
      _resetAutoTurnSweep();
      return;
    }
    _autoTurnSweepProgress.value =
        _sweepElapsed.inMicroseconds / interval.inMicroseconds;
  }

  void _advanceAutoTurn({bool swept = false}) {
    final fallbackWidth =
        (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal)
            .clamp(160.0, 4000.0);
    final width = _lastViewportSize?.width ?? fallbackWidth;
    if (_isAtEndOfBook(width)) {
      _setAutoTurnActive(false);
      _showToast('已读至全书末尾');
      return;
    }
    if (swept) {
      _autoTurnSweepCommitRevision = _pageRevision + 1;
    }
    _nextPage(width);
  }

  bool _isAtEndOfBook(double viewportWidth) {
    final totalChapters = widget.chapters.length;
    if (totalChapters > 0 && _chapterIndex + 1 < totalChapters) {
      return false;
    }
    if (_pages.isEmpty) {
      return true;
    }
    final step = _pageStep(viewportWidth);
    return _pageIndex + step >= _pages.length;
  }

  String? _resolveCommentBaseUrl(BookSource? source) {
    // Prefer the origin of sibling absolute paragraph-comment URLs in the
    // same chapter (e.g. `https://v1.qingtian618.com/get_para_review?...` when
    // resolving relative `/get_review?...` for "本章说").
    for (final p in _scrollParagraphs) {
      for (final m in p.commentMarkers) {
        final sibling = ParagraphCommentMarker.parseShowCmt(m.action);
        final sUrl = sibling?.url.trim() ?? '';
        if (sUrl.startsWith('http://') || sUrl.startsWith('https://')) {
          return sUrl;
        }
      }
    }
    if (_chapterIndex >= 0 && _chapterIndex < widget.chapters.length) {
      final chapterUrl = widget.chapters[_chapterIndex].url.trim();
      if (chapterUrl.startsWith('http://') ||
          chapterUrl.startsWith('https://')) {
        return chapterUrl;
      }
    }
    final bookUrl = widget.book.bookUrl.trim();
    if (bookUrl.startsWith('http://') || bookUrl.startsWith('https://')) {
      return bookUrl;
    }
    return source?.url;
  }

  String _applyDisplayTransform(String text) {
    if (!widget.readerSettings.traditionalChinese) {
      return text;
    }
    final lines = text.split('\n');
    return lines
        .map((line) {
          final t = line.trim();
          if (t.startsWith('[IMG:') && t.endsWith(']')) {
            return line;
          }
          if (!line.contains('[DP:')) {
            return ChineseConverter.toTraditional(line);
          }
          final out = StringBuffer();
          var cursor = 0;
          for (final m in ParagraphCommentMarker.markerPattern.allMatches(line)) {
            if (m.start > cursor) {
              out.write(
                ChineseConverter.toTraditional(line.substring(cursor, m.start)),
              );
            }
            out.write(m.group(0));
            cursor = m.end;
          }
          if (cursor < line.length) {
            out.write(ChineseConverter.toTraditional(line.substring(cursor)));
          }
          return out.toString();
        })
        .join('\n');
  }

  String _displayChapterTitleForIndex(int idx) {
    if (idx < 0 || idx >= widget.chapters.length) {
      return '';
    }
    final trad = widget.readerSettings.traditionalChinese;
    if (!identical(_cachedTitleChapters, widget.chapters) ||
        _cachedTitleTraditional != trad) {
      _convertedTitleCache.clear();
      _cachedTitleChapters = widget.chapters;
      _cachedTitleTraditional = trad;
    }
    return _convertedTitleCache.putIfAbsent(
      idx,
      () => _applyDisplayTransform(widget.chapters[idx].title),
    );
  }

  static bool _hasLayoutRelevantSettingsChange(
    ReaderSettings? previous,
    ReaderSettings current,
  ) {
    if (previous == null) {
      return true;
    }
    if (identical(previous, current)) {
      return false;
    }
    return previous.fontSize != current.fontSize ||
        previous.lineHeight != current.lineHeight ||
        previous.paragraphSpacing != current.paragraphSpacing ||
        previous.horizontalPadding != current.horizontalPadding ||
        previous.traditionalChinese != current.traditionalChinese ||
        previous.twoColumnOnWideScreen != current.twoColumnOnWideScreen ||
        previous.showParagraphComments != current.showParagraphComments ||
        previous.titleAlignment != current.titleAlignment;
  }

  void _ensureChapterPrepared() {
    final trad = widget.readerSettings.traditionalChinese;
    if (_preparedContentVersion == _contentVersion &&
        _preparedTraditional == trad) {
      return;
    }
    _preparedContentVersion = _contentVersion;
    _preparedTraditional = trad;
    _preparedDisplayTitle = _applyDisplayTransform(_chapterTitle);
    _preparedDisplayContent = _applyDisplayTransform(_chapterContent);
    _scrollParagraphs = TextPaginator.buildChapterParagraphs(
      chapterTitle: _preparedDisplayTitle,
      content: _preparedDisplayContent,
    );
    _normalizedChapterBody =
        TextPaginator.buildNormalizedBodyTextFromParagraphs(_scrollParagraphs);
  }

  String get _displayChapterTitle {
    _ensureChapterPrepared();
    return _preparedDisplayTitle;
  }

  String get _displayChapterContent {
    _ensureChapterPrepared();
    return _preparedDisplayContent;
  }

  BookChapter? get _currentChapter {
    if (widget.chapters.isEmpty ||
        _chapterIndex < 0 ||
        _chapterIndex >= widget.chapters.length) {
      return null;
    }
    return widget.chapters[_chapterIndex];
  }

  int _clampChapterIndex(int index) {
    if (widget.chapters.isEmpty) {
      return 0;
    }
    return index.clamp(0, widget.chapters.length - 1);
  }

  Future<bool> _verifyChallengeInWebView({
    required String url,
    required String title,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final verifier = widget.onVerifyInWebView;
    if (verifier == null || _verifyingWebView) {
      return false;
    }
    _verifyingWebView = true;
    final token = _loadToken;
    try {
      final verified = await verifier(url, title, headers);
      if (!mounted || token != _loadToken) return false;
      if (verified) {
        setState(() {
          _challengeUrl = null;
          _challengeHeaders = const <String, String>{};
        });
      }
      return verified;
    } finally {
      _verifyingWebView = false;
    }
  }

  Future<void> _loadChapter(
    int index, {
    int initialPageIndex = 0,
    bool jumpToLastPage = false,
    int? explicitDirection,
    bool preserveRatio = false,
    ReadingHighlight? highlightToLocate,
    bool forceRefresh = false,
    bool allowAutoVerify = true,
  }) async {
    final token = ++_loadToken;
    _highlightAfterPagination = null;
    _loadError = null;
    _retryFailedLoad = null;
    _challengeUrl = null;
    _challengeHeaders = const <String, String>{};
    if (widget.chapters.isEmpty) {
      setState(() {
        _loadingChapter = false;
        _challengeUrl = null;
        _ttsInitialStartText = null;
        _ttsInitialCharOffset = null;
        _chapterIndex = 0;
        _chapterTitle = widget.book.currentChapterTitle.isEmpty
            ? '正文'
            : widget.book.currentChapterTitle;
        _chapterContent = '当前书籍暂无章节内容。';
        _pageIndex = 0;
        _contentVersion++;
        _lastPaginatedChapter = -1;
        _hasPaginatedCurrentChapter = false;
        _ensureChapterPrepared();
      });
      return;
    }

    final safeIndex = _clampChapterIndex(index);
    final chapter = widget.chapters[safeIndex];
    final computedDir = explicitDirection ??
        (safeIndex > _chapterIndex
            ? 1
            : (safeIndex < _chapterIndex ? -1 : _turnDirection));

    setState(() {
      _loadingChapter = true;
      _activeSelection = null;
      _clearSelectionNonce++;
    });

    void fail(String message) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loadingChapter = false;
        _loadError = '${chapter.title}\n$message';
        _retryFailedLoad = (allowVerify) => _loadChapter(
          safeIndex,
          initialPageIndex: initialPageIndex,
          jumpToLastPage: jumpToLastPage,
          explicitDirection: explicitDirection,
          preserveRatio: preserveRatio,
          highlightToLocate: highlightToLocate,
          forceRefresh: true,
          allowAutoVerify: allowVerify,
        );
      });
    }

    String content;
    try {
      content = await widget.loadChapterContent(
        chapter,
        forceRefresh: forceRefresh,
      );
      if (mounted && token == _loadToken) {
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
      }
    } on AntiBotChallengeException catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      _challengeUrl = error.challengeUrl;
      _challengeHeaders = error.headers;
      if (allowAutoVerify && widget.onVerifyInWebView != null) {
        final verified = await _verifyChallengeInWebView(
          url: error.challengeUrl,
          title: '${widget.book.title} - 人机验证',
          headers: error.headers,
        );
        if (verified && mounted && token == _loadToken) {
          await _loadChapter(
            safeIndex,
            initialPageIndex: initialPageIndex,
            jumpToLastPage: jumpToLastPage,
            explicitDirection: explicitDirection,
            preserveRatio: preserveRatio,
            highlightToLocate: highlightToLocate,
            forceRefresh: true,
            allowAutoVerify: false,
          );
          return;
        }
      }
      fail('站点触发人机验证，请点击下方「打开 WebView 验证」完成后重试。');
      return;
    } catch (error) {
      fail('章节加载失败：$error\n可点击顶部或下方「重试」重新获取。');
      return;
    }

    if (!mounted || token != _loadToken) {
      return;
    }

    final oldTotal = _pages.length;
    final oldPage = _pageIndex;

    setState(() {
      _loadingChapter = false;
      _turnDirection = computedDir;
      _chapterIndex = safeIndex;
      _chapterTitle = chapter.title;
      _chapterContent = content;
      _ttsInitialStartText = null;
      _ttsInitialCharOffset = null;
      _contentVersion++;
      _pageRevision++;
      _hasPaginatedCurrentChapter = false;
      _ensureChapterPrepared();

      if (_lastViewportSize != null &&
          widget.readerSettings.pageTurnMode != PageTurnMode.scroll) {
        _paginateForViewport(
          _lastViewportSize!,
          preserveRatio: preserveRatio,
          overrideOldTotal: oldTotal,
          overrideOldPage: oldPage,
        );
        if (highlightToLocate != null) {
          final range = TextPaginator.resolveHighlightRange(
            normalizedBodyText: _normalizedChapterBody,
            highlight: highlightToLocate,
          );
          _pageIndex = range != null
              ? TextPaginator.findPageIndexForOffset(_pages, range.start)
              : 0;
        } else if (preserveRatio && oldTotal > 1 && _pages.length > 1) {
          final ratio = oldPage / (oldTotal - 1);
          _pageIndex =
              (ratio * (_pages.length - 1)).round().clamp(0, _pages.length - 1);
        } else if (jumpToLastPage && _pages.isNotEmpty) {
          final isTwoCol = TextPaginator.isTwoColumnLayout(
            _lastViewportSize!.width,
            widget.readerSettings,
          );
          if (isTwoCol && _pages.length > 1) {
            _pageIndex =
                _pages.length.isEven ? _pages.length - 2 : _pages.length - 1;
          } else {
            _pageIndex = _pages.length - 1;
          }
        } else {
          _pageIndex = initialPageIndex.clamp(
            0,
            _pages.isEmpty ? 0 : _pages.length - 1,
          );
        }
      } else {
        _pageIndex = initialPageIndex;
        _highlightAfterPagination = highlightToLocate;
      }
    });

    if (highlightToLocate != null) {
      _triggerFlashHighlight(highlightToLocate.id);
    }
    if (_highlightAfterPagination == null) _emitProgress();
  }

  Future<void> _refreshCurrentChapter({bool allowAutoVerify = true}) async {
    final retry = _retryFailedLoad;
    if (retry != null) {
      await retry(allowAutoVerify);
      return;
    }
    if (_loadingChapter || _refreshingChapter || widget.chapters.isEmpty) {
      return;
    }
    final chapter = _currentChapter;
    if (chapter == null) {
      return;
    }

    final targetIndex = _chapterIndex;
    final token = ++_loadToken;
    setState(() => _refreshingChapter = true);

    try {
      final fresh =
          await widget.loadChapterContent(chapter, forceRefresh: true);
      if (!mounted || token != _loadToken) {
        return;
      }
      final oldTotal = _pages.length;
      final oldPage = _pageIndex;
      setState(() {
        _refreshingChapter = false;
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
        _chapterIndex = targetIndex;
        _chapterTitle = chapter.title;
        _chapterContent = fresh;
        _contentVersion++;
        _hasPaginatedCurrentChapter = false;
        _activeSelection = null;
        _clearSelectionNonce++;
        _ensureChapterPrepared();
        if (_lastViewportSize != null &&
            widget.readerSettings.pageTurnMode != PageTurnMode.scroll) {
          _paginateForViewport(
            _lastViewportSize!,
            preserveRatio: true,
            overrideOldTotal: oldTotal,
            overrideOldPage: oldPage,
          );
        }
      });
      _emitProgress();
      _showToast('已刷新当前章节');
    } on AntiBotChallengeException catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _refreshingChapter = false;
        _challengeUrl = error.challengeUrl;
        _challengeHeaders = error.headers;
      });
      if (allowAutoVerify && widget.onVerifyInWebView != null) {
        final verified = await _verifyChallengeInWebView(
          url: error.challengeUrl,
          title: '${widget.book.title} - 人机验证',
          headers: error.headers,
        );
        if (verified && mounted && token == _loadToken) {
          await _refreshCurrentChapter(allowAutoVerify: false);
          return;
        }
      }
      _showToast('站点触发人机验证，请完成验证后重试');
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _refreshingChapter = false);
      _showToast('刷新失败，请检查网络或书源');
    }
  }

  void _triggerFlashHighlight(String highlightId) {
    _flashTimer?.cancel();
    setState(() => _flashingHighlightId = highlightId);
    _flashTimer = Timer(const Duration(milliseconds: 950), () {
      if (mounted) {
        setState(() => _flashingHighlightId = null);
      }
    });
  }

  void _paginateForViewport(
    Size viewportSize, {
    required bool preserveRatio,
    int? overrideOldTotal,
    int? overrideOldPage,
  }) {
    final oldTotal = overrideOldTotal ?? _pages.length;
    final oldPage = overrideOldPage ?? _pageIndex;
    final anchorOffset = (preserveRatio &&
            overrideOldTotal == null &&
            overrideOldPage == null &&
            oldPage >= 0 &&
            oldPage < _pages.length)
        ? _pages[oldPage].firstBodyOffset
        : -1;

    _ensureChapterPrepared();
    final displayTitle = _preparedDisplayTitle;
    final displayContent = _preparedDisplayContent;

    final paginated = _paginator.paginateSync(
      chapterTitle: displayTitle,
      content: displayContent,
      chapterIndex: _chapterIndex,
      prebuiltParagraphs: _scrollParagraphs,
      viewport: LayoutViewport(
        width: viewportSize.width,
        height: viewportSize.height,
        settings: widget.readerSettings,
      ),
    );

    _lastViewportSize = viewportSize;
    _lastPaginatedSettings = widget.readerSettings;
    _lastPaginatedChapter = _chapterIndex;
    _lastPaginatedContentVersion = _contentVersion;
    _hasPaginatedCurrentChapter = true;
    _pages = paginated;

    if (preserveRatio && anchorOffset >= 0 && paginated.isNotEmpty) {
      _pageIndex = TextPaginator.findPageIndexForOffset(paginated, anchorOffset)
          .clamp(0, paginated.length - 1);
    } else if (preserveRatio && oldTotal > 1 && paginated.length > 1) {
      final ratio = oldPage / (oldTotal - 1);
      _pageIndex =
          (ratio * (paginated.length - 1)).round().clamp(0, paginated.length - 1);
    } else {
      _pageIndex = _pageIndex.clamp(0, paginated.length - 1);
    }
  }

  void _ensurePaginated(Size viewportSize) {
    if (_loadingChapter || _loadError != null) {
      return;
    }
    _ensureChapterPrepared();
    if (widget.readerSettings.pageTurnMode == PageTurnMode.scroll) {
      _lastViewportSize = viewportSize;
      _lastPaginatedSettings = widget.readerSettings;
      _lastPaginatedChapter = _chapterIndex;
      _lastPaginatedContentVersion = _contentVersion;
      _hasPaginatedCurrentChapter = false;
      _pages = const <TextPageData>[];
      _pageIndex = 0;
      if (_highlightAfterPagination != null) {
        _highlightAfterPagination = null;
        final token = _loadToken;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && token == _loadToken) _emitProgress();
        });
      }
      return;
    }
    final sizeChanged = _lastViewportSize == null ||
        (_lastViewportSize!.width - viewportSize.width).abs() > 1.0 ||
        (_lastViewportSize!.height - viewportSize.height).abs() > 1.0;
    final previousSettings = _lastPaginatedSettings;
    final currentSettings = widget.readerSettings;
    final settingsChanged =
        _hasLayoutRelevantSettingsChange(previousSettings, currentSettings);
    if (!settingsChanged) _lastPaginatedSettings = currentSettings;
    final chapterChanged = _lastPaginatedChapter != _chapterIndex;
    final contentChanged = _lastPaginatedContentVersion != _contentVersion;

    if (!_hasPaginatedCurrentChapter ||
        sizeChanged ||
        settingsChanged ||
        chapterChanged ||
        contentChanged) {
      _paginateForViewport(
        viewportSize,
        preserveRatio:
            _hasPaginatedCurrentChapter &&
            (sizeChanged || settingsChanged || contentChanged) &&
            !chapterChanged,
      );
    }
    final highlight = _highlightAfterPagination;
    if (highlight != null) {
      _highlightAfterPagination = null;
      final range = TextPaginator.resolveHighlightRange(
        normalizedBodyText: _normalizedChapterBody,
        highlight: highlight,
      );
      if (range != null) {
        _pageIndex = TextPaginator.findPageIndexForOffset(_pages, range.start);
      }
      final token = _loadToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && token == _loadToken) _emitProgress();
      });
    }
  }

  int _pageStep(double width) {
    return TextPaginator.isTwoColumnLayout(width, widget.readerSettings) ? 2 : 1;
  }

  void _nextPage(double viewportWidth) {
    if (_loadingChapter || _loadError != null || _pages.isEmpty || _isScreenLocked) {
      return;
    }
    final step = _pageStep(viewportWidth);
    if (_pageIndex + step < _pages.length) {
      setState(() {
        _turnDirection = 1;
        _pageRevision++;
        _pageIndex += step;
      });
      _emitProgress();
      return;
    }
    if (_chapterIndex + 1 < widget.chapters.length) {
      unawaited(
        _loadChapter(
          _chapterIndex + 1,
          initialPageIndex: 0,
          explicitDirection: 1,
        ),
      );
    }
  }

  void _previousPage(double viewportWidth) {
    if (_loadingChapter || _loadError != null || _pages.isEmpty || _isScreenLocked) {
      return;
    }
    final step = _pageStep(viewportWidth);
    if (_pageIndex - step >= 0) {
      setState(() {
        _turnDirection = -1;
        _pageRevision++;
        _pageIndex -= step;
      });
      _emitProgress();
      return;
    }
    if (_pageIndex > 0) {
      setState(() {
        _turnDirection = -1;
        _pageRevision++;
        _pageIndex = 0;
      });
      _emitProgress();
      return;
    }
    if (_chapterIndex > 0) {
      unawaited(
        _loadChapter(
          _chapterIndex - 1,
          jumpToLastPage: true,
          explicitDirection: -1,
        ),
      );
    }
  }

  double get _computedProgress {
    final totalChapters = widget.chapters.isEmpty ? 1 : widget.chapters.length;
    final totalPages = _pages.isEmpty ? 1 : _pages.length;
    final inChapter = (_pageIndex + 1) / totalPages;
    return ((_chapterIndex + inChapter) / totalChapters).clamp(0.0, 1.0);
  }

  void _emitProgress({bool force = false}) {
    if (_loadingChapter || _loadError != null || widget.chapters.isEmpty) return;
    if (!force && !_routeOpenSettled) {
      _hasPendingProgressEmit = true;
      return;
    }
    _hasPendingProgressEmit = false;
    widget.onProgressChanged?.call(
      chapterIndex: _chapterIndex,
      chapterTitle: _chapterTitle,
      pageIndex: _pageIndex,
      progress: _computedProgress,
    );
  }

  Bookmark? get _currentChapterBookmark {
    for (final item in widget.bookmarks) {
      if (item.chapterIndex == _chapterIndex) {
        return item;
      }
    }
    return null;
  }

  bool _bookmarkMutationPending = false;

  Future<bool> _toggleCurrentBookmark() => _updateCurrentBookmark();

  Future<bool> _updateCurrentBookmark({bool addOnly = false}) async {
    final existing = _currentChapterBookmark;
    if (_bookmarkMutationPending) return existing != null;
    if (addOnly && existing != null) {
      _showToast('当前章已有书签');
      return true;
    }
    if (existing == null && widget.onAddBookmark == null ||
        existing != null && widget.onRemoveBookmark == null) {
      return existing != null;
    }
    _bookmarkMutationPending = true;
    try {
      if (existing != null) {
        await widget.onRemoveBookmark?.call(existing.id);
        _showToast('已移除当前书签');
        return false;
      }
      final excerptSource = _pages.isNotEmpty
          ? _pages[_pageIndex.clamp(0, _pages.length - 1)]
              .paragraphs
              .where((p) => !p.isHeading)
              .map((p) => p.text.replaceAll('\u3000', '').trim())
              .firstWhere(
                (t) => t.isNotEmpty,
                orElse: () => _chapterTitle,
              )
          : _chapterTitle;
      final excerpt = excerptSource.length > 48
          ? '${excerptSource.substring(0, 48)}...'
          : excerptSource;

      await widget.onAddBookmark?.call(
        Bookmark(
          id: '${widget.book.id}-bm-$_chapterIndex',
          bookId: widget.book.id,
          chapterIndex: _chapterIndex,
          chapterTitle: _chapterTitle,
          excerpt: excerpt,
          createdAtEpochMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      _showToast('已添加书签');
      return true;
    } catch (_) {
      _showToast('书签操作失败');
      return existing != null;
    } finally {
      _bookmarkMutationPending = false;
    }
  }

  void _addSwipeBookmark() {
    if (_showOverlay || _isModalSheetOpen || _loadingChapter ||
        _refreshingChapter || _isScreenLocked || _loadError != null) {
      return;
    }
    unawaited(_updateCurrentBookmark(addOnly: true));
  }

  void _clearSelection() {
    if (_activeSelection == null) {
      return;
    }
    setState(() {
      _activeSelection = null;
      _clearSelectionNonce++;
    });
  }

  Future<void> _runModalSheet(Future<void> Function() opener) async {
    _clearSelection();
    setState(() => _modalSheetDepth++);
    _syncPlatformCapabilities();
    try {
      await opener();
    } finally {
      if (mounted) {
        setState(() => _modalSheetDepth = math.max(0, _modalSheetDepth - 1));
        _syncPlatformCapabilities();
      }
    }
  }

  void _handleChangeSourceTap() {
    if (widget.book.isLocal || widget.onOpenChangeSource == null) {
      _showToast('本地书籍不支持换源');
      return;
    }
    unawaited(_runModalSheet(widget.onOpenChangeSource!));
  }

  Future<void> _handleOpenBookInfo() async {
    if (widget.onOpenBookInfo == null) {
      return;
    }
    final oldSourceUrl = widget.book.sourceUrl;
    final oldChapterIndex = widget.book.currentChapterIndex;
    await widget.onOpenBookInfo!();
    if (!mounted) {
      return;
    }
    if (widget.book.sourceUrl != oldSourceUrl ||
        widget.book.currentChapterIndex != oldChapterIndex) {
      await _loadChapter(
        _clampChapterIndex(widget.book.currentChapterIndex),
        initialPageIndex: 0,
      );
    }
  }

  Future<void> _handleOpenReplaceRules() async {
    if (widget.onOpenReplaceRules == null) {
      return;
    }
    await widget.onOpenReplaceRules!();
    if (!mounted) {
      return;
    }
    await _loadChapter(
      _chapterIndex,
      preserveRatio: true,
      explicitDirection: _turnDirection,
    );
  }

  Future<void> _handleSourceLogin() async {
    if (widget.book.isLocal) {
      _showToast('本地书籍无需书源登录');
      return;
    }
    final source = widget.matchedSource;
    if (source == null) {
      _showToast('未找到当前书源配置');
      return;
    }

    var loginFields = BookSource.parseLoginUi(source.loginUi);
    if (widget.onResolveLoginUi != null) {
      try {
        loginFields = await widget.onResolveLoginUi!(source);
      } catch (_) {}
    }

    String? webLoginUrl =
        source.hasWebLoginUrl ? source.loginUrl!.trim() : null;
    if (widget.onResolveLoginWebUrl != null) {
      try {
        final resolvedUrl = await widget.onResolveLoginWebUrl!(source);
        if (resolvedUrl != null && resolvedUrl.trim().isNotEmpty) {
          webLoginUrl = resolvedUrl.trim();
        }
      } catch (_) {}
    }

    if (!mounted) {
      return;
    }

    Future<bool> openWeb(
      String targetUrl,
      String title,
      Map<String, String> headers,
    ) async {
      final mergedHeaders = headers.isNotEmpty ? headers : widget.sourceHeaders;
      if (widget.onVerifyInWebView != null) {
        final verified = await _verifyChallengeInWebView(
          url: targetUrl,
          title: title,
          headers: mergedHeaders,
        );
        if (verified && mounted) {
          unawaited(_refreshCurrentChapter(allowAutoVerify: false));
        }
        return verified;
      }
      if (widget.onOpenBrowserUrl != null) {
        await widget.onOpenBrowserUrl!(
          targetUrl,
          title: title,
          headers: mergedHeaders,
        );
        return true;
      }
      _showToast('当前环境不支持内置浏览器登录');
      return false;
    }

    if (loginFields.isNotEmpty) {
      await _runModalSheet(
        () => showReaderSourceLoginUiSheet(
          context: context,
          source: source,
          fields: loginFields,
          webLoginUrl: webLoginUrl,
          onOpenWebUrl: openWeb,
          onExecuteAction: widget.onExecuteLoginAction == null
              ? null
              : (action, formValues) async {
                  final res = await widget.onExecuteLoginAction!(
                    source,
                    action,
                    formValues,
                  );
                  if (res.updatedVariable != null && mounted) {
                    unawaited(_refreshCurrentChapter(allowAutoVerify: false));
                  }
                  return res;
                },
          onRefreshFields: widget.onResolveLoginUi == null
              ? null
              : () => widget.onResolveLoginUi!(source),
          onSaveVariables: (jsonStr) async {
            await widget.onSaveSourceVariable?.call(source.url, jsonStr);
            _showToast('已保存书源登录参数');
            if (mounted) {
              unawaited(_refreshCurrentChapter(allowAutoVerify: false));
            }
          },
        ),
      );
      return;
    }

    if (webLoginUrl != null && webLoginUrl.isNotEmpty) {
      await openWeb(webLoginUrl, '${source.name} 登录', widget.sourceHeaders);
      return;
    }

    if (source.loginJs != null && widget.onExecuteLoginAction != null) {
      try {
        final res = await widget.onExecuteLoginAction!(
          source,
          'login()',
          const <String, String>{},
        );
        final msg = res.toasts.isNotEmpty ? res.toasts.last : res.message;
        _showToast(msg != null && msg.trim().isNotEmpty ? msg : '已执行登录脚本');
        if (res.updatedVariable != null && mounted) {
          unawaited(_refreshCurrentChapter(allowAutoVerify: false));
        }
      } catch (error) {
        _showToast('登录脚本执行失败: $error');
      }
      return;
    }

    _showToast('当前书源未提供登录配置');
  }

  void _handleOpenContentAddress() {
    final chapter = _currentChapter;
    final url = chapter?.url ?? '';
    if (url.trim().isEmpty &&
        widget.book.tocUrl.trim().isEmpty &&
        widget.book.bookUrl.trim().isEmpty) {
      _showToast('暂无可用正文地址');
      return;
    }
    unawaited(
      _runModalSheet(
        () => showReaderContentAddressSheet(
          context: context,
          book: widget.book,
          chapterTitle: _displayChapterTitle,
          chapterUrl: url,
          onCopied: () => _showToast('已复制正文地址'),
          onOpenBrowser: widget.onOpenBrowserUrl == null
              ? null
              : (targetUrl) => widget.onOpenBrowserUrl!(
                    targetUrl,
                    title: _displayChapterTitle,
                    headers: widget.sourceHeaders,
                  ),
        ),
      ),
    );
  }

  bool get _usesAppStyle =>
      widget.hasAppStyle && widget.readerSettings.followAppStyle;

  bool get _isDarkTheme {
    final preset = widget.themePreset;
    return _usesAppStyle || preset == ThemePreset.system
        ? Theme.of(context).brightness == Brightness.dark
        : preset == ThemePreset.inkDark;
  }

  void _toggleDayNightTheme() {
    final wasDark = _isDarkTheme;
    if (_usesAppStyle) {
      widget.onUpdateReaderSettings(
        widget.readerSettings.copyWith(followAppStyle: false),
      );
    }
    if (wasDark) {
      widget.onSelectThemePreset(_lastLightThemePreset);
      return;
    }
    if (_isLightPreset(widget.themePreset)) {
      _lastLightThemePreset = widget.themePreset;
    }
    widget.onSelectThemePreset(ThemePreset.inkDark);
  }

  void _toggleAutoTurnFromDock() {
    if (_isAutoTurnActive) {
      _setAutoTurnActive(false);
      _showToast('已停止自动翻页');
      return;
    }
    _setAutoTurnActive(true);
    _showToast('已开启自动翻页 ($_autoTurnSeconds秒)，点击停止或前往设置调速');
  }

  void _openMoreSheet() {
    unawaited(
      _runModalSheet(
        () => showReaderMoreSheet(
          context: context,
          book: widget.book,
          matchedSource: widget.matchedSource,
          isBookmarked: _currentChapterBookmark != null,
          onOpenBookInfo: () => unawaited(_handleOpenBookInfo()),
          onOpenSourceLogin: _handleSourceLogin,
          onOpenContentAddress: _handleOpenContentAddress,
          onToggleBookmark: _toggleCurrentBookmark,
          onOpenSearch: () => _openSearchSheet(),
          onOpenReplaceRules: () => unawaited(_handleOpenReplaceRules()),
          onOpenChangeSource: _handleChangeSourceTap,
          onRefreshChapter: () => unawaited(_refreshCurrentChapter()),
          onOpenChapterDownload: widget.onOpenChapterDownload,
        ),
      ),
    );
  }

  void _openTocSheet() {
    unawaited(
      _runModalSheet(
        () => showReaderTocSheet(
          context: context,
          chapters: widget.chapters,
          currentChapterIndex: _chapterIndex,
          bookmarks: widget.bookmarks,
          highlights: widget.highlights,
          onSelectChapter: (idx) {
            setState(() => _showOverlay = false);
            unawaited(
              _loadChapter(
                idx,
                initialPageIndex: 0,
                explicitDirection: idx >= _chapterIndex ? 1 : -1,
              ),
            );
          },
          onSelectBookmark: (bm) {
            setState(() => _showOverlay = false);
            unawaited(
              _loadChapter(
                bm.chapterIndex,
                initialPageIndex: 0,
                explicitDirection: bm.chapterIndex >= _chapterIndex ? 1 : -1,
              ),
            );
          },
          onDeleteBookmark: (id) {
            unawaited(Future<void>.sync(() => widget.onRemoveBookmark?.call(id)));
          },
          onSelectHighlight: _jumpToHighlight,
          onEditHighlight: (hl) => _openEditHighlightSheet(hl),
          onDeleteHighlight: (id) {
            unawaited(
              Future<void>.sync(() => widget.onRemoveHighlight?.call(id)),
            );
          },
        ),
      ),
    );
  }

  void _jumpToHighlight(ReadingHighlight hl) {
    setState(() => _showOverlay = false);
    if (hl.chapterIndex == _chapterIndex) {
      final range = TextPaginator.resolveHighlightRange(
        normalizedBodyText: _normalizedChapterBody,
        highlight: hl,
      );
      final targetPage = range != null
          ? TextPaginator.findPageIndexForOffset(_pages, range.start)
          : 0;
      setState(() {
        _turnDirection = targetPage >= _pageIndex ? 1 : -1;
        _pageRevision++;
        _pageIndex = targetPage.clamp(
          0,
          _pages.isEmpty ? 0 : _pages.length - 1,
        );
      });
      _triggerFlashHighlight(hl.id);
      _emitProgress();
      return;
    }
    unawaited(
      _loadChapter(
        hl.chapterIndex,
        explicitDirection: hl.chapterIndex >= _chapterIndex ? 1 : -1,
        highlightToLocate: hl,
      ),
    );
  }

  void _openTypographySheet() {
    unawaited(
      _runModalSheet(
        () => showReaderTypographySheet(
          context: context,
          initialSettings: widget.readerSettings,
          initialThemePreset: widget.themePreset,
          canFollowAppStyle: widget.hasAppStyle,
          accentPreset: widget.accentPreset,
          customAccentRgb: widget.customAccentRgb,
          onUpdateSettings: widget.onUpdateReaderSettings,
          onSelectThemePreset: widget.onSelectThemePreset,
        ),
      ),
    );
  }

  void _openAiSheet() {
    final aiCtx = (
      bookTitle: widget.book.title,
      chapterTitle: _displayChapterTitle,
      chapterContent: _displayChapterContent,
    );
    unawaited(
      _runModalSheet(
        () => showFloatingSheet<void>(
          context: context,
          title: 'AI 阅读助手',
          builder: (sheetContext) {
            if (widget.aiSheetBuilder != null) {
              return widget.aiSheetBuilder!(sheetContext, aiCtx);
            }
            return Text(
              'AI 阅读助手将在当前章节上下文中为你总结与解读。',
              style: Theme.of(sheetContext).textTheme.bodyMedium,
            );
          },
        ),
      ),
    );
  }

  void _openSettingsSheet() {
    unawaited(
      _runModalSheet(
        () => showReaderSettingsSheet(
          context: context,
          initialSettings: widget.readerSettings,
          onUpdateSettings: (next) {
            final prevVol = widget.readerSettings.volumeKeyPageTurn;
            widget.onUpdateReaderSettings(next);
            if (!prevVol &&
                next.volumeKeyPageTurn &&
                !ReaderPlatformController.supportsVolumeKeys) {
              _showToast('音量键翻页目前仅支持 Android');
            }
          },
          onLockScreen: () {
            _clearSelection();
            setState(() {
              _showOverlay = false;
              _isScreenLocked = true;
            });
            _syncPlatformCapabilities();
          },
        ),
      ),
    );
  }

  void _openSearchSheet({String? initialQuery}) {
    Future<List<ReaderSearchMatch>> runLocalFallback(String query) async {
      final q = query.trim().toLowerCase();
      if (q.isEmpty) {
        return const <ReaderSearchMatch>[];
      }
      final results = <ReaderSearchMatch>[];
      for (var i = 0; i < widget.chapters.length; i++) {
        final c = widget.chapters[i];
        final body = (i == _chapterIndex ? _chapterContent : c.content) ?? '';
        final titleHit = c.title.toLowerCase().contains(q);
        final bodyIdx = body.toLowerCase().indexOf(q);
        if (titleHit || bodyIdx >= 0) {
          var snippet = c.title;
          if (bodyIdx >= 0) {
            final start = (bodyIdx - 18).clamp(0, body.length);
            final end = (bodyIdx + q.length + 36).clamp(start, body.length);
            snippet = body.substring(start, end).replaceAll('\n', ' ').trim();
          }
          results.add(
            (chapterIndex: i, chapterTitle: c.title, snippet: snippet),
          );
          if (results.length >= 60) {
            break;
          }
        }
      }
      return results;
    }

    unawaited(
      _runModalSheet(
        () => showReaderSearchSheet(
          context: context,
          initialQuery: initialQuery,
          onSearch: widget.onSearchInBook ?? runLocalFallback,
          onSelectMatch: (chapterIndex) {
            setState(() => _showOverlay = false);
            unawaited(
              _loadChapter(
                chapterIndex,
                initialPageIndex: 0,
                explicitDirection: chapterIndex >= _chapterIndex ? 1 : -1,
              ),
            );
          },
        ),
      ),
    );
  }

  String _cleanSelectionText(String raw) {
    return raw.replaceAll('\u3000\u3000', '').trim();
  }

  Future<void> _handleSelectionCopy(ReaderSelectionInfo sel) async {
    final text = _cleanSelectionText(sel.selectedText);
    _clearSelection();
    if (text.isEmpty) {
      _showToast('选中文本为空');
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    _showToast('已复制');
  }

  bool get _followSpeech =>
      (widget.ttsSettings?.autoPageTurn ?? true) &&
      widget.readerSettings.pageTurnMode != PageTurnMode.scroll;

  void _followSpeechOffset(int offset) {
    if (!mounted || !_showTtsBar || !_followSpeech || _loadingChapter ||
        _loadError != null || _pages.isEmpty) {
      return;
    }
    final step = _pageStep(_lastViewportSize!.width);
    final target = TextPaginator.findPageIndexForOffset(_pages, offset);
    if (target >= _pageIndex && target < _pageIndex + step) return;
    setState(() {
      _turnDirection = target > _pageIndex ? 1 : -1;
      _pageRevision++;
      _pageIndex = target - target % step;
    });
    _emitProgress();
  }

  void _toggleTtsFromDock() {
    final opening = !_showTtsBar;
    final offset = opening
        ? _canvasKey.currentState?.firstVisibleBodyOffset()
        : null;
    if (opening && (_loadingChapter || offset == null)) {
      _showToast(_loadingChapter ? '章节加载中' : '当前页没有可朗读的正文');
      return;
    }
    setState(() {
      _showTtsBar = opening;
      if (!opening) _ttsPlaying = false;
      _ttsInitialStartText = null;
      _ttsInitialCharOffset = offset;
    });
    _syncPlatformCapabilities();
  }

  void _handleSelectionReadAloud(ReaderSelectionInfo sel) {
    final clean = _cleanSelectionText(sel.selectedText);
    _clearSelection();
    if (clean.isEmpty) {
      _showToast('未选中可朗读的文本');
      return;
    }
    setState(() {
      _ttsInitialStartText = clean;
      _ttsInitialCharOffset = sel.startOffset;
      _showTtsBar = true;
    });
    _syncPlatformCapabilities();
  }

  void _handleSelectionDict(ReaderSelectionInfo sel) {
    var word = _cleanSelectionText(sel.selectedText).replaceAll('\n', ' ');
    _clearSelection();
    if (word.isEmpty) {
      _showToast('未选中可查询词句');
      return;
    }
    if (word.runes.length > 50) {
      word = String.fromCharCodes(word.runes.take(50));
      _showToast('已截取前 50 字查询词典');
    }

    final rules = widget.dictRules.where(
      (rule) => rule.enabled && rule.isSupported &&
          (rule.showRule.isNotEmpty || rule.browserUrl(word) != null),
    ).toList(growable: false);
    final browser = widget.onOpenBrowserUrl;
    unawaited(
      _runModalSheet(() async {
        final manage = await showFloatingSheet<bool>(
          context: context,
          title: '字典查询',
          builder: (sheetContext) => ReaderDictionaryBody(
            word: word,
            rules: rules,
            onLookup: widget.onLookupDictionary,
            onOpen: browser == null
                ? null
                : (url) async {
                    try {
                      await browser(url.toString(), title: '词典释义');
                    } catch (_) {
                      if (mounted) _showToast('无法打开查询网页');
                    }
                  },
            onManage: widget.onManageDictionaries == null
                ? null
                : () => Navigator.of(sheetContext).pop(true),
          ),
        );
        if (mounted && manage == true) widget.onManageDictionaries?.call();
      }),
    );
  }

  void _handleSelectionSearch(ReaderSelectionInfo sel) {
    var query = _cleanSelectionText(sel.selectedText).replaceAll('\n', ' ');
    _clearSelection();
    if (query.isEmpty) {
      return;
    }
    if (query.length > 40) {
      final firstClause = query
          .split(RegExp(r'[，。！？；;,.!?]+'))
          .map((s) => s.trim())
          .firstWhere((s) => s.isNotEmpty, orElse: () => query);
      query = firstClause.length > 30
          ? firstClause.substring(0, 30)
          : firstClause;
    }
    _openSearchSheet(initialQuery: query);
  }

  void _handleSelectionPurify(ReaderSelectionInfo sel) {
    final rawText = sel.selectedText;
    _clearSelection();
    unawaited(
      _runModalSheet(
        () => showReaderQuickPurifySheet(
          context: context,
          selectedText: rawText,
          defaultScope: widget.book.title,
          onSaveRule: (rule) async {
            if (widget.onAddReplaceRule == null) {
              throw StateError('未配置替换规则仓库');
            }
            await widget.onAddReplaceRule!(rule);
            await _loadChapter(
              _chapterIndex,
              preserveRatio: true,
              explicitDirection: _turnDirection,
            );
            _showToast('已保存规则并净化当前章节');
          },
        ),
      ),
    );
  }

  void _handleSelectionNote(ReaderSelectionInfo sel) {
    final now = DateTime.now().millisecondsSinceEpoch;
    unawaited(
      _runModalSheet(
        () => showReaderHighlightEditorSheet(
          context: context,
          selectedText: sel.selectedText,
          onSave: (colorIndex, note) async {
            final hl = ReadingHighlight(
              id: 'hl-${DateTime.now().microsecondsSinceEpoch}',
              bookId: widget.book.id,
              chapterIndex: _chapterIndex,
              chapterTitle: _displayChapterTitle,
              startOffset: sel.startOffset,
              endOffset: sel.endOffset,
              selectedText: sel.selectedText,
              note: note,
              colorIndex: colorIndex,
              createdAtEpochMs: now,
              updatedAtEpochMs: now,
            );
            await widget.onUpsertHighlight?.call(hl);
            _clearSelection();
            _showToast(note.isEmpty ? '已添加划线' : '已保存笔记');
          },
        ),
      ),
    );
  }

  Future<void> _openEditHighlightSheet(ReadingHighlight hl) async {
    await _runModalSheet(
      () => showReaderHighlightEditorSheet(
        context: context,
        selectedText: hl.selectedText,
        initialNote: hl.note,
        initialColorIndex: hl.colorIndex,
        onSave: (colorIndex, note) async {
          final updated = hl.copyWith(
            colorIndex: colorIndex,
            note: note,
            updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
          );
          await widget.onUpsertHighlight?.call(updated);
          _showToast('已更新划线与笔记');
        },
      ),
    );
  }

  void _handleTapExistingHighlight(ReadingHighlight hl, Rect anchorRect) {
    unawaited(
      _runModalSheet(
        () => showReaderHighlightViewSheet(
          context: context,
          highlight: hl,
          onChangeColor: (colorIndex) async {
            final updated = hl.copyWith(
              colorIndex: colorIndex,
              updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            );
            await widget.onUpsertHighlight?.call(updated);
          },
          onEditNote: () => unawaited(_openEditHighlightSheet(hl)),
          onCopyQuote: () async {
            final clean = _cleanSelectionText(hl.selectedText);
            if (clean.isNotEmpty) {
              await Clipboard.setData(ClipboardData(text: clean));
              _showToast('已复制划线原文');
            }
          },
          onDelete: () async {
            await widget.onRemoveHighlight?.call(hl.id);
            _showToast('已删除划线');
          },
        ),
      ),
    );
  }

  Widget _observeReaderActivity(Widget child) => Listener(
        onPointerDown: (event) {
          _readerPointers.add(event.pointer);
          _platformController.noteReaderInteraction();
        },
        onPointerUp: (event) {
          _readerPointers.remove(event.pointer);
          _platformController.noteReaderInteraction();
        },
        onPointerCancel: (event) => _readerPointers.remove(event.pointer),
        onPointerSignal: (_) => _platformController.noteReaderInteraction(),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final totalChapters = widget.chapters.isEmpty ? 1 : widget.chapters.length;
    final totalPages = _pages.isEmpty ? 1 : _pages.length;
    final bottomSafeInset = MediaQuery.paddingOf(context).bottom;
    final isDarkTheme = _isDarkTheme;
    final reduced = AppMotion.reduced(context);
    final menuVisible = _showOverlay && !_isScreenLocked;

    final prevChapterTitle = _chapterIndex > 0 && _chapterIndex - 1 < widget.chapters.length
        ? _displayChapterTitleForIndex(_chapterIndex - 1)
        : null;
    final nextChapterTitle = _chapterIndex + 1 < widget.chapters.length
        ? _displayChapterTitleForIndex(_chapterIndex + 1)
        : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemOverlayStyleForBackground(tokens.canvasBg),
      child: Scaffold(
        backgroundColor: tokens.canvasBg,
      body: _observeReaderActivity(LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
          final safeInsets = MediaQuery.paddingOf(context);
          final paginationSize = Size(
            (constraints.maxWidth - safeInsets.horizontal).clamp(160.0, 4000.0),
            (constraints.maxHeight - safeInsets.vertical).clamp(200.0, 4000.0),
          );
          _ensurePaginated(paginationSize);

          final step = _pageStep(paginationSize.width);
          final hasPrevPage =
              _pageIndex > 0 || _chapterIndex > 0;
          final hasNextPage = (_pages.isNotEmpty && _pageIndex + step < _pages.length) ||
              (_chapterIndex + 1 < widget.chapters.length);

          return Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent || _isScreenLocked) {
                return KeyEventResult.ignored;
              }
              final key = event.logicalKey;
              final isCtrlOrMeta = HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed;
              if (isCtrlOrMeta && key == LogicalKeyboardKey.keyF) {
                _openSearchSheet();
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.escape) {
                if (_showOverlay) {
                  setState(() => _showOverlay = false);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              }
              if (_showOverlay || _loadingChapter || _loadError != null) {
                return KeyEventResult.ignored;
              }
              if (key == LogicalKeyboardKey.arrowLeft ||
                  key == LogicalKeyboardKey.arrowUp ||
                  key == LogicalKeyboardKey.pageUp) {
                _previousPage(paginationSize.width);
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.arrowRight ||
                  key == LogicalKeyboardKey.arrowDown ||
                  key == LogicalKeyboardKey.pageDown ||
                  key == LogicalKeyboardKey.space) {
                _nextPage(paginationSize.width);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Stack(
            children: <Widget>[
              if (_loadError == null)
              MinimalReaderCanvas(
                key: _canvasKey,
                pages: _pages,
                currentPageIndex: _pageIndex,
                chapterIndex: _chapterIndex,
                turnDirection: _turnDirection,
                pageRevision: _pageRevision,
                autoTurnSweepProgress: _isAutoTurnActive && _usesAutoTurnSweep
                    ? _autoTurnSweepProgress
                    : null,
                autoTurnSweepCommitRevision: _autoTurnSweepCommitRevision,
                isLoadingChapter: _loadingChapter,
                isLocked: _isScreenLocked,
                chapterTitle: _displayChapterTitle,
                scrollParagraphs: _scrollParagraphs,
                settings: widget.readerSettings,
                bookTitle: widget.book.title,
                progressLabel:
                    '${(_computedProgress * 100).toStringAsFixed(1)}%',
                isBookmarked: _currentChapterBookmark != null,
                totalChapters: totalChapters,
                onSwipeDownBookmark:
                    widget.onAddBookmark == null ? null : _addSwipeBookmark,
                hasPreviousPage: hasPrevPage,
                hasNextPage: hasNextPage,
                previewPreviousChapterTitle: prevChapterTitle,
                previewNextChapterTitle: nextChapterTitle,
                highlights: widget.highlights,
                normalizedChapterBody: _normalizedChapterBody,
                flashingHighlightId: _flashingHighlightId,
                clearSelectionNonce: _clearSelectionNonce,
                onSelectionChanged: (info) {
                  if (_activeSelection == info) {
                    return;
                  }
                  if (SchedulerBinding.instance.schedulerPhase ==
                      SchedulerPhase.persistentCallbacks) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _activeSelection != info) {
                        setState(() => _activeSelection = info);
                      }
                    });
                    return;
                  }
                  setState(() => _activeSelection = info);
                },
                onTapHighlight: _handleTapExistingHighlight,
                onTapParagraphComment: (paragraphText, marker) {
                  final source = widget.matchedSource;
                  final baseUrl = _resolveCommentBaseUrl(source);
                  unawaited(
                    showParagraphCommentsSheet(
                      context: context,
                      paragraphText: paragraphText,
                      marker: marker,
                      sourceUrl: baseUrl,
                      headers: widget.sourceHeaders,
                      webViewBuilder: widget.paragraphCommentWebViewBuilder,
                      onOpenWebUrl: widget.onOpenBrowserUrl == null
                          ? null
                          : (url, title) async {
                              await widget.onOpenBrowserUrl!(
                                url,
                                title: title,
                              );
                            },
                      onRunSourceAction:
                          source != null &&
                              widget.onRunParagraphCommentAction != null
                          ? (m) =>
                              widget.onRunParagraphCommentAction!(source, m)
                          : null,
                    ),
                  );
                },
                onTapCenter: () {
                  if (_isScreenLocked) {
                    return;
                  }
                  setState(() => _showOverlay = !_showOverlay);
                },
                onTapPrevious: () => _previousPage(paginationSize.width),
                onTapNext: () => _nextPage(paginationSize.width),
                onPreviousChapter: _chapterIndex > 0
                    ? () => unawaited(
                          _loadChapter(
                            _chapterIndex - 1,
                            initialPageIndex: 0,
                            explicitDirection: -1,
                          ),
                        )
                    : null,
                onNextChapter: _chapterIndex + 1 < widget.chapters.length
                    ? () => unawaited(
                          _loadChapter(
                            _chapterIndex + 1,
                            initialPageIndex: 0,
                            explicitDirection: 1,
                          ),
                        )
                    : null,
              ),
              if (_activeSelection != null &&
                  !_activeSelection!.isDragging &&
                  !_isScreenLocked &&
                  !_showOverlay)
                ReaderSelectionActionBubble(
                  selectionInfo: _activeSelection!,
                  viewportSize: viewportSize,
                  bottomObstacleHeight: _showTtsBar ? 96.0 : 0.0,
                  onCopy: () => unawaited(_handleSelectionCopy(_activeSelection!)),
                  onReadAloud: () => _handleSelectionReadAloud(_activeSelection!),
                  onDict: () => _handleSelectionDict(_activeSelection!),
                  onSearch: () => _handleSelectionSearch(_activeSelection!),
                  onPurify: () => _handleSelectionPurify(_activeSelection!),
                  onNote: () => _handleSelectionNote(_activeSelection!),
                ),
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: reduced
                        ? Duration.zero
                        : AppMotion.readerScrim,
                    color: Colors.black.withValues(
                      alpha: menuVisible ? (isDarkTheme ? .12 : .055) : 0,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _ReaderMenuMotion(
                  duration: AppMotion.readerTop,
                  offset: const Offset(0, -12),
                  child:
                      (_showOverlay || _loadError != null) &&
                          !_isScreenLocked
                      ? ReaderHeadOverlay(
                          book: widget.book,
                          chapterTitle: _displayChapterTitle,
                          isRefreshing: _refreshingChapter,
                          onBack: () => Navigator.of(context).maybePop(),
                          onTapChangeSource: _handleChangeSourceTap,
                          onTapRefresh: () =>
                              unawaited(_refreshCurrentChapter()),
                          onTapMore: _openMoreSheet,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ReaderMenuMotion(
                        duration: AppMotion.readerBottom,
                        offset: const Offset(12, 0),
                        delay: .15,
                        child: menuVisible
                            ? ReaderRightEdgeDock(
                                isTtsActive: _showTtsBar,
                                isAutoTurnActive: _isAutoTurnActive,
                                autoTurnSeconds: _autoTurnSeconds,
                                isDarkTheme: isDarkTheme,
                                onToggleTts: _toggleTtsFromDock,
                                onToggleAutoTurn: _toggleAutoTurnFromDock,
                                onToggleDayNight: _toggleDayNightTheme,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    AnimatedSize(
                      alignment: Alignment.bottomCenter,
                      duration: reduced
                          ? Duration.zero
                          : AppMotion.readerBottom,
                      curve: AppMotion.settle,
                      child:
                          !_showTtsBar || widget.ttsOverlayBuilder == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                menuVisible ? 8 : 20 + bottomSafeInset,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 480,
                                  ),
                                  child: widget.ttsOverlayBuilder!(
                                    context,
                                    () {
                                      setState(() {
                                        _showTtsBar = false;
                                        _ttsPlaying = false;
                                        _ttsInitialStartText = null;
                                        _ttsInitialCharOffset = null;
                                      });
                                      _syncPlatformCapabilities();
                                    },
                                    _displayChapterTitle,
                                    _normalizedChapterBody,
                                    _chapterIndex + 1 <
                                            widget.chapters.length
                                        ? () => unawaited(
                                            _loadChapter(
                                              _chapterIndex + 1,
                                              initialPageIndex: 0,
                                              explicitDirection: 1,
                                            ),
                                          )
                                        : null,
                                    _ttsInitialStartText,
                                    _ttsInitialCharOffset,
                                    (playing) {
                                      if (_ttsPlaying != playing &&
                                          mounted) {
                                        setState(
                                          () => _ttsPlaying = playing,
                                        );
                                        _syncPlatformCapabilities();
                                      }
                                    },
                                    _followSpeech
                                        ? _pages.map((p) => p.firstBodyOffset)
                                            .where((offset) => offset > 0)
                                            .toList(growable: false)
                                        : const <int>[],
                                    _followSpeechOffset,
                                  ),
                                ),
                              ),
                            ),
                    ),
                    _ReaderMenuMotion(
                      liftSibling: _showTtsBar,
                      duration: AppMotion.readerBottom,
                      offset: const Offset(0, 20),
                      child: menuVisible
                          ? ReaderBottomDock(
                              chapterIndex: _chapterIndex,
                              totalChapters: totalChapters,
                              chapterTitleForIndex: _displayChapterTitleForIndex,
                              pageIndex: _pageIndex,
                              totalPages: totalPages,
                              progress: _computedProgress,
                              sliderMode:
                                  widget.readerSettings.menuSliderMode,
                              onPreviousChapter: _chapterIndex > 0
                                  ? () => unawaited(
                                      _loadChapter(
                                        _chapterIndex - 1,
                                        initialPageIndex: 0,
                                        explicitDirection: -1,
                                      ),
                                    )
                                  : null,
                              onNextChapter:
                                  _chapterIndex + 1 < totalChapters
                                  ? () => unawaited(
                                      _loadChapter(
                                        _chapterIndex + 1,
                                        initialPageIndex: 0,
                                        explicitDirection: 1,
                                      ),
                                    )
                                  : null,
                              onJumpToChapter: (idx) {
                                if (idx == _chapterIndex) {
                                  if (_pageIndex != 0) {
                                    setState(() {
                                      _turnDirection = -1;
                                      _pageRevision++;
                                      _pageIndex = 0;
                                    });
                                    _emitProgress();
                                  }
                                  return;
                                }
                                unawaited(
                                  _loadChapter(
                                    idx,
                                    initialPageIndex: 0,
                                    explicitDirection: idx > _chapterIndex
                                        ? 1
                                        : -1,
                                  ),
                                );
                              },
                              onJumpToPage: (targetPage) {
                                final clamped = targetPage
                                    .clamp(0, math.max(0, totalPages - 1))
                                    .toInt();
                                if (clamped == _pageIndex) {
                                  return;
                                }
                                setState(() {
                                  _turnDirection = clamped >= _pageIndex
                                      ? 1
                                      : -1;
                                  _pageRevision++;
                                  _pageIndex = clamped;
                                });
                                _emitProgress();
                              },
                              onToggleSliderMode: () {
                                final nextMode =
                                    widget
                                            .readerSettings
                                            .menuSliderMode ==
                                        ReaderMenuSliderMode.chapter
                                    ? ReaderMenuSliderMode.page
                                    : ReaderMenuSliderMode.chapter;
                                widget.onUpdateReaderSettings(
                                  widget.readerSettings.copyWith(
                                    menuSliderMode: nextMode,
                                  ),
                                );
                              },
                              onOpenToc: _openTocSheet,
                              onOpenTypography: _openTypographySheet,
                              onOpenAi: _openAiSheet,
                              onOpenSettings: _openSettingsSheet,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              if ((_loadError != null || _challengeUrl != null) && !_isScreenLocked)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: (_showOverlay ? 148.0 : 24.0) + bottomSafeInset,
                  child: FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          _loadError ?? '当前章节需完成人机验证',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (_challengeUrl != null && widget.onVerifyInWebView != null)
                          MinimalPill(
                            label: '打开 WebView 验证',
                            icon: Icons.verified_user_outlined,
                            selected: true,
                            onTap: _verifyingWebView
                                ? null
                                : () async {
                                    final token = _loadToken;
                                    final url = _challengeUrl;
                                    if (url == null) {
                                      return;
                                    }
                                    final ok = await _verifyChallengeInWebView(
                                      url: url,
                                      title: '${widget.book.title} - 人机验证',
                                      headers: _challengeHeaders,
                                    );
                                    if (ok && mounted && token == _loadToken) {
                                      await _refreshCurrentChapter(
                                        allowAutoVerify: false,
                                      );
                                    }
                                  },
                          ),
                        if (_challengeUrl != null)
                          MinimalPill(
                            label: '复制诊断',
                            icon: Icons.bug_report_outlined,
                            onTap: () {
                              final report = CloudflareDiagnostics.instance
                                  .formatReport(
                                    platformLabel: defaultTargetPlatform.name,
                                  );
                              unawaited(
                                Clipboard.setData(ClipboardData(text: report)),
                              );
                              _showToast('已复制验证诊断信息（不含 Cookie 值和账号）');
                            },
                          ),
                        MinimalPill(
                          label: '重试',
                          onTap: _refreshingChapter
                              ? null
                              : () => unawaited(_refreshCurrentChapter()),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_isScreenLocked)
                ReaderLockOverlay(
                  onUnlock: () {
                    setState(() => _isScreenLocked = false);
                    _syncPlatformCapabilities();
                    _showToast('屏幕已解锁');
                  },
                  onLockedTapHint: () => _showToast('屏幕已锁定，点击右下角按钮解锁'),
                ),
            ],
            ),
          );
        },
      )),
      ),
    );
  }
}

class _ReaderMenuMotion extends StatelessWidget {
  const _ReaderMenuMotion({
    required this.child,
    required this.duration,
    required this.offset,
    this.delay = 0,
    this.liftSibling = false,
  });

  final Widget child;
  final Duration duration;
  final Offset offset;
  final double delay;
  final bool liftSibling;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : duration,
      reverseDuration: reduced ? Duration.zero : AppMotion.readerScrim,
      switchInCurve: Interval(delay, 1, curve: AppMotion.settle),
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => SizeTransition(
        fixedCrossAxisSizeFactor: 1,
        sizeFactor: liftSibling ? animation : kAlwaysCompleteAnimation,
        child: FadeTransition(
          opacity: animation,
          child: AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (_, content) => Transform.translate(
              offset: offset * (1 - animation.value),
              child: content,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
