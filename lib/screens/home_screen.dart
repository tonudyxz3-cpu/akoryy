import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/track_artwork.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';
import 'artist_screen.dart';
import 'playlist_detail_screen.dart';

class HomeScreen extends StatelessWidget {
  final LibraryService library;
  final PlayerController player;
  final VoidCallback onOpenSearchTab;

  const HomeScreen({
    super.key,
    required this.library,
    required this.player,
    required this.onOpenSearchTab,
  });

  List<TrackItem> _getThreeShowcaseTracks() {
    final seen = <String>{};
    final result = <TrackItem>[];
    for (final t in [...library.recentTracks, ...library.likedPlaylist.tracks]) {
      if (seen.add(t.id)) {
        result.add(t);
      }
      if (result.length >= 3) break;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([library, player]),
      builder: (context, _) {
        final recent = library.recentTracks;
        final liked = library.likedPlaylist;
        final offline = library.offlineTracks;
        final artists = library.likedArtists;
        final showcase = _getThreeShowcaseTracks();
        final listTracks =
            liked.tracks.isNotEmpty ? liked.tracks : recent;

        void showWaveSoon() {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Моя волна скоро заработает')),
          );
        }

        return SafeArea(
          child: LayoutBuilder(
            builder: (context, screenBox) {
              final compact = screenBox.maxHeight < 620;
              return Padding(
                padding: EdgeInsets.fromLTRB(
                    18, compact ? 8 : 12, 18, compact ? 8 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                // 1. Шапка
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'akoryy',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.6,
                      ),
                    ),
                    Row(
                      children: [
                        if (player.isSleepTimerActive)
                          GestureDetector(
                            onTap: () => showSleepTimerSheet(
                                context: context, player: player),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AkoryyColors.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AkoryyColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.bedtime_rounded, size: 13),
                                  const SizedBox(width: 5),
                                  Text(
                                    player.formatRemainingSleep(),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        GestureDetector(
                          onTap: onOpenSearchTab,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AkoryyColors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: AkoryyColors.border),
                            ),
                            child: const Icon(Icons.search_rounded, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 2. Компактный, плотный блок «Моя волна» + 3 кликабельные обложки
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(compact ? 12 : 16),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Моя волна',
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.8,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.graphic_eq_rounded,
                                      size: 14,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Обычная • Персональный поток',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AkoryyColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: showWaveSoon,
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: AkoryyColors.accent,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: AkoryyColors.bg,
                                size: 32,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        showcase.isNotEmpty
                            ? 'Недавно слушали'
                            : 'Выбери первые треки в поиске',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AkoryyColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, box) {
                          final maxCover = ((box.maxWidth - 20) / 3)
                              .clamp(44.0, compact ? 68.0 : 100.0);
                          return Row(
                            children: List.generate(3, (i) {
                              final track =
                                  i < showcase.length ? showcase[i] : null;
                              final isCurrent = track != null &&
                                  player.currentTrack?.id == track.id;
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: i == 0 ? 0 : 5,
                                    right: i == 2 ? 0 : 5,
                                  ),
                                  child: _ClickableCoverCard(
                                    track: track,
                                    coverSize: maxCover,
                                    isCurrent: isCurrent,
                                    isPlaying: isCurrent && player.isPlaying,
                                    onTap: () {
                                      if (track != null) {
                                        player.playTrack(track,
                                            fromList: showcase);
                                      } else {
                                        onOpenSearchTab();
                                      }
                                    },
                                  ),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // 3. Три компактные плитки: Недавние / Любимые / Оффлайн
                Row(
                  children: [
                    Expanded(
                      child: _MiniStatCard(
                        icon: Icons.history_rounded,
                        title: 'Недавние',
                        count: '${recent.length}',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(
                                isRecentView: true,
                                library: library,
                                player: player,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniStatCard(
                        icon: Icons.favorite_rounded,
                        title: 'Любимые',
                        count: '${liked.tracks.length}',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(
                                playlist: liked,
                                library: library,
                                player: player,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniStatCard(
                        icon: Icons.download_rounded,
                        title: 'Оффлайн',
                        count: '${offline.length}',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(
                                isOfflineView: true,
                                library: library,
                                player: player,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // 4. Заполняем оставшееся место реальными треками (без скролла)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, area) {
                      if (area.maxHeight < 44) {
                        return const SizedBox.shrink();
                      }
                      final maxRows =
                          ((area.maxHeight - 28) / 64).floor().clamp(0, 4);
                      if (listTracks.isEmpty || maxRows == 0) {
                        return Container(
                          width: double.infinity,
                          height: area.maxHeight,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AkoryyColors.border),
                          ),
                          child: InkWell(
                            onTap: onOpenSearchTab,
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: AkoryyColors.textSecondary,
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Найди любимые треки в поиске',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AkoryyColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final visible = listTracks.take(maxRows).toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 4),
                            child: Text(
                              liked.tracks.isNotEmpty
                                  ? 'Избранное'
                                  : 'Последнее в плеере',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                          ),
                          ...visible.map((track) {
                            final isCurrent =
                                player.currentTrack?.id == track.id;
                            return TrackTile(
                              track: track,
                              isCurrent: isCurrent,
                              isPlaying: isCurrent && player.isPlaying,
                              onTap: () =>
                                  player.playTrack(track, fromList: listTracks),
                              onLikeTap: () => library.toggleLike(track),
                              onMoreTap: () => showTrackOptionsSheet(
                                context: context,
                                track: track,
                                library: library,
                                player: player,
                              ),
                            );
                          }),
                        ],
                      );
                    },
                  ),
                ),

                const SizedBox(height: 8),

                // 5. Компактная полоса «Любимые артисты»
                SizedBox(
                  height: 54,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: artists.isNotEmpty
                        ? ListView.builder(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: artists.length,
                            itemBuilder: (context, i) {
                              final a = artists[i];
                              return GestureDetector(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ArtistScreen(
                                        initialProfile: a,
                                        artistName: a.name,
                                        artistId: a.id,
                                        musicService: player.musicService,
                                        library: library,
                                        player: player,
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(right: 14),
                                  child: Row(
                                    children: [
                                      ClipOval(
                                        child: a.avatarUrl != null
                                            ? Image.network(
                                                a.avatarUrl!,
                                                width: 32,
                                                height: 32,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) =>
                                                    _smallArtistPlaceholder(),
                                              )
                                            : _smallArtistPlaceholder(),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        a.name,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          )
                        : InkWell(
                            onTap: onOpenSearchTab,
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.person_outline_rounded,
                                  size: 20,
                                  color: AkoryyColors.textSecondary,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Любимые артисты • найти в поиске',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ],
            ),
          );
            },
          ),
        );
      },
    );
  }

  Widget _smallArtistPlaceholder() => Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: AkoryyColors.elevated,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.person_rounded, size: 16),
      );
}

class _ClickableCoverCard extends StatelessWidget {
  final TrackItem? track;
  final double coverSize;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;

  const _ClickableCoverCard({
    required this.track,
    required this.coverSize,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (track == null) {
      return GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              height: coverSize,
              decoration: BoxDecoration(
                color: AkoryyColors.elevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: const Icon(
                Icons.add_rounded,
                color: AkoryyColors.textSecondary,
                size: 24,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Найти',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AkoryyColors.textSecondary,
              ),
            ),
            const Text(' ', style: TextStyle(fontSize: 10)),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            height: coverSize,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TrackArtwork(
                  track: track!,
                  size: coverSize,
                  borderRadius: 14,
                ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? AkoryyColors.accent
                          : Colors.black.withValues(alpha: 0.7),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 15,
                      color: isCurrent
                          ? AkoryyColors.bg
                          : AkoryyColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            track!.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            track!.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              color: AkoryyColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String count;
  final VoidCallback onTap;

  const _MiniStatCard({
    required this.icon,
    required this.title,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AkoryyColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 17, color: AkoryyColors.textPrimary),
                Text(
                  count,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
