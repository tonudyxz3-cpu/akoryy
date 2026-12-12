import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../services/app_settings_service.dart';
import '../services/locale_service.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

class TrackTile extends StatelessWidget {
  final TrackItem track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onLikeTap;
  final VoidCallback onMoreTap;
  final VoidCallback? onAddToQueue;
  final bool showSourceBadge;

  const TrackTile({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onLikeTap,
    required this.onMoreTap,
    this.onAddToQueue,
    this.showSourceBadge = true,
  });

  Widget _swipeBg(SwipeAction action, Alignment align) {
    final icon = switch (action) {
      SwipeAction.like => Icons.favorite_rounded,
      SwipeAction.addToQueue || SwipeAction.playNext => Icons.queue_music_rounded,
      _ => Icons.block_rounded,
    };
    return Container(
      alignment: align,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: AkoryyColors.elevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: AkoryyColors.accent),
          const SizedBox(width: 6),
          Text(
            AppSettingsService.swipeLabel(action),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AkoryyColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  void _executeSwipe(BuildContext context, SwipeAction action) {
    HapticFeedback.lightImpact();
    switch (action) {
      case SwipeAction.like:
        onLikeTap();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1100),
            content: Text(S.t('Лайк обновлён', 'Like updated')),
          ),
        );
      case SwipeAction.addToQueue:
      case SwipeAction.playNext:
        if (onAddToQueue != null) {
          onAddToQueue!();
        } else {
          onMoreTap();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1100),
            content: Text(
              S.t('Добавлено в очередь', 'Added to queue'),
            ),
          ),
        );
      case SwipeAction.disabled:
      case SwipeAction.nextTrack:
      case SwipeAction.prevTrack:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final leftEnabled = cfg.libSwipeLeft != SwipeAction.disabled;
    final rightEnabled = cfg.libSwipeRight != SwipeAction.disabled;
    final effectiveShowBadge = showSourceBadge && cfg.showPlatformBadges;

    final tile = InkWell(
      onTap: onTap,
      onLongPress: onMoreTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? AkoryyColors.elevated
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isCurrent
              ? Border.all(
                  color: AkoryyColors.accent.withValues(alpha: 0.25),
                  width: 0.8,
                )
              : null,
        ),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                TrackArtwork(track: track, size: 48, borderRadius: 10),
                if (isCurrent)
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isPlaying
                          ? Icons.graphic_eq_rounded
                          : Icons.pause_rounded,
                      color: AkoryyColors.accent,
                      size: 22,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (effectiveShowBadge) ...[
                        _SourceBadge(source: track.musicSource),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ),
                      if (track.isDownloaded) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.download_done_rounded,
                          size: 13,
                          color: AkoryyColors.accent,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: Text(
                track.duration,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AkoryyColors.textSecondary,
                ),
              ),
            ),
            IconButton(
              onPressed: onMoreTap,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: AkoryyColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );

    if (!leftEnabled && !rightEnabled) return tile;

    final direction = (leftEnabled && rightEnabled)
        ? DismissDirection.horizontal
        : leftEnabled
            ? DismissDirection.endToStart
            : DismissDirection.startToEnd;

    return Dismissible(
      key: ValueKey('swipe_${track.id}_${cfg.libSwipeLeft.name}_${cfg.libSwipeRight.name}'),
      direction: direction,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.25,
      },
      background: rightEnabled
          ? _swipeBg(cfg.libSwipeRight, Alignment.centerLeft)
          : const SizedBox.shrink(),
      secondaryBackground: leftEnabled
          ? _swipeBg(cfg.libSwipeLeft, Alignment.centerRight)
          : const SizedBox.shrink(),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.endToStart && leftEnabled) {
          _executeSwipe(context, cfg.libSwipeLeft);
        } else if (dir == DismissDirection.startToEnd && rightEnabled) {
          _executeSwipe(context, cfg.libSwipeRight);
        }
        return false;
      },
      child: tile,
    );
  }
}

class _SourceBadge extends StatelessWidget {
  final MusicSource source;

  const _SourceBadge({required this.source});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: source.badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: source.badgeColor.withValues(alpha: 0.35),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            source.icon,
            size: 11,
            color: source.badgeColor,
          ),
          const SizedBox(width: 3),
          Text(
            source.shortLabel,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: source.badgeColor,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
