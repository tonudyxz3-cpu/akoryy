import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/app_settings_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/track_skeleton_list.dart';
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
  final Set<MusicSource> _failedSources = {};

  /// Selected platforms for multi-search (Yandex Music when connected, YouTube Music, SoundCloud).
  final Set<MusicSource> _selectedSources =
      AkoryyMusicService.availableSources.toSet();
  bool _lastYandexEnabled = AppSettingsService.instance.isYandexMusicEnabled;

  /// Active result tab filter: null means "Все выбранные", otherwise a specific source.
  MusicSource? _activeResultTab;

  bool _isSearching = false;
  bool _hasSearched = false;
  bool _showNoSourceHint = false;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    AppSettingsService.instance.addListener(_onSettingsChanged);
  }

  void _onSettingsChanged() {
    final ymEnabled = AppSettingsService.instance.isYandexMusicEnabled;
    if (ymEnabled == _lastYandexEnabled) return;
    _lastYandexEnabled = ymEnabled;
    if (!mounted) return;
    setState(() {
      if (ymEnabled) {
        _selectedSources.add(MusicSource.yandexMusic);
      } else {
        _selectedSources.remove(MusicSource.yandexMusic);
        if (_activeResultTab == MusicSource.yandexMusic) {
          _activeResultTab = null;
        }
      }
    });
  }

  @override
  void dispose() {
    AppSettingsService.instance.removeListener(_onSettingsChanged);
    _controller.dispose();
    super.dispose();
  }

  List<MusicSource> get _orderedSelectedSources =>
      AkoryyMusicService.availableSources
          .where(_selectedSources.contains)
          .toList();

  void _toggleSource(MusicSource source) {
    setState(() {
      if (_selectedSources.contains(source)) {
        _selectedSources.remove(source);
        if (_activeResultTab == source) {
          _activeResultTab = null;
        }
      } else {
        _selectedSources.add(source);
      }
      _showNoSourceHint = _selectedSources.isEmpty;
    });

    final query = _controller.text.trim();
    if (_selectedSources.isEmpty) {
      _searchGeneration++;
      setState(() {
        _isSearching = false;
        _results.clear();
        _artists.clear();
        _failedSources.clear();
      });
    } else if (_hasSearched && query.isNotEmpty) {
      _runSearch(query);
    }
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    if (_selectedSources.isEmpty) {
      setState(() => _showNoSourceHint = true);
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.clearSnackBars();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(S.t('Выберите хотя бы один источник для поиска', 'Select at least one search source')),
        ),
      );
      return;
    }

    _controller.text = trimmed;
    _controller.selection =
        TextSelection.fromPosition(TextPosition(offset: trimmed.length));
    widget.library.addSearchQuery(trimmed);

    final gen = ++_searchGeneration;
    final sourcesSnapshot = Set<MusicSource>.from(_selectedSources);

    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _showNoSourceHint = false;
      _results.clear();
      _artists.clear();
      _failedSources.clear();
      if (_activeResultTab != null &&
          !sourcesSnapshot.contains(_activeResultTab)) {
        _activeResultTab = null;
      }
    });

    void applyResult(MultiSearchResult res) {
      if (!mounted || gen != _searchGeneration) return;
      for (final t in res.tracks) {
        widget.library.hydrateTrack(t);
      }

      setState(() {
        _results
          ..clear()
          ..addAll(res.tracks);
        _artists
          ..clear()
          ..addAll(res.artists);
        _failedSources
          ..clear()
          ..addAll(res.failedSources);
      });
    }

    try {
      final res = await widget.musicService.searchPlatforms(
        trimmed,
        sourcesSnapshot,
        onPartialResult: applyResult,
      );
      applyResult(res);
    } catch (e) {
      debugPrint('SearchScreen _runSearch error: $e');
      if (mounted && gen == _searchGeneration) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.clearSnackBars();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(S.t('Не удалось выполнить поиск. Попробуйте ещё раз.', 'Search failed. Please try again.')),
          ),
        );
      }
    } finally {
      if (mounted && gen == _searchGeneration) {
        setState(() => _isSearching = false);
      }
    }
  }

  Widget _avatarFallback() => Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          color: AkoryyColors.elevated,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.person_rounded,
          color: AkoryyColors.textPrimary,
          size: 28,
        ),
      );

  List<TrackItem> get _filteredResults {
    final visible = _results.where((t) => !widget.library.isHidden(t));
    if (_activeResultTab == null) {
      return visible
          .where((t) => _selectedSources.contains(t.musicSource))
          .toList();
    }
    return visible.where((t) => t.musicSource == _activeResultTab).toList();
  }

  int _countForSource(MusicSource source) => _results
      .where((t) => t.musicSource == source && !widget.library.isHidden(t))
      .length;

  Widget _buildSourceChips() {
    final available = AkoryyMusicService.availableSources;
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: available.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final src = available[index];
          final selected = _selectedSources.contains(src);
          return GestureDetector(
            onTap: () => _toggleSource(src),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? src.badgeColor.withValues(alpha: 0.16)
                    : AkoryyColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? src.badgeColor.withValues(alpha: 0.65)
                      : AkoryyColors.border,
                  width: selected ? 1.1 : 0.9,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    src.icon,
                    size: 14,
                    color: selected
                        ? src.badgeColor
                        : AkoryyColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    src.displayName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AkoryyColors.textPrimary
                          : AkoryyColors.textSecondary,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: src.badgeColor,
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildResultFilterTabs() {
    final selectedList = _orderedSelectedSources;
    if (selectedList.length <= 1) return const SizedBox.shrink();

    final totalCount = _results
        .where((t) => _selectedSources.contains(t.musicSource))
        .length;

    Widget buildTab({
      required String label,
      required int count,
      required bool active,
      required VoidCallback onTap,
      IconData? icon,
      Color? tint,
    }) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? AkoryyColors.textPrimary : AkoryyColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? AkoryyColors.textPrimary : AkoryyColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: active
                      ? AkoryyColors.bg
                      : (tint ?? AkoryyColors.textSecondary),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                '$label · $count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? AkoryyColors.bg : AkoryyColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        height: 32,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            buildTab(
              label: S.t('Все выбранные', 'All selected'),
              count: totalCount,
              active: _activeResultTab == null,
              onTap: () => setState(() => _activeResultTab = null),
            ),
            for (final src in selectedList) ...[
              const SizedBox(width: 8),
              buildTab(
                label: src.shortLabel,
                count: _countForSource(src),
                active: _activeResultTab == src,
                icon: src.icon,
                tint: src.badgeColor,
                onTap: () => setState(() => _activeResultTab = src),
              ),
            ],
          ],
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
        LocaleService.instance,
        AppSettingsService.instance,
      ]),
      builder: (context, _) {
        final visible = _filteredResults;
        final history = widget.library.searchHistory;
        final hasArtistSource =
            _selectedSources.contains(MusicSource.soundcloud) ||
                _selectedSources.contains(MusicSource.yandexMusic);
        final showArtists = _artists.isNotEmpty &&
            hasArtistSource &&
            (_activeResultTab == null ||
                _activeResultTab == MusicSource.soundcloud ||
                _activeResultTab == MusicSource.yandexMusic);

        return SafeArea(
          child: ResponsiveCenter(
            maxWidth: DesktopLayout.contentMaxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Text(
                  S.t('Поиск', 'Search'),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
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
                      hintText: S.t('Трек или исполнитель', 'Track or artist'),
                      hintStyle: TextStyle(
                        color: AkoryyColors.textSecondary,
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AkoryyColors.textSecondary,
                      ),
                      suffixIcon: _isSearching
                          ? Padding(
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
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: AkoryyColors.textSecondary,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _controller.clear();
                                    _searchGeneration++;
                                    setState(() {
                                      _results.clear();
                                      _artists.clear();
                                      _failedSources.clear();
                                      _hasSearched = false;
                                      _isSearching = false;
                                      _activeResultTab = null;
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
              const SizedBox(height: 10),
              _buildSourceChips(),
              if (_showNoSourceHint || _selectedSources.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AkoryyColors.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AkoryyColors.danger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: AkoryyColors.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            S.t('Выберите хотя бы один источник для поиска', 'Select at least one search source'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AkoryyColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              if (_hasSearched &&
                  (!_isSearching || _results.isNotEmpty) &&
                  _selectedSources.isNotEmpty)
                _buildResultFilterTabs(),
              if (_hasSearched &&
                  !_isSearching &&
                  _failedSources.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text(
                    S.t('Часть сервисов не ответила: ${_failedSources.map((s) => s.shortLabel).join(', ')}', 'Some platforms did not respond: ${_failedSources.map((s) => s.shortLabel).join(', ')}'),
                    style: TextStyle(
                      fontSize: 11,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),
              Expanded(
                child: (_isSearching && _results.isEmpty && _artists.isEmpty)
                    ? TrackSkeletonList(
                        showArtistsRow: hasArtistSource,
                      )
                    : !_hasSearched
                        ? history.isEmpty
                            ? Center(
                                child: Text(
                                  S.t('Введи запрос и нажми поиск', 'Enter a query and press search'),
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
                                    leading: Icon(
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
                                      icon: Icon(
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
                        : _selectedSources.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: EdgeInsets.all(32),
                                  child: Text(
                                    S.t('Выберите хотя бы одну платформу выше, чтобы увидеть результаты', 'Select at least one platform above to see results'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AkoryyColors.textSecondary,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              )
                            : visible.isEmpty && !showArtists
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(32),
                                      child: Text(
                                        _activeResultTab != null
                                            ? S.t('В ${_activeResultTab!.displayName} ничего не найдено по запросу «${_controller.text}»', 'Nothing found on ${_activeResultTab!.displayName} for "${_controller.text}"')
                                            : S.t('Ничего не найдено по запросу «${_controller.text}»', 'Nothing found for "${_controller.text}"'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AkoryyColors.textSecondary,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  )
                                : ListView(
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                        10, 4, 10, 24),
                                    children: [
                                      if (showArtists) ...[
                                        Padding(
                                          padding: EdgeInsets.fromLTRB(
                                              10, 4, 10, 8),
                                          child: Text(
                                            S.t('Исполнители', 'Artists'),
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  AkoryyColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          height: 98,
                                          child: ListView.builder(
                                            scrollDirection: Axis.horizontal,
                                            physics:
                                                const BouncingScrollPhysics(),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10),
                                            itemCount: _artists
                                                .where((a) => !widget.library
                                                    .isArtistDisliked(a.name))
                                                .length,
                                            itemBuilder: (context, i) {
                                              final visibleArtists = _artists
                                                  .where((a) => !widget.library
                                                      .isArtistDisliked(a.name))
                                                  .toList();
                                              final artist = visibleArtists[i];
                                              return GestureDetector(
                                                onTap: () {
                                                  Navigator.of(context).push(
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          ArtistScreen(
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
                                                        child: artist
                                                                    .avatarUrl !=
                                                                null
                                                            ? Image.network(
                                                                artist
                                                                    .avatarUrl!,
                                                                width: 62,
                                                                height: 62,
                                                                fit: BoxFit
                                                                    .cover,
                                                                errorBuilder: (
                                                                  _,
                                                                  _,
                                                                  _,
                                                                ) =>
                                                                    _avatarFallback(),
                                                              )
                                                            : _avatarFallback(),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        artist.name,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        textAlign:
                                                            TextAlign.center,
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
                                          isPlaying: isCurrent &&
                                              widget.player.isPlaying,
                                          onTap: () => widget.player.playTrack(
                                            track,
                                            fromList: visible,
                                            contextTitle: S.t('Поиск', 'Search'),
                                          ),
                                          onLikeTap: () =>
                                              widget.library.toggleLike(track),
                                          onAddToQueue: () =>
                                              widget.player.addToQueue(track),
                                          onMoreTap: () =>
                                              showTrackOptionsSheet(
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
          ),
        );
      },
    );
  }
}
