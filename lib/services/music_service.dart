import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';

class ImportedPlaylistData {
  final String? title;
  final List<TrackItem> tracks;

  const ImportedPlaylistData({this.title, required this.tracks});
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

  /// Fast YouTube search via Innertube API (~400ms), with youtube_explode_dart fallback.
  Future<List<TrackItem>> searchYouTubeMusic(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final innertube = await _searchYouTubeInnertube(trimmed);
    if (innertube.isNotEmpty) return innertube;

    return _searchYouTubeExplode(trimmed);
  }

  Future<List<TrackItem>> _searchYouTubeInnertube(String query) async {
    try {
      final res = await http
          .post(
            Uri.parse(
                'https://www.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': browserUa,
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB',
                  'clientVersion': '2.20241126.01.00',
                  'hl': 'ru',
                  'gl': 'RU',
                },
              },
              'query': query,
              'params': 'EgIQAQ%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode != 200) return [];

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final sections = data['contents']?['twoColumnSearchResultsRenderer']
              ?['primaryContents']?['sectionListRenderer']?['contents']
          as List?;
      if (sections == null) return [];

      final results = <TrackItem>[];
      for (final section in sections) {
        final items = section['itemSectionRenderer']?['contents'] as List?;
        if (items == null) continue;
        for (final entry in items) {
          final v = entry['videoRenderer'] as Map<String, dynamic>?;
          if (v == null) continue;
          final videoId = v['videoId'] as String?;
          if (videoId == null) continue;

          final titleRuns = v['title']?['runs'] as List?;
          final title = titleRuns?.map((r) => r['text']).join() ?? 'Без названия';
          final ownerRuns = v['ownerText']?['runs'] as List?;
          final artist = ownerRuns?.firstOrNull?['text'] as String? ?? 'YouTube';
          final lengthText =
              v['lengthText']?['simpleText'] as String? ?? '';
          if (lengthText.isEmpty) continue; // skip livestreams

          final durationSec = _parseDurationText(lengthText);
          if (durationSec <= 0) continue;

          results.add(
            TrackItem(
              id: 'yt_$videoId',
              remoteId: videoId,
              title: title,
              artist: artist,
              source: 'YT Music',
              duration: lengthText,
              durationSec: durationSec,
              artworkUrl: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
            ),
          );
          if (results.length >= 15) return results;
        }
      }
      return results;
    } catch (e) {
      debugPrint('YT Innertube search error: $e');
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
          .search(query)
          .timeout(const Duration(seconds: 6));
      return searchList.take(12).map((video) {
        final dur = video.duration ?? const Duration(minutes: 3);
        final remoteId = video.id.value;
        return TrackItem(
          id: 'yt_$remoteId',
          remoteId: remoteId,
          title: video.title,
          artist: video.author,
          source: 'YT Music',
          duration: formatDuration(dur),
          durationSec: dur.inSeconds,
          artworkUrl: video.thumbnails.highResUrl,
        );
      }).toList();
    } catch (e) {
      debugPrint('YT explode search error: $e');
      _yt.close();
      _yt = YoutubeExplode();
      return [];
    }
  }

  /// Searches SoundCloud, YouTube Music, Yandex Music, and Spotify in parallel.
  Future<List<TrackItem>> searchAll(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final results = await Future.wait([
      searchSoundCloud(trimmed),
      searchYouTubeMusic(trimmed),
      searchYandexMusic(trimmed),
      searchSpotify(trimmed),
    ]);

    final sc = results[0];
    final yt = results[1];
    final ym = results[2];
    final sp = results[3];
    final combined = <TrackItem>[];
    final maxLen = [sc.length, yt.length, ym.length, sp.length]
        .reduce((a, b) => a > b ? a : b);
    for (int i = 0; i < maxLen; i++) {
      if (i < sc.length) combined.add(sc[i]);
      if (i < ym.length) combined.add(ym[i]);
      if (i < sp.length) combined.add(sp[i]);
      if (i < yt.length) combined.add(yt[i]);
    }
    return combined;
  }

