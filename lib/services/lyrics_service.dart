import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';

class LyricLine {
  final Duration time;
  final String text;
  final bool isInstrumental;

  const LyricLine({
    required this.time,
    required this.text,
    this.isInstrumental = false,
  });
}

class LyricsResult {
  final List<LyricLine> syncedLines;
  final List<String> plainLines;
  final bool instrumental;
  final String source;
  final bool isEstimatedSync;

  const LyricsResult({
    this.syncedLines = const [],
    this.plainLines = const [],
    this.instrumental = false,
    this.source = 'LRCLIB',
    this.isEstimatedSync = false,
  });

  bool get isSynced => syncedLines.isNotEmpty;
  bool get hasAnyLyrics => syncedLines.isNotEmpty || plainLines.isNotEmpty;

  /// Builds proportional line-by-line estimated timestamps when only plain lyrics
  /// exist (no LRC timestamps available in any database).
  static List<LyricLine> buildEstimatedLines(
    List<String> plainLines,
    Duration trackDuration,
  ) {
    final cleaned = plainLines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return const [];

    final totalMs = trackDuration.inMilliseconds;
    if (totalMs < 10000) return const [];

    // Reserve realistic intro (~6%, 3s..14s) and outro (~5%, 2s..12s).
    final introMs = (totalMs * 0.06).round().clamp(3000, 14000);
    final outroMs = (totalMs * 0.05).round().clamp(2000, 12000);
    final vocalSpanMs = (totalMs - introMs - outroMs).clamp(4000, totalMs);

    // Weight each line by character length + base line weight so short refrains
    // advance faster and longer bars get proportionally more time.
    final weights = <double>[];
    double totalWeight = 0;
    for (final line in cleaned) {
      final w = line.length.toDouble().clamp(4.0, 90.0) + 12.0;
      weights.add(w);
      totalWeight += w;
    }

    final result = <LyricLine>[];
    double acc = 0;
    for (int i = 0; i < cleaned.length; i++) {
      final frac = totalWeight > 0 ? acc / totalWeight : i / cleaned.length;
      final ms = introMs + (vocalSpanMs * frac).round();
      result.add(
        LyricLine(
          time: Duration(milliseconds: ms),
          text: cleaned[i],
        ),
      );
      acc += weights[i];
    }
    return result;
  }

  /// Returns index of the currently active synced line for [position], or -1.
  int activeIndexFor(Duration position, {Duration offset = Duration.zero}) {
    if (syncedLines.isEmpty) return -1;
    // Slight 180ms look-ahead so lyric highlight feels snappy with vocals.
    final targetMs = position.inMilliseconds + offset.inMilliseconds + 180;
    int lo = 0;
    int hi = syncedLines.length - 1;
    int ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (syncedLines[mid].time.inMilliseconds <= targetMs) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }

  /// Estimates end time of synced line [index] for smooth word-by-word progress.
  Duration lineEndTime(int index, Duration trackDuration) {
    if (index < 0 || index >= syncedLines.length) return Duration.zero;
    final startMs = syncedLines[index].time.inMilliseconds;
    int endMs;
    if (index + 1 < syncedLines.length) {
      endMs = syncedLines[index + 1].time.inMilliseconds;
    } else if (trackDuration.inMilliseconds > startMs) {
      endMs = trackDuration.inMilliseconds;
    } else {
      endMs = startMs + 4200;
    }
    // Cap overly long gaps (e.g. before a bridge/outro) so words don't crawl.
    final wordCount =
        syncedLines[index].text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final maxReasonableMs = (wordCount * 680).clamp(2400, 9000);
    if (endMs - startMs > maxReasonableMs) {
      endMs = startMs + maxReasonableMs;
    }
    if (endMs <= startMs + 350) {
      endMs = startMs + 1500;
    }
    return Duration(milliseconds: endMs);
  }
}

