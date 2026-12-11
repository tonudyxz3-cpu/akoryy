import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';

class ImportedPlaylistData {
  final String? title;
  final List<TrackItem> tracks;
  final String? error;

  const ImportedPlaylistData({
    this.title,
    required this.tracks,
    this.error,
  });
}

class MultiSearchResult {
  final List<TrackItem> tracks;
  final List<ArtistProfile> artists;
  final Set<MusicSource> failedSources;

  const MultiSearchResult({
    required this.tracks,
    this.artists = const [],
    this.failedSources = const {},
  });
}

class _CachedStreamEntry {
  final List<ResolvedStream> streams;
  final DateTime expiresAt;

  _CachedStreamEntry(this.streams, this.expiresAt);

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class AkoryyMusicService {
  YoutubeExplode _yt = YoutubeExplode();
  String? _scClientId;
  final Map<String, _CachedStreamEntry> _streamCache = {};

  static const String browserUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String mobileUa =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const Map<String, String> _scHeaders = {
    'User-Agent': browserUa,
    'Accept': 'application/json, text/plain, */*',
  };

  static String formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }

  /// Pre-warms SoundCloud client_id on app startup so first playback has zero delay.
  Future<void> warmUp() async {
    await _getSoundCloudClientId();
  }

  /// Extracts SoundCloud client_id from m.soundcloud.com __NEXT_DATA__
  /// (which works reliably without needing third-party CORS proxies).
  Future<String?> _getSoundCloudClientId({bool forceRefresh = false}) async {
    if (_scClientId != null && !forceRefresh) return _scClientId;
    _scClientId = null;

    try {
      final res = await http
          .get(
            Uri.parse('https://m.soundcloud.com'),
            headers: {'User-Agent': mobileUa},
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final nextData = RegExp(
          r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
        ).firstMatch(res.body);
        if (nextData != null) {
          final jsonStr = nextData.group(1)!;
          final tokens = RegExp(r'"([a-zA-Z0-9]{32})"')
              .allMatches(jsonStr)
              .map((m) => m.group(1)!)
              .toSet();
          for (final token in tokens) {
            // Skip hex-only MD5 hashes; SC client_ids are mixed-case alphanumeric.
            if (RegExp(r'[A-Z]').hasMatch(token) &&
                RegExp(r'[a-z]').hasMatch(token)) {
              _scClientId = token;
              return _scClientId;
            }
          }
          if (tokens.isNotEmpty) {
            _scClientId = tokens.first;
            return _scClientId;
          }
        }
      }
    } catch (e) {
      debugPrint('SC client_id fetch error: $e');
    }

    return null;
  }

  Future<List<TrackItem>> searchSoundCloud(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    String? clientId = await _getSoundCloudClientId();
    if (clientId == null) return [];

    http.Response? res = await _querySoundCloudSearch(trimmed, clientId);
    if (res != null && res.statusCode == 401) {
      clientId = await _getSoundCloudClientId(forceRefresh: true);
      if (clientId != null) {
        res = await _querySoundCloudSearch(trimmed, clientId);
      }
    }

    if (res == null || res.statusCode != 200) return [];

    try {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final collection = (data['collection'] as List?) ?? [];
      final results = <TrackItem>[];

      for (final item in collection) {
        final track = _parseSoundCloudTrack(item as Map<String, dynamic>);
        if (track != null) results.add(track);
      }
      return results;
    } catch (e) {
      debugPrint('SC parse error: $e');
      return [];
    }
  }

  TrackItem? _parseSoundCloudTrack(Map<String, dynamic> item) {
    if (item['policy'] == 'BLOCK' || item['policy'] == 'SNIP') return null;

    final transcodings = (item['media']?['transcodings'] as List?) ?? [];
    String? selectedUrl;

    for (final t in transcodings) {
      if (t['format']?['protocol'] == 'progressive') {
        selectedUrl = t['url'] as String?;
        break;
      }
    }
    selectedUrl ??= transcodings
        .where((t) =>
            t['format']?['protocol'] == 'hls' &&
            ((t['format']?['mime_type'] as String?) ?? '').contains('mp4'))
        .map((t) => t['url'] as String?)
        .firstOrNull;
    selectedUrl ??= transcodings
        .where((t) => t['format']?['protocol'] == 'hls')
        .map((t) => t['url'] as String?)
        .firstOrNull;

    if (selectedUrl == null) return null;

    final ms = (item['duration'] as int?) ?? 180000;
    final dur = Duration(milliseconds: ms);
    final rawArt = item['artwork_url'] as String?;
    final remoteId = item['id'].toString();
    final user = item['user'] as Map<String, dynamic>?;
    final rawAvatar = user?['avatar_url'] as String?;

    return TrackItem(
      id: 'sc_$remoteId',
      remoteId: remoteId,
      title: (item['title'] as String?) ?? 'Без названия',
      artist: (user?['username'] as String?) ?? 'SoundCloud',
      source: 'SoundCloud',
      duration: formatDuration(dur),
      durationSec: dur.inSeconds,
      artworkUrl: rawArt?.replaceAll('-large', '-t500x500'),
      streamTranscodingUrl: selectedUrl,
      artistId: user?['id']?.toString(),
      artistAvatarUrl: rawAvatar?.replaceAll('-large', '-t500x500'),
      playbackCount: (item['playback_count'] as int?) ?? 0,
    );
  }

