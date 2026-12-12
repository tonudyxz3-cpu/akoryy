import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/track.dart';
import 'music_service.dart';

class UnblurredMapping {
  final String sourcePlatform;
  final String sourceTrackId;
  final String targetPlatform;
  final String targetTrackId;
  final String? targetTitle;
  final String? targetArtist;
  final int? targetDurationSec;
  final String? targetStreamUrl;
  final int confirmationsCount;
  final bool fromCache;

  const UnblurredMapping({
    required this.sourcePlatform,
    required this.sourceTrackId,
    required this.targetPlatform,
    required this.targetTrackId,
    this.targetTitle,
    this.targetArtist,
    this.targetDurationSec,
    this.targetStreamUrl,
    this.confirmationsCount = 1,
    this.fromCache = true,
  });

  factory UnblurredMapping.fromJson(Map<String, dynamic> j) => UnblurredMapping(
        sourcePlatform: (j['source_platform'] as String?) ?? '',
        sourceTrackId: (j['source_track_id'] as String?) ?? '',
        targetPlatform: (j['target_platform'] as String?) ?? 'SoundCloud',
        targetTrackId: (j['target_track_id'] as String?) ?? '',
        targetTitle: j['target_title'] as String?,
        targetArtist: j['target_artist'] as String?,
        targetDurationSec: (j['target_duration_sec'] as num?)?.toInt(),
        targetStreamUrl: j['target_stream_url'] as String?,
        confirmationsCount: (j['confirmations_count'] as num?)?.toInt() ?? 1,
        fromCache: true,
      );

  TrackItem toTrackItem(TrackItem original) {
    final src = MusicSource.fromSourceName(targetPlatform);
    final prefix = switch (src) {
      MusicSource.yandexMusic => 'ym_',
      MusicSource.soundcloud => 'sc_',
      MusicSource.youtubeMusic => 'yt_',
    };
    final fullId = targetTrackId.startsWith(prefix)
        ? targetTrackId
        : '$prefix$targetTrackId';
    final remoteId = targetTrackId.startsWith(prefix)
        ? targetTrackId.substring(prefix.length)
        : targetTrackId;
    final durSec = targetDurationSec ?? original.durationSec;

    return TrackItem(
      id: fullId,
      remoteId: remoteId,
      title: (targetTitle != null && targetTitle!.isNotEmpty)
          ? targetTitle!
          : original.title,
      artist: (targetArtist != null && targetArtist!.isNotEmpty)
          ? targetArtist!
          : original.artist,
      source: src.sourceName,
      duration: AkoryyMusicService.formatDuration(Duration(seconds: durSec)),
      durationSec: durSec,
      artworkUrl: original.artworkUrl,
      streamTranscodingUrl:
          (targetStreamUrl != null && targetStreamUrl!.isNotEmpty)
              ? targetStreamUrl
              : null,
    );
  }
}

/// Handles "Анти-блюр" (uncensored version discovery, strict candidate filtering,
/// and community cache synchronization via Supabase `unblurred_tracks`).
class AntiBlurService {
  static const int maxDurationDeltaSec = 4;

  static const List<String> _excludedKeywords = [
    'slowed',
    'reverb',
    'speed up',
    'sped up',
    'remix',
    'cover',
    'minus',
    'минус',
    'clean',
    'censored',
    'radio edit',
    'nightcore',
    '8d',
    'instrumental',
    'karaoke',
    'караоке',
  ];

  static const List<String> _explicitBoostKeywords = [
    'explicit',
    'uncensored',
    'без цензуры',
    'orig',
    'original',
    'dirty',
    'unclean',
    'мат',
    'полная',
  ];

  /// Local in-memory cache keyed by `<sourcePlatform>::<sourceTrackId>`
  final Map<String, List<TrackItem>> _memoryCache = {};

