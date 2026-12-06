import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SourceManageScreen extends StatelessWidget {
  const SourceManageScreen({
    super.key,
    required this.sources,
    required this.onToggleSource,
  });

  final List<BookSource> sources;
  final void Function(String url, bool enabled) onToggleSource;

  String _policyLabel(SourceExecutionPolicy policy) {
    switch (policy) {
      case SourceExecutionPolicy.localOnly:
        return '本地解析';
      case SourceExecutionPolicy.preferLocalFallbackRemote:
        return '本地优先';
      case SourceExecutionPolicy.remoteOnly:
        return '远端代理';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('书源管理'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: MinimalPill(
              label: '导入书源',
              icon: Icons.add_rounded,
              onTap: () => _showImportStub(context),
            ),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        itemCount: sources.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final source = sources[index];
          return FloatingCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              source.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          MinimalPill(
                            label: _policyLabel(source.executionPolicy),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        source.comment.isEmpty ? source.url : source.comment,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Switch(
                  value: source.enabled,
                  onChanged: (value) => onToggleSource(source.url, value),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showImportStub(BuildContext context) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '导入 Legado 书源',
        builder: (sheetContext) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'M3 阶段将支持从本地 JSON、剪贴板或订阅链接导入 Legado 标准书源，并按规则复杂度自动路由至本地 QuickJS 或后续自建远端解析代理。',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: MinimalPill(
                  label: '知道了',
                  selected: true,
                  onTap: () => Navigator.of(sheetContext).pop(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
