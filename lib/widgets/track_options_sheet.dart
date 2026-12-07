import 'package:flutter/material.dart';
import '../models/track.dart';
import '../screens/artist_screen.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';

void showTrackOptionsSheet({
  required BuildContext context,
  required TrackItem track,
  required LibraryService library,
  required PlayerController player,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AkoryyColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return ListenableBuilder(
        listenable: Listenable.merge([library, player]),
        builder: (context, _) {
          final isLiked = library.isLiked(track.id);
          final isDownloadingThis =
              player.isDownloading && player.downloadingTrackId == track.id;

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
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Row(
                      children: [
                        TrackArtwork(track: track, size: 50, borderRadius: 10),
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
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${track.artist} • ${track.source}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _OptionCard(
                    icon: isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    label: isLiked
                        ? 'Убрать из «Понравившихся»'
                        : 'Добавить в «Понравившиеся»',
                    onTap: () => library.toggleLike(track),
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.person_outline_rounded,
                    label: 'Перейти к исполнителю',
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ArtistScreen(
                            artistName: track.artist,
                            artistId: track.artistId,
                            musicService: player.musicService,
                            library: library,
                            player: player,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.playlist_add_rounded,
                    label: 'Добавить в плейлист',
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      showAddToPlaylistDialog(
                        context: context,
                        track: track,
                        library: library,
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: track.isDownloaded
                        ? Icons.delete_outline_rounded
                        : Icons.download_rounded,
                    color: track.isDownloaded
                        ? AkoryyColors.danger
                        : AkoryyColors.textPrimary,
                    label: track.isDownloaded
                        ? 'Удалить из оффлайна'
                        : isDownloadingThis
                            ? 'Загрузка ${(player.downloadProgress * 100).round()}%...'
                            : 'Скачать для оффлайна',
                    onTap: isDownloadingThis
                        ? null
                        : () async {
                            if (track.isDownloaded) {
                              await library.removeOfflineTrack(track);
                              if (context.mounted) {
                                Navigator.pop(sheetCtx);
                              }
                            } else {
                              final ok = await player.downloadTrack(track);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Трек сохранён в оффлайн'
                                          : 'Этот поток нельзя скачать (HLS)',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.bedtime_outlined,
                    label: 'Таймер сна',
                    trailing: player.isSleepTimerActive
                        ? player.formatRemainingSleep()
                        : 'Выкл',
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      showSleepTimerSheet(context: context, player: player);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _OptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? trailing;
  final Color? color;
  final VoidCallback? onTap;

  const _OptionCard({
    required this.icon,
    required this.label,
    this.trailing,
    this.color,
    required this.onTap,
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
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AkoryyColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void showAddToPlaylistDialog({
  required BuildContext context,
  required TrackItem track,
  required LibraryService library,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: AkoryyColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Добавить в плейлист',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _promptCreatePlaylist(context, library, track),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Новый'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...library.playlists.map((pl) {
                    final contains = pl.tracks.any((t) => t.id == track.id);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AkoryyColors.elevated,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          pl.id == LibraryService.likedPlaylistId
                              ? Icons.favorite_rounded
                              : Icons.queue_music_rounded,
                          color: AkoryyColors.textPrimary,
                          size: 20,
                        ),
                      ),
                      title: Text(pl.name),
                      subtitle: Text('${pl.tracks.length} треков'),
                      trailing: contains
                          ? const Icon(Icons.check_rounded,
                              color: AkoryyColors.accent)
                          : null,
                      onTap: () async {
                        await library.addTrackToPlaylist(pl.id, track);
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Добавлено в «${pl.name}»'),
                            ),
                          );
                        }
                      },
                    );
                  }),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

Future<void> _promptCreatePlaylist(
  BuildContext context,
  LibraryService library,
  TrackItem? initialTrack,
) async {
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
    final pl = await library.createPlaylist(name);
    if (initialTrack != null) {
      await library.addTrackToPlaylist(pl.id, initialTrack);
    }
  }
}

void showSleepTimerSheet({
  required BuildContext context,
  required PlayerController player,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: AkoryyColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Таймер сна',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        player.isSleepTimerActive
                            ? player.formatRemainingSleep()
                            : '${player.sleepSliderMinutes} мин',
                        style: const TextStyle(
                          color: AkoryyColors.accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: player.sleepSliderMinutes.toDouble(),
                    min: 5,
                    max: 90,
                    divisions: 17,
                    activeColor: AkoryyColors.accent,
                    onChanged: (v) => player.setSleepSliderMinutes(v.round()),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (player.isSleepTimerActive)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              player.cancelSleepTimer();
                              Navigator.pop(ctx);
                            },
                            child: const Text('Отключить'),
                          ),
                        ),
                      if (player.isSleepTimerActive) const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            player.startSleepTimer(player.sleepSliderMinutes);
                            Navigator.pop(ctx);
                          },
                          child: const Text('Запустить'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
