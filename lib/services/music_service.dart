import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';
import 'app_settings_service.dart';
import 'local_stream_proxy.dart';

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

class _CachedSearchEntry<T> {
  final T data;
  final DateTime expiresAt;

  _CachedSearchEntry(this.data, this.expiresAt);

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class _YtInnertubeResult {
  final List<TrackItem> tracks;
  final bool networkFailed;

  const _YtInnertubeResult(this.tracks, {this.networkFailed = false});
}

class AkoryyMusicService {
  YoutubeExplode _yt = YoutubeExplode();
  final http.Client _http = http.Client();
  String? _scClientId;
  Future<String?>? _scClientIdInFlight;
  final Map<String, _CachedStreamEntry> _streamCache = {};
  final Map<String, _CachedSearchEntry<List<TrackItem>>> _searchCache = {};
  final Map<String, _CachedSearchEntry<List<ArtistProfile>>>
      _artistSearchCache = {};
  DateTime? _ytDegradedUntil;

  static const Duration _searchCacheTtl = Duration(minutes: 3);
  static const int _maxSearchCacheEntries = 40;

  bool get isYouTubeDegraded =>
      _ytDegradedUntil != null && DateTime.now().isBefore(_ytDegradedUntil!);

  void invalidateStreamCache(String trackId) {
    _streamCache.remove(trackId);
  }

  static const String browserUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String mobileUa =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const Map<String, String> _scHeaders = {
    'User-Agent': browserUa,
    'Accept': 'application/json, text/plain, */*',
  };

  static const String _ymSignSalt = 'XGRlBW9FXlekgbPrRHuSiA';
  static const String yandexOAuthUrl =
      'https://oauth.yandex.ru/authorize?response_type=token&client_id=23cabbbdc6cd418abb4b39c32c41195d';

  /// Extracts a clean Yandex OAuth token from either a raw token string,
  /// `"OAuth <token>"`, or a full redirect URL containing `access_token=...`.
  static String extractYandexToken(String raw) {
    var clean = raw.trim().replaceAll('"', '').replaceAll("'", '');
    final urlMatch = RegExp(r'access_token=([^&\s#]+)').firstMatch(clean);
    if (urlMatch != null) {
      clean = Uri.decodeComponent(urlMatch.group(1)!).trim();
    }
    if (clean.toLowerCase().startsWith('oauth ')) {
      clean = clean.substring(6).trim();
    }
    return clean;
  }

  static Map<String, String> _ymHeaders(String token) => {
        'Authorization': 'OAuth $token',
        'X-Yandex-Music-Client': 'YandexMusicAndroid/24023621',
        'User-Agent': 'Yandex-Music-API',
        'Accept': 'application/json',
      };

