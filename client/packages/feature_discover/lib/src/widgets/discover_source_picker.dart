import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a floating sheet for switching the active discover book source.
Future<void> showDiscoverSourcePicker({
  required BuildContext context,
  required List<BookSource> sources,
  required BookSource? selectedSource,
  required ValueChanged<BookSource> onSelected,
  Map<String, int> kindCountsByUrl = const <String, int>{},
  List<String> recentSourceUrls = const <String>[],
}) {
  if (sources.isEmpty) {
    return Future<void>.value();
  }
  return showFloatingSheet<void>(
    context: context,
    title: '切换发现书源 (${sources.length})',
    builder: (sheetContext) => _DiscoverSourcePickerBody(
      sources: sources,
      selectedSource: selectedSource,
      kindCountsByUrl: kindCountsByUrl,
      recentSourceUrls: recentSourceUrls,
      onSelected: onSelected,
    ),
  );
}

class _DiscoverSourcePickerBody extends StatefulWidget {
  const _DiscoverSourcePickerBody({
    required this.sources,
    required this.selectedSource,
    required this.kindCountsByUrl,
    required this.recentSourceUrls,
    required this.onSelected,
  });

  final List<BookSource> sources;
  final BookSource? selectedSource;
  final Map<String, int> kindCountsByUrl;
  final List<String> recentSourceUrls;
  final ValueChanged<BookSource> onSelected;

  @override
  State<_DiscoverSourcePickerBody> createState() =>
      _DiscoverSourcePickerBodyState();
}

class _DiscoverSourcePickerBodyState extends State<_DiscoverSourcePickerBody> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _mediaLabel(BookSourceType type) => switch (type) {
    BookSourceType.text => '小说',
    BookSourceType.audio => '听书',
    BookSourceType.manga => '漫画',
    BookSourceType.video => '视频',
  };

  String? _effectiveGroup(BookSource item) {
    final groupText = item.group.trim();
    if (groupText.isEmpty ||
        groupText == '默认' ||
        (item.isQysg && groupText == '轻悦时光')) {
      return null;
    }
    return groupText;
  }

  String _cleanHost(BookSource item) {
    final hostUri = Uri.tryParse(item.url.trim());
    if (hostUri != null &&
        (hostUri.scheme == 'http' || hostUri.scheme == 'https') &&
        hostUri.host.trim().isNotEmpty) {
      return hostUri.host.trim().replaceFirst(RegExp(r'^www\.'), '');
    }
    return '';
  }

  String _subtitleFor(BookSource item) {
    final groupText = _effectiveGroup(item);
    final cleanHost = _cleanHost(item);
    final kindCount = widget.kindCountsByUrl[item.url] ?? 0;
    final subtitleParts = <String>[
      _mediaLabel(item.type),
      if (groupText != null) groupText,
      if (cleanHost.isNotEmpty)
        cleanHost
      else if (kindCount > 0)
        '$kindCount 个分类',
    ];
    return subtitleParts.join(' · ');
  }

  void _selectSource(BookSource item) {
    final isSelected = widget.selectedSource?.url == item.url;
    Navigator.of(context).pop();
    if (isSelected) return;
    widget.onSelected(item);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final showSearch = widget.sources.length > 5;

    final sourceByUrl = <String, BookSource>{
      for (final item in widget.sources) item.url: item,
    };

    final recentSources = <BookSource>[];
    if (_query.isEmpty && widget.recentSourceUrls.length >= 2) {
      final seenRecent = <String>{};
      for (final url in widget.recentSourceUrls) {
        final match = sourceByUrl[url];
        if (match != null && seenRecent.add(url)) {
          recentSources.add(match);
        }
      }
    }
    final showRecentStrip = _query.isEmpty && recentSources.length >= 2;

    final filtered = widget.sources.where((item) {
      if (_query.isEmpty) {
        return true;
      }
      final nameMatch = item.name.toLowerCase().contains(_query);
      if (nameMatch) return true;
      final group = _effectiveGroup(item);
      if (group != null && group.toLowerCase().contains(_query)) {
        return true;
      }
      return _cleanHost(item).toLowerCase().contains(_query);
    }).toList(growable: false);

    final view = MediaQuery.of(context);
    final maxListHeight = ((view.size.height - view.viewInsets.bottom) * 0.52)
        .clamp(160.0, 420.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showSearch) ...<Widget>[
          FloatingCard(
            elevated: false,
            role: AppSurfaceRole.input,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: tokens.inkMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: '搜索书源名称、分组或域名',
                      hintStyle: TextStyle(
                        color: tokens.inkMuted,
                        fontSize: 13,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                    ),
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    tooltip: '清空',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: tokens.inkMuted,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (showRecentStrip) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '最近使用',
              style: TextStyle(
                color: tokens.inkMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (var i = 0; i < recentSources.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: MinimalPill(
                      label: recentSources[i].name,
                      selected:
                          widget.selectedSource?.url == recentSources[i].url,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      onTap: () => _selectSource(recentSources[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (finish.ruled) const HairlineDivider(),
          if (finish.ruled) const SizedBox(height: 4),
        ],
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxListHeight),
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.search_off_rounded,
                        size: 24,
                        color: tokens.inkMuted,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '没有匹配的书源',
                        style: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  primary: false,
                  padding: EdgeInsets.zero,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => finish.ruled
                      ? const HairlineDivider()
                      : const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final isSelected = widget.selectedSource?.url == item.url;
                    return AppChoiceRow(
                      label: item.name,
                      selected: isSelected,
                      subtitle: _subtitleFor(item),
                      trailing: MinimalPill(
                        label: item.isQysg ? '轻悦时光' : '阅读',
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.5,
                        ),
                      ),
                      onTap: () => _selectSource(item),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
