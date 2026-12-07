import 'package:flutter/material.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

class MiniPlayer extends StatelessWidget {
  final PlayerController player;
  final VoidCallback onTap;

  const MiniPlayer({
    super.key,
    required this.player,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final track = player.currentTrack;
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
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                decoration: BoxDecoration(
                  color: AkoryyColors.elevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AkoryyColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      child: Row(
                        children: [
                          TrackArtwork(track: track, size: 42, borderRadius: 8),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AkoryyColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AkoryyColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (player.isLoadingAudio)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AkoryyColors.accent,
                                ),
                              ),
                            )
                          else
                            IconButton(
                              onPressed: player.togglePlayPause,
                              icon: Icon(
                                player.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: AkoryyColors.textPrimary,
                                size: 28,
                              ),
                            ),
                          IconButton(
                            onPressed: player.playNext,
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              color: AkoryyColors.textSecondary,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                    LinearProgressIndicator(
                      value: player.progress,
                      minHeight: 2,
                      backgroundColor: AkoryyColors.bg,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          AkoryyColors.accent),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
