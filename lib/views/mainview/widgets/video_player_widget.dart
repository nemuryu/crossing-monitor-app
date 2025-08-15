import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// A simple video player with:
/// - Autoplay (optional).
/// - External playback speed control via a [ValueNotifier<double>] passed in.
/// - Tap-to-toggle controls that auto-hide after 1 second.
/// - Aspect-fit sizing within its parent using letterboxing as needed.
class VideoPlayerWidget extends StatefulWidget {
  /// Network URL of the video to play.
  final String videoUrl;

  /// Notifier controlling playback speed externally (e.g., from a dropdown).
  /// The widget listens to changes and updates the controller’s speed.
  final ValueNotifier<double> playbackSpeedNotifier;

  /// If true, playback starts automatically after initialization.
  final bool autoplay;

  const VideoPlayerWidget({
    super.key,
    required this.videoUrl,
    required this.playbackSpeedNotifier,
    this.autoplay = false,
  });

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  late VideoPlayerController _controller;
  late VoidCallback _speedListener;

  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();

    // Initialize controller from network URL.
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        _controller.setLooping(true);
        _controller.setPlaybackSpeed(widget.playbackSpeedNotifier.value);
        if (widget.autoplay) {
          _controller.play();
        }
        _startHideTimer();
        setState(() {});
      });

    // Keep controller speed in sync with the external notifier.
    _speedListener = () {
      if (_controller.value.isInitialized) {
        _controller.setPlaybackSpeed(widget.playbackSpeedNotifier.value);
      }
    };
    widget.playbackSpeedNotifier.addListener(_speedListener);
  }

  @override
  void dispose() {
    widget.playbackSpeedNotifier.removeListener(_speedListener);
    _controller.dispose();
    _hideTimer?.cancel();
    super.dispose();
  }

  // ==========================
  // Controls interaction logic
  // ==========================

  void _togglePlayPause() {
    setState(() {
      _controller.value.isPlaying ? _controller.pause() : _controller.play();
    });
    _resetHideTimer();
  }

  void _toggleControlsVisibility() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) _startHideTimer();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 1), () {
      setState(() => _showControls = false);
    });
  }

  void _resetHideTimer() {
    if (_showControls) {
      _startHideTimer();
    }
  }

  // =====
  // Build
  // =====

  @override
  Widget build(BuildContext context) {
    if (!_controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    final size = _controller.value.size;

    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final containerWidth = constraints.maxWidth;
          final containerHeight = constraints.maxHeight;
          final videoAspectRatio = size.width / size.height;
          final containerAspectRatio = containerWidth / containerHeight;

          double width, height;

          // Letterbox: fit video within container bounds preserving aspect ratio.
          if (containerAspectRatio > videoAspectRatio) {
            height = containerHeight;
            width = height * videoAspectRatio;
          } else {
            width = containerWidth;
            height = width / videoAspectRatio;
          }

          return Stack(
            children: [
              // Video layer
              Center(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: VideoPlayer(_controller),
                  ),
                ),
              ),
              // Gesture layer (always fills player)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    setState(() => _showControls = !_showControls);
                    if (_showControls) _startHideTimer();
                  },
                  onPanDown: (_) => _resetHideTimer(),
                ),
              ),
              // Controls (fade in/out)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: AnimatedOpacity(
                    opacity: _showControls ? 1 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: IconButton(
                            iconSize: 64,
                            color: Colors.white.withOpacity(0.9),
                            icon: Icon(
                              _controller.value.isPlaying
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_fill,
                            ),
                            onPressed: _togglePlayPause,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: VideoProgressIndicator(
                            _controller,
                            allowScrubbing: true,
                            padding: const EdgeInsets.only(bottom: 8),
                            colors: const VideoProgressColors(
                              playedColor: Colors.red,
                              bufferedColor: Colors.grey,
                              backgroundColor: Colors.black26,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
