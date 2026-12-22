import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class LibraryReadingSettingsScreen extends StatefulWidget {
  const LibraryReadingSettingsScreen({
    super.key,
    required this.settings,
    required this.onChanged,
    this.bookStoragePath,
    this.onBookStorageTap,
    this.configuringBookStorage = false,
    this.onUseDefaultBookStorage,
    this.onOpenCoverManage,
    this.uploadedCoverCount = 0,
  });

  final AppSettings settings;
  final String? bookStoragePath;
  final ValueChanged<GlobalKey>? onBookStorageTap;
  final bool configuringBookStorage;
  final VoidCallback? onUseDefaultBookStorage;
  final VoidCallback? onOpenCoverManage;
  final int uploadedCoverCount;
  final ValueChanged<AppSettings> onChanged;

  @override
  State<LibraryReadingSettingsScreen> createState() =>
      _LibraryReadingSettingsScreenState();
}

class _LibraryReadingSettingsScreenState
    extends State<LibraryReadingSettingsScreen> {
  final _sort = GlobalKey();
  final _bookStorage = GlobalKey();

  String _sortLabel(BookshelfSort sort) => switch (sort) {
    BookshelfSort.recentRead => '最近阅读',
    BookshelfSort.recentAdded => '最近加入',
    BookshelfSort.titleAsc => '书名升序',
  };

  static const _mediaLabels = {
    LibraryMediaType.novels: '小说',
    LibraryMediaType.manga: '漫画',
    LibraryMediaType.video: '视频',
    LibraryMediaType.audio: '听书',
  };

  Future<void> _chooseSort() async {
    final result = await showFloatingMenu<BookshelfSort>(
      context: context,
      anchorKey: _sort,
      items: [
        for (final sort in BookshelfSort.values)
          FloatingMenuItem(
            value: sort,
            label: _sortLabel(sort),
            selected: sort == widget.settings.bookshelfSort,
          ),
      ],
    );
    if (mounted && result != null) {
      widget.onChanged(widget.settings.copyWith(bookshelfSort: result));
    }
  }

  void _update(LibraryReadingSettings reading) =>
      widget.onChanged(widget.settings.copyWith(libraryReading: reading));

  void _updateTts(TtsSettings tts) =>
      widget.onChanged(widget.settings.copyWith(tts: tts));

  @override
  Widget build(BuildContext context) {
    final reading = widget.settings.libraryReading;
    final tts = widget.settings.tts;
    return Scaffold(
      backgroundColor: context.tokens.canvasBg,
      appBar: AppBar(title: const Text('阅读设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          if (widget.configuringBookStorage) ...[
            FloatingCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MinimalSettingRow(
                    key: _bookStorage,
                    icon: Icons.folder_outlined,
                    title: '书籍存储目录',
                    subtitle: widget.bookStoragePath ?? '应用默认目录',
                    onTap: widget.onBookStorageTap == null
                        ? null
                        : () => widget.onBookStorageTap!(_bookStorage),
                  ),
                  const HairlineDivider(),
                  MinimalSettingRow(
                    title: '使用默认目录',
                    onTap: widget.onUseDefaultBookStorage,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MinimalSettingRow(
                  key: _sort,
                  icon: Icons.sort_rounded,
                  title: '书架排序',
                  subtitle: _sortLabel(widget.settings.bookshelfSort),
                  onTap: _chooseSort,
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  title: '打开动画',
                  subtitle: '打开或退出书籍、漫画及播放器时显示过渡动画',
                  trailing: Switch.adaptive(
                    value: reading.openAnimation,
                    onChanged: (value) =>
                        _update(reading.copyWith(openAnimation: value)),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  title: '书架显示继续阅读',
                  subtitle: '在书架顶部显示最近读过的书和进度',
                  trailing: Switch.adaptive(
                    value: reading.showContinueReading,
                    onChanged: (value) =>
                        _update(reading.copyWith(showContinueReading: value)),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  title: '启动时继续阅读',
                  subtitle: '启动应用时打开上次阅读的书籍，恢复阅读位置',
                  trailing: Switch.adaptive(
                    value: reading.resumeOnLaunch,
                    onChanged: (value) =>
                        _update(reading.copyWith(resumeOnLaunch: value)),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.cleaning_services_outlined,
                  title: '启用正文替换净化规则',
                  trailing: Switch.adaptive(
                    value: widget.settings.enableReplaceRules,
                    onChanged: (value) => widget.onChanged(
                      widget.settings.copyWith(enableReplaceRules: value),
                    ),
                  ),
                ),
                if (widget.onOpenCoverManage != null) ...[
                  const HairlineDivider(),
                  MinimalSettingRow(
                    key: const ValueKey('settings-cover-manage-row'),
                    icon: Icons.photo_library_outlined,
                    title: '书封管理',
                    subtitle: widget.settings.activeUnifiedCoverPath != null
                        ? '已开启统一默认书封 · 已上传 ${widget.uploadedCoverCount} 张'
                        : '管理已上传封面图片与统一默认书封（共 ${widget.uploadedCoverCount} 张）',
                    onTap: widget.onOpenCoverManage,
                  ),
                ],
                if (!widget.configuringBookStorage &&
                    widget.onBookStorageTap != null) ...[
                  const HairlineDivider(),
                  MinimalSettingRow(
                    key: _bookStorage,
                    icon: Icons.folder_outlined,
                    title: '书籍存储目录',
                    subtitle: widget.bookStoragePath ?? '应用默认目录',
                    onTap: () => widget.onBookStorageTap!(_bookStorage),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const MinimalSectionHeader(
                  title: '显示类型',
                  subtitle: '只影响书架展示，不会移除书籍',
                ),
                for (final type in LibraryMediaType.values) ...[
                  const HairlineDivider(),
                  MinimalSettingRow(
                    title: _mediaLabels[type]!,
                    trailing: Switch.adaptive(
                      value: reading.shows(type),
                      onChanged: (value) =>
                          _update(reading.withMedia(type, value)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const MinimalSectionHeader(
                  title: 'TTS 设置',
                  subtitle: '设置听书翻页、朗读缓存与后台播放',
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.auto_stories_outlined,
                  title: '听书自动翻页',
                  subtitle: '读完当前页后自动翻到下一页',
                  trailing: Switch.adaptive(
                    value: tts.autoPageTurn,
                    onChanged: (value) => _updateTts(
                      tts.copyWith(autoPageTurn: value),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.cached_rounded,
                  title: '朗读缓存',
                  subtitle: '提前缓存后续 ${tts.cacheSegments} 段（默认 15 段）',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MinimalPill(
                        label: '-1',
                        onTap: tts.cacheSegments > 0
                            ? () => _updateTts(
                                tts.copyWith(
                                  cacheSegments: tts.cacheSegments - 1,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 6),
                      MinimalPill(
                        label: '+1',
                        onTap: tts.cacheSegments < 50
                            ? () => _updateTts(
                                tts.copyWith(
                                  cacheSegments: tts.cacheSegments + 1,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.headphones_rounded,
                  title: '后台播放',
                  subtitle: '切至后台或息屏后继续朗读',
                  trailing: Switch.adaptive(
                    value: tts.backgroundPlay,
                    onChanged: (value) =>
                        _updateTts(tts.copyWith(backgroundPlay: value)),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.graphic_eq_rounded,
                  title: '同时播放',
                  subtitle: '不抢占其他应用音频焦点，可与背景声音同时播放',
                  trailing: Switch.adaptive(
                    value: tts.allowSimultaneousPlay,
                    onChanged: (value) =>
                        _updateTts(tts.copyWith(allowSimultaneousPlay: value)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
