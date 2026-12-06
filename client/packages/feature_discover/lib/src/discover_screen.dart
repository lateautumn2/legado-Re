import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({
    super.key,
    required this.sources,
    required this.onOpenSources,
  });

  final List<BookSource> sources;
  final VoidCallback onOpenSources;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 24;
    final enabledSources =
        widget.sources.where((s) => s.enabled).toList(growable: false);

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottomPadding),
      children: <Widget>[
        Text('发现', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(
          '专注书源搜索与分类浏览 (已移除 RSS 与订阅源)',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        FloatingCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          borderRadius: 16,
          child: Row(
            children: <Widget>[
              Icon(Icons.search_rounded, size: 19, color: tokens.inkMuted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    hintText: '搜索书名 / 作者',
                    hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 14),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: TextStyle(color: tokens.inkPrimary, fontSize: 14),
                ),
              ),
              if (_query.isNotEmpty)
                MinimalPill(
                  label: 'M3 接入',
                  selected: true,
                  onTap: () {},
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FloatingCard(
          onTap: widget.onOpenSources,
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.accent.withValues(alpha: 0.3),
                    width: tokens.hairlineWidth,
                  ),
                ),
                child: Icon(Icons.hub_outlined, size: 20, color: tokens.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '书源管理',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '已启用 ${enabledSources.length} / ${widget.sources.length} 个书源 (本地与远端路由)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const MinimalSectionHeader(
          title: '可用发现源',
          subtitle: 'M3 将加载书源内置发现榜单',
        ),
        const SizedBox(height: 12),
        ...enabledSources.map(
          (source) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FloatingCard(
              elevated: false,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          source.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          source.comment.isEmpty ? source.group : source.comment,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  MinimalPill(label: source.group),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
