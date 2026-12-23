import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a floating sheet listing all discover primary groups.
Future<void> showDiscoverGroupPicker({
  required BuildContext context,
  required List<String> groupTitles,
  required int activeIndex,
  required ValueChanged<int> onSelected,
}) => showFloatingSheet<void>(
  context: context,
  title: '全部分组 (${groupTitles.length})',
  builder: (_) => _DiscoverFilterableChipSheet(
    titles: groupTitles,
    activeIndex: activeIndex,
    fallbackLabel: '分组',
    onSelected: onSelected,
  ),
);

/// Opens a floating sheet listing all discover categories within a group.
Future<void> showDiscoverKindPicker({
  required BuildContext context,
  required List<String> kindTitles,
  required int activeIndex,
  required ValueChanged<int> onSelected,
}) => showFloatingSheet<void>(
  context: context,
  title: '全部分类 (${kindTitles.length})',
  builder: (_) => _DiscoverFilterableChipSheet(
    titles: kindTitles,
    activeIndex: activeIndex,
    fallbackLabel: '分类',
    onSelected: onSelected,
  ),
);

class _DiscoverFilterableChipSheet extends StatefulWidget {
  const _DiscoverFilterableChipSheet({
    required this.titles,
    required this.activeIndex,
    required this.fallbackLabel,
    required this.onSelected,
  });

  final List<String> titles;
  final int activeIndex;
  final String fallbackLabel;
  final ValueChanged<int> onSelected;

  @override
  State<_DiscoverFilterableChipSheet> createState() =>
      _DiscoverFilterableChipSheetState();
}

class _DiscoverFilterableChipSheetState
    extends State<_DiscoverFilterableChipSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _cleanLabel(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    return cleaned.isEmpty ? widget.fallbackLabel : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final showSearch = widget.titles.length > 10;

    final items = <({int index, String label})>[
      for (var i = 0; i < widget.titles.length; i++)
        (index: i, label: _cleanLabel(widget.titles[i])),
    ];
    final filtered = _query.isEmpty
        ? items
        : items
              .where((item) => item.label.toLowerCase().contains(_query))
              .toList(growable: false);

    final view = MediaQuery.of(context);
    final maxHeight = ((view.size.height - view.viewInsets.bottom) * 0.5)
        .clamp(160.0, 380.0);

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
                      hintText: '筛选名称…',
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
          const SizedBox(height: 12),
        ],
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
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
                        '没有匹配的选项',
                        style: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final item in filtered)
                        MinimalPill(
                          label: item.label,
                          selected: item.index == widget.activeIndex,
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelected(item.index);
                          },
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