  Future<List<ArtistProfile>> searchSoundCloudArtists(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    String? clientId = await _getSoundCloudClientId();
    if (clientId == null) return [];

    final uri = Uri.parse(
      'https://api-v2.soundcloud.com/search/users'
      '?q=${Uri.encodeComponent(trimmed)}&client_id=$clientId&limit=10',
    );
    try {
      var res =
          await http.get(uri, headers: _scHeaders).timeout(const Duration(seconds: 5));
      if (res.statusCode == 401) {
        clientId = await _getSoundCloudClientId(forceRefresh: true);
        if (clientId == null) return [];
        res = await http
            .get(
              Uri.parse(
                'https://api-v2.soundcloud.com/search/users'
                '?q=${Uri.encodeComponent(trimmed)}&client_id=$clientId&limit=10',
              ),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 5));
      }
      if (res.statusCode != 200) return [];

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final collection = (data['collection'] as List?) ?? [];
      final artists = collection.map((u) {
        final rawAvatar = u['avatar_url'] as String?;
        return ArtistProfile(
          id: u['id'].toString(),
          name: (u['username'] as String?) ?? 'Артист',
          avatarUrl: rawAvatar?.replaceAll('-large', '-t500x500'),
          followersCount: (u['followers_count'] as int?) ?? 0,
          trackCount: (u['track_count'] as int?) ?? 0,
        );
      }).toList();

      // Prefer artists who actually have tracks uploaded
      artists.sort((a, b) {
        final aHas = a.trackCount > 0 ? 1 : 0;
        final bHas = b.trackCount > 0 ? 1 : 0;
        if (aHas != bHas) return bHas.compareTo(aHas);
        return b.followersCount.compareTo(a.followersCount);
      });
      return artists;
    } catch (e) {
      debugPrint('SC artist search error: $e');
      return [];
    }
  }

  Future<ArtistProfile?> getSoundCloudArtistProfile(String userId) async {
    final clientId = await _getSoundCloudClientId();
    if (clientId == null) return null;
    try {
      final res = await http
          .get(
            Uri.parse(
                'https://api-v2.soundcloud.com/users/$userId?client_id=$clientId'),
            headers: _scHeaders,
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final u = jsonDecode(res.body) as Map<String, dynamic>;
      final rawAvatar = u['avatar_url'] as String?;
      return ArtistProfile(
        id: u['id'].toString(),
        name: (u['username'] as String?) ?? 'Артист',
        avatarUrl: rawAvatar?.replaceAll('-large', '-t500x500'),
        followersCount: (u['followers_count'] as int?) ?? 0,
        trackCount: (u['track_count'] as int?) ?? 0,
      );
    } catch (e) {
      debugPrint('SC artist profile error: $e');
      return null;
    }
  }

  Future<List<TrackItem>> getSoundCloudArtistTracks(String userId) async {
    final clientId = await _getSoundCloudClientId();
    if (clientId == null) return [];
    try {
      final byId = <String, TrackItem>{};

      void addFromJsonList(List? collection) {
        if (collection == null) return;
        for (final item in collection) {
          if (item is Map<String, dynamic>) {
            final parsed = _parseSoundCloudTrack(item);
            if (parsed != null) {
              byId[parsed.id] = parsed;
            }
          }
        }
      }

      // 1. Fetch official SoundCloud top tracks + first page of all tracks in parallel
      final initial = await Future.wait([
        http
            .get(
              Uri.parse(
                  'https://api-v2.soundcloud.com/users/$userId/toptracks?client_id=$clientId&limit=50'),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 6))
            .catchError((_) => http.Response('', 500)),
        http
            .get(
              Uri.parse(
                  'https://api-v2.soundcloud.com/users/$userId/tracks?client_id=$clientId&limit=100'),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 6))
            .catchError((_) => http.Response('', 500)),
      ]);

      if (initial[0].statusCode == 200) {
        final topData = jsonDecode(initial[0].body) as Map<String, dynamic>;
        addFromJsonList(topData['collection'] as List?);
      }

      String? nextHref;
      if (initial[1].statusCode == 200) {
        final allData = jsonDecode(initial[1].body) as Map<String, dynamic>;
        addFromJsonList(allData['collection'] as List?);
        nextHref = allData['next_href'] as String?;
      }

      // 2. Follow up to 2 more pages so older hits are included in popularity sort
      for (int page = 0; page < 2 && nextHref != null; page++) {
        final sep = nextHref.contains('?') ? '&' : '?';
        final pageRes = await http
            .get(
              Uri.parse('$nextHref${sep}client_id=$clientId'),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 6));
        if (pageRes.statusCode != 200) break;
        final pageData = jsonDecode(pageRes.body) as Map<String, dynamic>;
        addFromJsonList(pageData['collection'] as List?);
        nextHref = pageData['next_href'] as String?;
      }

      final tracks = byId.values.toList();
      // Sort strictly from most popular to least popular
      tracks.sort((a, b) => b.playbackCount.compareTo(a.playbackCount));
      return tracks;
    } catch (e) {
      debugPrint('SC artist tracks error: $e');
      return [];
    }
  }

  Future<http.Response?> _querySoundCloudSearch(
      String query, String clientId) async {
    try {
      final uri = Uri.parse(
        'https://api-v2.soundcloud.com/search/tracks'
        '?q=${Uri.encodeComponent(query)}&client_id=$clientId&limit=15',
      );
      return await http
          .get(uri, headers: _scHeaders)
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('SC search request error: $e');
      return null;
    }
  }

  /// Fast YouTube Music search via YT Music Innertube API (strictly Songs),
  /// with filtered youtube_explode_dart fallback.
  Future<List<TrackItem>> searchYouTubeMusic(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final ytMusic = await _searchYouTubeMusicInnertube(trimmed);
    if (ytMusic.isNotEmpty) return ytMusic;

    return _searchYouTubeExplode(trimmed);
  }

  /// Queries music.youtube.com Innertube API with the Songs-only filter param
  /// (`EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D`) so regular YouTube videos are excluded.
  Future<List<TrackItem>> _searchYouTubeMusicInnertube(String query) async {
    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': browserUa,
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': '1.20241127.01.00',
                  'hl': 'ru',
                  'gl': 'RU',
                },
              },
              'query': query,
              // Songs-only filter on YouTube Music
              'params': 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode != 200) return [];

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tabs =
          data['contents']?['tabbedSearchResultsRenderer']?['tabs'] as List?;
      if (tabs == null || tabs.isEmpty) return [];

      final sections = tabs.first['tabRenderer']?['content']
          ?['sectionListRenderer']?['contents'] as List?;
      if (sections == null) return [];

      final results = <TrackItem>[];
      final durationRegex = RegExp(r'^\d+:\d{2}(:\d{2})?$');

      for (final section in sections) {
        final shelf = section['musicShelfRenderer'] as Map<String, dynamic>?;
        if (shelf == null) continue;
        final items = shelf['contents'] as List?;
        if (items == null) continue;

        for (final entry in items) {
          final item =
              entry['musicResponsiveListItemRenderer'] as Map<String, dynamic>?;
          if (item == null) continue;

          final videoId = (item['playlistItemData']?['videoId'] as String?) ??
              (item['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
                      ?['musicPlayButtonRenderer']?['playNavigationEndpoint']
                  ?['watchEndpoint']?['videoId'] as String?);
          if (videoId == null || videoId.isEmpty) continue;

          final flexColumns = item['flexColumns'] as List?;
          if (flexColumns == null || flexColumns.isEmpty) continue;

          final titleRuns = flexColumns[0]
                  ['musicResponsiveListItemFlexColumnRenderer']?['text']
              ?['runs'] as List?;
          final title =
              titleRuns?.map((r) => r['text']?.toString() ?? '').join().trim() ??
                  '';
          if (title.isEmpty) continue;

          String artist = 'YouTube Music';
          String lengthText = '';
          if (flexColumns.length > 1) {
            final subRuns = flexColumns[1]
                    ['musicResponsiveListItemFlexColumnRenderer']?['text']
                ?['runs'] as List?;
            if (subRuns != null) {
              final artistParts = <String>[];
              for (final r in subRuns) {
                final text = (r['text']?.toString() ?? '').trim();
                if (text.isEmpty || text == '•') continue;
                if (durationRegex.hasMatch(text)) {
                  lengthText = text;
                  continue;
                }
                final lower = text.toLowerCase();
                if (lower == 'песня' ||
                    lower == 'song' ||
                    lower == 'видео' ||
                    lower == 'video') {
                  continue;
                }
                final hasBrowse = r['navigationEndpoint']?['browseEndpoint'] !=
                    null;
                final pageType = r['navigationEndpoint']?['browseEndpoint']
                            ?['browseEndpointContextSupportedConfigs']
                        ?['browseEndpointContextMusicConfig']?['pageType']
                    as String?;
                if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
                    (artistParts.isEmpty && !hasBrowse)) {
                  artistParts.add(text);
                }
              }
              if (artistParts.isNotEmpty) {
                artist = artistParts.join(', ');
              }
            }
          }

          if (lengthText.isEmpty) continue;
          final durationSec = _parseDurationText(lengthText);
          if (durationSec <= 0 || durationSec > 900) continue;

          String? artUrl;
          final thumbs = item['thumbnail']?['musicThumbnailRenderer']
              ?['thumbnail']?['thumbnails'] as List?;
          if (thumbs != null && thumbs.isNotEmpty) {
            final rawUrl = thumbs.last['url'] as String?;
            if (rawUrl != null && rawUrl.isNotEmpty) {
              artUrl = rawUrl.replaceAll(
                RegExp(r'=w\d+-h\d+[^&]*'),
                '=w600-h600-l90-rj',
              );
            }
          }
          artUrl ??= 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

          results.add(
            TrackItem(
              id: 'yt_$videoId',
              remoteId: videoId,
              title: title,
              artist: artist,
              source: 'YT Music',
              duration: lengthText,
              durationSec: durationSec,
              artworkUrl: artUrl,
            ),
          );
          if (results.length >= 15) return results;
        }
      }
      return results;
    } catch (e) {
      debugPrint('YT Music Innertube search error: $e');
      return [];
    }
  }

  int _parseDurationText(String text) {
    final parts = text.split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return 0;
    if (parts.length == 2) return parts[0]! * 60 + parts[1]!;
    if (parts.length == 3) {
      return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
    }
    return 0;
  }

  Future<List<TrackItem>> _searchYouTubeExplode(String query) async {
    try {
      final searchList = await _yt.search
          .search('$query audio')
          .timeout(const Duration(seconds: 6));
      final results = <TrackItem>[];
      for (final video in searchList) {
        final dur = video.duration;
        if (dur == null) continue;
        // Exclude short clips (<30s) and long non-music videos (>12m)
        if (dur.inSeconds < 30 || dur.inSeconds > 720) continue;
        final remoteId = video.id.value;
        results.add(
          TrackItem(
            id: 'yt_$remoteId',
            remoteId: remoteId,
            title: video.title,
            artist: video.author.replaceAll(' - Topic', ''),
            source: 'YT Music',
            duration: formatDuration(dur),
            durationSec: dur.inSeconds,
            artworkUrl: video.thumbnails.highResUrl,
          ),
        );
        if (results.length >= 12) break;
      }
      return results;
    } catch (e) {
      debugPrint('YT explode search error: $e');
      _yt.close();
      _yt = YoutubeExplode();
      return [];
    }
  }

  /// Searches the selected [sources] (YouTube Music and/or SoundCloud) in parallel.
  /// Individual platform failures or timeouts are isolated so remaining
  /// platforms still return results cleanly.
  Future<MultiSearchResult> searchPlatforms(
    String query,
    Set<MusicSource> sources,
  ) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || sources.isEmpty) {
      return const MultiSearchResult(tracks: []);
    }

    final orderedSources = MusicSource.values
        .where(sources.contains)
        .toList();
    final failedSources = <MusicSource>{};
    final perSourceResults = <MusicSource, List<TrackItem>>{};
    List<ArtistProfile> artists = const [];

    Future<void> runSource(MusicSource src) async {
      try {
        final List<TrackItem> items;
        switch (src) {
          case MusicSource.youtubeMusic:
            items = await searchYouTubeMusic(trimmed)
                .timeout(const Duration(seconds: 9));
            break;
          case MusicSource.soundcloud:
            items = await searchSoundCloud(trimmed)
                .timeout(const Duration(seconds: 8));
            break;
        }
        perSourceResults[src] = items;
      } catch (e) {
        debugPrint('Multi-search failed for ${src.displayName}: $e');
        failedSources.add(src);
        perSourceResults[src] = const [];
      }
    }

    final futures = <Future<void>>[
      for (final src in orderedSources) runSource(src),
    ];

    if (sources.contains(MusicSource.soundcloud)) {
      futures.add(() async {
        try {
          artists = await searchSoundCloudArtists(trimmed)
              .timeout(const Duration(seconds: 7));
        } catch (e) {
          debugPrint('Multi-search SC artists error: $e');
        }
      }());
    }

    await Future.wait(futures);

    final merged = mergeAndRankResults(
      query: trimmed,
      perSourceResults: perSourceResults,
    );

    return MultiSearchResult(
      tracks: merged,
      artists: artists,
      failedSources: failedSources,
    );
  }

  /// Combines tracks from YouTube Music and SoundCloud and sorts them by query relevance
  /// weighted with catalog priority: YouTube Music (1) -> SoundCloud (2).
  static List<TrackItem> mergeAndRankResults({
    required String query,
    required Map<MusicSource, List<TrackItem>> perSourceResults,
  }) {
    final normQuery = _normalizeSearchText(query);
    final queryTokens = _tokenize(normQuery);
    final queryHasRemixTerm = _remixNoiseTerms.any(normQuery.contains);

    final scored = <_ScoredTrack>[];
    final seenIds = <String>{};

    for (final src in MusicSource.values) {
      final list = perSourceResults[src];
      if (list == null || list.isEmpty) continue;

      for (int idx = 0; idx < list.length; idx++) {
        final track = list[idx];
        if (!seenIds.add(track.id)) continue;

        final score = _computeTrackScore(
          track: track,
          source: src,
          indexInSource: idx,
          normQuery: normQuery,
          queryTokens: queryTokens,
          queryHasRemixTerm: queryHasRemixTerm,
        );
        scored.add(_ScoredTrack(
          track: track,
          score: score,
          priorityRank: src.priorityRank,
          indexInSource: idx,
        ));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byPriority = a.priorityRank.compareTo(b.priorityRank);
      if (byPriority != 0) return byPriority;
      return a.indexInSource.compareTo(b.indexInSource);
    });

    return scored.map((e) => e.track).toList();
  }

  static const List<String> _remixNoiseTerms = [
    'remix',
    'slowed',
    'reverb',
    'nightcore',
    'sped up',
    'speed up',
    '8d',
    'mashup',
    'bass boosted',
    'type beat',
    'karaoke',
    'instrumental',
    'cover',
    'flip',
    'bootleg',
  ];

  static String _normalizeSearchText(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> _tokenize(String normalized) {
    if (normalized.isEmpty) return const [];
    return normalized.split(' ').where((t) => t.isNotEmpty).toList();
  }

  static double _computeTrackScore({
    required TrackItem track,
    required MusicSource source,
    required int indexInSource,
    required String normQuery,
    required List<String> queryTokens,
    required bool queryHasRemixTerm,
  }) {
    final normTitle = _normalizeSearchText(track.title);
    final normArtist = _normalizeSearchText(track.artist);
    final combined = '$normArtist $normTitle'.trim();

    double score = 0.0;

    // 1. Catalog priority weight (YT Music > SoundCloud)
    score += source.priorityWeight;

    // 2. Platform's own ranking position (earlier = more relevant)
    score += ((15 - indexInSource).clamp(0, 15)) * 1.1;

    // 3. Exact / prefix / phrase relevance
    if (normQuery.isNotEmpty) {
      if (normTitle == normQuery || combined == normQuery) {
        score += 55.0;
      } else if (normTitle.startsWith(normQuery) ||
          normArtist == normQuery) {
        score += 36.0;
      } else if (normTitle.contains(normQuery) ||
          combined.contains(normQuery)) {
        score += 24.0;
      }
    }

    // 4. Token coverage across title and artist
    if (queryTokens.isNotEmpty) {
      int matchedInTitle = 0;
      int matchedInCombined = 0;
      for (final token in queryTokens) {
        if (normTitle.contains(token)) matchedInTitle++;
        if (combined.contains(token)) matchedInCombined++;
      }
      final titleRatio = matchedInTitle / queryTokens.length;
      final combinedRatio = matchedInCombined / queryTokens.length;
      score += titleRatio * 24.0;
      score += combinedRatio * 28.0;
      if (matchedInCombined == queryTokens.length) {
        score += 14.0;
      }
    }

    // 5. Demote unofficial remixes / slowed / nightcore unless explicitly requested
    if (!queryHasRemixTerm) {
      for (final term in _remixNoiseTerms) {
        if (normTitle.contains(term)) {
          score -= 18.0;
          break;
        }
      }
    }

    return score;
  }

  /// Searches all supported platforms (YouTube Music & SoundCloud) in parallel with priority ranking.
  Future<List<TrackItem>> searchAll(String query) async {
    final res = await searchPlatforms(query, MusicSource.values.toSet());
    return res.tracks;
  }

  Future<List<ResolvedStream>> resolveStreams(TrackItem track) async {
    final cached = _streamCache[track.id];
    if (cached != null && cached.isValid) {
      return cached.streams;
    }

    final streams = <ResolvedStream>[];
    if (track.isSoundCloud && track.streamTranscodingUrl != null) {
      await _resolveSoundCloudStream(track, streams);
    } else if (track.source == 'YT Music' || track.id.startsWith('yt_')) {
      await _resolveYouTubeStream(track.remoteId, streams);
    } else {
      await _resolveCatalogFallbackStreams(track, streams);
    }

    if (streams.isNotEmpty) {
      _streamCache[track.id] = _CachedStreamEntry(
        streams,
        DateTime.now().add(const Duration(minutes: 25)),
      );
    }
    return streams;
  }

  /// First-winner parallel race via SoundCloud and YouTube Music for tracks
  /// imported from external playlists (Yandex, Spotify, Deezer, etc.).
  Future<void> _resolveCatalogFallbackStreams(
    TrackItem track,
    List<ResolvedStream> out,
  ) async {
    final cleanTitle = track.title
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .trim();
    final q =
        '${track.artist} ${cleanTitle.isNotEmpty ? cleanTitle : track.title}';

    final winner = Completer<List<ResolvedStream>>();
    int remaining = 2;

    void finishOne(List<ResolvedStream> found) {
      if (found.isNotEmpty && !winner.isCompleted) {
        winner.complete(found);
        return;
      }
      remaining--;
      if (remaining <= 0 && !winner.isCompleted) {
        winner.complete(const []);
      }
    }

    // Pipeline A: SoundCloud
    () async {
      try {
        final scMatches = await searchSoundCloud(q)
            .timeout(const Duration(seconds: 4), onTimeout: () => const []);
        if (scMatches.isNotEmpty && !winner.isCompleted) {
          final scOut = <ResolvedStream>[];
          await _resolveSoundCloudStream(scMatches.first, scOut)
              .timeout(const Duration(seconds: 4), onTimeout: () {});
          finishOne(scOut);
          return;
        }
      } catch (_) {}
      finishOne(const []);
    }();

    // Pipeline B: YouTube Music
    () async {
      try {
        final ytMatches = await searchYouTubeMusic(q)
            .timeout(const Duration(seconds: 5), onTimeout: () => const []);
        if (ytMatches.isNotEmpty && !winner.isCompleted) {
          final ytOut = <ResolvedStream>[];
          await _resolveYouTubeStream(ytMatches.first.remoteId, ytOut)
              .timeout(const Duration(seconds: 5), onTimeout: () {});
          finishOne(ytOut);
          return;
        }
      } catch (_) {}
      finishOne(const []);
    }();

    final resolved = await winner.future
        .timeout(const Duration(seconds: 8), onTimeout: () => const []);
    out.addAll(resolved);
  }

  Future<void> _resolveSoundCloudStream(
      TrackItem track, List<ResolvedStream> out) async {
    final transcodingUrl = track.streamTranscodingUrl;
    if (transcodingUrl == null) return;

    final clientId = await _getSoundCloudClientId();
    if (clientId == null) return;

    final sep = transcodingUrl.contains('?') ? '&' : '?';
    final url = '$transcodingUrl${sep}client_id=$clientId';

    try {
      final res = await http
          .get(Uri.parse(url), headers: _scHeaders)
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final mediaUrl = json['url'] as String?;
        if (mediaUrl != null && mediaUrl.isNotEmpty) {
          out.add(
            ResolvedStream(
              url: mediaUrl,
              isHls: mediaUrl.contains('.m3u8'),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('SC stream resolve error: $e');
    }
  }

  Future<void> _resolveYouTubeStream(
      String videoId, List<ResolvedStream> out) async {
    // YoutubeApiClient.android resolves in ~1-2s; avoid dead clients that stall 5s+ each.
    final clients = [
      YoutubeApiClient.android,
      YoutubeApiClient.tv,
    ];

    for (final client in clients) {
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(videoId, ytClients: [client])
            .timeout(const Duration(seconds: 6));

        final audioOnly = manifest.audioOnly.toList();
        if (audioOnly.isEmpty) continue;

        final mp4 = audioOnly
            .where((s) => s.codec.mimeType.contains('mp4'))
            .toList()
          ..sort((a, b) => b.bitrate.compareTo(a.bitrate));

        final chosen = mp4.isNotEmpty
            ? mp4.first
            : (audioOnly..sort((a, b) => b.bitrate.compareTo(a.bitrate))).first;

        out.add(ResolvedStream(
          url: chosen.url.toString(),
          totalBytes: chosen.size.totalBytes,
          mimeType: chosen.codec.mimeType.split(';').first.trim(),
        ));
        return;
      } catch (e) {
        debugPrint('YT $client manifest error: $e');
        if (e.toString().contains('reloaded')) {
          _yt.close();
          _yt = YoutubeExplode();
        }
      }
    }
  }

  String preferredFileExtension(ResolvedStream stream) {
    final mime = (stream.mimeType ?? '').toLowerCase();
    final url = stream.url.toLowerCase();
    if (mime.contains('mpeg') || mime.contains('mp3') || url.contains('.mp3')) {
      return 'mp3';
    }
    if (mime.contains('webm') || url.contains('.webm')) {
      return 'webm';
    }
    if (mime.contains('ogg') || url.contains('.ogg')) {
      return 'ogg';
    }
    return 'm4a';
  }

  /// Resolves streams prioritized for offline downloading:
  /// 1) Direct progressive streams from the track's own source.
  /// 2) Unencrypted HLS streams (supported by [downloadToFile]).
  /// 3) YouTube Music progressive fallback if the primary source has no progressive stream.
  Future<List<ResolvedStream>> resolveDownloadableStreams(
    TrackItem track,
  ) async {
    final primary = await resolveStreams(track);
    final progressive = primary.where((s) => !s.isHls).toList();
    final hls = primary.where((s) => s.isHls).toList();

    if (progressive.isNotEmpty) {
      return [...progressive, ...hls];
    }

    // Try YouTube Music progressive fallback so HLS-only SoundCloud tracks also download reliably.
    final fallback = <ResolvedStream>[];
    try {
      final cleanTitle = track.title
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
          .trim();
      final q =
          '${track.artist} ${cleanTitle.isNotEmpty ? cleanTitle : track.title}';
      final ytMatches = await searchYouTubeMusic(q)
          .timeout(const Duration(seconds: 6), onTimeout: () => const []);
      if (ytMatches.isNotEmpty) {
        await _resolveYouTubeStream(ytMatches.first.remoteId, fallback)
            .timeout(const Duration(seconds: 6), onTimeout: () {});
      }
    } catch (e) {
      debugPrint('Download YT fallback error: $e');
    }

    return [
      ...fallback.where((s) => !s.isHls),
      ...hls,
    ];
  }

  Future<bool> _downloadHlsToFile(
    ResolvedStream stream,
    File targetFile,
    void Function(double progress)? onProgress,
  ) async {
    final client = http.Client();
    IOSink? sink;
    try {
      var playlistUri = Uri.parse(stream.url);
      var res = await client
          .get(playlistUri, headers: stream.headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return false;

      var body = res.body;
      // Follow master playlist if needed
      if (body.contains('#EXT-X-STREAM-INF')) {
        final lines = body.split(RegExp(r'\r?\n'));
        String? variantLine;
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
          variantLine = trimmed;
          break;
        }
        if (variantLine == null) return false;
        playlistUri = playlistUri.resolve(variantLine);
        res = await client
            .get(playlistUri, headers: stream.headers)
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) return false;
        body = res.body;
      }

      // Bail out on encrypted HLS streams
      if (body.contains('#EXT-X-KEY:') && !body.contains('METHOD=NONE')) {
        return false;
      }

      final segmentUris = <Uri>[];
      final lines = body.split(RegExp(r'\r?\n'));
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        if (line.startsWith('#EXT-X-MAP:')) {
          final match = RegExp(r'URI="([^"]+)"').firstMatch(line);
          if (match != null) {
            segmentUris.add(playlistUri.resolve(match.group(1)!));
          }
          continue;
        }
        if (line.startsWith('#')) continue;
        segmentUris.add(playlistUri.resolve(line));
      }

      if (segmentUris.isEmpty) return false;

      final activeSink = targetFile.openWrite();
      sink = activeSink;
      for (int i = 0; i < segmentUris.length; i++) {
        final segRes = await client
            .get(segmentUris[i], headers: stream.headers)
            .timeout(const Duration(seconds: 12));
        if (segRes.statusCode != 200 && segRes.statusCode != 206) {
          await activeSink.close();
          sink = null;
          if (await targetFile.exists()) await targetFile.delete();
          return false;
        }
        activeSink.add(segRes.bodyBytes);
        onProgress?.call(((i + 1) / segmentUris.length).clamp(0.0, 1.0));
      }
      await activeSink.close();
      sink = null;
      return await targetFile.length() > 10000;
    } catch (e) {
      debugPrint('HLS download error: $e');
      try {
        await sink?.close();
      } catch (_) {}
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      return false;
    } finally {
      client.close();
    }
  }

  Future<bool> downloadToFile(
    ResolvedStream stream,
    File targetFile,
    void Function(double progress)? onProgress,
  ) async {
    if (stream.isHls) {
      return _downloadHlsToFile(stream, targetFile, onProgress);
    }
    final client = http.Client();
    try {
      final knownTotal = stream.totalBytes;
      if (knownTotal != null && knownTotal > 0) {
        const chunkSize = 512 * 1024;
        int offset = 0;
        final sink = targetFile.openWrite();
        while (offset < knownTotal) {
          final end = (offset + chunkSize - 1) < knownTotal
              ? offset + chunkSize - 1
              : knownTotal - 1;
          final req = http.Request('GET', Uri.parse(stream.url));
          req.headers.addAll(stream.headers);
          req.headers['Range'] = 'bytes=$offset-$end';
          final res =
              await client.send(req).timeout(const Duration(seconds: 10));
          if (res.statusCode != 200 && res.statusCode != 206) {
            await sink.close();
            return false;
          }
          await for (final chunk in res.stream) {
            sink.add(chunk);
            offset += chunk.length;
            onProgress?.call((offset / knownTotal).clamp(0.0, 1.0));
          }
        }
        await sink.close();
        return await targetFile.length() > 10000;
      }

      final req = http.Request('GET', Uri.parse(stream.url));
      req.headers.addAll(stream.headers);
      final res = await client.send(req).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200 && res.statusCode != 206) return false;

      final total = res.contentLength ?? 0;
      int received = 0;
      final sink = targetFile.openWrite();

      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.close();
      return await targetFile.length() > 10000;
    } catch (e) {
      debugPrint('Download error: $e');
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      return false;
    } finally {
      client.close();
    }
  }

  Future<String> _expandSoundCloudShortUrl(String rawUrl) async {
    var url = rawUrl.trim();
    if (url.contains('on.soundcloud.com')) {
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(url))
          ..followRedirects = false
          ..headers['User-Agent'] = mobileUa;
        final res = await client.send(req).timeout(const Duration(seconds: 5));
        final loc = res.headers['location'];
        if (loc != null && loc.isNotEmpty) {
          url = loc;
        }
      } catch (_) {} finally {
        client.close();
      }
    }
    final parsed = Uri.tryParse(url);
    if (parsed != null) {
      url = '${parsed.scheme}://${parsed.host}${parsed.path}';
    }
    return url.replaceFirst('m.soundcloud.com', 'soundcloud.com');
  }

  Future<ImportedPlaylistData> importSoundCloudPlaylist(String rawInput) async {
    final clientId = await _getSoundCloudClientId();
    if (clientId == null) return const ImportedPlaylistData(tracks: []);
    try {
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(rawInput);
      final extracted = urlMatch?.group(0) ?? rawInput.trim();
      final cleanUrl = await _expandSoundCloudShortUrl(extracted);

      // Handle /likes URL if user wants to import their SoundCloud Likes
      final isLikesUrl = cleanUrl.endsWith('/likes');
      final resolveTarget =
          isLikesUrl ? cleanUrl.substring(0, cleanUrl.length - 6) : cleanUrl;

      final resolveUri = Uri.parse(
        'https://api-v2.soundcloud.com/resolve'
        '?url=${Uri.encodeComponent(resolveTarget)}&client_id=$clientId',
      );
      final res = await http
          .get(resolveUri, headers: _scHeaders)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const ImportedPlaylistData(tracks: []);

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final kind = data['kind'] as String?;

      if (kind == 'user') {
        final userId = data['id'].toString();
        final username = (data['username'] as String?) ?? 'SoundCloud';
        if (isLikesUrl) {
          final likesRes = await http
              .get(
                Uri.parse(
                    'https://api-v2.soundcloud.com/users/$userId/likes?client_id=$clientId&limit=100'),
                headers: _scHeaders,
              )
              .timeout(const Duration(seconds: 8));
          if (likesRes.statusCode == 200) {
            final col =
                (jsonDecode(likesRes.body)['collection'] as List?) ?? [];
            final likedTracks = <TrackItem>[];
            for (final entry in col) {
              final trackJson = entry['track'] as Map<String, dynamic>?;
              if (trackJson != null) {
                final t = _parseSoundCloudTrack(trackJson);
                if (t != null) likedTracks.add(t);
              }
            }
            return ImportedPlaylistData(
              title: '$username • Лайки',
              tracks: likedTracks,
            );
          }
        }
        final userTracks = await getSoundCloudArtistTracks(userId);
        return ImportedPlaylistData(title: username, tracks: userTracks);
      }

      final playlistTitle = data['title'] as String?;
      final rawTracks = (data['tracks'] as List?) ?? [];
      final parsed = <TrackItem>[];
      final missingIds = <int>[];

      for (final item in rawTracks) {
        if (item is Map<String, dynamic>) {
          if (item.containsKey('title') && item.containsKey('media')) {
            final t = _parseSoundCloudTrack(item);
            if (t != null) parsed.add(t);
          } else if (item['id'] is int) {
            missingIds.add(item['id'] as int);
          }
        }
      }

      // SoundCloud returns stub IDs beyond the first 5 tracks in /resolve
      for (int i = 0; i < missingIds.length; i += 25) {
        final batch = missingIds.skip(i).take(25).join(',');
        final batchRes = await http
            .get(
              Uri.parse(
                  'https://api-v2.soundcloud.com/tracks?ids=$batch&client_id=$clientId'),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 8));
        if (batchRes.statusCode == 200) {
          final list = jsonDecode(batchRes.body) as List;
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              final t = _parseSoundCloudTrack(item);
              if (t != null) parsed.add(t);
            }
          }
        }
      }
      return ImportedPlaylistData(title: playlistTitle, tracks: parsed);
    } catch (e) {
      debugPrint('SC playlist import error: $e');
      return const ImportedPlaylistData(tracks: []);
    }
  }

  Future<List<TrackItem>> importYouTubePlaylist(String urlOrId) async {
    try {
      final videos = await _yt.playlists
          .getVideos(urlOrId.trim())
          .take(300)
          .toList()
          .timeout(const Duration(seconds: 25));
      return videos.map((v) {
        final dur = v.duration ?? const Duration(minutes: 3);
        final remoteId = v.id.value;
        return TrackItem(
          id: 'yt_$remoteId',
          remoteId: remoteId,
          title: v.title,
          artist: v.author,
          source: 'YT Music',
          duration: formatDuration(dur),
          durationSec: dur.inSeconds,
          artworkUrl: v.thumbnails.highResUrl,
        );
      }).toList();
    } catch (e) {
      debugPrint('YT playlist import error: $e');
      return [];
    }
  }

  Future<String> _expandRedirectUrl(String rawUrl) async {
    final parsed = Uri.tryParse(rawUrl);
    if (parsed == null) return rawUrl;
    final host = parsed.host.toLowerCase();
    if (!host.contains('ya.cc') && !host.contains('clck.ru')) {
      return rawUrl;
    }
    final client = http.Client();
    try {
      final req = http.Request('GET', parsed)
        ..followRedirects = true
        ..headers['User-Agent'] = browserUa;
      final res = await client.send(req).timeout(const Duration(seconds: 8));
      await res.stream.drain<void>();
      return res.request?.url.toString() ?? rawUrl;
    } catch (_) {
      return rawUrl;
    } finally {
      client.close();
    }
  }

  TrackItem? _parseYandexTrackMap(Map<String, dynamic> t) {
    final id = t['id']?.toString();
    final tTitle = t['title'] as String?;
    if (id == null || tTitle == null || tTitle.isEmpty) return null;

    final artists = ((t['artists'] as List?) ?? [])
        .map((a) => a['name']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');
    final ms = (t['durationMs'] as num?)?.toInt() ?? 180000;
    final dur = Duration(milliseconds: ms);
    final rawCover = t['coverUri'] as String?;
    final artUrl = rawCover != null && rawCover.isNotEmpty
        ? 'https://${rawCover.replaceAll('%%', '400x400')}'
        : null;

    return TrackItem(
      id: 'ym_$id',
      remoteId: id,
      title: tTitle,
      artist: artists.isNotEmpty ? artists : 'Яндекс Музыка',
      source: 'Яндекс',
      duration: formatDuration(dur),
      durationSec: dur.inSeconds,
      artworkUrl: artUrl,
    );
  }

  Future<ImportedPlaylistData> importYandexMusicPlaylist(
    String rawInput, {
    bool preferSoundCloud = true,
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(rawInput);
      var url = urlMatch?.group(0) ?? rawInput.trim();
      url = await _expandRedirectUrl(url);

      Uri? apiUri;
      final userPl =
          RegExp(r'users/([^/]+)/playlists/(\d+)').firstMatch(url);
      final iframePl =
          RegExp(r'iframe/playlist/([^/]+)/(\d+)').firstMatch(url);

      if (userPl != null) {
        apiUri = Uri.parse(
          'https://api.music.yandex.net/users/${userPl.group(1)}/playlists/${userPl.group(2)}?rich-tracks=true',
        );
      } else if (iframePl != null) {
        apiUri = Uri.parse(
          'https://api.music.yandex.net/users/${iframePl.group(1)}/playlists/${iframePl.group(2)}?rich-tracks=true',
        );
      } else {
        final uuidPl = RegExp(r'playlists?/([^/?#\s]+)').firstMatch(url);
        final bareUuid = RegExp(
          r'^(?:[a-z]{2}\.)?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).firstMatch(url.trim());
        final slug = uuidPl?.group(1) ?? bareUuid?.group(0);
        if (slug != null && slug.isNotEmpty) {
          apiUri = Uri.parse(
            'https://api.music.yandex.net/playlist/$slug?rich-tracks=true',
          );
        }
      }

      if (apiUri == null) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Некорректная ссылка на плейлист Яндекс Музыки',
        );
      }

      final ymHeaders = {
        'User-Agent': browserUa,
        'Accept': 'application/json',
        'Accept-Language': 'ru',
      };

      final res = await http
          .get(apiUri, headers: ymHeaders)
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 404 || res.statusCode == 403 || res.statusCode == 401) {
        return const ImportedPlaylistData(
          tracks: [],
          error:
              'Плейлист приватный или недоступен. Откройте доступ к плейлисту в настройках Яндекс Музыки.',
        );
      }
      if (res.statusCode == 451) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Яндекс Музыка ограничила доступ (попробуйте отключить VPN)',
        );
      }
      if (res.statusCode != 200) {
        return ImportedPlaylistData(
          tracks: [],
          error: 'Яндекс Музыка вернула ошибку (${res.statusCode})',
        );
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final result = data['result'] as Map<String, dynamic>?;
      if (result == null) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Не удалось прочитать ответ Яндекс Музыки',
        );
      }

      final title = result['title'] as String?;
      final rawTracks = (result['tracks'] as List?) ?? [];
      final tracks = <TrackItem>[];
      final missingTrackIds = <String>[];

      for (final item in rawTracks) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final nested = map['track'];
        if (nested is Map) {
          final parsed = _parseYandexTrackMap(Map<String, dynamic>.from(nested));
          if (parsed != null) {
            tracks.add(parsed);
            continue;
          }
        }
        final direct = _parseYandexTrackMap(map);
        if (direct != null) {
          tracks.add(direct);
          continue;
        }
        final stubId = map['id']?.toString();
        if (stubId != null && stubId.isNotEmpty) {
          final albumId = map['albumId']?.toString();
          missingTrackIds.add(
            albumId != null && albumId.isNotEmpty ? '$stubId:$albumId' : stubId,
          );
        }
      }

      if (missingTrackIds.isNotEmpty) {
        int done = tracks.length;
        final total = tracks.length + missingTrackIds.length;
        for (int i = 0; i < missingTrackIds.length; i += 100) {
          final batch = missingTrackIds.skip(i).take(100).toList();
          try {
            final batchRes = await http
                .post(
                  Uri.parse('https://api.music.yandex.net/tracks'),
                  headers: {
                    ...ymHeaders,
                    'Content-Type': 'application/x-www-form-urlencoded',
                  },
                  body: {'track-ids': batch.join(',')},
                )
                .timeout(const Duration(seconds: 15));
            if (batchRes.statusCode == 200) {
              final batchJson =
                  jsonDecode(batchRes.body) as Map<String, dynamic>;
              final list = (batchJson['result'] as List?) ?? [];
              for (final raw in list) {
                if (raw is Map) {
                  final parsed =
                      _parseYandexTrackMap(Map<String, dynamic>.from(raw));
                  if (parsed != null) tracks.add(parsed);
                }
              }
            }
          } catch (e) {
            debugPrint('YM tracks batch fetch error: $e');
          }
          done += batch.length;
          onProgress?.call(done.clamp(0, total), total);
        }
      }

      if (tracks.isEmpty) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'В плейлисте нет доступных треков',
        );
      }

      return ImportedPlaylistData(title: title, tracks: tracks);
    } on TimeoutException {
      return const ImportedPlaylistData(
        tracks: [],
        error: 'Превышено время ожидания Яндекс Музыки (проверьте сеть/VPN)',
      );
    } catch (e) {
      debugPrint('YM playlist import error: $e');
      return const ImportedPlaylistData(
        tracks: [],
        error: 'Ошибка подключения к Яндекс Музыке (проверьте сеть/VPN)',
      );
    }
  }

  Future<ImportedPlaylistData> importSpotifyPlaylist(
    String rawInput, {
    bool preferSoundCloud = true,
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(rawInput);
      final url = urlMatch?.group(0) ?? rawInput.trim();
      final idMatch = RegExp(r'playlist/([a-zA-Z0-9]+)').firstMatch(url);
      if (idMatch == null) return const ImportedPlaylistData(tracks: []);
      final playlistId = idMatch.group(1)!;

      final res = await http
          .get(
            Uri.parse('https://open.spotify.com/embed/playlist/$playlistId'),
            headers: {'User-Agent': browserUa},
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const ImportedPlaylistData(tracks: []);

      final nextData = RegExp(
        r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
      ).firstMatch(res.body);
      if (nextData == null) return const ImportedPlaylistData(tracks: []);

      final json = jsonDecode(nextData.group(1)!) as Map<String, dynamic>;
      final entity = json['props']?['pageProps']?['state']?['data']?['entity']
          as Map<String, dynamic>?;
      if (entity == null) return const ImportedPlaylistData(tracks: []);

      final title = entity['name'] as String?;
      final trackList = (entity['trackList'] as List?) ?? [];
      final coverSources =
          (entity['coverArt']?['sources'] as List?) ?? [];
      final playlistArt = coverSources.isNotEmpty
          ? coverSources.first['url'] as String?
          : null;

      final tracks = <TrackItem>[];
      for (int i = 0; i < trackList.length; i++) {
        final item = trackList[i];
        final tTitle = item['title'] as String?;
        if (tTitle == null || tTitle.isEmpty) continue;
        final artist = (item['subtitle'] as String?) ?? 'Spotify';
        final uri = (item['uri'] as String?) ?? 'sp_${playlistId}_$i';
        final remoteId = uri.split(':').last;
        final ms = (item['duration'] as int?) ?? 180000;
        final dur = Duration(milliseconds: ms);

        tracks.add(
          TrackItem(
            id: 'sp_$remoteId',
            remoteId: remoteId,
            title: tTitle,
            artist: artist,
            source: 'Spotify',
            duration: formatDuration(dur),
            durationSec: dur.inSeconds,
            artworkUrl: playlistArt,
          ),
        );
      }

      return ImportedPlaylistData(title: title, tracks: tracks);
    } catch (e) {
      debugPrint('Spotify playlist import error: $e');
      return const ImportedPlaylistData(tracks: []);
    }
  }

  Future<ImportedPlaylistData> importDeezerPlaylist(
    String rawInput, {
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      var url = rawInput.trim();
      if (url.contains('deezer.page.link') || url.contains('dzr.page.link')) {
        try {
          final client = HttpClient();
          final req = await client.getUrl(Uri.parse(url));
          req.followRedirects = true;
          final resp = await req.close().timeout(const Duration(seconds: 8));
          final finalUri = resp.redirects.isNotEmpty
              ? resp.redirects.last.location.toString()
              : url;
          url = finalUri;
          client.close();
        } catch (_) {}
      }

      final match = RegExp(r'playlist/(\d+)').firstMatch(url) ??
          RegExp(r'^(\d+)$').firstMatch(url);
      if (match == null) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Укажите корректную ссылку на плейлист Deezer (deezer.com/playlist/...)',
        );
      }

      final playlistId = match.group(1)!;
      final res = await http
          .get(
            Uri.parse('https://api.deezer.com/playlist/$playlistId'),
            headers: {'Accept': 'application/json', 'User-Agent': browserUa},
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Не удалось загрузить плейлист Deezer',
        );
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (data.containsKey('error')) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Плейлист Deezer недоступен или приватный',
        );
      }

      final title = (data['title'] as String?)?.trim();
      final rawTracks = (data['tracks']?['data'] as List?) ?? const [];
      final tracks = <TrackItem>[];
      final total = rawTracks.length;

      for (int i = 0; i < rawTracks.length; i++) {
        final item = rawTracks[i];
        if (item is! Map) continue;
        final id = item['id']?.toString();
        final tTitle = (item['title'] as String?)?.trim();
        if (id == null || tTitle == null || tTitle.isEmpty) continue;
        final artist = (item['artist']?['name'] as String?)?.trim() ?? 'Deezer';
        final durSec = (item['duration'] as num?)?.toInt() ?? 180;
        final cover = (item['album']?['cover_big'] as String?) ??
            (item['album']?['cover_medium'] as String?) ??
            (item['album']?['cover'] as String?);
        tracks.add(
          TrackItem(
            id: 'dz_$id',
            remoteId: id,
            title: tTitle,
            artist: artist,
            source: 'Deezer',
            duration: formatDuration(Duration(seconds: durSec)),
            durationSec: durSec,
            artworkUrl: cover,
          ),
        );
        onProgress?.call(i + 1, total);
      }

      return ImportedPlaylistData(title: title, tracks: tracks);
    } catch (e) {
      debugPrint('Deezer playlist import error: $e');
      return const ImportedPlaylistData(
        tracks: [],
        error: 'Ошибка загрузки плейлиста Deezer',
      );
    }
  }

  Future<ImportedPlaylistData> importVkMusicPlaylist(
    String rawInput, {
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      final url = rawInput.trim();
      final uri = Uri.tryParse(url);
      if (uri == null ||
          (!url.toLowerCase().contains('vk.com') &&
              !url.toLowerCase().contains('vk.ru'))) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Укажите ссылку на плейлист VK Музыки (vk.com/music/playlist/...)',
        );
      }

      final res = await http
          .get(
            uri,
            headers: {
              'User-Agent': mobileUa,
              'Accept-Language': 'ru-RU,ru;q=0.9',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) {
        return const ImportedPlaylistData(
          tracks: [],
          error: 'Не удалось открыть страницу плейлиста VK Музыки',
        );
      }

      final html = res.body;
      String? title;
      final titleMatch =
          RegExp(r'<meta[^>]+property="og:title"[^>]+content="([^"]+)"')
              .firstMatch(html);
      if (titleMatch != null) {
        title = titleMatch.group(1)?.replaceAll('&quot;', '"').trim();
      }

      final queries = <String>[];
      final itemReg = RegExp(
        r'class="[^"]*ai_artist[^"]*"[^>]*>([^<]+)<.*?class="[^"]*ai_title[^"]*"[^>]*>([^<]+)<',
        dotAll: true,
      );
      for (final m in itemReg.allMatches(html)) {
        final artist = m.group(1)?.trim() ?? '';
        final song = m.group(2)?.trim() ?? '';
        if (artist.isNotEmpty && song.isNotEmpty) {
          queries.add('$artist - $song');
        }
      }

      if (queries.isEmpty) {
        final jsonTrackReg =
            RegExp(r'"artist"\s*:\s*"([^"]+)"[^}]*"title"\s*:\s*"([^"]+)"');
        for (final m in jsonTrackReg.allMatches(html)) {
          final artist = m.group(1)?.trim() ?? '';
          final song = m.group(2)?.trim() ?? '';
          if (artist.isNotEmpty && song.isNotEmpty) {
            queries.add('$artist - $song');
          }
        }
      }

      if (queries.isEmpty) {
        return const ImportedPlaylistData(
          tracks: [],
          error:
              'VK ограничил доступ к этому плейлисту. Сделайте его публичным или импортируйте треки через «Импорт списка».',
        );
      }

      final uniqueQueries = queries.toSet().take(100).toList();
      final tracks = await importFromTextLines(
        uniqueQueries,
        preferredSource: MusicSource.soundcloud,
        onProgress: onProgress,
      );
      return ImportedPlaylistData(
        title: (title != null && title.isNotEmpty) ? title : 'VK Музыка',
        tracks: tracks,
      );
    } catch (e) {
      debugPrint('VK playlist import error: $e');
      return const ImportedPlaylistData(
        tracks: [],
        error: 'Ошибка загрузки плейлиста VK Музыки',
      );
    }
  }

  Future<List<TrackItem>> _searchSingleSource(
    MusicSource source,
    String query,
  ) {
    return switch (source) {
      MusicSource.youtubeMusic => searchYouTubeMusic(query),
      MusicSource.soundcloud => searchSoundCloud(query),
    };
  }

  Future<List<TrackItem>> importFromTextLines(
    List<String> lines, {
    bool preferSoundCloud = true,
    MusicSource? preferredSource,
    void Function(int done, int total)? onProgress,
  }) async {
    final cleanLines = lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final results = <TrackItem>[];
    int done = 0;

    final primary = preferredSource ??
        (preferSoundCloud ? MusicSource.soundcloud : MusicSource.youtubeMusic);
    final fallbackOrder = <MusicSource>[
      primary,
      if (primary != MusicSource.soundcloud) MusicSource.soundcloud,
      if (primary != MusicSource.youtubeMusic) MusicSource.youtubeMusic,
    ];

    // Resolve in batches of 6 in parallel so 160+ track playlists import quickly
    for (int i = 0; i < cleanLines.length; i += 6) {
      final batch = cleanLines.skip(i).take(6).toList();
      final batchResults = await Future.wait(batch.map((raw) async {
        final query = raw.replaceAll('—', '-').replaceAll('–', '-');
        for (final src in fallbackOrder) {
          try {
            final found = await _searchSingleSource(src, query);
            if (found.isNotEmpty) return found.first;
          } catch (_) {}
        }
        return null;
      }));
      for (final item in batchResults) {
        if (item != null) results.add(item);
      }
      done += batch.length;
      onProgress?.call(done, cleanLines.length);
    }
    return results;
  }

  // ===========================================================================
  // МОЯ ВОЛНА — STYLE-SIMILAR RECOMMENDATIONS BASED ON USER PLAYLISTS
  // ===========================================================================

  static String _cleanArtistToken(String raw) {
    var s = raw
        .replaceAll(RegExp(r'[\u2600-\u27BF\uE000-\uF8FF★☆•·|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s;
  }

  static List<String> _extractArtistsFromTrack(TrackItem t) {
    final raw = t.artist;
    if (raw.trim().isEmpty) return const [];
    final lower = raw.toLowerCase();
    if (lower == 'soundcloud' ||
        lower == 'yt music' ||
        lower == 'youtube music' ||
        lower == 'unknown') {
      return const [];
    }
    final parts = raw.split(
      RegExp(
        r'\s*(?:,|&|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b|\bwith\b|\bw/\b|\bx\b|×)\s*',
        caseSensitive: false,
      ),
    );
    final result = <String>[];
    for (final p in parts) {
      final cleaned = _cleanArtistToken(p);
      if (cleaned.length >= 2) {
        result.add(cleaned);
      }
    }
    return result;
  }

  /// Builds a personalized "My Wave" queue maximally matching the style of
  /// [seedTracks] (user's playlists + liked tracks). If [anchorTrack] is
  /// provided, prioritizes style/artists around that track.
  Future<List<TrackItem>> buildMyWave(
    List<TrackItem> seedTracks, {
    TrackItem? anchorTrack,
    int limit = 45,
  }) async {
    if (seedTracks.isEmpty && anchorTrack == null) return const [];

    final rng = Random();
    final artistWeights = <String, int>{};
    final artistDisplay = <String, String>{};

    void addWeight(String artist, int weight) {
      final key = artist.toLowerCase();
      artistWeights[key] = (artistWeights[key] ?? 0) + weight;
      artistDisplay.putIfAbsent(key, () => artist);
    }

    if (anchorTrack != null) {
      for (final a in _extractArtistsFromTrack(anchorTrack)) {
        addWeight(a, 10);
      }
    }
    for (final t in seedTracks) {
      for (final a in _extractArtistsFromTrack(t)) {
        addWeight(a, 1);
      }
    }

    final rankedKeys = artistWeights.keys.toList()
      ..sort((a, b) => artistWeights[b]!.compareTo(artistWeights[a]!));

    // Pick top 3 artists + 1 random mid-tier artist for variety
    final targetArtists = <String>[];
    for (final k in rankedKeys.take(3)) {
      targetArtists.add(artistDisplay[k]!);
    }
    if (rankedKeys.length > 3) {
      final rest = rankedKeys.skip(3).take(8).toList();
      final pick = rest[rng.nextInt(rest.length)];
      targetArtists.add(artistDisplay[pick]!);
    }

    // Track whether the user likes slowed/remix styles
    final seedText = seedTracks
        .map((t) => t.title.toLowerCase())
        .join(' ');
    final userLikesEdits = seedText.contains('slowed') ||
        seedText.contains('remix') ||
        seedText.contains('speed up') ||
        seedText.contains('sped up') ||
        seedText.contains('nightcore');

    final editNoiseRe = RegExp(
      r'\b(slowed|reverb|nightcore|8d|speed\s*up|sped\s*up|karaoke|instrumental|cover|type\s*beat|ringtone)\b',
      caseSensitive: false,
    );

    final futures = <Future<List<TrackItem>>>[];
    // Discovery via YouTube Music & SoundCloud
    final allSources = MusicSource.values.toSet();
    for (final artist in targetArtists.take(4)) {
      futures.add(
        searchPlatforms(artist, allSources)
            .then((res) => res.tracks)
            .timeout(const Duration(seconds: 6), onTimeout: () => <TrackItem>[])
            .catchError((_) => <TrackItem>[]),
      );
    }

    final fetchedGroups = await Future.wait(futures);

    final seedSignatures = <String>{};
    final seedIds = <String>{};
    for (final t in seedTracks) {
      seedIds.add(t.id);
      seedSignatures.add(_waveSignature(t));
    }
    if (anchorTrack != null) {
      seedIds.add(anchorTrack.id);
      seedSignatures.add(_waveSignature(anchorTrack));
    }

    final seenSig = <String>{};
    final seenIds = <String>{};
    final freshSimilar = <TrackItem>[];

    for (final group in fetchedGroups) {
      for (final t in group) {
        if (t.durationSec > 0 && (t.durationSec < 50 || t.durationSec > 480)) {
          continue;
        }
        if (!userLikesEdits && editNoiseRe.hasMatch(t.title)) {
          continue;
        }
        final sig = _waveSignature(t);
        if (seedIds.contains(t.id) || seedSignatures.contains(sig)) continue;
        if (!seenIds.add(t.id) || !seenSig.add(sig)) continue;
        freshSimilar.add(t);
      }
    }

    freshSimilar.shuffle(rng);

    final familiarPool = List<TrackItem>.from(seedTracks)..shuffle(rng);
    final result = <TrackItem>[];
    final finalIds = <String>{};

    if (anchorTrack != null) {
      result.add(anchorTrack);
      finalIds.add(anchorTrack.id);
    }

    int freshIdx = 0;
    int famIdx = 0;

    // Interleave 3 fresh style-matched tracks with 1 familiar playlist track
    while (result.length < limit &&
        (freshIdx < freshSimilar.length || famIdx < familiarPool.length)) {
      for (int k = 0; k < 3 && freshIdx < freshSimilar.length; k++) {
        final t = freshSimilar[freshIdx++];
        if (finalIds.add(t.id)) result.add(t);
        if (result.length >= limit) break;
      }
      if (result.length >= limit) break;
      if (famIdx < familiarPool.length) {
        final t = familiarPool[famIdx++];
        if (finalIds.add(t.id)) result.add(t);
      }
    }

    return result;
  }

  static String _waveSignature(TrackItem t) {
    final a = t.artist
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-zа-яё0-9]+'), '');
    final title = t.title
        .toLowerCase()
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'[^a-zа-яё0-9]+'), '');
    return '$a::$title';
  }

  void dispose() {
    _yt.close();
  }
}

class _ScoredTrack {
  final TrackItem track;
  final double score;
  final int priorityRank;
  final int indexInSource;

  const _ScoredTrack({
    required this.track,
    required this.score,
    required this.priorityRank,
    required this.indexInSource,
  });
}
