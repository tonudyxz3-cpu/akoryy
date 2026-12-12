import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../models/track.dart';
import '../screens/artist_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/equalizer_screen.dart';
import '../services/auth_service.dart';
import '../services/equalizer_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../services/player_controller.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';
import 'responsive_layout.dart';
import 'track_artwork.dart';

void showTrackOptionsSheet({
  required BuildContext context,
  required TrackItem track,
  required LibraryService library,
  required PlayerController player,
  AuthService? auth,
  String? currentPlaylistId,
}) {
  if (DesktopLayout.isDesktop(context)) {
    _showDesktopTrackOptionsDialog(
      context: context,
      track: track,
      library: library,
      player: player,
      auth: auth,
      currentPlaylistId: currentPlaylistId,
    );
    return;
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AkoryyColors.solidSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      final maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.86;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: ListenableBuilder(
        listenable: Listenable.merge([library, player]),
        builder: (context, _) {
          final isLiked = library.isLiked(track.id);
          final isDownloaded =
              track.isDownloaded || library.isDownloaded(track.id);
          final isDownloadingThis =
              player.isDownloading && player.downloadingTrackId == track.id;

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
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
                                style: TextStyle(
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
                        ? S.t('Убрать из «Понравившихся»', 'Remove from Liked')
                        : S.t('Добавить в «Понравившиеся»', 'Add to Liked'),
                    onTap: () => library.toggleLike(track),
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.person_outline_rounded,
                    label: S.t('Перейти к исполнителю', 'Go to artist'),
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
                    icon: Icons.waves_rounded,
                    label: S.t('Моя волна по треку', 'My Wave by track'),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(milliseconds: 1400),
                          content: Text(
                            S.t(
                              'Подбираем похожие на «${track.title}»...',
                              'Finding tracks similar to "${track.title}"...',
                            ),
                          ),
                        ),
                      );
                      final wave = (await player.musicService.buildMyWave(
                        [track],
                        anchorTrack: track,
                      ))
                          .where((t) => !library.isHidden(t))
                          .toList();
                      final queue = wave.isNotEmpty ? wave : [track];
                      await player.playTrack(
                        queue.first,
                        fromList: queue,
                        contextTitle: '${S.t('Волна', 'Wave')}: ${track.title}',
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.playlist_add_rounded,
                    label: S.t('Добавить в плейлист', 'Add to playlist'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      showAddToPlaylistDialog(
                        context: context,
                        track: track,
                        library: library,
                        auth: auth,
                      );
                    },
                  ),
                  if (currentPlaylistId != null) ...[
                    const SizedBox(height: 8),
                    _OptionCard(
                      icon: Icons.playlist_remove_rounded,
                      color: AkoryyColors.danger,
                      label: currentPlaylistId == LibraryService.likedPlaylistId
                          ? S.t('Убрать из любимых', 'Remove from Liked')
                          : S.t('Убрать из плейлиста', 'Remove from playlist'),
                      onTap: () async {
                        Navigator.pop(sheetCtx);
                        await library.removeTrackFromPlaylist(
                          currentPlaylistId,
                          track.id,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                S.t(
                                  'Трек убран из плейлиста',
                                  'Track removed from playlist',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: isDownloaded
                        ? Icons.delete_outline_rounded
                        : Icons.download_rounded,
                    color: isDownloaded
                        ? AkoryyColors.danger
                        : AkoryyColors.textPrimary,
                    label: isDownloaded
                        ? S.t('Удалить из локальных', 'Remove from local')
                        : isDownloadingThis
                            ? '${S.t('Скачивание', 'Downloading')} ${(player.downloadProgress * 100).round()}%...'
                            : S.t('Скачать в локальные', 'Download locally'),
                    onTap: isDownloadingThis
                        ? null
                        : () async {
                            if (isDownloaded) {
                              await library.removeOfflineTrack(track);
                              if (context.mounted) {
                                Navigator.pop(sheetCtx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      S.t(
                                        'Трек удалён из локальных',
                                        'Track removed from local',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            } else if (player.isDownloading ||
                                player.isBatchDownloading) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      S.t(
                                        'Дождитесь окончания текущей загрузки',
                                        'Wait for the current download to finish',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            } else {
                              final ok = await player.downloadTrack(track);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? S.t(
                                              'Трек сохранён в локальные («Скачанные»)',
                                              'Track saved locally ("Downloads")',
                                            )
                                          : S.t(
                                              'Не удалось скачать этот трек',
                                              'Failed to download this track',
                                            ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.graphic_eq_rounded,
                    label: S.t('Эквалайзер', 'Equalizer'),
                    trailing: EqualizerService.instance.activeLabel(
                      isEn: LocaleService.instance.isEn,
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const EqualizerScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.bedtime_outlined,
                    label: S.t('Таймер сна', 'Sleep timer'),
                    trailing: player.isSleepTimerActive
                        ? player.formatRemainingSleep()
                        : S.t('Выкл', 'Off'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      showSleepTimerSheet(context: context, player: player);
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.thumb_down_off_alt_rounded,
                    color: AkoryyColors.danger,
                    label: S.t('Дизлайк песне', 'Dislike song'),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await library.dislikeTrack(track);
                      if (player.currentTrack?.id == track.id) {
                        player.playNext();
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              S.t(
                                'Песня добавлена в чёрный список',
                                'Song added to blacklist',
                              ),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _OptionCard(
                    icon: Icons.person_off_outlined,
                    color: AkoryyColors.danger,
                    label: S.t('Дизлайк автору', 'Dislike artist'),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await library.dislikeArtist(track.artist);
                      if (player.currentTrack != null &&
                          library.isArtistDisliked(player.currentTrack!.artist)) {
                        player.playNext();
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              S.t(
                                'Автор «${track.artist}» добавлен в чёрный список',
                                'Artist "${track.artist}" added to blacklist',
                              ),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
      );
    },
  );
}

void _showDesktopTrackOptionsDialog({
  required BuildContext context,
  required TrackItem track,
  required LibraryService library,
  required PlayerController player,
  AuthService? auth,
  String? currentPlaylistId,
}) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dlgCtx, _, _) {
      return SafeArea(
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 64, 24, 24),
            child: Material(
              type: MaterialType.transparency,
              child: ListenableBuilder(
                listenable: Listenable.merge([library, player]),
                builder: (ctx, _) {
                  final isLight = ThemeService.instance.isLight;
                  final isLiked = library.isLiked(track.id);
                  final isDownloaded =
                      track.isDownloaded || library.isDownloaded(track.id);
                  final isDownloadingThis = player.isDownloading &&
                      player.downloadingTrackId == track.id;
                  final dividerColor = isLight
                      ? Colors.black.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.08);
                  final panelBg = isLight
                      ? const Color(0xEBFAFAFC)
                      : const Color(0xD8141418);
                  final borderCol = isLight
                      ? Colors.black.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.14);

                  return ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 312,
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
                    ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Container(
                      decoration: BoxDecoration(
                        color: panelBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderCol, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 40,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                              child: Row(
                                children: [
                                  TrackArtwork(
                                    track: track,
                                    size: 44,
                                    borderRadius: 10,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: AkoryyColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${track.artist} • ${track.source}',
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
                                ],
                              ),
                            ),
                            Divider(height: 1, color: dividerColor),
                            const SizedBox(height: 4),
                            _DesktopMenuRow(
                              icon: isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              iconColor:
                                  isLiked ? const Color(0xFFFF4D6D) : null,
                              label: isLiked
                                  ? S.t('Убрать из «Понравившихся»',
                                      'Remove from Liked')
                                  : S.t('Добавить в «Понравившиеся»',
                                      'Add to Liked'),
                              onTap: () => library.toggleLike(track),
                            ),
                            _DesktopMenuRow(
                              icon: Icons.person_outline_rounded,
                              label: S.t('Перейти к исполнителю', 'Go to artist'),
                              onTap: () {
                                Navigator.pop(dlgCtx);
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
                            _DesktopMenuRow(
                              icon: Icons.waves_rounded,
                              label: S.t('Моя волна по треку', 'My Wave by track'),
                              onTap: () async {
                                Navigator.pop(dlgCtx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    duration: const Duration(milliseconds: 1400),
                                    content: Text(
                                      S.t(
                                        'Подбираем похожие на «${track.title}»...',
                                        'Finding tracks similar to "${track.title}"...',
                                      ),
                                    ),
                                  ),
                                );
                                final wave = (await player.musicService
                                        .buildMyWave([track],
                                            anchorTrack: track))
                                    .where((t) => !library.isHidden(t))
                                    .toList();
                                final queue = wave.isNotEmpty ? wave : [track];
                                await player.playTrack(
                                  queue.first,
                                  fromList: queue,
                                  contextTitle:
                                      '${S.t('Волна', 'Wave')}: ${track.title}',
                                );
                              },
                            ),
                            _DesktopMenuRow(
                              icon: Icons.playlist_add_rounded,
                              label: S.t('Добавить в плейлист', 'Add to playlist'),
                              onTap: () {
                                Navigator.pop(dlgCtx);
                                showAddToPlaylistDialog(
                                  context: context,
                                  track: track,
                                  library: library,
                                  auth: auth,
                                );
                              },
                            ),
                            if (currentPlaylistId != null)
                              _DesktopMenuRow(
                                icon: Icons.playlist_remove_rounded,
                                color: AkoryyColors.danger,
                                label: currentPlaylistId ==
                                        LibraryService.likedPlaylistId
                                    ? S.t('Убрать из любимых', 'Remove from Liked')
                                    : S.t('Убрать из плейлиста',
                                        'Remove from playlist'),
                                onTap: () async {
                                  Navigator.pop(dlgCtx);
                                  await library.removeTrackFromPlaylist(
                                    currentPlaylistId,
                                    track.id,
                                  );
                                },
                              ),
                            _DesktopMenuRow(
                              icon: isDownloaded
                                  ? Icons.delete_outline_rounded
                                  : Icons.download_rounded,
                              color: isDownloaded ? AkoryyColors.danger : null,
                              label: isDownloaded
                                  ? S.t('Удалить из локальных',
                                      'Remove from local')
                                  : isDownloadingThis
                                      ? '${S.t('Скачивание', 'Downloading')} ${(player.downloadProgress * 100).round()}%...'
                                      : S.t('Скачать в локальные',
                                          'Download locally'),
                              onTap: isDownloadingThis
                                  ? null
                                  : () async {
                                      if (isDownloaded) {
                                        await library.removeOfflineTrack(track);
                                        if (dlgCtx.mounted) {
                                          Navigator.pop(dlgCtx);
                                        }
                                      } else if (player.isDownloading ||
                                          player.isBatchDownloading) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(S.t(
                                                'Дождитесь окончания текущей загрузки',
                                                'Wait for the current download to finish',
                                              )),
                                            ),
                                          );
                                        }
                                      } else {
                                        final ok =
                                            await player.downloadTrack(track);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                ok
                                                    ? S.t(
                                                        'Трек сохранён в локальные («Скачанные»)',
                                                        'Track saved locally ("Downloads")',
                                                      )
                                                    : S.t(
                                                        'Не удалось скачать этот трек',
                                                        'Failed to download this track',
                                                      ),
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Divider(height: 1, color: dividerColor),
                            ),
                            _DesktopMenuRow(
                              icon: Icons.graphic_eq_rounded,
                              label: S.t('Эквалайзер', 'Equalizer'),
                              trailing: EqualizerService.instance.activeLabel(
                                isEn: LocaleService.instance.isEn,
                              ),
                              onTap: () {
                                Navigator.pop(dlgCtx);
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const EqualizerScreen(),
                                  ),
                                );
                              },
                            ),
                            _DesktopMenuRow(
                              icon: Icons.bedtime_outlined,
                              label: S.t('Таймер сна', 'Sleep timer'),
                              trailing: player.isSleepTimerActive
                                  ? player.formatRemainingSleep()
                                  : S.t('Выкл', 'Off'),
                              onTap: () {
                                Navigator.pop(dlgCtx);
                                showSleepTimerSheet(
                                    context: context, player: player);
                              },
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Divider(height: 1, color: dividerColor),
                            ),
                            _DesktopMenuRow(
                              icon: Icons.thumb_down_off_alt_rounded,
                              color: AkoryyColors.danger,
                              label: S.t('Дизлайк песне', 'Dislike song'),
                              onTap: () async {
                                Navigator.pop(dlgCtx);
                                await library.dislikeTrack(track);
                                if (player.currentTrack?.id == track.id) {
                                  player.playNext();
                                }
                              },
                            ),
                            _DesktopMenuRow(
                              icon: Icons.person_off_outlined,
                              color: AkoryyColors.danger,
                              label: S.t('Дизлайк автору', 'Dislike artist'),
                              onTap: () async {
                                Navigator.pop(dlgCtx);
                                await library.dislikeArtist(track.artist);
                                if (player.currentTrack != null &&
                                    library.isArtistDisliked(
                                        player.currentTrack!.artist)) {
                                  player.playNext();
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
    },
  );
}

class _DesktopMenuRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final String? trailing;
  final Color? color;
  final Color? iconColor;
  final VoidCallback? onTap;

  const _DesktopMenuRow({
    required this.icon,
    required this.label,
    this.trailing,
    this.color,
    this.iconColor,
    required this.onTap,
  });

  @override
  State<_DesktopMenuRow> createState() => _DesktopMenuRowState();
}

class _DesktopMenuRowState extends State<_DesktopMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isLight = ThemeService.instance.isLight;
    final fg = widget.color ?? AkoryyColors.textPrimary;
    final ic = widget.iconColor ?? fg;
    final hoverBg = isLight
        ? Colors.black.withValues(alpha: 0.06)
        : Colors.white.withValues(alpha: 0.09);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 18, color: ic),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              if (widget.trailing != null)
                Text(
                  widget.trailing!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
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
                style: TextStyle(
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
  AuthService? auth,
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
                      Text(
                        S.t('Добавить в плейлист', 'Add to playlist'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _promptCreatePlaylist(context, library, track, auth),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(S.t('Новый', 'New')),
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
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AkoryyColors.elevated,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: pl.tracks.isNotEmpty &&
                                pl.tracks.first.artworkUrl != null &&
                                pl.tracks.first.artworkUrl!.isNotEmpty
                            ? Image.network(
                                pl.tracks.first.artworkUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(
                                  pl.id == LibraryService.likedPlaylistId
                                      ? Icons.favorite_rounded
                                      : Icons.queue_music_rounded,
                                  color: AkoryyColors.textPrimary,
                                  size: 20,
                                ),
                              )
                            : Icon(
                                pl.id == LibraryService.likedPlaylistId
                                    ? Icons.favorite_rounded
                                    : Icons.queue_music_rounded,
                                color: AkoryyColors.textPrimary,
                                size: 20,
                              ),
                      ),
                      title: Text(pl.name),
                      subtitle: Text('${pl.tracks.length} ${S.t('треков', 'tracks')}'),
                      trailing: contains
                          ? Icon(Icons.check_rounded,
                              color: AkoryyColors.accent)
                          : null,
                      onTap: () async {
                        await library.addTrackToPlaylist(pl.id, track);
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(S.t('Добавлено в «${pl.name}»', 'Added to "${pl.name}"')),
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
  AuthService? auth,
) async {
  final limit = playlistLimitFor(auth?.profile);
  if (limit != null && library.userPlaylistCount >= limit) {
    await requireRole(
      context,
      user: auth?.profile,
      requiredRole: AppRole.vibe,
      featureName: S.t('Неограниченные плейлисты (лимит $limit)', 'Unlimited playlists (limit $limit)'),
      onOpenAuth: auth == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => LoginScreen(auth: auth)),
              ),
    );
    return;
  }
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
                      Text(
                        S.t('Таймер сна', 'Sleep timer'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        player.isSleepTimerActive
                            ? player.formatRemainingSleep()
                            : '${player.sleepSliderMinutes} ${S.t('мин', 'min')}',
                        style: TextStyle(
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
                            child: Text(S.t('Отключить', 'Turn off')),
                          ),
                        ),
                      if (player.isSleepTimerActive) const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            player.startSleepTimer(player.sleepSliderMinutes);
                            Navigator.pop(ctx);
                          },
                          child: Text(S.t('Запустить', 'Start')),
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
