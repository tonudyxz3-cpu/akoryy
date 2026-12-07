import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/library_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/track_tile.dart';
import 'artist_screen.dart';

class SearchScreen extends StatefulWidget {
  final AkoryyMusicService musicService;
  final LibraryService library;
  final PlayerController player;

  const SearchScreen({
    super.key,
    required this.musicService,
    required this.library,
    required this.player,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<TrackItem> _results = [];
  final List<ArtistProfile> _artists = [];

  int _sourceFilter = 1; // 1: SoundCloud, 2: YT Music, 3: Яндекс, 4: Spotify
  bool _isSearching = false;
  bool _hasSearched = false;
  int _searchGeneration = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _sourceLabel {
    switch (_sourceFilter) {
      case 2:
        return 'YT Music';
      case 3:
        return 'Яндекс';
      case 4:
        return 'Spotify';
      default:
        return 'SoundCloud';
    }
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    _controller.text = trimmed;
    _controller.selection =
        TextSelection.fromPosition(TextPosition(offset: trimmed.length));
    widget.library.addSearchQuery(trimmed);

    final gen = ++_searchGeneration;
    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      List<TrackItem> found = [];
      List<ArtistProfile> artists = [];

      if (_sourceFilter == 2) {
        found = await widget.musicService.searchYouTubeMusic(trimmed);
      } else if (_sourceFilter == 3) {
        found = await widget.musicService.searchYandexMusic(trimmed);
      } else if (_sourceFilter == 4) {
        found = await widget.musicService.searchSpotify(trimmed);
      } else {
        final res = await Future.wait([
          widget.musicService.searchSoundCloud(trimmed),
          widget.musicService.searchSoundCloudArtists(trimmed),
        ]);
        found = res[0] as List<TrackItem>;
        artists = res[1] as List<ArtistProfile>;
      }

      if (!mounted || gen != _searchGeneration) return;
      for (final t in found) {
        widget.library.hydrateTrack(t);
      }

      setState(() {
        _results
          ..clear()
          ..addAll(found);
        _artists
          ..clear()
          ..addAll(artists);
      });
    } finally {
      if (mounted && gen == _searchGeneration) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _openSourcePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AkoryyColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        Widget item(String title, IconData icon, int index) {
          final selected = _sourceFilter == index;
          return InkWell(
            onTap: () {
              setState(() => _sourceFilter = index);
              Navigator.pop(ctx);
              if (_controller.text.trim().isNotEmpty) {
                _runSearch(_controller.text);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: selected ? AkoryyColors.elevated : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: AkoryyColors.textPrimary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(Icons.check_rounded,
                        size: 20, color: AkoryyColors.accent),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                item('SoundCloud', Icons.cloud_outlined, 1),
                const SizedBox(height: 6),
                item('YouTube Music', Icons.play_circle_outline_rounded, 2),
                const SizedBox(height: 6),
                item('Яндекс Музыка', Icons.music_note_rounded, 3),
                const SizedBox(height: 6),
                item('Spotify', Icons.album_outlined, 4),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _avatarFallback() => Container(
        width: 62,
        height: 62,
        decoration: const BoxDecoration(
          color: AkoryyColors.elevated,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.person_rounded,
          color: AkoryyColors.textPrimary,
          size: 28,
        ),
      );

  List<TrackItem> get _filteredResults {
    if (_sourceFilter == 2) {
      return _results.where((t) => t.source == 'YT Music').toList();
    }
    if (_sourceFilter == 3) {
      return _results.where((t) => t.source == 'Яндекс').toList();
    }
    if (_sourceFilter == 4) {
      return _results.where((t) => t.source == 'Spotify').toList();
    }
    return _results.where((t) => t.isSoundCloud).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, widget.player]),
      builder: (context, _) {
        final visible = _filteredResults;
        final history = widget.library.searchHistory;

        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Text(
                  'Поиск',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: TextField(
                          controller: _controller,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _runSearch,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Трек или исполнитель',
                            hintStyle: const TextStyle(
                              color: AkoryyColors.textSecondary,
                              fontSize: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: AkoryyColors.textSecondary,
                            ),
                            suffixIcon: _isSearching
                                ? const Padding(
                                    padding: EdgeInsets.all(13),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AkoryyColors.accent,
                                      ),
                                    ),
                                  )
                                : _controller.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          color: AkoryyColors.textSecondary,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _controller.clear();
                                          setState(() {
                                            _results.clear();
                                            _artists.clear();
                                            _hasSearched = false;
                                          });
                                        },
                                      )
                                    : null,
                            border: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _openSourcePicker,
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _sourceLabel,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: AkoryyColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _isSearching && visible.isEmpty && _artists.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AkoryyColors.accent,
                        ),
                      )
                    : !_hasSearched
                        ? history.isEmpty
                            ? const Center(
                                child: Text(
                                  'Введи запрос и нажми поиск',
                                  style: TextStyle(
                                    color: AkoryyColors.textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(20, 4, 20, 24),
                                itemCount: history.length,
                                itemBuilder: (context, i) {
                                  final q = history[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.history_rounded,
                                      size: 20,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                    title: Text(
                                      q,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: AkoryyColors.textSecondary,
                                      ),
                                      onPressed: () =>
                                          widget.library.removeSearchQuery(q),
                                    ),
                                    onTap: () => _runSearch(q),
                                  );
                                },
                              )
                        : visible.isEmpty && _artists.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Text(
                                    'Ничего не найдено по запросу «${_controller.text}»',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AkoryyColors.textSecondary,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              )
                            : ListView(
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(10, 4, 10, 24),
                                children: [
                                  if (_artists.isNotEmpty &&
                                      _sourceFilter == 1) ...[
                                    const Padding(
                                      padding:
                                          EdgeInsets.fromLTRB(10, 4, 10, 8),
                                      child: Text(
                                        'Исполнители',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: AkoryyColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      height: 98,
                                      child: ListView.builder(
                                        scrollDirection: Axis.horizontal,
                                        physics: const BouncingScrollPhysics(),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10),
                                        itemCount: _artists.length,
                                        itemBuilder: (context, i) {
                                          final artist = _artists[i];
                                          return GestureDetector(
                                            onTap: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) => ArtistScreen(
                                                    initialProfile: artist,
                                                    artistName: artist.name,
                                                    artistId: artist.id,
                                                    musicService:
                                                        widget.musicService,
                                                    library: widget.library,
                                                    player: widget.player,
                                                  ),
                                                ),
                                              );
                                            },
                                            child: Container(
                                              width: 78,
                                              margin: const EdgeInsets.only(
                                                  right: 12),
                                              child: Column(
                                                children: [
                                                  ClipOval(
                                                    child: artist.avatarUrl !=
                                                            null
                                                        ? Image.network(
                                                            artist.avatarUrl!,
                                                            width: 62,
                                                            height: 62,
                                                            fit: BoxFit.cover,
                                                            errorBuilder: (_,
                                                                    _, _) =>
                                                                _avatarFallback(),
                                                          )
                                                        : _avatarFallback(),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    artist.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  ...visible.map((track) {
                                    final isCurrent =
                                        widget.player.currentTrack?.id ==
                                            track.id;
                                    return TrackTile(
                                      track: track,
                                      isCurrent: isCurrent,
                                      isPlaying:
                                          isCurrent && widget.player.isPlaying,
                                      onTap: () => widget.player
                                          .playTrack(track, fromList: visible),
                                      onLikeTap: () =>
                                          widget.library.toggleLike(track),
                                      onMoreTap: () => showTrackOptionsSheet(
                                        context: context,
                                        track: track,
                                        library: widget.library,
                                        player: widget.player,
                                      ),
                                    );
                                  }),
                                ],
                              ),
              ),
            ],
          ),
        );
      },
    );
  }
}