  static String? get _activeYandexToken {
    final raw = AppSettingsService.instance.yandexMusicToken?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  static List<MusicSource> get availableSources => [
        if (AppSettingsService.instance.isYandexMusicEnabled)
          MusicSource.yandexMusic,
        MusicSource.youtubeMusic,
        MusicSource.soundcloud,
      ];

  /// Validates a Yandex Music OAuth token against `/account/status`.
  static Future<({bool ok, String? accountName, bool hasPlus, String? error})>
      verifyYandexMusicToken(String rawToken) async {
    final token = extractYandexToken(rawToken);
    if (token.length < 16) {
      return (
        ok: false,
        accountName: null,
        hasPlus: false,
        error: 'Токен слишком короткий. Вставьте токен или полную ссылку после авторизации.',
      );
    }
    final client = http.Client();
    try {
      final res = await client
          .get(
            Uri.parse('https://api.music.yandex.net/account/status'),
            headers: _ymHeaders(token),
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 401 || res.statusCode == 403) {
        return (
          ok: false,
          accountName: null,
          hasPlus: false,
          error: 'Неверный или истёкший токен Яндекс Музыки.',
        );
      }
      if (res.statusCode != 200) {
        return (
          ok: false,
          accountName: null,
          hasPlus: false,
          error: 'Ошибка ответа Яндекса (HTTP ${res.statusCode}).',
        );
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final result = body['result'] as Map<String, dynamic>?;
      final account = result?['account'] as Map<String, dynamic>?;
      final uid = account?['uid'];
      if (uid == null) {
        return (
          ok: false,
          accountName: null,
          hasPlus: false,
          error: 'Токен не привязан к аккаунту Яндекс Музыки.',
        );
      }
      final displayName = (account?['displayName'] as String?)?.trim();
      final fullName = (account?['fullName'] as String?)?.trim();
      final login = (account?['login'] as String?)?.trim();
      final name = (displayName != null && displayName.isNotEmpty)
          ? displayName
          : (fullName != null && fullName.isNotEmpty)
              ? fullName
              : (login != null && login.isNotEmpty ? login : 'ID $uid');
      final plus = result?['plus'] as Map<String, dynamic>?;
      final hasPlus = plus?['hasPlus'] == true;
      return (ok: true, accountName: name, hasPlus: hasPlus, error: null);
    } catch (e) {
      return (
        ok: false,
        accountName: null,
        hasPlus: false,
        error: 'Не удалось подключиться к api.music.yandex.net: $e',
      );
    } finally {
      client.close();
    }
  }

  static String? _formatYmCover(String? rawUri, {String size = '400x400'}) {
    if (rawUri == null || rawUri.trim().isEmpty) return null;
    final clean = rawUri.trim().replaceAll('%%', size);
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    return 'https://$clean';
  }

  TrackItem? _parseYandexTrack(Map<String, dynamic> item) {
    if (item['available'] == false) return null;
    final rawId = item['id']?.toString();
    if (rawId == null || rawId.isEmpty) return null;

    final rawTitle = (item['title'] as String?)?.trim() ?? 'Без названия';
    final version = (item['version'] as String?)?.trim();
    final title = (version != null && version.isNotEmpty)
        ? '$rawTitle ($version)'
        : rawTitle;

    final artistsList = (item['artists'] as List?) ?? const [];
    final artistNames = <String>[];
    String? firstArtistId;
    String? firstArtistAvatar;
    for (final a in artistsList) {
      if (a is Map) {
        final name = (a['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) artistNames.add(name);
        if (firstArtistId == null && a['id'] != null) {
          firstArtistId = 'ym_${a['id']}';
          final cover = a['cover'] as Map?;
          firstArtistAvatar = _formatYmCover(cover?['uri'] as String?);
        }
      }
    }
    final artist =
        artistNames.isNotEmpty ? artistNames.join(', ') : 'Яндекс Музыка';

    final ms = (item['durationMs'] as num?)?.toInt() ?? 180000;
    final dur = Duration(milliseconds: ms);

    String? coverUri = item['coverUri'] as String?;
    if (coverUri == null || coverUri.isEmpty) {
      final albums = (item['albums'] as List?) ?? const [];
      if (albums.isNotEmpty && albums.first is Map) {
        coverUri = (albums.first as Map)['coverUri'] as String?;
      }
    }

    return TrackItem(
      id: 'ym_$rawId',
      remoteId: rawId,
      title: title,
      artist: artist,
      source: MusicSource.yandexMusic.sourceName,
      duration: formatDuration(dur),
      durationSec: dur.inSeconds,
      artworkUrl: _formatYmCover(coverUri),
      artistId: firstArtistId,
      artistAvatarUrl: firstArtistAvatar,
    );
  }

  Future<List<TrackItem>> searchYandexMusic(String query) async {
    final token = _activeYandexToken;
    final trimmed = query.trim();
    if (token == null || trimmed.isEmpty) return [];

    try {
      final uri = Uri.parse(
        'https://api.music.yandex.net/search'
        '?text=${Uri.encodeComponent(trimmed)}&page=0&type=track&nococrrect=false',
      );
      final res = await _http
          .get(uri, headers: _ymHeaders(token))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tracksMap = data['result']?['tracks'] as Map<String, dynamic>?;
      final results = (tracksMap?['results'] as List?) ?? const [];
      final parsed = <TrackItem>[];
      for (final raw in results) {
        if (raw is Map<String, dynamic>) {
          final track = _parseYandexTrack(raw);
          if (track != null) parsed.add(track);
        } else if (raw is Map) {
          final track = _parseYandexTrack(Map<String, dynamic>.from(raw));
          if (track != null) parsed.add(track);
        }
      }
      return parsed;
    } catch (e) {
      debugPrint('Yandex Music search error: $e');
      return [];
    }
  }

  Future<List<ArtistProfile>> searchYandexMusicArtists(String query) async {
    final token = _activeYandexToken;
    final trimmed = query.trim();
    if (token == null || trimmed.isEmpty) return [];

    try {
      final uri = Uri.parse(
        'https://api.music.yandex.net/search'
        '?text=${Uri.encodeComponent(trimmed)}&page=0&type=artist&nococrrect=false',
      );
      final res = await _http
          .get(uri, headers: _ymHeaders(token))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final artistsMap = data['result']?['artists'] as Map<String, dynamic>?;
      final results = (artistsMap?['results'] as List?) ?? const [];
      final out = <ArtistProfile>[];
      for (final raw in results.take(10)) {
        if (raw is! Map) continue;
        final id = raw['id']?.toString();
        final name = (raw['name'] as String?)?.trim();
        if (id == null || name == null || name.isEmpty) continue;
        final cover = raw['cover'] as Map?;
        final counts = raw['counts'] as Map?;
        out.add(ArtistProfile(
          id: 'ym_$id',
          name: name,
          avatarUrl: _formatYmCover(cover?['uri'] as String?),
          followersCount: (raw['likesCount'] as num?)?.toInt() ?? 0,
          trackCount: (counts?['tracks'] as num?)?.toInt() ?? 0,
        ));
      }
      return out;
    } catch (e) {
      debugPrint('Yandex Music artist search error: $e');
      return [];
    }
  }

  Future<ArtistProfile?> getYandexArtistProfile(String artistId) async {
    final token = _activeYandexToken;
    if (token == null) return null;
    final cleanId =
        artistId.startsWith('ym_') ? artistId.substring(3) : artistId;
    try {
      final res = await _http
          .get(
            Uri.parse(
              'https://api.music.yandex.net/artists/$cleanId/brief-info',
            ),
            headers: _ymHeaders(token),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final artist = data['result']?['artist'] as Map<String, dynamic>?;
      if (artist == null) return null;
      final cover = artist['cover'] as Map?;
      final counts = artist['counts'] as Map?;
      return ArtistProfile(
        id: 'ym_${artist['id'] ?? cleanId}',
        name: (artist['name'] as String?) ?? 'Артист',
        avatarUrl: _formatYmCover(cover?['uri'] as String?),
        followersCount: (artist['likesCount'] as num?)?.toInt() ?? 0,
        trackCount: (counts?['tracks'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      debugPrint('Yandex artist profile error: $e');
      return null;
    }
  }

  Future<List<TrackItem>> getYandexArtistTracks(String artistId) async {
    final token = _activeYandexToken;
    if (token == null) return [];
    final cleanId =
        artistId.startsWith('ym_') ? artistId.substring(3) : artistId;
    try {
      final res = await _http
          .get(
            Uri.parse(
              'https://api.music.yandex.net/artists/$cleanId/tracks?page=0&page-size=50',
            ),
            headers: _ymHeaders(token),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tracks = (data['result']?['tracks'] as List?) ?? const [];
      final out = <TrackItem>[];
      for (final raw in tracks) {
        if (raw is Map) {
          final parsed = _parseYandexTrack(Map<String, dynamic>.from(raw));
          if (parsed != null) out.add(parsed);
        }
      }
      return out;
    } catch (e) {
      debugPrint('Yandex artist tracks error: $e');
      return [];
    }
  }

  Future<void> _resolveYandexMusicStream(
    String trackId,
    List<ResolvedStream> out,
  ) async {
    final token = _activeYandexToken;
    if (token == null) return;
    final cleanId = trackId.startsWith('ym_') ? trackId.substring(3) : trackId;
    try {
      final infoRes = await _http
          .get(
            Uri.parse(
              'https://api.music.yandex.net/tracks/$cleanId/download-info',
            ),
            headers: _ymHeaders(token),
          )
          .timeout(const Duration(seconds: 6));
      if (infoRes.statusCode != 200) return;

      final data = jsonDecode(infoRes.body) as Map<String, dynamic>;
      final infos = (data['result'] as List?)?.whereType<Map>().toList() ?? [];
      if (infos.isEmpty) return;

      // Prefer MP3 with highest bitrate (e.g. 320 / 192 kbps)
      infos.sort((a, b) {
        final aMp3 = (a['codec']?.toString().toLowerCase() == 'mp3') ? 1 : 0;
        final bMp3 = (b['codec']?.toString().toLowerCase() == 'mp3') ? 1 : 0;
        if (aMp3 != bMp3) return bMp3.compareTo(aMp3);
        final aBr = (a['bitrateInKbps'] as num?)?.toInt() ?? 0;
        final bBr = (b['bitrateInKbps'] as num?)?.toInt() ?? 0;
        return bBr.compareTo(aBr);
      });

      for (final chosen in infos.take(2)) {
        final rawDlUrl = chosen['downloadInfoUrl'] as String?;
        if (rawDlUrl == null || rawDlUrl.isEmpty) continue;
        final dlUrl = rawDlUrl.contains('?')
            ? '$rawDlUrl&format=json'
            : '$rawDlUrl?format=json';

        final xmlOrJsonRes = await _http
            .get(Uri.parse(dlUrl), headers: _ymHeaders(token))
            .timeout(const Duration(seconds: 6));
        if (xmlOrJsonRes.statusCode != 200) continue;

        String? host;
        String? path;
        String? ts;
        String? s;

        final bodyText = xmlOrJsonRes.body.trim();
        if (bodyText.startsWith('{')) {
          final map = jsonDecode(bodyText) as Map<String, dynamic>;
          host = map['host'] as String?;
          path = map['path'] as String?;
          ts = map['ts']?.toString();
          s = map['s'] as String?;
        } else {
          host = RegExp(r'<host>(.*?)</host>').firstMatch(bodyText)?.group(1);
          path = RegExp(r'<path>(.*?)</path>').firstMatch(bodyText)?.group(1);
          ts = RegExp(r'<ts>(.*?)</ts>').firstMatch(bodyText)?.group(1);
          s = RegExp(r'<s>(.*?)</s>').firstMatch(bodyText)?.group(1);
        }

        if (host == null || path == null || ts == null || s == null) continue;
        final pathNoSlash = path.startsWith('/') ? path.substring(1) : path;
        final sign =
            md5.convert(utf8.encode('$_ymSignSalt$pathNoSlash$s')).toString();
        final directUrl = 'https://$host/get-mp3/$sign/$ts$path';
        final codec = chosen['codec']?.toString().toLowerCase() ?? 'mp3';
        out.add(ResolvedStream(
          url: directUrl,
          mimeType: codec == 'aac' ? 'audio/mp4' : 'audio/mpeg',
        ));
      }
    } catch (e) {
      debugPrint('Yandex stream resolve error: $e');
    }
  }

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
    if (!forceRefresh && _scClientIdInFlight != null) {
      return _scClientIdInFlight!;
    }
    if (forceRefresh) {
      _scClientId = null;
    }

    final future = _fetchSoundCloudClientId();
    _scClientIdInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_scClientIdInFlight, future)) {
        _scClientIdInFlight = null;
      }
    }
  }

  Future<String?> _fetchSoundCloudClientId() async {
    try {
      final res = await _http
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
      playbackCount: (item['playback_count'] as num?)?.toInt() ?? 0,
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
      var res = await _http
          .get(uri, headers: _scHeaders)
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 401) {
        clientId = await _getSoundCloudClientId(forceRefresh: true);
        if (clientId == null) return [];
        res = await _http
            .get(
              Uri.parse(
                'https://api-v2.soundcloud.com/search/users'
                '?q=${Uri.encodeComponent(trimmed)}&client_id=$clientId&limit=10',
              ),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 4));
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
      final res = await _http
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
              final existing = byId[parsed.id];
              if (existing == null ||
                  parsed.playbackCount >= existing.playbackCount) {
                byId[parsed.id] = parsed;
              }
            }
          }
        }
      }

      // 1. Fetch official SoundCloud top tracks + first page of all tracks in parallel
      final initial = await Future.wait([
        _http
            .get(
              Uri.parse(
                  'https://api-v2.soundcloud.com/users/$userId/toptracks?client_id=$clientId&limit=50'),
              headers: _scHeaders,
            )
            .timeout(const Duration(seconds: 6))
            .catchError((_) => http.Response('', 500)),
        _http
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
        final pageRes = await _http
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
      return await _http
          .get(uri, headers: _scHeaders)
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('SC search request error: $e');
      return null;
    }
  }

  /// Fast YouTube Music search via YT Music Innertube API (strictly Songs),
  /// with filtered youtube_explode_dart fallback only when YouTube is reachable.
  Future<List<TrackItem>> searchYouTubeMusic(
    String query, {
    Duration? timeout,
    bool rethrowOnNetworkError = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final innertubeTimeout = timeout ??
        (isYouTubeDegraded
            ? const Duration(milliseconds: 2000)
            : const Duration(seconds: 4));

    final ytMusic = await _searchYouTubeMusicInnertube(
      trimmed,
      timeout: innertubeTimeout,
    );
    if (ytMusic.tracks.isNotEmpty) {
      _ytDegradedUntil = null;
      return ytMusic.tracks;
    }

    if (ytMusic.networkFailed) {
      // YouTube is unreachable / throttled — do not waste another timeout on
      // youtube_explode_dart (it hits the same blocked host).
      _ytDegradedUntil = DateTime.now().add(const Duration(minutes: 2));
      if (rethrowOnNetworkError) {
        throw TimeoutException('YouTube Music unreachable');
      }
      return [];
    }

    return _searchYouTubeExplode(trimmed);
  }

  /// Queries music.youtube.com Innertube API with the Songs-only filter param
  /// (`EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D`) so regular YouTube videos are excluded.
  Future<_YtInnertubeResult> _searchYouTubeMusicInnertube(
    String query, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    try {
      final res = await _http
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
          .timeout(timeout);

      if (res.statusCode != 200) return const _YtInnertubeResult([]);

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tabs =
          data['contents']?['tabbedSearchResultsRenderer']?['tabs'] as List?;
      if (tabs == null || tabs.isEmpty) return const _YtInnertubeResult([]);

      final sections = tabs.first['tabRenderer']?['content']
          ?['sectionListRenderer']?['contents'] as List?;
      if (sections == null) return const _YtInnertubeResult([]);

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
          if (results.length >= 15) return _YtInnertubeResult(results);
        }
      }
      return _YtInnertubeResult(results);
    } on TimeoutException catch (e) {
      debugPrint('YT Music Innertube search timeout: $e');
      return const _YtInnertubeResult([], networkFailed: true);
    } on SocketException catch (e) {
      debugPrint('YT Music Innertube search socket error: $e');
      return const _YtInnertubeResult([], networkFailed: true);
    } on http.ClientException catch (e) {
      debugPrint('YT Music Innertube search client error: $e');
      return const _YtInnertubeResult([], networkFailed: true);
    } catch (e) {
      debugPrint('YT Music Innertube search error: $e');
      return const _YtInnertubeResult([]);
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
          .timeout(const Duration(seconds: 4));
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

  void _putSearchCache<T>(
    Map<String, _CachedSearchEntry<T>> cache,
    String key,
    T value,
  ) {
    if (cache.length >= _maxSearchCacheEntries) {
      cache.remove(cache.keys.first);
    }
    cache[key] = _CachedSearchEntry(
      value,
      DateTime.now().add(_searchCacheTtl),
    );
  }

  /// Searches the selected [sources] (YouTube Music and/or SoundCloud) in parallel.
  /// Calls [onPartialResult] as soon as each platform responds so the UI never
  /// blocks on a slow or unreachable source.
  Future<MultiSearchResult> searchPlatforms(
    String query,
    Set<MusicSource> sources, {
    void Function(MultiSearchResult partial)? onPartialResult,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || sources.isEmpty) {
      return const MultiSearchResult(tracks: []);
    }

    final normKey = _normalizeSearchText(trimmed);
    final orderedSources = MusicSource.values
        .where(sources.contains)
        .toList();
    final failedSources = <MusicSource>{};
    final perSourceResults = <MusicSource, List<TrackItem>>{};
    List<ArtistProfile> artists = const [];

    MultiSearchResult buildSnapshot() {
      final merged = mergeAndRankResults(
        query: trimmed,
        perSourceResults: perSourceResults,
      );
      return MultiSearchResult(
        tracks: merged,
        artists: artists,
        failedSources: Set<MusicSource>.from(failedSources),
      );
    }

    void emitPartial() {
      if (onPartialResult == null) return;
      onPartialResult(buildSnapshot());
    }

    final uncachedSources = <MusicSource>[];
    bool hadCachedData = false;

    for (final src in orderedSources) {
      final cacheKey = '${src.name}:$normKey';
      final cached = _searchCache[cacheKey];
      if (cached != null && cached.isValid) {
        perSourceResults[src] = cached.data;
        hadCachedData = true;
      } else {
        uncachedSources.add(src);
      }
    }

    final wantScArtists = sources.contains(MusicSource.soundcloud);
    final wantYmArtists = sources.contains(MusicSource.yandexMusic) &&
        AppSettingsService.instance.isYandexMusicEnabled;
    bool needArtists = wantScArtists || wantYmArtists;
    final artistCacheKey =
        '${wantYmArtists ? 'ym' : ''}${wantScArtists ? 'sc' : ''}:$normKey';
    if (needArtists) {
      final cachedArtists = _artistSearchCache[artistCacheKey];
      if (cachedArtists != null && cachedArtists.isValid) {
        artists = cachedArtists.data;
        needArtists = false;
        hadCachedData = true;
      }
    }

    if (hadCachedData) {
      if (uncachedSources.isEmpty && !needArtists) {
        return buildSnapshot();
      }
      emitPartial();
    }

    Future<void> runSource(MusicSource src) async {
      try {
        final List<TrackItem> items;
        switch (src) {
          case MusicSource.yandexMusic:
            items = await searchYandexMusic(trimmed)
                .timeout(const Duration(seconds: 6));
            break;
          case MusicSource.youtubeMusic:
            final ytTimeout = (isYouTubeDegraded && sources.length > 1)
                ? const Duration(milliseconds: 1800)
                : const Duration(seconds: 4);
            items = await searchYouTubeMusic(
              trimmed,
              timeout: ytTimeout,
              rethrowOnNetworkError: true,
            ).timeout(ytTimeout + const Duration(seconds: 1));
            break;
          case MusicSource.soundcloud:
            items = await searchSoundCloud(trimmed)
                .timeout(const Duration(seconds: 6));
            break;
        }
        perSourceResults[src] = items;
        if (items.isNotEmpty) {
          _putSearchCache(_searchCache, '${src.name}:$normKey', items);
        }
      } catch (e) {
        debugPrint('Multi-search failed for ${src.displayName}: $e');
        failedSources.add(src);
        perSourceResults[src] = const [];
      }
      emitPartial();
    }

    final futures = <Future<void>>[
      for (final src in uncachedSources) runSource(src),
    ];

    if (needArtists) {
      futures.add(() async {
        try {
          final artistFutures = <Future<List<ArtistProfile>>>[
            if (wantYmArtists)
              searchYandexMusicArtists(trimmed)
                  .timeout(const Duration(seconds: 5), onTimeout: () => const []),
            if (wantScArtists)
              searchSoundCloudArtists(trimmed)
                  .timeout(const Duration(seconds: 4), onTimeout: () => const []),
          ];
          final groups = await Future.wait(artistFutures);
          final combined = <ArtistProfile>[];
          final seenNames = <String>{};
          for (final g in groups) {
            for (final a in g) {
              final key = a.name.toLowerCase().trim();
              if (seenNames.add(key)) {
                combined.add(a);
              }
            }
          }
          artists = combined;
          if (artists.isNotEmpty) {
            _putSearchCache(_artistSearchCache, artistCacheKey, artists);
            emitPartial();
          }
        } catch (e) {
          debugPrint('Multi-search artists error: $e');
        }
      }());
    }

    await Future.wait(futures);

    return buildSnapshot();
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
    final res = await searchPlatforms(query, availableSources.toSet());
    return res.tracks;
  }

  Future<List<ResolvedStream>> resolveStreams(
    TrackItem track, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = _streamCache[track.id];
      if (cached != null && cached.isValid) {
        return cached.streams;
      }
    } else {
      _streamCache.remove(track.id);
    }

    final streams = <ResolvedStream>[];
    if (track.isYandexMusic) {
      await _resolveYandexMusicStream(track.remoteId, streams);
    } else if (track.isSoundCloud) {
      await _resolveSoundCloudStream(track, streams);
    } else if (track.source == 'YT Music' || track.id.startsWith('yt_')) {
      if (isYouTubeDegraded) {
        // YouTube failed recently (e.g. ISP throttling / bot-check).
        // Race YouTube against SoundCloud in parallel so playback starts fast
        // without blocking 15+ seconds, while still preferring YouTube if VPN
        // or network recovers.
        await _resolveYouTubeOrSoundCloudRace(track, streams);
      } else {
        await _resolveYouTubeStream(
          track.remoteId,
          streams,
          preferAlternativeClients: forceRefresh,
        );
      }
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

  /// First-winner parallel race via SoundCloud and YouTube Music when a track
  /// needs fallback stream resolution.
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
            .timeout(const Duration(seconds: 7), onTimeout: () => const []);
        if (scMatches.isNotEmpty && !winner.isCompleted) {
          final scOut = <ResolvedStream>[];
          await _resolveSoundCloudStream(scMatches.first, scOut)
              .timeout(const Duration(seconds: 7), onTimeout: () {});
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
            .timeout(const Duration(seconds: 7), onTimeout: () => const []);
        if (ytMatches.isNotEmpty && !winner.isCompleted) {
          final ytOut = <ResolvedStream>[];
          await _resolveYouTubeStream(ytMatches.first.remoteId, ytOut)
              .timeout(const Duration(seconds: 8), onTimeout: () {});
          finishOne(ytOut);
          return;
        }
      } catch (_) {}
      finishOne(const []);
    }();

    final resolved = await winner.future
        .timeout(const Duration(seconds: 12), onTimeout: () => const []);
    out.addAll(resolved);
  }

  Future<ResolvedStream?> _fetchSoundCloudTranscoding(
    String transcodingUrl, {
    String? mimeType,
  }) async {
    String? clientId = await _getSoundCloudClientId();
    if (clientId == null) return null;

    Future<http.Response> sendReq(String cid) {
      final sep = transcodingUrl.contains('?') ? '&' : '?';
      final url = '$transcodingUrl${sep}client_id=$cid';
      return _http
          .get(Uri.parse(url), headers: _scHeaders)
          .timeout(const Duration(seconds: 9));
    }

    try {
      var res = await sendReq(clientId);
      if (res.statusCode == 401) {
        clientId = await _getSoundCloudClientId(forceRefresh: true);
        if (clientId == null) return null;
        res = await sendReq(clientId);
      }
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final mediaUrl = json['url'] as String?;
        if (mediaUrl != null && mediaUrl.isNotEmpty) {
          final isHls = mediaUrl.contains('.m3u8');
          final inferredMime = mimeType ??
              (transcodingUrl.contains('mp3') || mediaUrl.contains('.mp3')
                  ? 'audio/mpeg'
                  : null);
          return ResolvedStream(
            url: mediaUrl,
            // SoundCloud CDN does not require custom headers; leaving headers
            // empty avoids just_audio spinning up its internal header-proxy
            // (which breaks HLS .m3u8 playback on Windows Media Foundation).
            headers: const {},
            isHls: isHls,
            mimeType: inferredMime,
          );
        }
      }
    } catch (e) {
      debugPrint('SC stream resolve error: $e');
    }
    return null;
  }

  Future<void> _resolveSoundCloudStream(
    TrackItem track,
    List<ResolvedStream> out, {
    bool includeAllTranscodings = false,
  }) async {
    final seenTranscodingUrls = <String>{};

    final transcodingUrl = track.streamTranscodingUrl;
    if (transcodingUrl != null && transcodingUrl.isNotEmpty) {
      seenTranscodingUrls.add(transcodingUrl);
      final resolved = await _fetchSoundCloudTranscoding(transcodingUrl);
      if (resolved != null) {
        out.add(resolved);
      }
    }

    // Re-fetch track transcodings if none resolved, or when downloading and we
    // don't yet have a progressive stream (e.g. saved URL was HLS or stale).
    final needFullLookup = out.isEmpty ||
        (includeAllTranscodings && !out.any((s) => !s.isHls));
    if (!needFullLookup || track.remoteId.isEmpty) return;

    String? clientId = await _getSoundCloudClientId();
    if (clientId == null) return;

    try {
      Future<http.Response> fetchTrack(String cid) => _http
          .get(
            Uri.parse(
                'https://api-v2.soundcloud.com/tracks/${track.remoteId}?client_id=$cid'),
            headers: _scHeaders,
          )
          .timeout(const Duration(seconds: 9));

      var res = await fetchTrack(clientId);
      if (res.statusCode == 401) {
        clientId = await _getSoundCloudClientId(forceRefresh: true);
        if (clientId == null) return;
        res = await fetchTrack(clientId);
      }
      if (res.statusCode != 200) return;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final transcodings = (data['media']?['transcodings'] as List?) ?? [];
      if (transcodings.isEmpty) return;

      final ordered = <Map<String, dynamic>>[];
      for (final t in transcodings) {
        if (t is Map && t['format']?['protocol'] == 'progressive') {
          ordered.add(Map<String, dynamic>.from(t));
        }
      }
      for (final t in transcodings) {
        if (t is Map &&
            t['format']?['protocol'] == 'hls' &&
            ((t['format']?['mime_type'] as String?) ?? '').contains('mp4')) {
          ordered.add(Map<String, dynamic>.from(t));
        }
      }
      for (final t in transcodings) {
        if (t is Map && t['format']?['protocol'] == 'hls') {
          final m = Map<String, dynamic>.from(t);
          if (!ordered.any((e) => e['url'] == m['url'])) {
            ordered.add(m);
          }
        }
      }

      for (final t in ordered) {
        final tUrl = t['url'] as String?;
        if (tUrl == null || tUrl.isEmpty || !seenTranscodingUrls.add(tUrl)) {
          continue;
        }
        final mime = t['format']?['mime_type'] as String?;
        final resolved = await _fetchSoundCloudTranscoding(tUrl, mimeType: mime);
        if (resolved != null) {
          out.add(resolved);
          if (!includeAllTranscodings) return;
        }
      }
    } catch (e) {
      debugPrint('SC full track lookup error: $e');
    }
  }

  String _userAgentForYtClient(YoutubeApiClient client) {
    final context = client.payload['context'];
    if (context is Map) {
      final clientMap = context['client'];
      if (clientMap is Map) {
        final ua = clientMap['userAgent'];
        if (ua is String && ua.isNotEmpty) return ua;
      }
    }
    return browserUa;
  }

  Future<List<ResolvedStream>> _resolveYouTubeWithClient(
    String videoId,
    YoutubeApiClient client,
  ) async {
    try {
      final manifest = await _yt.videos.streamsClient
          .getManifest(videoId, ytClients: [client])
          .timeout(const Duration(seconds: 7));

      final audioOnly = manifest.audioOnly.toList();
      if (audioOnly.isEmpty) return const [];

      final mp4 = audioOnly
          .where((s) => s.codec.mimeType.contains('mp4'))
          .toList()
        ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
      final other = audioOnly
          .where((s) => !s.codec.mimeType.contains('mp4'))
          .toList()
        ..sort((a, b) => b.bitrate.compareTo(a.bitrate));

      final ua = _userAgentForYtClient(client);
      ResolvedStream toResolved(AudioOnlyStreamInfo chosen) {
        final rawUrl = chosen.url.toString();
        return ResolvedStream(
          url: rawUrl,
          headers: {'User-Agent': ua},
          isHls: rawUrl.contains('.m3u8'),
          totalBytes: chosen.size.totalBytes,
          mimeType: chosen.codec.mimeType.split(';').first.trim(),
          byteStreamFactory: () => _yt.videos.streamsClient.get(chosen),
        );
      }

      final result = <ResolvedStream>[];
      if (mp4.isNotEmpty) {
        result.add(toResolved(mp4.first));
      }
      if (other.isNotEmpty) {
        result.add(toResolved(other.first));
      }
      return result;
    } catch (e) {
      debugPrint('YT $client manifest error: $e');
      if (e.toString().contains('reloaded') ||
          e.toString().contains('closed')) {
        _yt.close();
        _yt = YoutubeExplode();
      }
      return const [];
    }
  }

  Future<List<ResolvedStream>> _raceYouTubeClients(
    String videoId,
    List<YoutubeApiClient> clients, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (clients.isEmpty) return const [];
    final winner = Completer<List<ResolvedStream>>();
    int remaining = clients.length;

    for (final client in clients) {
      unawaited(() async {
        final found = await _resolveYouTubeWithClient(videoId, client);
        if (found.isNotEmpty && !winner.isCompleted) {
          winner.complete(found);
          return;
        }
        remaining--;
        if (remaining <= 0 && !winner.isCompleted) {
          winner.complete(const []);
        }
      }());
    }

    return winner.future.timeout(
      timeout,
      onTimeout: () => const [],
    );
  }

  Future<void> _resolveYouTubeStream(
    String videoId,
    List<ResolvedStream> out, {
    bool preferAlternativeClients = false,
  }) async {
    // Race the fastest clients together in one 5s window so unreachable/blocked
    // YouTube fails fast instead of stalling for 15-30 seconds.
    final clients = preferAlternativeClients
        ? [
            YoutubeApiClient.androidVr,
            YoutubeApiClient.ios,
            YoutubeApiClient.androidSdkless,
          ]
        : [
            YoutubeApiClient.androidSdkless,
            YoutubeApiClient.androidVr,
            YoutubeApiClient.ios,
          ];

    final found = await _raceYouTubeClients(
      videoId,
      clients,
      timeout: const Duration(seconds: 5),
    );
    if (found.isNotEmpty) {
      _ytDegradedUntil = null;
      out.addAll(found);
      return;
    }

    // Mark YouTube as degraded for 3 minutes so subsequent YT Music tracks
    // immediately race with SoundCloud in parallel instead of waiting 5s each.
    _ytDegradedUntil = DateTime.now().add(const Duration(minutes: 3));
  }

  Future<void> _resolveYouTubeOrSoundCloudRace(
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

    // Pipeline A: SoundCloud (fast & reliable when YT is blocked/throttled)
    unawaited(() async {
      try {
        final scMatches = await searchSoundCloud(q)
            .timeout(const Duration(seconds: 6), onTimeout: () => const []);
        for (final match in scMatches.take(2)) {
          if (winner.isCompleted) return;
          final scOut = <ResolvedStream>[];
          await _resolveSoundCloudStream(match, scOut)
              .timeout(const Duration(seconds: 5), onTimeout: () {});
          if (scOut.isNotEmpty) {
            finishOne(scOut);
            return;
          }
        }
      } catch (_) {}
      finishOne(const []);
    }());

    // Pipeline B: YouTube probe (recovers automatically if VPN is enabled)
    unawaited(() async {
      try {
        final ytOut = await _raceYouTubeClients(
          track.remoteId,
          [YoutubeApiClient.androidSdkless, YoutubeApiClient.androidVr],
          timeout: const Duration(seconds: 4),
        );
        if (ytOut.isNotEmpty) {
          _ytDegradedUntil = null;
          finishOne(ytOut);
          return;
        }
      } catch (_) {}
      finishOne(const []);
    }());

    final resolved = await winner.future
        .timeout(const Duration(seconds: 9), onTimeout: () => const []);
    out.addAll(resolved);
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
    if (mime.contains('aac') || url.contains('.aac')) {
      return 'aac';
    }
    return 'm4a';
  }

  /// Resolves fresh streams prioritized for offline downloading (bypasses playback
  /// cache so YouTube never blocks a second download of the same stream URL):
  /// 1) Direct progressive streams from the track's own source.
  /// 2) Unencrypted HLS streams from the track's own source.
  /// 3) Cross-source fallback (YouTube Music <-> SoundCloud) if needed.
  Future<List<ResolvedStream>> resolveDownloadableStreams(
    TrackItem track,
  ) async {
    final primary = <ResolvedStream>[];
    if (track.isYandexMusic) {
      await _resolveYandexMusicStream(track.remoteId, primary);
    } else if (track.isSoundCloud) {
      await _resolveSoundCloudStream(
        track,
        primary,
        includeAllTranscodings: true,
      );
    } else if (track.source == 'YT Music' || track.id.startsWith('yt_')) {
      await _resolveYouTubeStream(track.remoteId, primary);
    } else {
      await _resolveCatalogFallbackStreams(track, primary);
    }

    final progressive = primary.where((s) => !s.isHls).toList();
    final hls = primary.where((s) => s.isHls).toList();

    if (progressive.isNotEmpty) {
      return [...progressive, ...hls];
    }

    // Cross-source fallback so tracks with missing/blocked/HLS-only primary
    // streams still download reliably.
    final fallback = <ResolvedStream>[];
    try {
      final cleanTitle = track.title
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
          .trim();
      final q =
          '${track.artist} ${cleanTitle.isNotEmpty ? cleanTitle : track.title}';
      if (track.isSoundCloud) {
        final ytMatches = await searchYouTubeMusic(q)
            .timeout(const Duration(seconds: 7), onTimeout: () => const []);
        if (ytMatches.isNotEmpty) {
          await _resolveYouTubeStream(ytMatches.first.remoteId, fallback)
              .timeout(const Duration(seconds: 8), onTimeout: () {});
        }
      } else {
        final scMatches = await searchSoundCloud(q)
            .timeout(const Duration(seconds: 7), onTimeout: () => const []);
        if (scMatches.isNotEmpty) {
          await _resolveSoundCloudStream(
            scMatches.first,
            fallback,
            includeAllTranscodings: true,
          ).timeout(const Duration(seconds: 8), onTimeout: () {});
        }
      }
    } catch (e) {
      debugPrint('Download cross-source fallback error: $e');
    }

    return [
      ...hls,
      ...fallback.where((s) => !s.isHls),
      ...fallback.where((s) => s.isHls),
    ];
  }

  Future<bool> _finalizeTempFile(File partFile, File targetFile) async {
    if (!await partFile.exists()) return false;
    final len = await partFile.length();
    if (len <= 4096) {
      await partFile.delete();
      return false;
    }
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await partFile.rename(targetFile.path);
    return true;
  }

  Future<bool> _downloadHlsToFile(
    ResolvedStream stream,
    File targetFile,
    void Function(double progress)? onProgress,
  ) async {
    final client = http.Client();
    final partFile = File('${targetFile.path}.part');
    final headers = <String, String>{
      'User-Agent': browserUa,
      ...stream.headers,
    };
    IOSink? sink;
    try {
      if (await partFile.exists()) await partFile.delete();
      var playlistUri = Uri.parse(stream.url);
      var res = await client
          .get(playlistUri, headers: headers)
          .timeout(const Duration(seconds: 12));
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
            .get(playlistUri, headers: headers)
            .timeout(const Duration(seconds: 12));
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

      final activeSink = partFile.openWrite();
      sink = activeSink;
      for (int i = 0; i < segmentUris.length; i++) {
        final segBytes = await LocalStreamProxy.fetchBytesResilient(
          segmentUris[i],
          headers: headers,
        );
        if (segBytes == null || segBytes.isEmpty) {
          await activeSink.close();
          sink = null;
          if (await partFile.exists()) await partFile.delete();
          return false;
        }
        activeSink.add(segBytes);
        onProgress?.call(((i + 1) / segmentUris.length).clamp(0.0, 1.0));
      }
      await activeSink.flush();
      await activeSink.close();
      sink = null;
      return await _finalizeTempFile(partFile, targetFile);
    } catch (e) {
      debugPrint('HLS download error: $e');
      try {
        await sink?.close();
      } catch (_) {}
      if (await partFile.exists()) {
        await partFile.delete();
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

    final partFile = File('${targetFile.path}.part');

    // 1. Prefer native youtube_explode_dart byte stream when provided
    if (stream.byteStreamFactory != null) {
      IOSink? sink;
      try {
        if (await partFile.exists()) await partFile.delete();
        final activeSink = partFile.openWrite();
        sink = activeSink;
        final total = stream.totalBytes ?? 0;
        int received = 0;
        final byteStream = stream.byteStreamFactory!();
        await for (final chunk in byteStream.timeout(
          const Duration(seconds: 25),
        )) {
          activeSink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
        await activeSink.flush();
        await activeSink.close();
        sink = null;
        if (await _finalizeTempFile(partFile, targetFile)) {
          return true;
        }
      } catch (e) {
        debugPrint('Native YT stream download error, falling back to HTTP: $e');
        try {
          await sink?.close();
        } catch (_) {}
        if (await partFile.exists()) {
          await partFile.delete();
        }
      }
    }

    // 2. Standard HTTP progressive download (chunked with retries or direct)
    final client = http.Client();
    final headers = <String, String>{
      'User-Agent': browserUa,
      ...stream.headers,
    };
    IOSink? sink;
    try {
      if (await partFile.exists()) await partFile.delete();
      final knownTotal = stream.totalBytes;
      if (knownTotal != null && knownTotal > 0) {
        const chunkSize = 512 * 1024;
        int offset = 0;
        final activeSink = partFile.openWrite();
        sink = activeSink;
        while (offset < knownTotal) {
          final end = (offset + chunkSize - 1) < knownTotal
              ? offset + chunkSize - 1
              : knownTotal - 1;
          int chunkReceived = 0;
          bool gotFullResponse = false;
          bool chunkOk = false;

          for (int attempt = 0; attempt < 3 && !chunkOk; attempt++) {
            try {
              final req = http.Request('GET', Uri.parse(stream.url));
              req.headers.addAll(headers);
              req.headers['Range'] = 'bytes=$offset-$end';
              final res =
                  await client.send(req).timeout(const Duration(seconds: 15));
              if (res.statusCode != 200 && res.statusCode != 206) {
                if (attempt == 2) break;
                continue;
              }
              gotFullResponse = res.statusCode == 200;
              await for (final chunk in res.stream.timeout(
                const Duration(seconds: 20),
              )) {
                activeSink.add(chunk);
                chunkReceived += chunk.length;
                offset += chunk.length;
                onProgress?.call((offset / knownTotal).clamp(0.0, 1.0));
              }
              chunkOk = chunkReceived > 0;
            } catch (e) {
              debugPrint('Download chunk retry ($attempt): $e');
              if (attempt == 2) rethrow;
            }
          }

          if (!chunkOk) {
            await activeSink.close();
            sink = null;
            if (await partFile.exists()) await partFile.delete();
            return false;
          }
          if (gotFullResponse) break;
        }
        await activeSink.flush();
        await activeSink.close();
        sink = null;
        return await _finalizeTempFile(partFile, targetFile);
      }

      final req = http.Request('GET', Uri.parse(stream.url));
      req.headers.addAll(headers);
      final res = await client.send(req).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 && res.statusCode != 206) return false;

      final total = res.contentLength ?? 0;
      int received = 0;
      final activeSink = partFile.openWrite();
      sink = activeSink;

      await for (final chunk in res.stream.timeout(
        const Duration(seconds: 25),
      )) {
        activeSink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
      await activeSink.flush();
      await activeSink.close();
      sink = null;
      return await _finalizeTempFile(partFile, targetFile);
    } catch (e) {
      debugPrint('Download error: $e');
      try {
        await sink?.close();
      } catch (_) {}
      if (await partFile.exists()) {
        await partFile.delete();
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

  Future<List<TrackItem>> _searchSingleSource(
    MusicSource source,
    String query,
  ) {
    return switch (source) {
      MusicSource.yandexMusic => searchYandexMusic(query),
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
    // Discovery via enabled catalog sources
    final allSources = availableSources.toSet();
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
    _http.close();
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
