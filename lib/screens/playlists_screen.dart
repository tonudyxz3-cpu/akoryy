import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/track_artwork.dart';
import 'artist_screen.dart';
import 'import_playlist_screen.dart';
import 'playlist_detail_screen.dart';

class PlaylistsScreen extends StatefulWidget {
  final LibraryService library;
  final PlayerController player;

  const PlaylistsScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  int _filter = 0; // 0: Все, 1: Плейлисты, 2: Артисты

  Future<void> _createPlaylist(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AkoryyColors.surface,
        title: const Text('Новый плейлист'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Название плейлиста'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, controller.text),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await widget.library.createPlaylist(name);
    }
  }

  void _openImportScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImportPlaylistScreen(
          musicService: widget.player.musicService,
          library: widget.library,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.library,
      builder: (context, _) {
        final playlists = widget.library.playlists;
        final liked = widget.library.likedPlaylist;
        final offlineCount = widget.library.offlineTracks.length;
        final artists = widget.library.likedArtists;

        final showPlaylists = _filter == 0 || _filter == 1;
        final showArtists = _filter == 0 || _filter == 2;

        final gridItems = <Widget>[
          if (showPlaylists)
            ...playlists.map((pl) => _GridPlaylistTile(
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
                )),
          if (showArtists)
            ...artists.map((artist) => _GridArtistTile(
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
                )),
        ];

        return SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              // Верхние карточки: «Понравившиеся» и «Скачанные»
              SizedBox(
                height: 112,
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _TopFeatureCard(
                        icon: Icons.favorite_rounded,
                        title: 'Понравившиеся',
                        subtitle: '${liked.tracks.length} треков',
                        highlighted: true,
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
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _TopFeatureCard(
                        icon: Icons.download_rounded,
                        title: 'Скачанные',
                        subtitle: '$offlineCount треков',
                        highlighted: false,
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
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Ряд действий и фильтров: (+), (Импорт), [Все] [Плейлисты] [Артисты]
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    _CircleActionButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Создать плейлист',
                      onTap: () => _createPlaylist(context),
                    ),
                    const SizedBox(width: 8),
                    _CircleActionButton(
                      icon: Icons.cloud_download_outlined,
                      tooltip: 'Импорт',
                      onTap: () => _openImportScreen(context),
                    ),
                    const SizedBox(width: 10),
                    _FilterPill(
                      label: 'Все',
                      selected: _filter == 0,
                      onTap: () => setState(() => _filter = 0),
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: 'Плейлисты',
                      selected: _filter == 1,
                      onTap: () => setState(() => _filter = 1),
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: 'Артисты',
                      selected: _filter == 2,
                      onTap: () => setState(() => _filter = 2),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              if (gridItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      _filter == 2
                          ? 'Лайкай авторов, и они появятся здесь'
                          : 'Пока нет плейлистов',
                      style: const TextStyle(
                        color: AkoryyColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: gridItems.length,
                  itemBuilder: (_, idx) => gridItems[idx],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TopFeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;
  final VoidCallback onTap;

  const _TopFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlighted ? AkoryyColors.elevated : AkoryyColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, size: 24, color: AkoryyColors.textPrimary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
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
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: AkoryyColors.border),
          ),
          child: Icon(icon, size: 21, color: AkoryyColors.textPrimary),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AkoryyColors.accent : AkoryyColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AkoryyColors.accent : AkoryyColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? AkoryyColors.bg : AkoryyColors.textPrimary,
          ),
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
    final isLiked = playlist.id == LibraryService.likedPlaylistId;
    final previewTrack =
        playlist.tracks.isNotEmpty ? playlist.tracks.first : null;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AkoryyColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: previewTrack != null
                  ? LayoutBuilder(
                      builder: (context, c) => TrackArtwork(
                        track: previewTrack,
                        size: c.maxWidth,
                        borderRadius: 18,
                      ),
                    )
                  : Icon(
                      isLiked
                          ? Icons.favorite_rounded
                          : Icons.queue_music_rounded,
                      size: 40,
                      color: AkoryyColors.textSecondary,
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
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${playlist.tracks.length} треков',
            style: const TextStyle(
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AkoryyColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: artist.avatarUrl != null && artist.avatarUrl!.isNotEmpty
                  ? Image.network(
                      artist.avatarUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.person_rounded,
                        size: 40,
                        color: AkoryyColors.textSecondary,
                      ),
                    )
                  : const Icon(
                      Icons.person_rounded,
                      size: 40,
                      color: AkoryyColors.textSecondary,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            artist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Text(
            'Артист • SoundCloud',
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
