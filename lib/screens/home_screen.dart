import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/player_controller.dart';
import '../services/quest_service.dart';
import '../services/room_service.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/dot_matrix_artwork.dart';
import '../widgets/point_cloud_mp3_hero.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';
import 'artist_screen.dart';
import 'auth/login_screen.dart';
import 'playlist_detail_screen.dart';
import 'profile_screen.dart';
import 'rooms_screen.dart';

class HomeScreen extends StatefulWidget {
  final LibraryService library;
  final PlayerController player;
  final AuthService auth;
  final QuestService quests;
  final RoomService rooms;
  final AdminService admin;
  final VoidCallback onOpenSearchTab;
  final VoidCallback? onOpenProfileTab;
  final bool isActiveTab;

  const HomeScreen({
    super.key,
    required this.library,
    required this.player,
    required this.auth,
    required this.quests,
    required this.rooms,
    required this.admin,
    required this.onOpenSearchTab,
    this.onOpenProfileTab,
    this.isActiveTab = true,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isBuildingWave = false;
  String? _activeWaveId;

  /// Collects all unique non-blacklisted tracks from user's playlists, liked, then recent.
  List<TrackItem> _collectPlaylistPool() {
    final seen = <String>{};
    final pool = <TrackItem>[];
    for (final pl in widget.library.playlists) {
      for (final t in pl.tracks) {
        if (!widget.library.isHidden(t) && seen.add(t.id)) pool.add(t);
      }
    }
    for (final t in widget.library.likedPlaylist.tracks) {
      if (!widget.library.isHidden(t) && seen.add(t.id)) pool.add(t);
    }
    for (final t in widget.library.recentTracks) {
      if (!widget.library.isHidden(t) && seen.add(t.id)) pool.add(t);
    }
    return pool;
  }

  List<String> _topArtistsSummary(List<TrackItem> tracks, {int max = 3}) {
    final counts = <String, int>{};
    final display = <String, String>{};
    for (final t in tracks) {
      final raw = t.artist.trim();
      if (raw.isEmpty) continue;
      final first = raw
          .split(RegExp(r'\s*(?:,|&|\bfeat\.?\b|\bft\.?\b|\bw/\b)\s*',
              caseSensitive: false))
          .first
          .replaceAll(RegExp(r'[\u2600-\u27BF\uE000-\uF8FF★☆]'), '')
          .trim();
      if (first.length < 2) continue;
      final key = first.toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
      display.putIfAbsent(key, () => first);
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return sorted.take(max).map((k) => display[k]!).toList();
  }

  List<String> _uniqueCovers(List<TrackItem> tracks, {int max = 3}) {
    final out = <String>[];
    final seen = <String>{};
    for (final t in tracks) {
      final url = t.artworkUrl;
      if (url != null && url.isNotEmpty && seen.add(url)) {
        out.add(url);
        if (out.length >= max) break;
      }
    }
    return out;
  }

  Future<void> _launchMyWave({
    required String waveId,
    String? waveTitle,
    List<TrackItem>? customSeed,
    TrackItem? anchorTrack,
    bool directShuffleOnly = false,
  }) async {
    if (_isBuildingWave) return;

    final seed = (customSeed ?? _collectPlaylistPool())
        .where((t) => !widget.library.isHidden(t))
        .toList();
    if (seed.isEmpty && anchorTrack == null) {
      widget.onOpenSearchTab();
      return;
    }

    final ctxTitle = waveTitle ?? S.t('Моя волна', 'My Wave');

    if (directShuffleOnly) {
      final mix = List<TrackItem>.from(seed)..shuffle();
      if (mix.isEmpty) return;
      setState(() => _activeWaveId = waveId);
      await widget.player.playTrack(
        mix.first,
        fromList: mix,
        contextTitle: ctxTitle,
      );
      return;
    }

    setState(() {
      _isBuildingWave = true;
      _activeWaveId = waveId;
    });

    try {
      final wave = (await widget.player.musicService.buildMyWave(
        seed,
        anchorTrack: anchorTrack,
      ))
          .where((t) => !widget.library.isHidden(t))
          .toList();
      if (!mounted) return;
      final fallback = List<TrackItem>.from(seed)..shuffle();
      final queue = wave.isNotEmpty ? wave : fallback;
      if (queue.isNotEmpty) {
        await widget.player.playTrack(
          queue.first,
          fromList: queue,
          contextTitle: ctxTitle,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBuildingWave = false);
      }
    }
  }

  void _onMainWaveButtonTap() {
    if (_isBuildingWave) return;
    if (widget.player.currentTrack != null && widget.player.isPlaying) {
      widget.player.togglePlayPause();
      return;
    }
    _launchMyWave(waveId: 'main');
  }

  void _openProfileOrLogin() {
    if (widget.onOpenProfileTab != null) {
      widget.onOpenProfileTab!();
      return;
    }
    final profile = widget.auth.profile;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => profile != null
            ? ProfileScreen(
                auth: widget.auth,
                admin: widget.admin,
                rooms: widget.rooms,
                player: widget.player,
                library: widget.library,
                quests: widget.quests,
              )
            : LoginScreen(auth: widget.auth),
      ),
    );
  }

  void _openRooms() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RoomsScreen(
          auth: widget.auth,
          rooms: widget.rooms,
          player: widget.player,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.library,
        widget.player,
        widget.auth,
        widget.rooms,
        LocaleService.instance,
      ]),
      builder: (context, _) {
        final recent = widget.library.recentTracks;
        final liked = widget.library.likedPlaylist;
        final artists = widget.library.likedArtists;
        final profile = widget.auth.profile;
        final accent = Theme.of(context).colorScheme.primary;
        final historyPreview = (recent.isNotEmpty ? recent : liked.tracks)
            .where((t) => !widget.library.isHidden(t))
            .toList();
        final playlistPool = _collectPlaylistPool();
        final topArtists = _topArtistsSummary(playlistPool);
        final anchorTrack =
            widget.player.currentTrack ??
            (recent.isNotEmpty
                ? recent.first
                : (liked.tracks.isNotEmpty ? liked.tracks.first : null));

        // Build horizontal "My Wave" cards (pixelated dot-matrix covers)
        final waveCards = <_WaveCardData>[
          _WaveCardData(
            id: 'main',
            title: S.t('Для вас', 'For you'),
            subtitle: topArtists.isNotEmpty
                ? topArtists.join(', ')
                : S.t('По стилю плейлистов', 'Based on playlists'),
            covers: _uniqueCovers(playlistPool, max: 4),
            fallbackIcon: Icons.waves_rounded,
            onTap: () => _launchMyWave(waveId: 'main'),
          ),
          if (anchorTrack != null)
            _WaveCardData(
              id: 'by_track',
              title: S.t('Волна по треку', 'Wave by track'),
              subtitle: anchorTrack.title,
              covers: anchorTrack.artworkUrl != null
                  ? [anchorTrack.artworkUrl!]
                  : _uniqueCovers(playlistPool, max: 1),
              fallbackIcon: Icons.graphic_eq_rounded,
              onTap: () => _launchMyWave(
                waveId: 'by_track',
                waveTitle: '${S.t('Волна', 'Wave')}: ${anchorTrack.title}',
                customSeed: [anchorTrack],
                anchorTrack: anchorTrack,
              ),
            ),
          ...widget.library.playlists
              .where((p) => p.tracks.isNotEmpty)
              .take(2)
              .map(
                (pl) => _WaveCardData(
                  id: 'pl_${pl.id}',
                  title: pl.name,
                  subtitle: _topArtistsSummary(pl.tracks, max: 3).isNotEmpty
                      ? _topArtistsSummary(pl.tracks, max: 3).join(', ')
                      : '${pl.tracks.length} ${S.t('треков', 'tracks')}',
                  covers: _uniqueCovers(pl.tracks, max: 4),
                  fallbackIcon: Icons.queue_music_rounded,
                  onTap: () => _launchMyWave(
                    waveId: 'pl_${pl.id}',
                    customSeed: pl.tracks,
                  ),
                ),
              ),
          if (playlistPool.isNotEmpty)
            _WaveCardData(
              id: 'mix',
              title: S.t('Микс плейлистов', 'Playlist mix'),
              subtitle:
                  '${playlistPool.length} ${S.t('треков', 'tracks')}',
              covers: _uniqueCovers(playlistPool.reversed.toList(), max: 4),
              fallbackIcon: Icons.shuffle_rounded,
              onTap: () => _launchMyWave(
                waveId: 'mix',
                directShuffleOnly: true,
              ),
            ),
        ];

        return SafeArea(
          child: ResponsiveCenter(
            maxWidth: DesktopLayout.contentMaxWidth,
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                DesktopLayout.horizontalPadding(context),
                12,
                DesktopLayout.horizontalPadding(context),
                32,
              ),
              children: [
              // 1. Minimalist Top Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (!DesktopLayout.isDesktop(context))
                    const Text(
                      'akoryy',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.4,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  Row(
                    children: [
                      if (widget.player.isSleepTimerActive)
                        GestureDetector(
                          onTap: () => showSleepTimerSheet(
                            context: context,
                            player: widget.player,
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AkoryyColors.surface,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.bedtime_rounded, size: 13),
                                const SizedBox(width: 5),
                                Text(
                                  widget.player.formatRemainingSleep(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () => LocaleService.instance.toggle(),
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Center(
                            child: Text(
                              LocaleService.instance.isEn ? 'EN' : 'RU',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _openRooms,
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            borderRadius: BorderRadius.circular(17),
                            border: widget.rooms.isInRoom
                                ? Border.all(color: accent)
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.podcasts_rounded,
                                size: 15,
                                color: widget.rooms.isInRoom
                                    ? accent
                                    : AkoryyColors.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                widget.rooms.isInRoom
                                    ? S.t('В эфире', 'Live')
                                    : S.t('Комнаты', 'Rooms'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: widget.rooms.isInRoom
                                      ? accent
                                      : AkoryyColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _openProfileOrLogin,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AkoryyColors.surface,
                            border: Border.all(
                              color: AkoryyColors.border,
                              width: 1,
                            ),
                          ),
                          child: CircleAvatar(
                            backgroundColor: AkoryyColors.elevated,
                            backgroundImage: profile?.avatarUrl != null
                                ? NetworkImage(profile!.avatarUrl!)
                                : null,
                            child: profile == null
                                ? Icon(
                                    Icons.person_outline_rounded,
                                    size: 17,
                                    color: AkoryyColors.textPrimary,
                                  )
                                : profile.avatarUrl == null
                                    ? Text(
                                        profile.username.isNotEmpty
                                            ? profile.username[0].toUpperCase()
                                            : '?',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AkoryyColors.textPrimary,
                                        ),
                                      )
                                    : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 4),

              // 2. Frameless High-Density 3D Point-Cloud MP3 Player + EarPods
              PointCloudMp3Hero(
                isPlaying: widget.player.isPlaying,
                height: DesktopLayout.isDesktop(context)
                    ? (MediaQuery.sizeOf(context).height * 0.48)
                        .clamp(440.0, 560.0)
                    : 368,
                isVisible: widget.isActiveTab,
              ),

              const SizedBox(height: 26),

              // 3. «Моя волна» Header & Play Button
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.t('Моя волна', 'My Wave'),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.3,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isBuildingWave
                              ? S.t(
                                  'Подбираем похожие треки по вашим плейлистам...',
                                  'Matching similar tracks to your playlists...',
                                )
                              : widget.player.currentTrack != null
                                  ? '${widget.player.currentTrack!.artist} — ${widget.player.currentTrack!.title}'
                                  : S.t(
                                      'По стилю ваших плейлистов',
                                      'Matched to your playlists',
                                    ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: AkoryyColors.textSecondary,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: _onMainWaveButtonTap,
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: AkoryyColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: _isBuildingWave
                          ? Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AkoryyColors.bg,
                              ),
                            )
                          : Icon(
                              widget.player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: AkoryyColors.bg,
                              size: 26,
                            ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // 4. Horizontal «Моя волна» Pixelated Dot-Matrix Cover Cards
              SizedBox(
                height: 184,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: waveCards.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final card = waveCards[index];
                    final isLoadingThis =
                        _isBuildingWave && _activeWaveId == card.id;
                    return _WaveCoverCard(
                      data: card,
                      isLoading: isLoadingThis,
                    );
                  },
                ),
              ),

              const SizedBox(height: 24),

              // 5. Minimalist «Недавно в плеере»
              _SectionHeader(
                title: S.t('Недавно в плеере', 'Recently played'),
                actionLabel:
                    historyPreview.isNotEmpty ? S.t('Все', 'All') : null,
                onAction: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlaylistDetailScreen(
                        isRecentView: true,
                        library: widget.library,
                        player: widget.player,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              if (historyPreview.isEmpty)
                GestureDetector(
                  onTap: widget.onOpenSearchTab,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: AkoryyColors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            S.t(
                              'Добавьте треки в плейлисты, чтобы настроить «Мою волну»',
                              'Add tracks to playlists to tune My Wave',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...historyPreview.take(4).map((track) {
                  final isCurrent = widget.player.currentTrack?.id == track.id;
                  return TrackTile(
                    track: track,
                    isCurrent: isCurrent,
                    isPlaying: isCurrent && widget.player.isPlaying,
                    onTap: () => widget.player.playTrack(
                      track,
                      fromList: historyPreview,
                      contextTitle: S.t('Недавнее', 'Recent'),
                    ),
                    onLikeTap: () => widget.library.toggleLike(track),
                    onAddToQueue: () => widget.player.addToQueue(track),
                    onMoreTap: () => showTrackOptionsSheet(
                      context: context,
                      track: track,
                      library: widget.library,
                      player: widget.player,
                      auth: widget.auth,
                    ),
                  );
                }),

              // 6. Favorite Artists (only if present)
              if (artists.isNotEmpty) ...[
                const SizedBox(height: 24),
                _SectionHeader(
                  title: S.t('Избранные артисты', 'Favorite artists'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 94,
                  child: ListView.builder(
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
                                musicService: widget.player.musicService,
                                library: widget.library,
                                player: widget.player,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 74,
                          margin: const EdgeInsets.only(right: 12),
                          child: Column(
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: AkoryyColors.elevated,
                                  shape: BoxShape.circle,
                                ),
                                child: a.avatarUrl != null
                                    ? Image.network(
                                        a.avatarUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Icon(
                                          Icons.person_rounded,
                                          size: 26,
                                          color: AkoryyColors.textSecondary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.person_rounded,
                                        size: 26,
                                        color: AkoryyColors.textSecondary,
                                      ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
            ),
          ),
        );
      },
    );
  }
}

class _WaveCardData {
  final String id;
  final String title;
  final String subtitle;
  final List<String> covers;
  final IconData fallbackIcon;
  final VoidCallback onTap;

  const _WaveCardData({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.covers,
    required this.fallbackIcon,
    required this.onTap,
  });
}

class _WaveCoverCard extends StatelessWidget {
  final _WaveCardData data;
  final bool isLoading;

  const _WaveCoverCard({
    required this.data,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final bool isWideCollage = data.covers.length > 1;
    final double cardWidth = isWideCollage ? 186 : 148;
    const double cardHeight = 130;

    return GestureDetector(
      onTap: data.onTap,
      child: SizedBox(
        width: cardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact Dotify-proportioned pixelated dot-matrix artwork card
            SizedBox(
              width: cardWidth,
              height: cardHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DotMatrixArtwork(
                    coverUrls: data.covers,
                    fallbackIcon: data.fallbackIcon,
                    dotPitch: 5.2,
                    dotRadiusFactor: 0.39,
                    borderRadius: 16,
                  ),
                  if (isLoading)
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0x88000000),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              data.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              data.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: AkoryyColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              actionLabel!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AkoryyColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
