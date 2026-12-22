import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class CoverManageScreen extends StatefulWidget {
  const CoverManageScreen({
    super.key,
    required this.settings,
    required this.covers,
    this.onUpdateSettings,
    required this.onUploadCover,
    required this.onDeleteCover,
    this.autoSelectFirstUploaded = true,
  });

  final AppSettings settings;
  final List<BookCoverAsset> covers;
  final ValueChanged<AppSettings>? onUpdateSettings;
  final Future<BookCoverAsset?> Function() onUploadCover;
  final Future<bool> Function(String path) onDeleteCover;
  /// When false, the caller updates `unifiedCoverPath` using its latest state
  /// inside [onUploadCover] to avoid overwriting concurrent setting changes.
  final bool autoSelectFirstUploaded;

  @override
  State<CoverManageScreen> createState() => _CoverManageScreenState();
}

class _CoverManageScreenState extends State<CoverManageScreen> {
  bool _uploading = false;

  Future<void> _handleUpload() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final added = await widget.onUploadCover();
      if (!mounted || added == null) return;
      if (widget.autoSelectFirstUploaded) {
        final settings = widget.settings;
        if (settings.unifiedCoverPath == null ||
            settings.unifiedCoverPath!.trim().isEmpty) {
          widget.onUpdateSettings?.call(
            settings.copyWith(unifiedCoverPath: added.path),
          );
        }
      }
      _showMessage('已上传封面图片（${added.formattedSize}）');
    } catch (error) {
      if (mounted) _showMessage(error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _confirmDelete(BookCoverAsset asset) async {
    final isUnified = widget.settings.unifiedCoverPath == asset.path;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除封面图片'),
        content: Text(
          isUnified
              ? '该图片当前正作为「统一默认书封」使用，删除后将自动关闭统一设置书封。确定要删除吗？'
              : '确定要删除这张已上传的封面图片吗？使用该图片的书籍将自动回退到原封面或默认封面。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await widget.onDeleteCover(asset.path);
    if (!mounted) return;
    _showMessage(ok ? '已删除封面图片' : '删除失败或文件不存在');
  }

  void _previewCover(BookCoverAsset asset) {
    final tokens = context.tokens;
    final isSelected = widget.settings.unifiedCoverPath == asset.path;
    unawaited(
      showAppDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: tokens.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: MinimalBookCover(
                    title: '',
                    author: '',
                    mediaLabel: '',
                    coverUrl: asset.path,
                    showEditorialText: false,
                    showMediaBadge: false,
                    borderRadius: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  asset.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '大小：${asset.formattedSize}',
                  style: TextStyle(color: tokens.inkMuted, fontSize: 12),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          unawaited(_confirmDelete(asset));
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('删除'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          widget.onUpdateSettings?.call(
                            widget.settings.copyWith(
                              unifiedCoverPath: asset.path,
                            ),
                          );
                          Navigator.of(dialogContext).pop();
                          _showMessage(
                            widget.settings.useUnifiedCover
                                ? '已切换统一默认书封'
                                : '已选为统一默认书封，开启上方开关即可生效',
                          );
                        },
                        icon: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.auto_awesome_mosaic_outlined,
                          size: 18,
                        ),
                        label: Text(isSelected ? '当前选中' : '设为统一'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleUnified(bool enabled) {
    final settings = widget.settings;
    if (enabled &&
        (settings.unifiedCoverPath == null ||
            settings.unifiedCoverPath!.trim().isEmpty)) {
      if (widget.covers.isEmpty) {
        _showMessage('请先上传一张图片作为统一默认书封');
        return;
      }
      widget.onUpdateSettings?.call(
        settings.copyWith(
          useUnifiedCover: true,
          unifiedCoverPath: widget.covers.first.path,
        ),
      );
      return;
    }
    widget.onUpdateSettings?.call(settings.copyWith(useUnifiedCover: enabled));
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = widget.settings;
    final selectedPath = settings.unifiedCoverPath;
    final activePath = settings.activeUnifiedCoverPath;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('书封管理')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                MinimalSettingRow(
                  icon: Icons.auto_awesome_mosaic_outlined,
                  title: '统一设置书封',
                  subtitle: '开启后，所选图片将作为所有无封面书籍的默认封面（单本单独设置优先）',
                  trailing: Switch.adaptive(
                    key: const ValueKey('unified-cover-switch'),
                    value: settings.useUnifiedCover,
                    onChanged: _toggleUnified,
                  ),
                ),
                const HairlineDivider(),
                Opacity(
                  opacity: settings.useUnifiedCover ? 1.0 : 0.48,
                  child: MinimalSettingRow(
                    icon: Icons.explore_outlined,
                    title: '应用于发现页与未入架书籍',
                    subtitle: settings.useUnifiedCover
                        ? '关闭时仅对已加入书架的无封面书籍生效'
                        : '请先开启上方「统一设置书封」开关',
                    trailing: Switch.adaptive(
                      key: const ValueKey('unified-cover-unadded-switch'),
                      value: settings.unifiedCoverApplyToUnadded,
                      onChanged: settings.useUnifiedCover
                          ? (value) => widget.onUpdateSettings?.call(
                              settings.copyWith(
                                unifiedCoverApplyToUnadded: value,
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
                const HairlineDivider(),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 48,
                        height: 64,
                        child: activePath != null ||
                                (selectedPath != null &&
                                    selectedPath.isNotEmpty)
                            ? MinimalBookCover(
                                title: '',
                                author: '',
                                mediaLabel: '',
                                coverUrl: activePath ?? selectedPath,
                                showEditorialText: false,
                                showMediaBadge: false,
                                borderRadius: 8,
                              )
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tokens.cardSurfaceSubtle,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: tokens.hairlineBorder,
                                    width: tokens.hairlineWidth,
                                  ),
                                ),
                                child: Icon(
                                  Icons.image_outlined,
                                  size: 20,
                                  color: tokens.inkMuted,
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              activePath != null
                                  ? '统一封面已生效'
                                  : (selectedPath != null &&
                                          selectedPath.isNotEmpty)
                                      ? '已选定图片（开关未开启）'
                                      : '尚未选择统一封面',
                              style: TextStyle(
                                color: tokens.inkPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '点击下方已上传的图片即可选作统一封面',
                              style: TextStyle(
                                color: tokens.inkMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                MinimalSectionHeader(
                  title: '已上传封面',
                  subtitle: '支持 JPG / PNG / WebP / GIF / BMP，单张不超过 3MB（共 ${widget.covers.length} 张）',
                  trailingLabel: _uploading ? '上传中…' : '上传图片',
                  onTrailingTap: _uploading ? null : _handleUpload,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('upload-cover-button'),
                  onPressed: _uploading ? null : _handleUpload,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: Text(_uploading ? '正在校验并保存…' : '上传新封面图片'),
                ),
                const SizedBox(height: 16),
                if (widget.covers.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 34,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.cardSurfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: tokens.hairlineBorder,
                        width: tokens.hairlineWidth,
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Icon(
                          Icons.collections_outlined,
                          size: 30,
                          color: tokens.inkMuted,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '还没有上传任何封面图片',
                          style: TextStyle(
                            color: tokens.inkSecondary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '上传后可设为统一默认封面，也可在长按书籍时单独选用',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: widget.covers.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.66,
                        ),
                    itemBuilder: (context, index) {
                      final asset = widget.covers[index];
                      final isSelected = selectedPath == asset.path;
                      return _CoverGridTile(
                        asset: asset,
                        selected: isSelected,
                        onTap: () {
                          widget.onUpdateSettings?.call(
                            widget.settings.copyWith(
                              unifiedCoverPath: asset.path,
                            ),
                          );
                          _showMessage(
                            widget.settings.useUnifiedCover
                                ? '已切换统一默认书封'
                                : '已选中，开启上方「统一设置书封」即可生效',
                          );
                        },
                        onLongPress: () => _previewCover(asset),
                        onDelete: () => unawaited(_confirmDelete(asset)),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverGridTile extends StatelessWidget {
  const _CoverGridTile({
    required this.asset,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
  });

  final BookCoverAsset asset;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: GestureDetector(
            onTap: onTap,
            onLongPress: onLongPress,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? tokens.accent : tokens.hairlineBorder,
                  width: selected ? 2.0 : tokens.hairlineWidth,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(selected ? 2 : 0),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    MinimalBookCover(
                      title: '',
                      author: '',
                      mediaLabel: '',
                      coverUrl: asset.path,
                      showEditorialText: false,
                      showMediaBadge: false,
                      borderRadius: selected ? 8 : 9,
                    ),
                    if (selected)
                      Positioned(
                        left: 5,
                        top: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: tokens.canvasBg,
                          ),
                        ),
                      ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.56),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onDelete,
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          asset.formattedSize,
          maxLines: 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? tokens.accent : tokens.inkMuted,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