  Future<List<TrackItem>> searchSpotify(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    // 1. Try Spotify anonymous web-player token (works in supported regions/VPN)
    try {
      final tokRes = await http
          .get(
            Uri.parse(
                'https://open.spotify.com/get_access_token?reason=transport&productType=web_player'),
            headers: {'User-Agent': browserUa},
          )
          .timeout(const Duration(seconds: 3));
      if (tokRes.statusCode == 200) {
        final token = jsonDecode(tokRes.body)['accessToken'] as String?;
        if (token != null && token.isNotEmpty) {
          final sRes = await http
              .get(
                Uri.parse(
                    'https://api.spotify.com/v1/search?q=${Uri.encodeComponent(trimmed)}&type=track&limit=15'),
                headers: {
                  'Authorization': 'Bearer $token',
                  'User-Agent': browserUa,
                },
              )
              .timeout(const Duration(seconds: 5));
          if (sRes.statusCode == 200) {
            final items =
                (jsonDecode(sRes.body)['tracks']?['items'] as List?) ?? [];
            final results = <TrackItem>[];
            for (final t in items) {
              final id = t['id']?.toString();
              final title = t['name'] as String?;
              if (id == null || title == null) continue;
              final artists = ((t['artists'] as List?) ?? [])
                  .map((a) => a['name']?.toString() ?? '')
                  .where((n) => n.isNotEmpty)
                  .join(', ');
              final ms = (t['duration_ms'] as int?) ?? 180000;
              final dur = Duration(milliseconds: ms);
              final images = (t['album']?['images'] as List?) ?? [];
              final art = images.isNotEmpty ? images.first['url'] as String? : null;
              results.add(TrackItem(
                id: 'sp_$id',
                remoteId: id,
                title: title,
                artist: artists.isNotEmpty ? artists : 'Spotify',
                source: 'Spotify',
                duration: formatDuration(dur),
                durationSec: dur.inSeconds,
                artworkUrl: art,
              ));
            }
            if (results.isNotEmpty) return results;
          }
        }
      }
    } catch (_) {}

    // 2. Fallback to public catalog metadata when Spotify anonymous token is geo-blocked
    try {
      final res = await http
          .get(
            Uri.parse(
                'https://itunes.apple.com/search?term=${Uri.encodeComponent(trimmed)}&media=music&entity=song&limit=15'),
            headers: {'User-Agent': browserUa},
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data['results'] as List?) ?? [];
      final results = <TrackItem>[];
      for (final item in list) {
        final id = item['trackId']?.toString();
        final title = item['trackName'] as String?;
        if (id == null || title == null) continue;
        final artist = (item['artistName'] as String?) ?? 'Spotify';
        final ms = (item['trackTimeMillis'] as int?) ?? 180000;
        final dur = Duration(milliseconds: ms);
        final rawArt = item['artworkUrl100'] as String?;
        results.add(TrackItem(
          id: 'sp_$id',
          remoteId: id,
          title: title,
          artist: artist,
          source: 'Spotify',
          duration: formatDuration(dur),
          durationSec: dur.inSeconds,
          artworkUrl: rawArt?.replaceAll('100x100bb', '500x500bb'),
        ));
      }
      return results;
    } catch (e) {
      debugPrint('Spotify catalog fallback error: $e');
      return [];
    }
  }

  Future<List<TrackItem>> searchYandexMusic(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    try {
      final uri = Uri.parse(
        'https://api.music.yandex.net/search'
        '?text=${Uri.encodeComponent(trimmed)}&type=track&page=0',
      );
      final res = await http
          .get(uri, headers: {'User-Agent': browserUa})
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return [];

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data['result']?['tracks']?['results'] as List?) ?? [];
      final results = <TrackItem>[];
      for (final item in list.take(15)) {
        final id = item['id']?.toString();
        final title = item['title'] as String?;
        if (id == null || title == null || title.isEmpty) continue;
        final artists = ((item['artists'] as List?) ?? [])
            .map((a) => a['name']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .join(', ');
        final ms = (item['durationMs'] as int?) ?? 180000;
        final dur = Duration(milliseconds: ms);
        final rawCover = item['coverUri'] as String?;
        final artUrl = rawCover != null && rawCover.isNotEmpty
            ? 'https://${rawCover.replaceAll('%%', '400x400')}'
            : null;

        results.add(
          TrackItem(
            id: 'ym_$id',
            remoteId: id,
            title: title,
            artist: artists.isNotEmpty ? artists : 'Яндекс Музыка',
            source: 'Яндекс',
            duration: formatDuration(dur),
            durationSec: dur.inSeconds,
            artworkUrl: artUrl,
          ),
        );
      }
      return results;
    } catch (e) {
      debugPrint('YM search error: $e');
      return [];
    }
  }

