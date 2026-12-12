import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../models/track.dart';
import '../services/auth_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/track_artwork.dart';
import 'artist_screen.dart';
import 'auth/login_screen.dart';
import 'import_playlist_screen.dart';
import 'playlist_detail_screen.dart';

enum _LibrarySort { defaultOrder, byName, byTrackCount }

class PlaylistsScreen extends StatefulWidget {
  final LibraryService library;
  final PlayerController player;
  final AuthService? auth;
  final VoidCallback? onOpenSearchTab;

  const PlaylistsScreen({
    super.key,
    required this.library,
    required this.player,
    this.auth,
    this.onOpenSearchTab,
  });

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  int _tab = 0; // 0: Все, 1: Плейлисты, 2: Альбомы, 3: Исполнители
  _LibrarySort _sort = _LibrarySort.defaultOrder;

  List<String> get _tabs => [
        S.t('Все', 'All'),
        S.t('Плейлисты', 'Playlists'),
        S.t('Альбомы', 'Albums'),
        S.t('Исполнители', 'Artists'),
      ];

  Future<bool> _checkPlaylistLimit(BuildContext context) async {
    final limit = playlistLimitFor(widget.auth?.profile);
    if (limit == null || widget.library.userPlaylistCount < limit) return true;
    return requireRole(
      context,
      user: widget.auth?.profile,
      requiredRole: AppRole.vibe,
      featureName: S.t('Неограниченные плейлисты (лимит $limit)', 'Unlimited playlists (limit $limit)'),
      onOpenAuth: widget.auth == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LoginScreen(auth: widget.auth!),
                ),
              ),
    );
  }

  Future<void> _createPlaylist(BuildContext context) async {
    if (!await _checkPlaylistLimit(context) || !context.mounted) return;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AkoryyColors.surface,
        title: Text(S.t('Новый плейлист', 'New playlist')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: S.t('Название плейлиста', 'Playlist name')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: Text(S.t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, controller.text),
            child: Text(S.t('Создать', 'Create')),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await widget.library.createPlaylist(name);
    }
  }

  Future<void> _openImportScreen(BuildContext context) async {
    if (!await _checkPlaylistLimit(context) || !context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImportPlaylistScreen(
          musicService: widget.player.musicService,
          library: widget.library,
          auth: widget.auth,
        ),
      ),
    );
  }

  void _openSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AkoryyColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget row(IconData icon, String label, _LibrarySort value) {
          final active = _sort == value;
          return InkWell(
            onTap: () {
              setState(() => _sort = value);
              Navigator.pop(ctx);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: active
                        ? AkoryyColors.textPrimary
                        : AkoryyColors.textSecondary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (active)
                    Icon(
                      Icons.check_rounded,
                      size: 20,
                      color: AkoryyColors.accent,
                    ),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AkoryyColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      row(Icons.sort_rounded, S.t('По умолчанию', 'Default'),
                          _LibrarySort.defaultOrder),
                      row(Icons.sort_by_alpha_rounded, S.t('По названию', 'By title'),
                          _LibrarySort.byName),
                      row(Icons.format_list_numbered_rounded,
                          S.t('По числу треков', 'By track count'), _LibrarySort.byTrackCount),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Playlist> _sortedPlaylists(List<Playlist> source) {
    final userPls = source.where((p) => !p.isSystem).toList();
    switch (_sort) {
      case _LibrarySort.byName:
        userPls.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case _LibrarySort.byTrackCount:
        userPls.sort((a, b) => b.tracks.length.compareTo(a.tracks.length));
        break;
      case _LibrarySort.defaultOrder:
        break;
    }
    return userPls;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, LocaleService.instance]),
      builder: (context, _) {
        final liked = widget.library.likedPlaylist;
        final offlineTracks = widget.library.offlineTracks;
        final offlineCount = offlineTracks.length;
        final userPlaylists = _sortedPlaylists(widget.library.playlists);
        final artists = widget.library.likedArtists;

        final showSystemAndPlaylists = _tab == 0 || _tab == 1;
        final showArtists = _tab == 0 || _tab == 3;
        final isAlbumsOnly = _tab == 2;

        final gridItems = <Widget>[
          if (showSystemAndPlaylists) ...[
            _SystemSquareCard(
              icon: Icons.favorite_rounded,
              title: S.t('Любимые', 'Liked'),
              subtitle: '${liked.tracks.length} ${S.t('треков', 'tracks')}',
              coverTrack: liked.tracks.isNotEmpty ? liked.tracks.first : null,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PlaylistDetailScreen(
                      playlist: liked,
                      library: widget.library,
                      player: widget.player,
                    ),
                  ),
                );
              },
            ),
            _SystemSquareCard(
              icon: Icons.download_rounded,
              title: S.t('Скачанные', 'Downloads'),
              subtitle: '$offlineCount ${S.t('треков', 'tracks')}',
              coverTrack:
                  offlineTracks.isNotEmpty ? offlineTracks.first : null,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PlaylistDetailScreen(
                      isOfflineView: true,
                      library: widget.library,
                      player: widget.player,
                    ),
                  ),
                );
              },
            ),
            ...userPlaylists.map(
              (pl) => _GridPlaylistTile(
                playlist: pl,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlaylistDetailScreen(
                        playlist: pl,
                        library: widget.library,
                        player: widget.player,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (showArtists)
            ...artists.map(
              (artist) => _GridArtistTile(
                artist: artist,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ArtistScreen(
                        initialProfile: artist,
                        artistName: artist.name,
                        artistId: artist.id,
                        musicService: widget.player.musicService,
                        library: widget.library,
                        player: widget.player,
                      ),
                    ),
                  );
                },
              ),
            ),
        ];

        return SafeArea(
          child: ResponsiveCenter(
            maxWidth: DesktopLayout.contentMaxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Top action bar: [Sort pill] ... [Import] [Search] [+]
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _openSortSheet,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sort_rounded, size: 18),
                            SizedBox(width: 8),
                            Icon(Icons.swap_vert_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (widget.auth?.isLoggedIn == true) ...[
                      _CircleActionButton(
                        icon: Icons.sync_rounded,
                        tooltip: S.t('Синхронизировать с облаком', 'Sync with cloud'),
                        onTap: () async {
                          await widget.library.syncNow();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                duration: const Duration(milliseconds: 1400),
                                content: Text(
                                  S.t('Медиатека синхронизирована',
                                      'Library synced with cloud'),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    _CircleActionButton(
                      icon: Icons.cloud_download_outlined,
                      tooltip: S.t('Импорт плейлиста', 'Import playlist'),
                      onTap: () => _openImportScreen(context),
                    ),
                    if (widget.onOpenSearchTab != null) ...[
                      const SizedBox(width: 8),
                      _CircleActionButton(
                        icon: Icons.search_rounded,
                        tooltip: S.t('Поиск', 'Search'),
                        onTap: widget.onOpenSearchTab!,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _CircleActionButton(
                      icon: Icons.add_rounded,
                      tooltip: S.t('Создать плейлист', 'Create playlist'),
                      onTap: () => _createPlaylist(context),
                    ),
                  ],
                ),
              ),

              // Editorial large text tabs: Все | Плейлисты | Альбомы | Исполнители
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: _tabs.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 18),
                  itemBuilder: (context, idx) {
                    final active = _tab == idx;
                    return GestureDetector(
                      onTap: () => setState(() => _tab = idx),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 160),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: active
                                ? AkoryyColors.textPrimary
                                : AkoryyColors.textSecondary.withValues(alpha: 0.55),
                          ),
                          child: Text(_tabs[idx]),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 12),

              Expanded(
                child: isAlbumsOnly
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            S.t('Сохранённые альбомы появятся здесь по мере прослушивания', 'Saved albums will appear here as you listen'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AkoryyColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    : gridItems.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                _tab == 3
                                    ? S.t('Лайкайте исполнителей, и они появятся здесь', 'Like artists and they will appear here')
                                    : S.t('Пока нет плейлистов', 'No playlists yet'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AkoryyColors.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final maxExtent =
                                  constraints.maxWidth >= 900 ? 220.0 : 195.0;
                              return GridView.builder(
                                physics: const BouncingScrollPhysics(),
                                padding: EdgeInsets.fromLTRB(
                                  DesktopLayout.horizontalPadding(context),
                                  4,
                                  DesktopLayout.horizontalPadding(context),
                                  28,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: maxExtent,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 18,
                                  childAspectRatio: 0.78,
                                ),
                                itemCount: gridItems.length,
                                itemBuilder: (_, idx) => gridItems[idx],
                              );
                            },
                          ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }
}

class _SystemSquareCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final TrackItem? coverTrack;
  final VoidCallback onTap;

  const _SystemSquareCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.coverTrack,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasCover = coverTrack != null;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: hasCover
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        TrackArtwork(
                          track: coverTrack!,
                          size: 220,
                          borderRadius: 0,
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.55),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 12,
                          bottom: 12,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Icon(
                              icon,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Icon(
                          icon,
                          size: 32,
                          color: AkoryyColors.textPrimary,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: AkoryyColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: AkoryyColors.border),
          ),
          child: Icon(icon, size: 20, color: AkoryyColors.textPrimary),
        ),
      ),
    );
  }
}

