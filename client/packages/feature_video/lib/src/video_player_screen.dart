import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Pure minimalist video player shell (danmaku intentionally removed).
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.book,
  });

  final Book book;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  bool _isPlaying = false;
  double _progress = 0.28;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: Text(widget.book.title),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: MinimalPill(label: '纯净播放'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          children: <Widget>[
            Expanded(
              child: FloatingCard(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        _isPlaying
                            ? Icons.play_circle_outline_rounded
                            : Icons.ondemand_video_outlined,
                        size: 52,
                        color: tokens.accent,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.book.currentChapterTitle.isEmpty
                            ? widget.book.title
                            : widget.book.currentChapterTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '纯净视频播放器外壳 (已彻底移除弹幕功能与弹幕层)',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FloatingCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Slider(
                    value: _progress,
                    onChanged: (value) => setState(() => _progress = value),
                  ),
                  Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: () =>
                            setState(() => _isPlaying = !_isPlaying),
                        icon: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: tokens.accent,
                        ),
                      ),
                      Text(
                        '${(_progress * 100).round()}%',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const Spacer(),
                      const MinimalPill(label: '1.0x'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