  SupabaseClient? get _client {
    if (!Env.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static String _cacheKey(TrackItem track) =>
      '${track.musicSource.sourceName}::${track.remoteId}';

  /// Removes `(Clean)`, `(Radio Edit)`, `[Censored]`, etc. from a track title
  /// before searching for the uncensored version.
  static String cleanTrackTitle(String title) {
    var cleaned = title.replaceAll(
      RegExp(
        r'[\(\[\{]\s*(clean|clean version|radio edit|edited|censored|tv edit|цензура|без мата)[^\)\]\}]*[\)\]\}]',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(
        r'\b(clean version|radio edit|censored)\b',
        caseSensitive: false,
      ),
      '',
    );
    return cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _norm(String input) => input
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Strictly filters and ranks uncensored candidates:
  /// - Duration delta must be within +/- 4 seconds of [original] (when durations are known).
  /// - Rejects slowed/reverb/remix/cover/minus/clean/censored unless present in [original].
  /// - Boosts explicit / uncensored / без цензуры / orig matches and close title/artist matches.
  static List<TrackItem> filterAndRankCandidates({
    required TrackItem original,
    required List<TrackItem> candidates,
  }) {
    final cleanOrigTitle = cleanTrackTitle(original.title);
    final origTitleNorm = _norm(cleanOrigTitle);
    final origArtistNorm = _norm(original.artist);
    final origFullNorm = '$origArtistNorm $origTitleNorm'.trim();
    final origTokens = origFullNorm
        .split(' ')
        .where((t) => t.length > 1)
        .toSet();

    final scored = <({TrackItem track, double score})>[];
    final seenIds = <String>{original.id};

    for (final cand in candidates) {
      if (!seenIds.add(cand.id)) continue;

      // 1. Strict duration check: +/- 4 seconds
      if (original.durationSec > 0 && cand.durationSec > 0) {
        final diff = (cand.durationSec - original.durationSec).abs();
        if (diff > maxDurationDeltaSec) continue;
      }

      final candTitleNorm = _norm(cand.title);
      final candArtistNorm = _norm(cand.artist);
      final candFullNorm = '$candArtistNorm $candTitleNorm'.trim();

      // 2. Reject remixes / slowed / clean / censored unless already in original title
      bool hasForbidden = false;
      for (final kw in _excludedKeywords) {
        if (candTitleNorm.contains(kw) && !origTitleNorm.contains(kw)) {
          hasForbidden = true;
          break;
        }
      }
      if (hasForbidden) continue;

      // 3. Score relevance + explicit boost
      double score = 0.0;

      if (origTokens.isNotEmpty) {
        int matched = 0;
        for (final tok in origTokens) {
          if (candFullNorm.contains(tok)) matched++;
        }
        final ratio = matched / origTokens.length;
        // Require at least half of the query tokens to match
        if (ratio < 0.45) continue;
        score += ratio * 45.0;
      }

      if (origTitleNorm.isNotEmpty && candTitleNorm.contains(origTitleNorm)) {
        score += 22.0;
      }
      if (origArtistNorm.isNotEmpty &&
          (candArtistNorm.contains(origArtistNorm) ||
              candTitleNorm.contains(origArtistNorm))) {
        score += 18.0;
      }

      // Duration precision bonus (0s diff = +12, 4s diff = 0)
      if (original.durationSec > 0 && cand.durationSec > 0) {
        final diff = (cand.durationSec - original.durationSec).abs();
        score += (maxDurationDeltaSec - diff) * 3.0;
      }

      // Explicit / uncensored tag boost
      for (final tag in _explicitBoostKeywords) {
        if (candTitleNorm.contains(tag)) {
          score += 20.0;
          break;
        }
      }

      // Slight preference for SoundCloud (most uncensored uploads)
      if (cand.isSoundCloud) {
        score += 4.0;
      }

      scored.add((track: cand, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.track).toList();
  }

  /// Looks up verified uncensored mappings in memory cache and Supabase `unblurred_tracks`.
  Future<List<TrackItem>> lookupCachedCandidates(TrackItem original) async {
    final key = _cacheKey(original);
    final mem = _memoryCache[key];
    if (mem != null && mem.isNotEmpty) {
      return List<TrackItem>.from(mem);
    }

    final client = _client;
    if (client == null) return const [];

    try {
      final rows = await client
          .from('unblurred_tracks')
          .select()
          .eq('source_platform', original.musicSource.sourceName)
          .eq('source_track_id', original.remoteId)
          .order('confirmations_count', ascending: false)
          .order('updated_at', ascending: false)
          .limit(5)
          .timeout(const Duration(seconds: 5));

      final tracks = <TrackItem>[];
      for (final row in rows) {
        final mapping =
            UnblurredMapping.fromJson(Map<String, dynamic>.from(row));
        if (mapping.targetTrackId.isNotEmpty) {
          tracks.add(mapping.toTrackItem(original));
        }
      }
      if (tracks.isNotEmpty) {
        _memoryCache[key] = tracks;
      }
      return tracks;
    } catch (e) {
      debugPrint('AntiBlur cache lookup error: $e');
      return const [];
    }
  }

  /// Searches SoundCloud and YouTube Music in parallel for uncensored candidates
  /// matching [original] within +/- 4 seconds and without remix/clean noise.
  Future<List<TrackItem>> searchLiveCandidates(
    TrackItem original,
    AkoryyMusicService musicService,
  ) async {
    final cleanTitle = cleanTrackTitle(original.title);
    final baseQuery = '${original.artist} $cleanTitle'.trim();
    if (baseQuery.isEmpty) return const [];

    final results = await Future.wait<List<TrackItem>>([
      musicService
          .searchSoundCloud(baseQuery)
          .timeout(const Duration(seconds: 7))
          .catchError((_) => <TrackItem>[]),
      musicService
          .searchSoundCloud('$baseQuery explicit')
          .timeout(const Duration(seconds: 7))
          .catchError((_) => <TrackItem>[]),
      musicService
          .searchYouTubeMusic(baseQuery)
          .timeout(const Duration(seconds: 7))
          .catchError((_) => <TrackItem>[]),
    ]);

    final all = <TrackItem>[
      ...results[0],
      ...results[1],
      ...results[2],
    ];

    return filterAndRankCandidates(
      original: original,
      candidates: all,
    );
  }

  /// Saves/confirms a working uncensored mapping into memory and Supabase `unblurred_tracks`.
  Future<void> confirmMapping({
    required TrackItem original,
    required TrackItem candidate,
  }) async {
    final key = _cacheKey(original);
    final existing = _memoryCache[key] ?? <TrackItem>[];
    existing.removeWhere((t) => t.id == candidate.id);
    existing.insert(0, candidate);
    _memoryCache[key] = existing;

    final client = _client;
    if (client == null) return;

    try {
      await client.rpc(
        'confirm_unblurred_track',
        params: {
          'p_source_platform': original.musicSource.sourceName,
          'p_source_track_id': original.remoteId,
          'p_target_platform': candidate.musicSource.sourceName,
          'p_target_track_id': candidate.remoteId,
          'p_target_title': candidate.title,
          'p_target_artist': candidate.artist,
          'p_target_duration_sec': candidate.durationSec,
          'p_target_stream_url': candidate.streamTranscodingUrl,
        },
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('AntiBlur confirmMapping RPC error: $e');
    }
  }
}