class _GridPlaylistTile extends StatelessWidget {
  final Playlist playlist;
  final VoidCallback onTap;

  const _GridPlaylistTile({
    required this.playlist,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final latestTrack =
        playlist.tracks.isNotEmpty ? playlist.tracks.first : null;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: latestTrack == null
                  ? Center(
                      child: Icon(
                        Icons.playlist_play_rounded,
                        size: 40,
                        color: AkoryyColors.textSecondary,
                      ),
                    )
                  : TrackArtwork(
                      track: latestTrack,
                      size: 220,
                      borderRadius: 0,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${playlist.tracks.length} ${S.t('треков', 'tracks')}',
            style: TextStyle(
              fontSize: 12,
              color: AkoryyColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _GridArtistTile extends StatelessWidget {
  final ArtistProfile artist;
  final VoidCallback onTap;

  const _GridArtistTile({
    required this.artist,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipOval(
              child: artist.avatarUrl != null
                  ? Image.network(
                      artist.avatarUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: AkoryyColors.surface,
                        child: Icon(
                          Icons.person_rounded,
                          size: 40,
                          color: AkoryyColors.textSecondary,
                        ),
                      ),
                    )
                  : Container(
                      color: AkoryyColors.surface,
                      child: Icon(
                        Icons.person_rounded,
                        size: 40,
                        color: AkoryyColors.textSecondary,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            artist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            S.t('Исполнитель', 'Artist'),
            style: TextStyle(
              fontSize: 12,
              color: AkoryyColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
