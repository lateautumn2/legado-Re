import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Right-edge fast scrubber overlay for long chapter directories.
class TocFastScrubber extends StatefulWidget {
  const TocFastScrubber({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.reversed,
    required this.titleBuilder,
    required this.onJumpToVisualIndex,
  });

  final ScrollController controller;
  final int itemCount;
  final bool reversed;
  final String Function(int dataIndex) titleBuilder;
  final ValueChanged<int> onJumpToVisualIndex;

  @override
  State<TocFastScrubber> createState() => _TocFastScrubberState();
}

class _TocFastScrubberState extends State<TocFastScrubber> {
  static const int _minItemCount = 24;
  static const double _hitZoneWidth = 28.0;
  static const double _thumbRightInset = 4.0;
  static const double _restThumbWidth = 4.5;
  static const double _activeThumbWidth = 6.0;
  static const double _minThumbHeight = 34.0;
  static const double _maxThumbHeight = 56.0;
  static const double _trackVerticalPadding = 6.0;
  static const double _bubbleRightOffset = 34.0;
  static const double _estimatedBubbleHeight = 56.0;
  static const Duration _bubbleFadeDuration = Duration(milliseconds: 120);
  static const Duration _thumbAnimDuration = Duration(milliseconds: 120);

  bool _isDragging = false;
  double _dragRatio = 0.0;
  int _activeDataIndex = 0;
  int? _lastVisualIndex;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleScrollChanged);
    _activeDataIndex = _initialDataIndex();
  }

  @override
  void didUpdateWidget(covariant TocFastScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleScrollChanged);
      widget.controller.addListener(_handleScrollChanged);
    }
    if (widget.itemCount <= _minItemCount) {
      _isDragging = false;
      _lastVisualIndex = null;
      _activeDataIndex = 0;
      return;
    }
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.reversed != widget.reversed) {
      _activeDataIndex = _activeDataIndex.clamp(0, widget.itemCount - 1);
      if (_isDragging) {
        final visualIndex = _visualIndexForRatio(_dragRatio);
        _activeDataIndex = _dataIndexForVisualIndex(visualIndex);
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleScrollChanged);
    super.dispose();
  }

  int _initialDataIndex() {
    if (widget.itemCount <= 0) return 0;
    return widget.reversed ? widget.itemCount - 1 : 0;
  }

  void _handleScrollChanged() {
    if (!mounted || _isDragging || widget.itemCount <= _minItemCount) return;
    setState(() {});
  }

  int _visualIndexForRatio(double ratio) {
    final maxIndex = widget.itemCount - 1;
    if (maxIndex <= 0) return 0;
    return (ratio.clamp(0.0, 1.0) * maxIndex).round().clamp(0, maxIndex);
  }

  int _dataIndexForVisualIndex(int visualIndex) {
    final clamped = visualIndex.clamp(0, widget.itemCount - 1);
    return widget.reversed ? widget.itemCount - 1 - clamped : clamped;
  }

  double _scrollRatio() {
    if (!widget.controller.hasClients ||
        widget.controller.positions.length != 1) {
      return 0.0;
    }
    final position = widget.controller.position;
    final maxExtent = position.maxScrollExtent;
    if (maxExtent <= 0) return 0.0;
    return (position.pixels / maxExtent).clamp(0.0, 1.0);
  }

  double _computeThumbHeight(double usableTrackHeight) {
    if (usableTrackHeight <= 0) return 0.0;
    final maxThumb = math.min(_maxThumbHeight, usableTrackHeight);
    final minThumb = math.min(_minThumbHeight, maxThumb);
    if (!widget.controller.hasClients ||
        widget.controller.positions.length != 1) {
      return maxThumb;
    }
    final position = widget.controller.position;
    final viewport = position.viewportDimension;
    final maxExtent = position.maxScrollExtent;
    final contentExtent = viewport + math.max(0.0, maxExtent);
    if (contentExtent <= 0) return maxThumb;
    final proportional = usableTrackHeight * (viewport / contentExtent);
    return proportional.clamp(minThumb, maxThumb);
  }

  double _ratioForLocalDy(
    double localDy,
    double usableTrackHeight,
    double thumbHeight,
  ) {
    final travelRange = usableTrackHeight - thumbHeight;
    if (travelRange <= 0) return 0.0;
    return ((localDy - _trackVerticalPadding - thumbHeight / 2) / travelRange)
        .clamp(0.0, 1.0);
  }

  void _jumpToRatio(double ratio, {required bool forceNotify}) {
    final visualIndex = _visualIndexForRatio(ratio);
    final dataIndex = _dataIndexForVisualIndex(visualIndex);
    setState(() {
      _dragRatio = ratio;
      _activeDataIndex = dataIndex;
    });
    if (forceNotify || _lastVisualIndex != visualIndex) {
      _lastVisualIndex = visualIndex;
      widget.onJumpToVisualIndex(visualIndex);
    }
  }

  void _handleTapDown(
    TapDownDetails details,
    double usableTrackHeight,
    double thumbHeight,
  ) {
    final ratio = _ratioForLocalDy(
      details.localPosition.dy,
      usableTrackHeight,
      thumbHeight,
    );
    _jumpToRatio(ratio, forceNotify: true);
  }

  void _handleDragStart(
    DragStartDetails details,
    double usableTrackHeight,
    double thumbHeight,
  ) {
    _isDragging = true;
    final ratio = _ratioForLocalDy(
      details.localPosition.dy,
      usableTrackHeight,
      thumbHeight,
    );
    _jumpToRatio(ratio, forceNotify: true);
  }

  void _handleDragUpdate(
    DragUpdateDetails details,
    double usableTrackHeight,
    double thumbHeight,
  ) {
    if (!_isDragging) return;
    final ratio = _ratioForLocalDy(
      details.localPosition.dy,
      usableTrackHeight,
      thumbHeight,
    );
    _jumpToRatio(ratio, forceNotify: false);
  }

  void _handleDragEnd() {
    if (!_isDragging) return;
    setState(() {
      _isDragging = false;
      _lastVisualIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount <= _minItemCount) {
      return const SizedBox.shrink();
    }

    final tokens = context.tokens;
    final reduced = AppMotion.reduced(context);
    final isLiquid = tokens.appStyle.name == 'liquidGlass';

    return LayoutBuilder(
      builder: (context, constraints) {
        final trackHeight = constraints.maxHeight;
        if (!trackHeight.isFinite || trackHeight <= 0) {
          return const SizedBox.shrink();
        }
        final usableTrackHeight =
            math.max(0.0, trackHeight - _trackVerticalPadding * 2);
        final thumbHeight = _computeThumbHeight(usableTrackHeight);
        final maxThumbTop = math.max(0.0, usableTrackHeight - thumbHeight);
        final ratio = _isDragging ? _dragRatio : _scrollRatio();
        final thumbTop = _trackVerticalPadding + ratio * maxThumbTop;
        final thumbCenterY = thumbTop + thumbHeight / 2;
        final safeDataIndex = _activeDataIndex.clamp(0, widget.itemCount - 1);
        final chapterTitle = widget.titleBuilder(safeDataIndex);
        final bubbleMaxWidth = constraints.maxWidth.isFinite
            ? math.max(120.0, math.min(240.0, constraints.maxWidth - 48.0))
            : 220.0;
        final bubbleTop = (thumbCenterY - _estimatedBubbleHeight / 2)
            .clamp(4.0, math.max(4.0, trackHeight - _estimatedBubbleHeight - 4.0))
            .toDouble();

        final thumbWidth = _isDragging ? _activeThumbWidth : _restThumbWidth;
        final thumbColor = _isDragging
            ? tokens.accent
            : tokens.inkMuted.withValues(alpha: 0.35);

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              right: _bubbleRightOffset,
              top: bubbleTop,
              child: IgnorePointer(
                child: Visibility(
                  visible: _isDragging,
                  maintainAnimation: true,
                  maintainState: true,
                  child: AnimatedScale(
                    scale: _isDragging ? 1.0 : 0.0,
                    alignment: Alignment.centerRight,
                    duration: reduced ? Duration.zero : _bubbleFadeDuration,
                    curve: AppMotion.settle,
                    child: _ScrubberPreviewBubble(
                      chapterNumber: safeDataIndex + 1,
                      itemCount: widget.itemCount,
                      title: chapterTitle,
                      maxWidth: bubbleMaxWidth,
                      isLiquid: isLiquid,
                      blurEnabled: isLiquid && _isDragging,
                      tokens: tokens,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: _hitZoneWidth,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapDown: (details) =>
                    _handleTapDown(details, usableTrackHeight, thumbHeight),
                onVerticalDragStart: (details) =>
                    _handleDragStart(details, usableTrackHeight, thumbHeight),
                onVerticalDragUpdate: (details) =>
                    _handleDragUpdate(details, usableTrackHeight, thumbHeight),
                onVerticalDragEnd: (_) => _handleDragEnd(),
                onVerticalDragCancel: _handleDragEnd,
                child: Stack(
                  children: <Widget>[
                    Positioned(
                      top: thumbTop,
                      right: _thumbRightInset,
                      child: AnimatedContainer(
                        duration: reduced ? Duration.zero : _thumbAnimDuration,
                        curve: AppMotion.settle,
                        width: thumbWidth,
                        height: thumbHeight,
                        decoration: BoxDecoration(
                          color: thumbColor,
                          borderRadius: BorderRadius.circular(thumbWidth / 2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScrubberPreviewBubble extends StatelessWidget {
  const _ScrubberPreviewBubble({
    required this.chapterNumber,
    required this.itemCount,
    required this.title,
    required this.maxWidth,
    required this.isLiquid,
    required this.blurEnabled,
    required this.tokens,
  });

  final int chapterNumber;
  final int itemCount;
  final String title;
  final double maxWidth;
  final bool isLiquid;
  final bool blurEnabled;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(14);
    final fillColor = tokens.cardSurface.withValues(
      alpha: isLiquid ? 0.72 : 0.92,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: tokens.shadowColor,
              blurRadius: 16,
              spreadRadius: -2,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            enabled: blurEnabled,
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: borderRadius,
                border: Border.all(
                  color: tokens.hairlineBorder,
                  width: tokens.hairlineWidth,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '第 $chapterNumber / $itemCount 章',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.accent,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: tokens.inkPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
