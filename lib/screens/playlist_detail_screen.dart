import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/full_player_sheet.dart';
import '../widgets/mini_player.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';

class PlaylistDetailScreen extends StatelessWidget {
  final Playlist? playlist;
  final bool isOfflineView;
  final bool isRecentView;
  final LibraryService library;
  final PlayerController player;

  const PlaylistDetailScreen({
    super.key,
    this.playlist,
    this.isOfflineView = false,
    this.isRecentView = false,
    required this.library,
    required this.player,
  });

  void _openPlaylistSheet(
    BuildContext context,
    String title,
    List<TrackItem> tracks,
    Playlist? currentPlaylist,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AkoryyColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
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
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${tracks.length} треков',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AkoryyColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _SheetRow(
                  icon: Icons.play_arrow_rounded,
                  label: 'Слушать',
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    if (tracks.isNotEmpty) {
                      player.playTrack(tracks.first, fromList: tracks);
                    }
                  },
                ),
                const SizedBox(height: 8),
                _SheetRow(
                  icon: Icons.shuffle_rounded,
                  label: 'Перемешать',
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    if (tracks.isNotEmpty) {
                      if (!player.isShuffle) player.toggleShuffle();
                      player.playTrack(tracks.first, fromList: tracks);
                    }
                  },
                ),
                if (currentPlaylist != null && !currentPlaylist.isSystem) ...[
                  const SizedBox(height: 8),
                  _SheetRow(
                    icon: Icons.edit_outlined,
                    label: 'Переименовать',
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _promptRename(context, currentPlaylist);
                    },
                  ),
                ],
                const SizedBox(height: 8),
                _SheetRow(
                  icon: Icons.copy_rounded,
                  label: 'Экспорт списком (Текст)',
                  onTap: () async {
                    final text = library.exportPlaylistAsText(title, tracks);
                    await Clipboard.setData(ClipboardData(text: text));
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Список треков скопирован'),
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                _SheetRow(
                  icon: Icons.code_rounded,
                  label: 'Экспорт кодом (akoryy)',
                  onTap: () async {
                    final jsonStr =
                        library.exportPlaylistAsJson(title, tracks);
                    await Clipboard.setData(ClipboardData(text: jsonStr));
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Код плейлиста скопирован'),
                        ),
                      );
                    }
                  },
                ),
                if (currentPlaylist != null && !currentPlaylist.isSystem) ...[
                  const SizedBox(height: 8),
                  _SheetRow(
                    icon: Icons.delete_outline_rounded,
                    label: 'Удалить',
                    color: AkoryyColors.danger,
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await library.deletePlaylist(currentPlaylist.id);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _promptRename(BuildContext context, Playlist pl) async {
    final controller = TextEditingController(text: pl.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AkoryyColors.surface,
        title: const Text('Переименовать'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, controller.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await library.renamePlaylist(pl.id, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([library, player]),
      builder: (context, _) {
        final Playlist? currentPlaylist =
            isOfflineView || isRecentView || playlist == null
                ? null
                : library.playlists.firstWhere(
                    (p) => p.id == playlist!.id,
                    orElse: () => playlist!,
                  );

        final String title = isOfflineView
            ? 'Скачанные'
            : isRecentView
                ? 'Недавние'
                : (currentPlaylist?.name ?? '');
        final List<TrackItem> tracks = isOfflineView
            ? library.offlineTracks
            : isRecentView
                ? library.recentTracks
                : (currentPlaylist?.tracks ?? []);
        final isLikedPlaylist =
            currentPlaylist?.id == LibraryService.likedPlaylistId;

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
          body: SafeArea(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _CircleIconBtn(
                      icon: Icons.chevron_left_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                    _CircleIconBtn(
                      icon: Icons.more_vert_rounded,
                      onTap: () => _openPlaylistSheet(
                        context,
                        title,
                        tracks,
                        currentPlaylist,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Icon(
                      isOfflineView
                          ? Icons.download_rounded
                          : isRecentView
                              ? Icons.history_rounded
                              : isLikedPlaylist
                                  ? Icons.favorite_rounded
                                  : Icons.queue_music_rounded,
                      size: 38,
                      color: AkoryyColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '${tracks.length} треков',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AkoryyColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () => player.playTrack(
                                    tracks.first,
                                    fromList: tracks,
                                  ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
                          label: const Text('Слушать'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _CircleIconBtn(
                      size: 48,
                      icon: Icons.shuffle_rounded,
                      active: player.isShuffle,
                      onTap: () {
                        player.toggleShuffle();
                        if (tracks.isNotEmpty && player.currentTrack == null) {
                          player.playTrack(tracks.first, fromList: tracks);
                        }
                      },
                    ),
                    if (currentPlaylist != null && !currentPlaylist.isSystem) ...[
                      const SizedBox(width: 10),
                      _CircleIconBtn(
                        size: 48,
                        icon: Icons.edit_outlined,
                        onTap: () => _promptRename(context, currentPlaylist),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 20),
                if (tracks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        isOfflineView
                            ? 'Нет скачанных треков'
                            : isRecentView
                                ? 'История прослушиваний пуста'
                                : isLikedPlaylist
                                    ? 'Лайкай треки, и они появятся здесь'
                                    : 'Плейлист пока пуст',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AkoryyColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  )
                else
                  ...tracks.map((track) {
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
                  }),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final bool active;

  const _CircleIconBtn({
    required this.icon,
    required this.onTap,
    this.size = 42,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? AkoryyColors.accent : AkoryyColors.elevated,
          shape: BoxShape.circle,
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Icon(
          icon,
          size: 20,
          color: active ? AkoryyColors.bg : AkoryyColors.textPrimary,
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _SheetRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AkoryyColors.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AkoryyColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: c),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
