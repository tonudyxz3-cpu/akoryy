import 'package:flutter/material.dart';
import '../screens/artist_screen.dart';
import '../services/library_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';
import 'track_options_sheet.dart';

void openFullPlayer({
  required BuildContext context,
  required PlayerController player,
  required LibraryService library,
}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, _, _) => FullPlayerScreen(
        player: player,
        library: library,
      ),
      transitionsBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutExpo,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    ),
  );
}

class FullPlayerScreen extends StatefulWidget {
  final PlayerController player;
  final LibraryService library;

  const FullPlayerScreen({
    super.key,
    required this.player,
    required this.library,
  });

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  double _dragOffset = 0.0;

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final next = _dragOffset + details.delta.dy;
    setState(() {
      _dragOffset = next < 0 ? 0.0 : next;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffset > 120 || velocity > 500) {
      Navigator.of(context).pop();
    } else {
      setState(() => _dragOffset = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.player, widget.library]),
      builder: (context, _) {
        final track = widget.player.currentTrack;
        if (track == null) {
          return const Scaffold(
            body: Center(child: Text('Нет активного трека')),
          );
        }

        final isLiked = widget.library.isLiked(track.id);
        final next = widget.player.nextTrack;

        return GestureDetector(
          onVerticalDragUpdate: _onVerticalDragUpdate,
          onVerticalDragEnd: _onVerticalDragEnd,
          child: AnimatedContainer(
            duration: _dragOffset == 0
                ? const Duration(milliseconds: 180)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _dragOffset, 0),
            child: Scaffold(
              backgroundColor: AkoryyColors.bg,
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AkoryyColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                                size: 32),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: AkoryyColors.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AkoryyColors.border),
                            ),
                            child: Text(
                              track.source,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: track.accentColor,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => showTrackOptionsSheet(
                              context: context,
                              track: track,
                              library: widget.library,
                              player: widget.player,
                            ),
                            icon:
                                const Icon(Icons.more_horiz_rounded, size: 26),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Center(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final artSize = (box.maxWidth < box.maxHeight
                                      ? box.maxWidth
                                      : box.maxHeight)
                                  .clamp(140.0, 320.0);
                              return TrackArtwork(
                                track: track,
                                size: artSize,
                                borderRadius: 20,
                              );
                            },
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ArtistScreen(
                                          artistName: track.artist,
                                          artistId: track.artistId,
                                          musicService:
                                              widget.player.musicService,
                                          library: widget.library,
                                          player: widget.player,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          track.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            color: AkoryyColors.accentSoft,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: AkoryyColors.accentSoft,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => widget.library.toggleLike(track),
                            icon: Icon(
                              isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: isLiked
                                  ? AkoryyColors.accent
                                  : AkoryyColors.textSecondary,
                              size: 28,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape:
                              const RoundSliderOverlayShape(overlayRadius: 14),
                          activeTrackColor: AkoryyColors.textPrimary,
                          inactiveTrackColor: AkoryyColors.elevated,
                          thumbColor: AkoryyColors.textPrimary,
                        ),
                        child: Slider(
                          value: widget.player.progress,
                          onChanged: (v) => widget.player.seekToFraction(v),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AkoryyMusicService.formatDuration(
                                  widget.player.position),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                            Text(
                              AkoryyMusicService.formatDuration(
                                  widget.player.duration),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: widget.player.toggleShuffle,
                            icon: Icon(
                              Icons.shuffle_rounded,
                              color: widget.player.isShuffle
                                  ? AkoryyColors.accent
                                  : AkoryyColors.textSecondary,
                            ),
                          ),
                          IconButton(
                            onPressed: widget.player.playPrevious,
                            icon: const Icon(Icons.skip_previous_rounded,
                                size: 38),
                          ),
                          Container(
                            width: 68,
                            height: 68,
                            decoration: const BoxDecoration(
                              color: AkoryyColors.textPrimary,
                              shape: BoxShape.circle,
                            ),
                            child: widget.player.isLoadingAudio
                                ? const Padding(
                                    padding: EdgeInsets.all(20),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: AkoryyColors.bg,
                                    ),
                                  )
                                : IconButton(
                                    onPressed: widget.player.togglePlayPause,
                                    icon: Icon(
                                      widget.player.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: AkoryyColors.bg,
                                      size: 36,
                                    ),
                                  ),
                          ),
                          IconButton(
                            onPressed: widget.player.playNext,
                            icon:
                                const Icon(Icons.skip_next_rounded, size: 38),
                          ),
                          IconButton(
                            onPressed: widget.player.cycleRepeat,
                            icon: Icon(
                              widget.player.repeatMode == 2
                                  ? Icons.repeat_one_rounded
                                  : Icons.repeat_rounded,
                              color: widget.player.repeatMode > 0
                                  ? AkoryyColors.accent
                                  : AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (next != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AkoryyColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.queue_music_rounded,
                                  size: 18, color: AkoryyColors.textSecondary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Далее: ${next.title} — ${next.artist}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AkoryyColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
