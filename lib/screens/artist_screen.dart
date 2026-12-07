import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/full_player_sheet.dart';
import '../widgets/mini_player.dart';
import '../widgets/track_artwork.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';

class ArtistScreen extends StatefulWidget {
  final ArtistProfile? initialProfile;
  final String artistName;
  final String? artistId;
  final AkoryyMusicService musicService;
  final LibraryService library;
  final PlayerController player;

  const ArtistScreen({
    super.key,
    this.initialProfile,
    required this.artistName,
    this.artistId,
    required this.musicService,
    required this.library,
    required this.player,
  });

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.92);
  ArtistProfile? _profile;
  List<TrackItem> _tracks = [];
  bool _isLoading = true;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    _loadArtistData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadArtistData() async {
    setState(() => _isLoading = true);
    try {
      ArtistProfile? profile = _profile;
      String? targetId = widget.artistId ?? profile?.id;

      if (targetId == null) {
        final candidates =
            await widget.musicService.searchSoundCloudArtists(widget.artistName);
        if (candidates.isNotEmpty) {
          profile = candidates.first;
          targetId = profile.id;
        }
      }

      List<TrackItem> tracks = [];
      if (targetId != null) {
        final results = await Future.wait([
          if (profile == null)
            widget.musicService.getSoundCloudArtistProfile(targetId)
          else
            Future.value(profile),
          widget.musicService.getSoundCloudArtistTracks(targetId),
        ]);
        profile = (results[0] as ArtistProfile?) ?? profile;
        tracks = results[1] as List<TrackItem>;
      }

      for (final t in tracks) {
        widget.library.hydrateTrack(t);
      }

      if (!mounted) return;
      setState(() {
        _profile = profile ??
            ArtistProfile(
              id: targetId ?? widget.artistName,
              name: widget.artistName,
            );
        _tracks = tracks;
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, widget.player]),
      builder: (context, _) {
        final profile = _profile ??
            ArtistProfile(
              id: widget.artistId ?? widget.artistName,
              name: widget.artistName,
            );
        final isArtistLiked = widget.library.isArtistLiked(profile.id);
        final topTracks = _tracks.take(9).toList();
        final pageCount = (topTracks.length / 3).ceil();

        return Scaffold(
          bottomNavigationBar: SafeArea(
            top: false,
            child: MiniPlayer(
              player: widget.player,
              onTap: () => openFullPlayer(
                context: context,
                player: widget.player,
                library: widget.library,
              ),
            ),
          ),
          appBar: AppBar(
            title: Text(
              profile.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                onPressed: () => widget.library.toggleArtistLike(profile),
                icon: Icon(
                  isArtistLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isArtistLiked
                      ? AkoryyColors.accent
                      : AkoryyColors.textPrimary,
                ),
              ),
            ],
          ),
          body: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AkoryyColors.accent),
                )
              : ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 32),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Column(
                        children: [
                          _ArtistAvatar(url: profile.avatarUrl, size: 112),
                          const SizedBox(height: 14),
                          Text(
                            profile.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'SoundCloud • ${_formatCount(profile.followersCount)} подписчиков',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AkoryyColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_tracks.isNotEmpty)
                                FilledButton.icon(
                                  onPressed: () => widget.player.playTrack(
                                    _tracks.first,
                                    fromList: _tracks,
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Слушать'),
                                ),
                              if (_tracks.isNotEmpty) const SizedBox(width: 12),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    widget.library.toggleArtistLike(profile),
                                icon: Icon(
                                  isArtistLiked
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  size: 18,
                                  color: isArtistLiked
                                      ? AkoryyColors.accent
                                      : AkoryyColors.textPrimary,
                                ),
                                label: Text(
                                  isArtistLiked ? 'Нравится' : 'Лайкнуть',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (topTracks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            'У этого исполнителя на SoundCloud нет доступных треков',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AkoryyColors.textSecondary),
                          ),
                        ),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Популярные треки',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => _ArtistAllTracksScreen(
                                      artistName: profile.name,
                                      tracks: _tracks,
                                      library: widget.library,
                                      player: widget.player,
                                    ),
                                  ),
                                );
                              },
                              child: const Text('Все треки'),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 224,
                        child: PageView.builder(
                          controller: _pageController,
                          padEnds: false,
                          onPageChanged: (p) =>
                              setState(() => _currentPage = p),
                          itemCount: pageCount,
                          itemBuilder: (context, pageIdx) {
                            final start = pageIdx * 3;
                            final end = (start + 3).clamp(0, topTracks.length);
                            final slice = topTracks.sublist(start, end);

                            return Padding(
                              padding: EdgeInsets.only(
                                left: pageIdx == 0 ? 20 : 8,
                                right: 8,
                              ),
                              child: Column(
                                children: List.generate(slice.length, (i) {
                                  final track = slice[i];
                                  final rank = start + i + 1;
                                  final isCurrent =
                                      widget.player.currentTrack?.id ==
                                          track.id;

                                  return _CompactPopularRow(
                                    rank: rank,
                                    track: track,
                                    playsLabel: _formatCount(track.playbackCount),
                                    isCurrent: isCurrent,
                                    isPlaying:
                                        isCurrent && widget.player.isPlaying,
                                    onTap: () => widget.player.playTrack(
                                      track,
                                      fromList: _tracks,
                                    ),
                                    onMoreTap: () => showTrackOptionsSheet(
                                      context: context,
                                      track: track,
                                      library: widget.library,
                                      player: widget.player,
                                    ),
                                  );
                                }),
                              ),
                            );
                          },
                        ),
                      ),
                      if (pageCount > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(pageCount, (i) {
                              final active = i == _currentPage;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                width: active ? 18 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: active
                                      ? AkoryyColors.accent
                                      : AkoryyColors.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              );
                            }),
                          ),
                        ),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => _ArtistAllTracksScreen(
                                  artistName: profile.name,
                                  tracks: _tracks,
                                  library: widget.library,
                                  player: widget.player,
                                ),
                              ),
                            );
                          },
                          child: Text('Смотреть все треки (${_tracks.length})'),
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class _ArtistAllTracksScreen extends StatelessWidget {
  final String artistName;
  final List<TrackItem> tracks;
  final LibraryService library;
  final PlayerController player;

  const _ArtistAllTracksScreen({
    required this.artistName,
    required this.tracks,
    required this.library,
    required this.player,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([library, player]),
      builder: (context, _) {
        return Scaffold(
          bottomNavigationBar: SafeArea(
            top: false,
            child: MiniPlayer(
              player: player,
              onTap: () => openFullPlayer(
                context: context,
                player: player,
                library: library,
              ),
            ),
          ),
          appBar: AppBar(
            title: Text(
              '$artistName • Все треки',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
            itemCount: tracks.length,
            itemBuilder: (context, idx) {
              final track = tracks[idx];
              final isCurrent = player.currentTrack?.id == track.id;
              return TrackTile(
                track: track,
                isCurrent: isCurrent,
                isPlaying: isCurrent && player.isPlaying,
                onTap: () => player.playTrack(track, fromList: tracks),
                onLikeTap: () => library.toggleLike(track),
                onMoreTap: () => showTrackOptionsSheet(
                  context: context,
                  track: track,
                  library: library,
                  player: player,
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _CompactPopularRow extends StatelessWidget {
  final int rank;
  final TrackItem track;
  final String playsLabel;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onMoreTap;

  const _CompactPopularRow({
    required this.rank,
    required this.track,
    required this.playsLabel,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onMoreTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 70,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isCurrent
              ? AkoryyColors.elevated.withValues(alpha: 0.75)
              : AkoryyColors.surface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isCurrent
                      ? AkoryyColors.accent
                      : AkoryyColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TrackArtwork(track: track, size: 46, borderRadius: 8),
            const SizedBox(width: 10),
            Expanded(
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
                      color: isCurrent
                          ? AkoryyColors.accent
                          : AkoryyColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$playsLabel просл. • ${track.duration}',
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
            IconButton(
              onPressed: onMoreTap,
              visualDensity: VisualDensity.compact,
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

class _ArtistAvatar extends StatelessWidget {
  final String? url;
  final double size;

  const _ArtistAvatar({required this.url, required this.size});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AkoryyColors.elevated,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.person_rounded,
        size: size * 0.45,
        color: AkoryyColors.accent,
      ),
    );

    if (url == null || url!.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
