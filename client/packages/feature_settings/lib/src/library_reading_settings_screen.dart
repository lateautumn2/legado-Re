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
  });

  final AppSettings settings;
  final String? bookStoragePath;
  final ValueChanged<GlobalKey>? onBookStorageTap;
  final bool configuringBookStorage;
  final VoidCallback? onUseDefaultBookStorage;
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

  @override
  Widget build(BuildContext context) {
    final reading = widget.settings.libraryReading;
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
                  title: '继续阅读',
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
        ],
      ),
    );
  }
}
