import 'package:flutter/material.dart';
import '../models/track.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

class TrackTile extends StatelessWidget {
  final TrackItem track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onLikeTap;
  final VoidCallback onMoreTap;

  const TrackTile({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onLikeTap,
    required this.onMoreTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: onMoreTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? AkoryyColors.elevated.withValues(alpha: 0.65)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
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
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ),
                      if (track.isDownloaded) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.download_done_rounded,
                          size: 13,
                          color: AkoryyColors.textSecondary,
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
                style: const TextStyle(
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
              icon: const Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: AkoryyColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