/// Fetches synced (LRC) and plain lyrics from LRCLIB (free, no API key needed)
/// with smart title/artist normalization and in-memory caching.
class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  static const _headers = {
    'User-Agent': 'akoryy-music/1.4 (https://akoryy.app)',
    'Accept': 'application/json',
  };

  final Map<String, LyricsResult?> _cache = {};
  final Map<String, Future<LyricsResult?>> _inFlight = {};
  final Map<String, List<String>> _translationCache = {};
  final Map<String, String> _clipUrlCache = {};

  LyricsResult? peekCached(String trackId) => _cache[trackId];
  bool hasCached(String trackId) => _cache.containsKey(trackId);
  List<String>? peekTranslation(String trackId) => _translationCache[trackId];

  /// Translates [lines] into Russian (or English if the lyrics are already Russian).
  Future<List<String>?> translateLines(
    String trackId,
    List<String> lines,
  ) async {
    if (_translationCache.containsKey(trackId)) {
      return _translationCache[trackId];
    }
    if (lines.isEmpty) return null;

    final joinedSample = lines.take(12).join(' ');
    final cyrCount = RegExp(r'[а-яА-ЯёЁ]').allMatches(joinedSample).length;
    final latCount = RegExp(r'[a-zA-Z]').allMatches(joinedSample).length;
    final targetLang = cyrCount > latCount ? 'en' : 'ru';

    try {
      final translated = List<String>.filled(lines.length, '');
      // Batch non-empty lines in chunks of ~1400 chars using newline separator.
      final nonEmptyIdx = <int>[];
      for (int i = 0; i < lines.length; i++) {
        if (lines[i].trim().isNotEmpty) nonEmptyIdx.add(i);
      }

      int cursor = 0;
      while (cursor < nonEmptyIdx.length) {
        final chunkIndices = <int>[];
        final buf = StringBuffer();
        while (cursor < nonEmptyIdx.length) {
          final idx = nonEmptyIdx[cursor];
          final txt = lines[idx].replaceAll('\n', ' ').trim();
          if (chunkIndices.isNotEmpty && buf.length + txt.length + 1 > 1400) {
            break;
          }
          if (chunkIndices.isNotEmpty) buf.write('\n');
          buf.write(txt);
          chunkIndices.add(idx);
          cursor++;
        }

        final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
          'client': 'gtx',
          'sl': 'auto',
          'tl': targetLang,
          'dt': 't',
          'q': buf.toString(),
        });
        final res = await http
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 9));
        if (res.statusCode != 200) continue;

        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded[0] is List) {
          final outBuf = StringBuffer();
          for (final seg in decoded[0] as List) {
            if (seg is List && seg.isNotEmpty && seg[0] is String) {
              outBuf.write(seg[0] as String);
            }
          }
          final parts = outBuf.toString().split('\n');
          for (int k = 0; k < chunkIndices.length && k < parts.length; k++) {
            translated[chunkIndices[k]] = parts[k].trim();
          }
        }
      }

      if (translated.any((t) => t.isNotEmpty)) {
        if (_translationCache.length > 60) {
          _translationCache.remove(_translationCache.keys.first);
        }
        _translationCache[trackId] = translated;
        return translated;
      }
    } catch (e) {
      debugPrint('Lyrics translate error: $e');
    }
    return null;
  }

  /// Finds the official YouTube music video URL for [track] (or search URL fallback).
  Future<String> findClipUrl(TrackItem track) async {
    final cached = _clipUrlCache[track.id];
    if (cached != null) return cached;

    final cleanArtist = _cleanArtist(track.artist);
    final cleanTitle = _cleanTitle(track.title);
    final query = cleanArtist.isNotEmpty
        ? '$cleanArtist $cleanTitle official music video'
        : '$cleanTitle official music video';

    try {
      final yt = YoutubeExplode();
      try {
        final results = await yt.search
            .search(query)
            .timeout(const Duration(seconds: 7));
        if (results.isNotEmpty) {
          final url = 'https://www.youtube.com/watch?v=${results.first.id.value}';
          _clipUrlCache[track.id] = url;
          return url;
        }
      } finally {
        yt.close();
      }
    } catch (e) {
      debugPrint('Lyrics clip search error: $e');
    }

    return Uri.https('www.youtube.com', '/results', {'search_query': query})
        .toString();
  }

  Future<LyricsResult?> fetchLyrics(TrackItem track, {bool force = false}) async {
    if (!force && _cache.containsKey(track.id)) {
      return _cache[track.id];
    }
    if (!force && _inFlight.containsKey(track.id)) {
      return _inFlight[track.id];
    }

    final future = _fetchLyricsInternal(track);
    _inFlight[track.id] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[track.id], future)) {
        _inFlight.remove(track.id);
      }
    }
  }

  Future<LyricsResult?> _fetchLyricsInternal(TrackItem track) async {
    final inferredArtist = _extractArtistFromTitle(track.title);
    final cleanArtist = _cleanArtist(track.artist);
    final cleanTitle = _cleanTitle(track.title);
    if (cleanTitle.isEmpty) {
      _cache[track.id] = null;
      return null;
    }

    // Collect distinct candidate artist names (uploader artist + "Artist - Title" prefix if present).
    final artistCandidates = <String>[
      if (inferredArtist.isNotEmpty) inferredArtist,
      if (cleanArtist.isNotEmpty &&
          _norm(cleanArtist) != _norm(inferredArtist))
        cleanArtist,
    ];
    final primaryArtist = artistCandidates.isNotEmpty ? artistCandidates.first : '';

    // Run exact /api/get and fuzzy /api/search in parallel for fast response.
    final futures = <Future<LyricsResult?>>[
      for (final art in artistCandidates)
        _tryGetExact(
          artist: art,
          title: cleanTitle,
          durationSec: track.durationSec,
        ),
      if (primaryArtist.isNotEmpty)
        _trySearch(
          query: '$primaryArtist $cleanTitle',
          expectedArtists: artistCandidates,
          expectedTitle: cleanTitle,
          durationSec: track.durationSec,
        )
      else
        _trySearch(
          query: cleanTitle,
          expectedArtists: const [],
          expectedTitle: cleanTitle,
          durationSec: track.durationSec,
        ),
    ];

    final results = await Future.wait(futures);
    LyricsResult? result;
    LyricsResult? plainFallback;
    // Prefer synced result first; remember plain fallback if nothing is synced yet.
    for (final r in results) {
      if (r == null) continue;
      if (r.isSynced) {
        result = r;
        break;
      }
      plainFallback ??= r;
    }

    // Structured track_name + artist_name search fallback (run even if we only have plain!).
    if (result == null && primaryArtist.isNotEmpty) {
      final structured = await _tryStructuredSearch(
        artist: primaryArtist,
        title: cleanTitle,
        expectedArtists: artistCandidates,
        durationSec: track.durationSec,
      );
      if (structured != null) {
        if (structured.isSynced) {
          result = structured;
        } else {
          plainFallback ??= structured;
        }
      }
    }

    // Title-only fallback ONLY if an entry actually matches one of our expected artists
    // (handles SoundCloud reuploads where artist is inside trackName or slightly varied).
    if (result == null && artistCandidates.isNotEmpty) {
      final titleOnly = await _trySearch(
        query: cleanTitle,
        expectedArtists: artistCandidates,
        expectedTitle: cleanTitle,
        durationSec: track.durationSec,
      );
      if (titleOnly != null) {
        if (titleOnly.isSynced) {
          result = titleOnly;
        } else {
          plainFallback ??= titleOnly;
        }
      }
    }

    // Secondary synced-lyrics provider: NetEase Cloud Music (great coverage for
    // synced LRC when LRCLIB only has plain lyrics or nothing).
    if (result == null) {
      final netEase = await _tryNetEaseSynced(
        artist: primaryArtist,
        title: cleanTitle,
        expectedArtists: artistCandidates,
        durationSec: track.durationSec,
      );
      if (netEase != null && netEase.isSynced) {
        result = netEase;
      }
    }

    result ??= plainFallback;

    if (_cache.length > 120) {
      _cache.remove(_cache.keys.first);
    }
    _cache[track.id] = result;
    return result;
  }

  /// Queries NetEase Cloud Music for synced LRC lyrics as a fallback when
  /// LRCLIB does not have synced timestamps for the track.
  Future<LyricsResult?> _tryNetEaseSynced({
    required String artist,
    required String title,
    required List<String> expectedArtists,
    required int durationSec,
  }) async {
    try {
      final query = artist.isNotEmpty ? '$artist $title' : title;
      final searchRes = await http
          .post(
            Uri.https('music.163.com', '/api/search/get'),
            headers: {
              'Referer': 'https://music.163.com/',
              'User-Agent': 'Mozilla/5.0',
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {'s': query, 'type': '1', 'limit': '6'},
          )
          .timeout(const Duration(seconds: 6));
      if (searchRes.statusCode != 200) return null;

      final decoded = jsonDecode(searchRes.body);
      final songs = (decoded is Map ? decoded['result'] : null)?['songs'];
      if (songs is! List || songs.isEmpty) return null;

      final normTitle = _norm(title);
      final titleTokens = _tokens(title);
      final normArtists = expectedArtists
          .map(_norm)
          .where((a) => a.isNotEmpty)
          .toList();

      // Score and sort NetEase song candidates using strict title & artist checks.
      final ranked = <({int id, double score})>[];
      for (final raw in songs.whereType<Map>()) {
        final id = (raw['id'] as num?)?.toInt();
        if (id == null) continue;
        final songName = (raw['name'] as String?) ?? '';
        final artistsList = raw['artists'] as List?;
        final candArtistRaw = artistsList != null
            ? artistsList
                .whereType<Map>()
                .map((a) => (a['name'] as String?) ?? '')
                .join(' ')
            : '';
        final candDurSec = ((raw['duration'] as num?)?.toDouble() ?? 0) / 1000.0;

        final candTitle = _norm(_cleanTitle(songName));
        final candTitleFull = _norm(songName);
        final candArtist = _norm(candArtistRaw);

        double titleScore = -1;
        if (candTitle == normTitle || candTitleFull == normTitle) {
          titleScore = 50;
        } else if (normTitle.length >= 4 &&
            candTitle.length >= 3 &&
            (candTitle.contains(normTitle) || normTitle.contains(candTitle))) {
          titleScore = 26;
        } else if (titleTokens.isNotEmpty) {
          final overlap =
              titleTokens.intersection(_tokens(_cleanTitle(songName))).length;
          if (overlap / titleTokens.length >= 0.75) {
            titleScore = 24;
          }
        }
        if (titleScore < 0) continue;

        double artistScore = 0;
        if (normArtists.isNotEmpty) {
          double bestArt = -1;
          for (final na in normArtists) {
            if (candArtist == na) {
              bestArt = bestArt < 45 ? 45 : bestArt;
            } else if (na.length >= 3 &&
                candArtist.length >= 3 &&
                (candArtist.contains(na) || na.contains(candArtist))) {
              bestArt = bestArt < 28 ? 28 : bestArt;
            }
          }
          if (bestArt < 0) continue;
          artistScore = bestArt;
        }

        double score = titleScore + artistScore;
        if (durationSec > 10 && candDurSec > 10) {
          final diff = (candDurSec - durationSec).abs();
          if (diff <= 5) {
            score += 20;
          } else if (diff > 30) {
            score -= 35;
          }
        }
        if (score >= 45) {
          ranked.add((id: id, score: score));
        }
      }

      ranked.sort((a, b) => b.score.compareTo(a.score));
      for (final cand in ranked.take(2)) {
        final lyrRes = await http
            .get(
              Uri.https('music.163.com', '/api/song/lyric', {
                'id': '${cand.id}',
                'lv': '1',
                'kv': '1',
                'tv': '-1',
              }),
              headers: {
                'Referer': 'https://music.163.com/',
                'User-Agent': 'Mozilla/5.0',
              },
            )
            .timeout(const Duration(seconds: 6));
        if (lyrRes.statusCode != 200) continue;
        final lyrJson = jsonDecode(lyrRes.body);
        final rawLrc = (lyrJson is Map ? lyrJson['lrc'] : null)?['lyric'];
        if (rawLrc is! String || rawLrc.trim().isEmpty) continue;

        // Filter out NetEase Chinese credit headers (作词 / 作曲 / 编曲 / 制作人).
        final cleanedLrc = rawLrc
            .split(RegExp(r'\r?\n'))
            .where((line) => !RegExp(
                  r'\]\s*(?:作词|作曲|编曲|制作人|混音|母带|录音|出品)\s*[:：]',
                ).hasMatch(line))
            .join('\n');
        final syncedLines = _parseLrc(cleanedLrc);
        if (syncedLines.length >= 3) {
          return LyricsResult(
            syncedLines: syncedLines,
            plainLines: syncedLines
                .where((l) => !l.isInstrumental && l.text.isNotEmpty)
                .map((l) => l.text)
                .toList(),
            source: 'NetEase',
          );
        }
      }
    } catch (e) {
      debugPrint('NetEase lyrics error: $e');
    }
    return null;
  }

  Future<LyricsResult?> _tryGetExact({
    required String artist,
    required String title,
    required int durationSec,
  }) async {
    try {
      final params = <String, String>{
        'artist_name': artist,
        'track_name': title,
        if (durationSec > 10) 'duration': '$durationSec',
      };
      final uri = Uri.https('lrclib.net', '/api/get', params);
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is Map<String, dynamic>) {
        return _parseEntry(data);
      }
    } catch (e) {
      debugPrint('LRCLIB exact error: $e');
    }
    return null;
  }

  Future<LyricsResult?> _tryStructuredSearch({
    required String artist,
    required String title,
    required List<String> expectedArtists,
    required int durationSec,
  }) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {
        'track_name': title,
        'artist_name': artist,
      });
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) return null;
      return _pickBestCandidate(
        decoded,
        expectedArtists: expectedArtists,
        expectedTitle: title,
        durationSec: durationSec,
      );
    } catch (e) {
      debugPrint('LRCLIB structured search error: $e');
    }
    return null;
  }

  Future<LyricsResult?> _trySearch({
    required String query,
    required List<String> expectedArtists,
    required String expectedTitle,
    required int durationSec,
  }) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {'q': query});
      final res = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) return null;

      return _pickBestCandidate(
        decoded,
        expectedArtists: expectedArtists,
        expectedTitle: expectedTitle,
        durationSec: durationSec,
      );
    } catch (e) {
      debugPrint('LRCLIB search error: $e');
    }
    return null;
  }

  LyricsResult? _pickBestCandidate(
    List<dynamic> items, {
    required List<String> expectedArtists,
    required String expectedTitle,
    required int durationSec,
  }) {
    final normTitle = _norm(expectedTitle);
    final titleTokens = _tokens(expectedTitle);
    final normArtists = expectedArtists
        .map(_norm)
        .where((a) => a.isNotEmpty)
        .toList();
    final artistTokenSets = expectedArtists
        .map(_tokens)
        .where((s) => s.isNotEmpty)
        .toList();

    Map<String, dynamic>? bestSynced;
    double bestSyncedScore = -1e9;
    Map<String, dynamic>? bestPlain;
    double bestPlainScore = -1e9;

    for (final item in items.whereType<Map>()) {
      final m = Map<String, dynamic>.from(item);
      final synced = (m['syncedLyrics'] as String?)?.trim() ?? '';
      final plain = (m['plainLyrics'] as String?)?.trim() ?? '';
      final isInstr = m['instrumental'] == true;
      if (synced.isEmpty && plain.isEmpty && !isInstr) continue;

      final rawCandTitle = (m['trackName'] as String?) ?? '';
      final rawCandArtist = (m['artistName'] as String?) ?? '';
      final candTitle = _norm(_cleanTitle(rawCandTitle));
      final candTitleFull = _norm(rawCandTitle);
      final candArtist = _norm(rawCandArtist);
      final candDur = (m['duration'] as num?)?.toDouble() ?? 0;

      // 1. Strict title match check: reject unrelated songs even by the same artist.
      double titleScore = -1;
      if (candTitle == normTitle || candTitleFull == normTitle) {
        titleScore = 50;
      } else if (normTitle.length >= 4 &&
          (candTitle.contains(normTitle) || normTitle.contains(candTitle)) &&
          candTitle.length >= 3) {
        titleScore = 26;
      } else if (titleTokens.isNotEmpty) {
        final candTokens = _tokens(_cleanTitle(rawCandTitle));
        final overlap = titleTokens.intersection(candTokens).length;
        final ratio = overlap / titleTokens.length;
        if (ratio >= 0.75) {
          titleScore = 24;
        }
      }
      if (titleScore < 0) continue;

      // 2. Strict artist match check: never return a different artist's song with the same title.
      double artistScore = 0;
      if (normArtists.isNotEmpty) {
        double bestArtistMatch = -1;
        final candArtistTokens = _tokens(rawCandArtist);
        final candTitleTokens = _tokens(rawCandTitle);

        for (int i = 0; i < normArtists.length; i++) {
          final na = normArtists[i];
          if (candArtist == na) {
            bestArtistMatch = bestArtistMatch < 45 ? 45 : bestArtistMatch;
          } else if (na.length >= 3 &&
              candArtist.length >= 3 &&
              (candArtist.contains(na) || na.contains(candArtist))) {
            bestArtistMatch = bestArtistMatch < 28 ? 28 : bestArtistMatch;
          } else if (na.length >= 4 && candTitleFull.contains(na)) {
            // Handles SoundCloud reuploads like trackName: "Artist - Title"
            bestArtistMatch = bestArtistMatch < 22 ? 22 : bestArtistMatch;
          } else if (i < artistTokenSets.length) {
            final expToks = artistTokenSets[i];
            if (expToks.isNotEmpty) {
              final artOverlap = expToks.intersection(candArtistTokens).length;
              final titleOverlap = expToks.intersection(candTitleTokens).length;
              final bestOv = artOverlap > titleOverlap ? artOverlap : titleOverlap;
              if (bestOv > 0 && bestOv / expToks.length >= 0.5) {
                bestArtistMatch = bestArtistMatch < 22 ? 22 : bestArtistMatch;
              }
            }
          }
        }

        // Artist did not match at all -> reject this candidate completely.
        if (bestArtistMatch < 0) continue;
        artistScore = bestArtistMatch;
      }

      double score = titleScore + artistScore;

      if (durationSec > 10 && candDur > 10) {
        final diff = (candDur - durationSec).abs();
        if (diff <= 3) {
          score += 25;
        } else if (diff <= 8) {
          score += 12;
        } else if (diff > 35) {
          score -= 40;
        } else if (diff > 20) {
          score -= 20;
        }
      }

      if (synced.isNotEmpty) {
        if (score > bestSyncedScore) {
          bestSyncedScore = score;
          bestSynced = m;
        }
      } else {
        if (score > bestPlainScore) {
          bestPlainScore = score;
          bestPlain = m;
        }
      }
    }

    // Always prefer a valid synced candidate over a plain-only candidate.
    if (bestSynced != null && bestSyncedScore >= 35) {
      return _parseEntry(bestSynced);
    }
    if (bestPlain != null && bestPlainScore >= 40) {
      return _parseEntry(bestPlain);
    }
    return null;
  }

  static LyricsResult? _parseEntry(Map<String, dynamic> data) {
    final instrumental = data['instrumental'] == true;
    final syncedRaw = (data['syncedLyrics'] as String?)?.trim() ?? '';
    final plainRaw = (data['plainLyrics'] as String?)?.trim() ?? '';

    final syncedLines = syncedRaw.isNotEmpty ? _parseLrc(syncedRaw) : <LyricLine>[];
    final plainLines = plainRaw.isNotEmpty
        ? plainRaw
            .split(RegExp(r'\r?\n'))
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList()
        : <String>[];

    if (syncedLines.isEmpty && plainLines.isEmpty && !instrumental) {
      return null;
    }

    return LyricsResult(
      syncedLines: syncedLines,
      plainLines: plainLines,
      instrumental: instrumental,
    );
  }

  static final RegExp _lrcTagRe = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');

  static List<LyricLine> _parseLrc(String raw) {
    final parsed = <LyricLine>[];
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final matches = _lrcTagRe.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;
      final text = rawLine.replaceAll(_lrcTagRe, '').trim();
      for (final m in matches) {
        final mins = int.tryParse(m.group(1) ?? '0') ?? 0;
        final secs = int.tryParse(m.group(2) ?? '0') ?? 0;
        final fracRaw = m.group(3) ?? '0';
        int ms = 0;
        if (fracRaw.length == 1) {
          ms = (int.tryParse(fracRaw) ?? 0) * 100;
        } else if (fracRaw.length == 2) {
          ms = (int.tryParse(fracRaw) ?? 0) * 10;
        } else {
          ms = int.tryParse(fracRaw.substring(0, 3)) ?? 0;
        }
        final dur = Duration(minutes: mins, seconds: secs, milliseconds: ms);
        parsed.add(
          LyricLine(
            time: dur,
            text: text,
            isInstrumental: text.isEmpty,
          ),
        );
      }
    }

    parsed.sort((a, b) => a.time.compareTo(b.time));

    // Insert subtle instrumental pause dots when there is a >8s gap between lines.
    final out = <LyricLine>[];
    for (int i = 0; i < parsed.length; i++) {
      final cur = parsed[i];
      if (cur.isInstrumental) {
        if (out.isNotEmpty && !out.last.isInstrumental) {
          out.add(cur);
        }
        continue;
      }
      if (out.isNotEmpty && !out.last.isInstrumental) {
        final gap = cur.time - out.last.time;
        if (gap.inSeconds >= 9) {
          out.add(
            LyricLine(
              time: out.last.time + const Duration(seconds: 3),
              text: '',
              isInstrumental: true,
            ),
          );
        }
      }
      out.add(cur);
    }
    return out;
  }

  static String _extractArtistFromTitle(String raw) {
    final sep = RegExp(r'\s+[-—–]\s+');
    final parts = raw.split(sep);
    if (parts.length == 2 &&
        parts[0].trim().length >= 2 &&
        parts[1].trim().length >= 2) {
      return _cleanArtist(parts[0]);
    }
    return '';
  }

  static String _cleanTitle(String raw) {
    var s = raw;
    // Strip common noise tags in brackets/parens
    s = s.replaceAll(
      RegExp(
        r'\s*[\(\[]\s*(?:official\s*(?:video|audio|lyric|music)|prod\.?[^)\]]*|feat\.?[^)\]]*|ft\.?[^)\]]*|lyric\s*video|visualizer|explicit|clean|remastered|hq|hd)\s*[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    // If SoundCloud title has "Artist - Track", extract Track
    final sep = RegExp(r'\s+[-—–]\s+');
    final parts = s.split(sep);
    if (parts.length == 2 && parts[1].trim().length >= 2) {
      s = parts[1];
    }
    return s.trim();
  }

  static String _cleanArtist(String raw) {
    var s = raw
        .split(RegExp(r'\s*(?:,|&|\bfeat\.?\b|\bft\.?\b|×)\s*',
            caseSensitive: false))
        .first
        .trim();
    s = s.replaceAll(
      RegExp(r'\s*(?:-\s*topic|official|archive|vevo|reupload)$',
          caseSensitive: false),
      '',
    );
    return s.trim();
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^a-zа-я0-9]+'), '')
      .trim();

  static Set<String> _tokens(String s) => s
      .toLowerCase()
      .replaceAll('ё', 'е')
      .split(RegExp(r'[^a-zа-я0-9]+'))
      .where((t) => t.length >= 2)
      .toSet();
}
