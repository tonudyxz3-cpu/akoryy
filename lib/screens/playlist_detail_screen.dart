import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/desktop_player_bar.dart';
import '../widgets/full_player_sheet.dart';
import '../widgets/mini_player.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';
import '../services/locale_service.dart';

enum _TrackSortMode { defaultOrder, byTitle, byArtist, byDuration }

class PlaylistDetailScreen extends StatefulWidget {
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

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  _TrackSortMode _sortMode = _TrackSortMode.defaultOrder;
  bool _showSearch = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<TrackItem> _applySortAndFilter(List<TrackItem> raw) {
    final q = _searchCtrl.text.trim().toLowerCase();
    var list = q.isEmpty
        ? List<TrackItem>.from(raw)
        : raw
            .where((t) =>
                t.title.toLowerCase().contains(q) ||
                t.artist.toLowerCase().contains(q))
            .toList();

    switch (_sortMode) {
      case _TrackSortMode.byTitle:
        list.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case _TrackSortMode.byArtist:
        list.sort(
            (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case _TrackSortMode.byDuration:
        list.sort((a, b) => a.durationSec.compareTo(b.durationSec));
        break;
      case _TrackSortMode.defaultOrder:
        break;
    }
    return list;
  }

  void _openSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AkoryyColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget item(IconData icon, String label, _TrackSortMode mode) {
          final active = _sortMode == mode;
          return InkWell(
            onTap: () {
              setState(() => _sortMode = mode);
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
                      item(Icons.sort_rounded, S.t('По умолчанию', 'Default'),
                          _TrackSortMode.defaultOrder),
                      item(Icons.title_rounded, S.t('Название', 'Title'),
                          _TrackSortMode.byTitle),
                      item(Icons.person_outline_rounded, S.t('Исполнитель', 'Artist'),
                          _TrackSortMode.byArtist),
                      item(Icons.schedule_rounded, S.t('Длительность', 'Duration'),
                          _TrackSortMode.byDuration),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AkoryyColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${tracks.length} ${S.t('треков', 'tracks')}',
                        style: TextStyle(
                          fontSize: 13,
                          color: AkoryyColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Dual Play / Shuffle capsule
                Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(26),
                          ),
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            if (tracks.isNotEmpty) {
                              widget.player.playTrack(
                                tracks.first,
                                fromList: tracks,
                                contextTitle: title,
                                isLikedContext:
                                    widget.playlist?.id == LibraryService.likedPlaylistId,
                              );
                            }
                          },
                          child: const Center(
                            child: Icon(Icons.play_arrow_outlined, size: 26),
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 24,
                        color: AkoryyColors.border,
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(26),
                          ),
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            if (tracks.isNotEmpty) {
                              if (!widget.player.isShuffle) {
                                widget.player.toggleShuffle();
                              }
                              widget.player.playTrack(
                                tracks.first,
                                fromList: tracks,
                                contextTitle: title,
                                isLikedContext:
                                    widget.playlist?.id == LibraryService.likedPlaylistId,
                              );
                            }
                          },
                          child: const Center(
                            child: Icon(Icons.shuffle_rounded, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (currentPlaylist != null && !currentPlaylist.isSystem) ...[
                  _SheetRow(
                    icon: Icons.edit_outlined,
                    label: S.t('Переименовать', 'Rename'),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _promptRename(context, currentPlaylist);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                _SheetRow(
                  icon: Icons.copy_rounded,
                  label: S.t('Сохранить списком (Текст)', 'Copy as text list'),
                  onTap: () async {
                    final text =
                        widget.library.exportPlaylistAsText(title, tracks);
                    await Clipboard.setData(ClipboardData(text: text));
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(S.t('Список треков скопирован', 'Track list copied')),
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                _SheetRow(
                  icon: Icons.code_rounded,
                  label: S.t('Экспорт кодом (akoryy)', 'Export code (akoryy)'),
                  onTap: () async {
                    final jsonStr =
                        widget.library.exportPlaylistAsJson(title, tracks);
                    await Clipboard.setData(ClipboardData(text: jsonStr));
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(S.t('Код плейлиста скопирован', 'Playlist code copied')),
                        ),
                      );
                    }
                  },
                ),
                if (currentPlaylist != null && !currentPlaylist.isSystem) ...[
                  const SizedBox(height: 8),
                  _SheetRow(
                    icon: Icons.delete_outline_rounded,
                    label: S.t('Удалить', 'Delete'),
                    color: AkoryyColors.danger,
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await widget.library.deletePlaylist(currentPlaylist.id);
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
        title: Text(S.t('Переименовать', 'Rename')),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: Text(S.t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, controller.text),
            child: Text(S.t('Сохранить', 'Save')),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await widget.library.renamePlaylist(pl.id, name);
    }
  }

  Future<void> _handleDownloadAll(
    BuildContext context,
    List<TrackItem> tracks,
    String batchId,
  ) async {
    if (tracks.isEmpty) return;

    if (widget.player.isBatchDownloading &&
        widget.player.batchDownloadId == batchId) {
      widget.player.cancelBatchDownload();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              S.t('Останавливаем загрузку...', 'Stopping download...'),
            ),
          ),
        );
      }
      return;
    }

    if (widget.player.isDownloading || widget.player.isBatchDownloading) {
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
      return;
    }

    final res = await widget.player.downloadTracks(tracks, batchId: batchId);
    if (res == null || !context.mounted) return;

    final String msg;
    if (res.downloaded == 0 && res.failed == 0 && !res.cancelled) {
      msg = S.t(
        'Все треки уже скачаны в локальные',
        'All tracks are already downloaded locally',
      );
    } else if (res.cancelled) {
      msg = S.t(
        'Загрузка отменена · скачано: ${res.downloaded}',
        'Download cancelled · saved: ${res.downloaded}',
      );
    } else if (res.failed > 0) {
      msg = S.t(
        'Скачано: ${res.downloaded}, не удалось: ${res.failed}',
        'Downloaded: ${res.downloaded}, failed: ${res.failed}',
      );
    } else {
      msg = S.t(
        'Скачано в локальные: ${res.downloaded}',
        'Downloaded locally: ${res.downloaded}',
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _buildDownloadAllButton(
    BuildContext context,
    List<TrackItem> tracks,
    String batchId, {
    required double height,
    bool expand = false,
  }) {
    final isDownloadingThisBatch = widget.player.isBatchDownloading &&
        widget.player.batchDownloadId == batchId;
    final downloadedCount = tracks
        .where((t) => t.isDownloaded || widget.library.isDownloaded(t.id))
        .length;
    final allDownloaded =
        tracks.isNotEmpty && downloadedCount == tracks.length;

    final button = SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          backgroundColor: isDownloadingThisBatch
              ? AkoryyColors.accent.withValues(alpha: 0.12)
              : AkoryyColors.surface,
          foregroundColor: allDownloaded || isDownloadingThisBatch
              ? AkoryyColors.accent
              : AkoryyColors.textPrimary,
          side: BorderSide(
            color: allDownloaded || isDownloadingThisBatch
                ? AkoryyColors.accent.withValues(alpha: 0.6)
                : AkoryyColors.border,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
        onPressed: tracks.isEmpty
            ? null
            : () => _handleDownloadAll(context, tracks, batchId),
        icon: isDownloadingThisBatch
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AkoryyColors.accent,
                ),
              )
            : Icon(
                allDownloaded
                    ? Icons.download_done_rounded
                    : Icons.download_rounded,
                size: 20,
              ),
        label: Text(
          isDownloadingThisBatch
              ? S.t(
                  'Отмена (${widget.player.batchDownloadCompleted}/${widget.player.batchDownloadTotal})',
                  'Cancel (${widget.player.batchDownloadCompleted}/${widget.player.batchDownloadTotal})',
                )
              : allDownloaded
                  ? S.t('Все скачаны', 'All downloaded')
                  : S.t('Скачать все', 'Download all'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
    return button;
  }

  Widget _buildBatchProgressBanner(String batchId) {
    final isDownloadingThisBatch = widget.player.isBatchDownloading &&
        widget.player.batchDownloadId == batchId;
    if (!isDownloadingThisBatch) return const SizedBox.shrink();

    final currentTitle = widget.player.batchCurrentTrackTitle ?? '';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AkoryyColors.accent.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  currentTitle.isEmpty
                      ? S.t('Скачивание плейлиста...', 'Downloading playlist...')
                      : '${S.t('Скачивание', 'Downloading')}: $currentTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${widget.player.batchDownloadCompleted}/${widget.player.batchDownloadTotal}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AkoryyColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: widget.player.batchDownloadFraction,
              minHeight: 4,
              backgroundColor: AkoryyColors.elevated,
              valueColor: AlwaysStoppedAnimation<Color>(AkoryyColors.accent),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, widget.player]),
      builder: (context, _) {
        final Playlist? currentPlaylist = widget.isOfflineView ||
                widget.isRecentView ||
                widget.playlist == null
            ? null
            : widget.library.playlists.firstWhere(
                (p) => p.id == widget.playlist!.id,
                orElse: () => widget.playlist!,
              );

        final String title = widget.isOfflineView
            ? S.t('Скачанные', 'Downloaded')
            : widget.isRecentView
                ? S.t('Недавние', 'Recent')
                : (currentPlaylist?.name ?? '');
        final List<TrackItem> rawTracks = widget.isOfflineView
            ? widget.library.offlineTracks
            : widget.isRecentView
                ? widget.library.recentTracks
                : (currentPlaylist?.tracks ?? []);
        final tracks = _applySortAndFilter(rawTracks);
        final isLikedPlaylist =
            currentPlaylist?.id == LibraryService.likedPlaylistId;

        final isDesktop = MediaQuery.sizeOf(context).width >= 840;

        return Scaffold(
          bottomNavigationBar: isDesktop
              ? DesktopPlayerBar(
                  player: widget.player,
                  library: widget.library,
                  onOpenFullPlayer: () => openFullPlayer(
                    context: context,
                    player: widget.player,
                    library: widget.library,
                  ),
                )
              : SafeArea(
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
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.contentMaxWidth,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  DesktopLayout.horizontalPadding(context),
                  isDesktop ? 18 : 12,
                  DesktopLayout.horizontalPadding(context),
                  28,
                ),
                children: [
                // Floating circular top actions
                Row(
                  children: [
                    _CircleIconBtn(
                      icon: Icons.chevron_left_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    _CircleIconBtn(
                      icon: Icons.search_rounded,
                      active: _showSearch,
                      onTap: () {
                        setState(() {
                          _showSearch = !_showSearch;
                          if (!_showSearch) _searchCtrl.clear();
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    _CircleIconBtn(
                      icon: Icons.filter_alt_outlined,
                      active: _sortMode != _TrackSortMode.defaultOrder,
                      onTap: _openSortSheet,
                    ),
                    const SizedBox(width: 8),
                    _CircleIconBtn(
                      icon: Icons.more_vert_rounded,
                      onTap: () => _openPlaylistSheet(
                        context,
                        title,
                        rawTracks,
                        currentPlaylist,
                      ),
                    ),
                  ],
                ),
                if (_showSearch) ...[
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: S.t('Найти трек в плейлисте...', 'Find a track in playlist...'),
                        hintStyle: TextStyle(
                          color: AkoryyColors.textSecondary,
                          fontSize: 14,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AkoryyColors.textSecondary,
                        ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
                if (isDesktop) ...[
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        width: 184,
                        height: 184,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AkoryyColors.accent.withValues(alpha: 0.34),
                              AkoryyColors.surface,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AkoryyColors.border),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 28,
                              offset: Offset(0, 12),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: rawTracks.isNotEmpty &&
                                rawTracks.first.artworkUrl != null &&
                                rawTracks.first.artworkUrl!.isNotEmpty
                            ? Image.network(
                                rawTracks.first.artworkUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Center(
                                  child: Icon(
                                    isLikedPlaylist
                                        ? Icons.favorite_rounded
                                        : Icons.queue_music_rounded,
                                    size: 64,
                                    color: AkoryyColors.textPrimary,
                                  ),
                                ),
                              )
                            : Center(
                                child: Icon(
                                  widget.isOfflineView
                                      ? Icons.download_rounded
                                      : widget.isRecentView
                                          ? Icons.history_rounded
                                          : isLikedPlaylist
                                              ? Icons.favorite_rounded
                                              : Icons.queue_music_rounded,
                                  size: 64,
                                  color: AkoryyColors.textPrimary,
                                ),
                              ),
                      ),
                      const SizedBox(width: 28),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isLikedPlaylist
                                  ? S.t('КОЛЛЕКЦИЯ', 'COLLECTION')
                                  : S.t('ПЛЕЙЛИСТ', 'PLAYLIST'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 42,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.0,
                                height: 1.08,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${rawTracks.length} ${S.t('треков', 'tracks')}',
                              style: TextStyle(
                                fontSize: 14,
                                color: AkoryyColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                SizedBox(
                                  height: 46,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 26),
                                    ),
                                    onPressed: tracks.isEmpty
                                        ? null
                                        : () => widget.player.playTrack(
                                              tracks.first,
                                              fromList: tracks,
                                              contextTitle: title,
                                              isLikedContext: isLikedPlaylist,
                                            ),
                                    icon: const Icon(Icons.play_arrow_rounded,
                                        size: 22),
                                    label: Text(S.t('Слушать', 'Play')),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                _CircleIconBtn(
                                  size: 46,
                                  icon: Icons.shuffle_rounded,
                                  active: widget.player.isShuffle,
                                  onTap: () {
                                    widget.player.toggleShuffle();
                                    if (tracks.isNotEmpty &&
                                        widget.player.currentTrack == null) {
                                      widget.player.playTrack(
                                        tracks.first,
                                        fromList: tracks,
                                        contextTitle: title,
                                        isLikedContext: isLikedPlaylist,
                                      );
                                    }
                                  },
                                ),
                                if (!widget.isOfflineView) ...[
                                  const SizedBox(width: 10),
                                  _buildDownloadAllButton(
                                    context,
                                    tracks,
                                    currentPlaylist?.id ??
                                        (widget.isRecentView
                                            ? 'recent'
                                            : 'playlist'),
                                    height: 46,
                                  ),
                                ],
                              ],
                            ),
                            if (!widget.isOfflineView)
                              _buildBatchProgressBanner(
                                currentPlaylist?.id ??
                                    (widget.isRecentView
                                        ? 'recent'
                                        : 'playlist'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        Text(
                          S.t('НАЗВАНИЕ', 'TITLE'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          S.t('ВРЕМЯ', 'TIME'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                  ),
                  Divider(color: AkoryyColors.border, height: 1),
                ] else ...[
                const SizedBox(height: 22),
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: rawTracks.isNotEmpty &&
                            rawTracks.first.artworkUrl != null &&
                            rawTracks.first.artworkUrl!.isNotEmpty
                        ? Image.network(
                            rawTracks.first.artworkUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              widget.isOfflineView
                                  ? Icons.download_rounded
                                  : widget.isRecentView
                                      ? Icons.history_rounded
                                      : isLikedPlaylist
                                          ? Icons.favorite_rounded
                                          : Icons.queue_music_rounded,
                              size: 42,
                              color: AkoryyColors.textPrimary,
                            ),
                          )
                        : Icon(
                            widget.isOfflineView
                                ? Icons.download_rounded
                                : widget.isRecentView
                                    ? Icons.history_rounded
                                    : isLikedPlaylist
                                        ? Icons.favorite_rounded
                                        : Icons.queue_music_rounded,
                            size: 42,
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
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '${rawTracks.length} ${S.t('треков', 'tracks')}',
                    style: TextStyle(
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
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () => widget.player.playTrack(
                                    tracks.first,
                                    fromList: tracks,
                                    contextTitle: title,
                                    isLikedContext: isLikedPlaylist,
                                  ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
                          label: Text(S.t('Слушать', 'Play')),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _CircleIconBtn(
                      size: 50,
                      icon: Icons.shuffle_rounded,
                      active: widget.player.isShuffle,
                      onTap: () {
                        widget.player.toggleShuffle();
                        if (tracks.isNotEmpty &&
                            widget.player.currentTrack == null) {
                          widget.player.playTrack(
                            tracks.first,
                            fromList: tracks,
                            contextTitle: title,
                            isLikedContext: isLikedPlaylist,
                          );
                        }
                      },
                    ),
                  ],
                ),
                if (!widget.isOfflineView && tracks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildDownloadAllButton(
                    context,
                    tracks,
                    currentPlaylist?.id ??
                        (widget.isRecentView ? 'recent' : 'playlist'),
                    height: 44,
                    expand: true,
                  ),
                  _buildBatchProgressBanner(
                    currentPlaylist?.id ??
                        (widget.isRecentView ? 'recent' : 'playlist'),
                  ),
                ],
                ],
                const SizedBox(height: 18),
                if (tracks.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        S.t('Здесь пока нет треков', 'No tracks here yet'),
                        style: TextStyle(
                          color: AkoryyColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  )
                else
                  ...tracks.map((track) {
                    final isCurrent = widget.player.currentTrack?.id == track.id;
                    return TrackTile(
                      track: track,
                      isCurrent: isCurrent,
                      isPlaying: isCurrent && widget.player.isPlaying,
                      onTap: () => widget.player.playTrack(
                        track,
                        fromList: tracks,
                        contextTitle: title,
                        isLikedContext: isLikedPlaylist,
                      ),
                      onLikeTap: () => widget.library.toggleLike(track),
                      onAddToQueue: () => widget.player.addToQueue(track),
                      onMoreTap: () => showTrackOptionsSheet(
                        context: context,
                        track: track,
                        library: widget.library,
                        player: widget.player,
                        currentPlaylistId: currentPlaylist?.id,
                      ),
                    );
                  }),
              ],
              ),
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
    this.size = 40,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? AkoryyColors.accent : AkoryyColors.surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: active ? AkoryyColors.accent : AkoryyColors.border,
          ),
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
  final Color? color;
  final VoidCallback onTap;

  const _SheetRow({
    required this.icon,
    required this.label,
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
          ],
        ),
      ),
    );
  }
}
