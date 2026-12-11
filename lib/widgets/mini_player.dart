import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/app_settings_service.dart';
import '../services/cover_palette_service.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

class MiniPlayer extends StatelessWidget {
  final PlayerController player;
  final LibraryService? library;
  final VoidCallback onTap;

  const MiniPlayer({
    super.key,
    required this.player,
    this.library,
    required this.onTap,
  });

  void _handleSwipe(SwipeAction action) {
    if (action == SwipeAction.disabled) return;
    HapticFeedback.lightImpact();
    switch (action) {
      case SwipeAction.nextTrack:
        player.playNext();
      case SwipeAction.prevTrack:
        player.playPrevious();
      case SwipeAction.like:
        final t = player.currentTrack;
        if (t != null) library?.toggleLike(t);
      case SwipeAction.disabled:
      case SwipeAction.addToQueue:
      case SwipeAction.playNext:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([cfg, CoverPaletteService.instance]),
      builder: (context, _) {
        final track = player.currentTrack;
        final style = cfg.miniPlayerStyle;
        final isCapsule = style == MiniPlayerStyle.capsule;
        final isStandard = style == MiniPlayerStyle.standard;
        final isMinimal = style == MiniPlayerStyle.minimal;
        final isDeck = style == MiniPlayerStyle.deck;

        final double radius = cfg.miniCornerRadius.clamp(4.0, 32.0);
        final bool isCircleCover = cfg.miniCoverCircle;
        final double squareCoverRadius =
            (cfg.miniCornerRadius * 0.42).clamp(4.0, 14.0);
        final bool isGlass = cfg.miniPlayerBg == MiniPlayerBg.glass;
        final bool isCoverBg = cfg.miniPlayerBg == MiniPlayerBg.coverColor &&
            track?.artworkUrl != null &&
            track!.artworkUrl!.isNotEmpty;

        final progressColor = (isCoverBg || isGlass)
            ? (cfg.dynamicCoverTheme
                ? (CoverPaletteService.instance.activePalette?.accent ??
                    Colors.white)
                : Colors.white)
            : AkoryyColors.accent;

        final double hMargin = switch (style) {
          MiniPlayerStyle.capsule => 16.0,
          MiniPlayerStyle.standard => 6.0,
          MiniPlayerStyle.minimal => 22.0,
          MiniPlayerStyle.deck => 14.0,
        };

        final double coverOuterSize = switch (style) {
          MiniPlayerStyle.minimal => 34.0,
          MiniPlayerStyle.deck => 48.0,
          _ => 42.0,
        };

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => SizeTransition(
            sizeFactor: anim,
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: track == null
              ? const SizedBox.shrink(key: ValueKey('empty'))
              : GestureDetector(
                  key: const ValueKey('mini'),
                  onTap: onTap,
                  onHorizontalDragEnd: (details) {
                    final vx = details.primaryVelocity ?? 0;
                    if (vx < -220) {
                      _handleSwipe(cfg.miniSwipeLeft);
                    } else if (vx > 220) {
                      _handleSwipe(cfg.miniSwipeRight);
                    }
                  },
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(hMargin, 0, hMargin, 8),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Stacked card layer behind for Deck style
                        if (isDeck)
                          Positioned(
                            top: -5,
                            left: 14,
                            right: 14,
                            height: 16,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AkoryyColors.elevated
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(
                                      (radius - 4).clamp(4.0, 24.0)),
                                ),
                                border: Border.all(
                                  color: AkoryyColors.border,
                                  width: 0.8,
                                ),
                              ),
                            ),
                          ),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: isGlass
                                ? Colors.white.withValues(alpha: 0.14)
                                : AkoryyColors.elevated,
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color: isGlass
                                  ? const Color(0x38FFFFFF)
                                  : isDeck
                                      ? AkoryyColors.accent
                                          .withValues(alpha: 0.36)
                                      : AkoryyColors.border,
                              width: isDeck ? 1.2 : 0.9,
                            ),
                            boxShadow: isDeck
                                ? const [
                                    BoxShadow(
                                      color: Color(0x70000000),
                                      blurRadius: 22,
                                      offset: Offset(0, 8),
                                    ),
                                  ]
                                : isCapsule
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x38000000),
                                          blurRadius: 12,
                                          offset: Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            children: [
                              if (isGlass)
                                Positioned.fill(
                                  child: BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: cfg.glassBlur.clamp(6.0, 24.0),
                                      sigmaY: cfg.glassBlur.clamp(6.0, 24.0),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              if (isCoverBg)
                                Positioned.fill(
                                  child: RepaintBoundary(
                                    child: ImageFiltered(
                                      imageFilter: ImageFilter.blur(
                                          sigmaX: 20, sigmaY: 20),
                                      child: ColorFiltered(
                                        colorFilter: ColorFilter.mode(
                                          Colors.black.withValues(alpha: 0.52),
                                          BlendMode.darken,
                                        ),
                                        child: Image.network(
                                          track.artworkUrl!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      isMinimal ? 8 : (isDeck ? 12 : 10),
                                      isMinimal ? 5 : (isDeck ? 10 : 8),
                                      isMinimal ? 4 : 6,
                                      isMinimal ? 5 : (isDeck ? 10 : 8),
                                    ),
                                    child: Row(
                                      children: [
                                        _MiniCoverWithProgress(
                                          track: track,
                                          outerSize: coverOuterSize,
                                          isCircle: isCircleCover,
                                          squareRadius: squareCoverRadius,
                                          showRing: cfg.miniProgressStyle ==
                                              MiniProgressStyle.coverRing,
                                          progress:
                                              player.progress.clamp(0.0, 1.0),
                                          progressColor: progressColor,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: isMinimal
                                                      ? 13
                                                      : (isDeck ? 14.5 : 14),
                                                  fontWeight: FontWeight.w700,
                                                  color: isCoverBg || isGlass
                                                      ? Colors.white
                                                      : AkoryyColors
                                                          .textPrimary,
                                                ),
                                              ),
                                              if (!isMinimal)
                                                Text(
                                                  track.artist,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: isCoverBg || isGlass
                                                        ? const Color(
                                                            0xCCFFFFFF)
                                                        : AkoryyColors
                                                            .textSecondary,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (isStandard)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: player.playPrevious,
                                            icon: Icon(
                                              Icons.skip_previous_rounded,
                                              color: isCoverBg || isGlass
                                                  ? const Color(0xCCFFFFFF)
                                                  : AkoryyColors.textSecondary,
                                              size: 22,
                                            ),
                                          ),
                                        if (player.isLoadingAudio)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10),
                                            child: SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: progressColor,
                                              ),
                                            ),
                                          )
                                        else
                                          IconButton(
                                            visualDensity: isMinimal
                                                ? VisualDensity.compact
                                                : VisualDensity.standard,
                                            onPressed: player.togglePlayPause,
                                            icon: Icon(
                                              player.isPlaying
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              color: isCoverBg || isGlass
                                                  ? Colors.white
                                                  : AkoryyColors.textPrimary,
                                              size: isMinimal ? 24 : 28,
                                            ),
                                          ),
                                        if (!isMinimal)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: player.playNext,
                                            icon: Icon(
                                              Icons.skip_next_rounded,
                                              color: isCoverBg || isGlass
                                                  ? const Color(0xCCFFFFFF)
                                                  : AkoryyColors.textSecondary,
                                              size: 23,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (cfg.miniProgressStyle ==
                                      MiniProgressStyle.bottomLine)
                                    LinearProgressIndicator(
                                      value: player.progress.clamp(0.0, 1.0),
                                      minHeight: 2.5,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.14),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        progressColor,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _MiniCoverWithProgress extends StatelessWidget {
  final dynamic track;
  final double outerSize;
  final bool isCircle;
  final double squareRadius;
  final bool showRing;
  final double progress;
  final Color progressColor;

  const _MiniCoverWithProgress({
    required this.track,
    required this.outerSize,
    required this.isCircle,
    required this.squareRadius,
    required this.showRing,
    required this.progress,
    required this.progressColor,
  });

  @override
  Widget build(BuildContext context) {
    final double innerSize = showRing ? outerSize - 7.0 : outerSize - 2.0;
    final double artRadius = isCircle ? innerSize * 0.5 : squareRadius;

    final cover = TrackArtwork(
      track: track,
      size: innerSize,
      borderRadius: artRadius,
    );

    if (!showRing) {
      return SizedBox(
        width: outerSize,
        height: outerSize,
        child: Center(
          child: isCircle ? ClipOval(child: cover) : cover,
        ),
      );
    }

    if (isCircle) {
      return SizedBox(
        width: outerSize,
        height: outerSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipOval(child: cover),
            SizedBox(
              width: outerSize,
              height: outerSize,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 2.2,
                backgroundColor: const Color(0x33FFFFFF),
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: outerSize,
      height: outerSize,
      child: CustomPaint(
        painter: _RoundedRectProgressPainter(
          progress: progress,
          radius: (squareRadius + 2).clamp(6.0, 16.0),
          activeColor: progressColor,
          trackColor: const Color(0x33FFFFFF),
          strokeWidth: 2.2,
        ),
        child: Center(child: cover),
      ),
    );
  }
}

class _RoundedRectProgressPainter extends CustomPainter {
  final double progress;
  final double radius;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  const _RoundedRectProgressPainter({
    required this.progress,
    required this.radius,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        inset,
        inset,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(path, trackPaint);

    if (progress <= 0.001) return;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    for (final metric in path.computeMetrics()) {
      final extract = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(extract, activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RoundedRectProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.radius != radius ||
      oldDelegate.activeColor != activeColor;
}