  Future<List<ResolvedStream>> resolveStreams(TrackItem track) async {
    final cached = _streamCache[track.id];
    if (cached != null && cached.isValid) {
      return cached.streams;
    }

    final streams = <ResolvedStream>[];
    if (track.isSoundCloud) {
      await _resolveSoundCloudStream(track, streams);
    } else if (track.source == 'Яндекс' || track.source == 'Spotify') {
      final q = '${track.artist} ${track.title}';
      final scMatches = await searchSoundCloud(q);
      if (scMatches.isNotEmpty) {
        await _resolveSoundCloudStream(scMatches.first, streams);
      }
      if (streams.isEmpty) {
        final ytMatches = await searchYouTubeMusic(q);
        if (ytMatches.isNotEmpty) {
          await _resolveYouTubeStream(ytMatches.first.remoteId, streams);
        }
      }
    } else {
      await _resolveYouTubeStream(track.remoteId, streams);
    }

    if (streams.isNotEmpty) {
      _streamCache[track.id] = _CachedStreamEntry(
        streams,
        DateTime.now().add(const Duration(minutes: 10)),
      );
    }
    return streams;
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

  Future<bool> downloadToFile(
    ResolvedStream stream,
    File targetFile,
    void Function(double progress)? onProgress,
  ) async {
    if (stream.isHls) return false;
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

  Future<ImportedPlaylistData> importYandexMusicPlaylist(
    String rawInput, {
    bool preferSoundCloud = true,
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(rawInput);
      final url = urlMatch?.group(0) ?? rawInput.trim();

      Uri? apiUri;
      final userPl =
          RegExp(r'users/([^/]+)/playlists/(\d+)').firstMatch(url);
      if (userPl != null) {
        apiUri = Uri.parse(
          'https://api.music.yandex.net/users/${userPl.group(1)}/playlists/${userPl.group(2)}',
        );
      } else {
        final uuidPl = RegExp(r'playlists/([^/?#]+)').firstMatch(url);
        if (uuidPl != null) {
          apiUri = Uri.parse(
            'https://api.music.yandex.net/playlist/${uuidPl.group(1)}',
          );
        }
      }
      if (apiUri == null) return const ImportedPlaylistData(tracks: []);

      final res = await http
          .get(apiUri, headers: {'User-Agent': browserUa})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const ImportedPlaylistData(tracks: []);

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final result = data['result'] as Map<String, dynamic>?;
      if (result == null) return const ImportedPlaylistData(tracks: []);

      final title = result['title'] as String?;
      final rawTracks = (result['tracks'] as List?) ?? [];
      final tracks = <TrackItem>[];
      for (final item in rawTracks) {
        final t = (item['track'] as Map<String, dynamic>?) ??
            (item as Map<String, dynamic>?);
        if (t == null) continue;
        final id = t['id']?.toString();
        final tTitle = t['title'] as String?;
        if (id == null || tTitle == null || tTitle.isEmpty) continue;

        final artists = ((t['artists'] as List?) ?? [])
            .map((a) => a['name']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .join(', ');
        final ms = (t['durationMs'] as int?) ?? 180000;
        final dur = Duration(milliseconds: ms);
        final rawCover = t['coverUri'] as String?;
        final artUrl = rawCover != null && rawCover.isNotEmpty
            ? 'https://${rawCover.replaceAll('%%', '400x400')}'
            : null;

        tracks.add(
          TrackItem(
            id: 'ym_$id',
            remoteId: id,
            title: tTitle,
            artist: artists.isNotEmpty ? artists : 'Яндекс Музыка',
            source: 'Яндекс',
            duration: formatDuration(dur),
            durationSec: dur.inSeconds,
            artworkUrl: artUrl,
          ),
        );
      }

      return ImportedPlaylistData(title: title, tracks: tracks);
    } catch (e) {
      debugPrint('YM playlist import error: $e');
      return const ImportedPlaylistData(tracks: []);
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

  Future<List<TrackItem>> importFromTextLines(
    List<String> lines, {
    bool preferSoundCloud = true,
    void Function(int done, int total)? onProgress,
  }) async {
    final cleanLines = lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final results = <TrackItem>[];
    int done = 0;

    // Resolve in batches of 6 in parallel so 160+ track playlists import quickly
    for (int i = 0; i < cleanLines.length; i += 6) {
      final batch = cleanLines.skip(i).take(6).toList();
      final batchResults = await Future.wait(batch.map((raw) async {
        final query = raw.replaceAll('—', '-').replaceAll('–', '-');
        var found = preferSoundCloud
            ? await searchSoundCloud(query)
            : await searchYouTubeMusic(query);
        if (found.isEmpty) {
          found = preferSoundCloud
              ? await searchYouTubeMusic(query)
              : await searchSoundCloud(query);
        }
        return found.isNotEmpty ? found.first : null;
      }));
      for (final item in batchResults) {
        if (item != null) results.add(item);
      }
      done += batch.length;
      onProgress?.call(done, cleanLines.length);
    }
    return results;
  }

  void dispose() {
    _yt.close();
  }
}
