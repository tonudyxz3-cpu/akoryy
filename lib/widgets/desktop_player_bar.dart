import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../services/app_settings_service.dart';
import '../services/cover_palette_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

/// Full-width desktop bottom playback bar for PC / wide screens.
class DesktopPlayerBar extends StatefulWidget {
  final PlayerController player;
  final LibraryService library;
  final VoidCallback onOpenFullPlayer;

  const DesktopPlayerBar({
    super.key,
    required this.player,
    required this.library,
    required this.onOpenFullPlayer,
  });

  @override
  State<DesktopPlayerBar> createState() => _DesktopPlayerBarState();
}

class _DesktopPlayerBarState extends State<DesktopPlayerBar> {
  double? _scrub;

  String _formatSpeed(double speed) {
    if (speed == speed.roundToDouble()) return '${speed.toStringAsFixed(1)}x';
    final s = speed.toStringAsFixed(2);
    if (s.endsWith('0')) return '${s.substring(0, s.length - 1)}x';
    return '${s}x';
  }

  void _cycleSpeed() {
    const presets = PlayerController.speedPresets;
    final cur = widget.player.playbackSpeed;
    int idx = presets.indexWhere((p) => (p - cur).abs() < 0.03);
    final next = presets[(idx + 1) % presets.length];
    widget.player.setPlaybackSpeed(next);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.player,
        widget.library,
        AppSettingsService.instance,
        CoverPaletteService.instance,
        LocaleService.instance,
      ]),
      builder: (context, _) {
        final track = widget.player.currentTrack;
        if (track == null) return const SizedBox.shrink();

        final accent = AkoryyColors.accent;
        final onAccent = accent.computeLuminance() > 0.45
            ? const Color(0xFF09090B)
            : Colors.white;
        final isLiked = widget.library.isLiked(track.id);
        final speed = widget.player.playbackSpeed;
        final speedModified = (speed - 1.0).abs() >= 0.02;
        final progress = _scrub ?? widget.player.progress.clamp(0.0, 1.0);
        final effectiveDurMs = widget.player.duration.inMilliseconds > 0
            ? widget.player.duration.inMilliseconds
            : (track.durationSec * 1000);
        final pos = _scrub != null
            ? Duration(milliseconds: (effectiveDurMs * _scrub!).round())
            : widget.player.position;
        final dur = widget.player.duration.inMilliseconds > 0
            ? widget.player.duration
            : Duration(seconds: track.durationSec);

        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: LayoutBuilder(
              builder: (context, barBox) {
                final barW = barBox.maxWidth;
                final compact = barW < 1100;
                final sideWidth = compact ? 228.0 : (barW >= 1600 ? 310.0 : 276.0);
                final volSliderWidth = compact ? 72.0 : 100.0;
                final hasTranslucentBg =
                    AppSettingsService.instance.hasCustomAppBg ||
                        ThemeService.instance.mode == AppThemeMode.liquid;
                return Container(
              height: 84,
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20),
              decoration: BoxDecoration(
                color: AkoryyColors.solidSurface
                    .withValues(alpha: hasTranslucentBg ? 0.52 : 0.92),
                border: Border(
                  top: BorderSide(color: AkoryyColors.border, width: 1),
                ),
              ),
              child: Row(
                children: [
                  // Left: Artwork + Title/Artist + Like
                  SizedBox(
                    width: sideWidth,
                    child: Row(
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: widget.onOpenFullPlayer,
                            child: TrackArtwork(
                              track: track,
                              size: 52,
                              borderRadius: AppSettingsService
                                  .instance.coverBorderRadius
                                  .clamp(6.0, 16.0),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: widget.onOpenFullPlayer,
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AkoryyColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AkoryyColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: isLiked
                              ? S.t('Убрать лайк', 'Unlike')
                              : S.t('Лайк', 'Like'),
                          onPressed: () => widget.library.toggleLike(track),
                          icon: Icon(
                            isLiked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 20,
                            color: isLiked
                                ? const Color(0xFFFF4D6D)
                                : AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Center: Transport Controls + Seek Bar
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: S.t('Перемешать', 'Shuffle'),
                              onPressed: widget.player.toggleShuffle,
                              icon: Icon(
                                Icons.shuffle_rounded,
                                size: 18,
                                color: widget.player.isShuffle
                                    ? accent
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: S.t('Предыдущий (Ctrl+←)', 'Previous (Ctrl+←)'),
                              onPressed: widget.player.playPrevious,
                              icon: Icon(
                                Icons.skip_previous_rounded,
                                size: 26,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                              child: widget.player.isLoadingAudio
                                  ? Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: onAccent,
                                      ),
                                    )
                                  : IconButton(
                                      padding: EdgeInsets.zero,
                                      onPressed: widget.player.togglePlayPause,
                                      icon: Icon(
                                        widget.player.isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 24,
                                        color: onAccent,
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: S.t('Следующий (Ctrl+→)', 'Next (Ctrl+→)'),
                              onPressed: widget.player.playNext,
                              icon: Icon(
                                Icons.skip_next_rounded,
                                size: 26,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: S.t('Повтор', 'Repeat'),
                              onPressed: widget.player.cycleRepeat,
                              icon: Icon(
                                widget.player.repeatMode == 2
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                size: 18,
                                color: widget.player.repeatMode > 0
                                    ? accent
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          height: 22,
                          child: Row(
                            children: [
                              const SizedBox(width: 12),
                              Text(
                                AkoryyMusicService.formatDuration(pos),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AkoryyColors.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 5,
                                    ),
                                    overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 11,
                                    ),
                                    activeTrackColor: accent,
                                    inactiveTrackColor: AkoryyColors.elevated,
                                    thumbColor: accent,
                                  ),
                                  child: Slider(
                                    value: progress.clamp(0.0, 1.0),
                                    onChanged: (v) =>
                                        setState(() => _scrub = v),
                                    onChangeEnd: (v) {
                                      setState(() => _scrub = null);
                                      widget.player.seekToFraction(v);
                                    },
                                  ),
                                ),
                              ),
                              Text(
                                AkoryyMusicService.formatDuration(dur),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AkoryyColors.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                          ),
                        ),
                      ],
                    ),
                      ),
                    ),
                  ),

                  // Right: Volume + Speed + Fullscreen Player
                  SizedBox(
                    width: sideWidth,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Listener(
                          onPointerSignal: (event) {
                            if (event is PointerScrollEvent) {
                              final delta =
                                  event.scrollDelta.dy < 0 ? 0.05 : -0.05;
                              widget.player.setVolume(
                                (widget.player.volume + delta).clamp(0.0, 1.0),
                              );
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: widget.player.isMuted
                                    ? S.t('Включить звук', 'Unmute')
                                    : '${S.t('Громкость', 'Volume')}: ${(widget.player.volume * 100).round()}%',
                                onPressed: widget.player.toggleMute,
                                icon: Icon(
                                  widget.player.isMuted
                                      ? Icons.volume_off_rounded
                                      : widget.player.volume < 0.5
                                          ? Icons.volume_down_rounded
                                          : Icons.volume_up_rounded,
                                  size: 20,
                                  color: widget.player.isMuted
                                      ? AkoryyColors.textSecondary
                                      : AkoryyColors.textPrimary,
                                ),
                              ),
                              SizedBox(
                                width: volSliderWidth,
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 5,
                                    ),
                                    overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 11,
                                    ),
                                    activeTrackColor: accent,
                                    inactiveTrackColor: AkoryyColors.elevated,
                                    thumbColor: accent,
                                  ),
                                  child: Slider(
                                    value: widget.player.volume.clamp(0.0, 1.0),
                                    onChanged: (v) => widget.player
                                        .setVolume(v, persist: false),
                                    onChangeEnd: (v) => widget.player
                                        .setVolume(v, persist: true),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: S.t('Скорость воспроизведения', 'Playback speed'),
                          child: InkWell(
                            onTap: _cycleSpeed,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: speedModified
                                    ? accent
                                    : AkoryyColors.elevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: speedModified
                                      ? accent
                                      : AkoryyColors.border,
                                ),
                              ),
                              child: Text(
                                _formatSpeed(speed),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: speedModified
                                      ? onAccent
                                      : AkoryyColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: S.t('Полноэкранный плеер', 'Full player'),
                          onPressed: widget.onOpenFullPlayer,
                          icon: Icon(
                            Icons.open_in_full_rounded,
                            size: 19,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
              },
            ),
          ),
        );
      },
    );
  }
}
