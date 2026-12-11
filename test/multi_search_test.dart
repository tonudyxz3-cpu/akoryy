import 'package:akoryy/models/track.dart';
import 'package:akoryy/services/antiblur_service.dart';
import 'package:akoryy/services/music_service.dart';
import 'package:flutter_test/flutter_test.dart';

TrackItem _track({
  required String id,
  required String title,
  required String artist,
  required MusicSource source,
  int durationSec = 180,
}) {
  return TrackItem(
    id: id,
    title: title,
    artist: artist,
    source: source.sourceName,
    duration: AkoryyMusicService.formatDuration(Duration(seconds: durationSec)),
    durationSec: durationSec,
  );
}

void main() {
  group('MusicSource 2-platform priority & parsing', () {
    test('catalog priority order is YT Music > SoundCloud', () {
      expect(
        MusicSource.values,
        equals([
          MusicSource.youtubeMusic,
          MusicSource.soundcloud,
        ]),
      );
      expect(
        MusicSource.youtubeMusic.priorityWeight,
        greaterThan(MusicSource.soundcloud.priorityWeight),
      );
      expect(
        MusicSource.youtubeMusic.priorityRank,
        lessThan(MusicSource.soundcloud.priorityRank),
      );
    });

    test('fromSourceName maps supported platform strings accurately', () {
      expect(MusicSource.fromSourceName('YT Music'), MusicSource.youtubeMusic);
      expect(MusicSource.fromSourceName('YouTube Music'), MusicSource.youtubeMusic);
      expect(MusicSource.fromSourceName('SoundCloud'), MusicSource.soundcloud);
    });
  });

  group('AkoryyMusicService.mergeAndRankResults', () {
    test('ranks equally relevant tracks by YouTube Music > SoundCloud hierarchy', () {
      final merged = AkoryyMusicService.mergeAndRankResults(
        query: 'Kino Gruppa Krovi',
        perSourceResults: {
          MusicSource.soundcloud: [
            _track(
              id: 'sc_1',
              title: 'Gruppa Krovi',
              artist: 'Kino',
              source: MusicSource.soundcloud,
            ),
          ],
          MusicSource.youtubeMusic: [
            _track(
              id: 'yt_1',
              title: 'Gruppa Krovi',
              artist: 'Kino',
              source: MusicSource.youtubeMusic,
            ),
          ],
        },
      );

      expect(merged[0].musicSource, equals(MusicSource.youtubeMusic));
      expect(merged[1].musicSource, equals(MusicSource.soundcloud));
    });

    test('demotes unofficial SoundCloud remixes below official tracks', () {
      final merged = AkoryyMusicService.mergeAndRankResults(
        query: 'Blinding Lights',
        perSourceResults: {
          MusicSource.soundcloud: [
            _track(
              id: 'sc_remix',
              title: 'Blinding Lights (Slowed + Reverb Remix)',
              artist: 'RandomDJ',
              source: MusicSource.soundcloud,
            ),
            _track(
              id: 'sc_orig',
              title: 'Blinding Lights',
              artist: 'The Weeknd',
              source: MusicSource.soundcloud,
            ),
          ],
          MusicSource.youtubeMusic: [
            _track(
              id: 'yt_orig',
              title: 'Blinding Lights',
              artist: 'The Weeknd',
              source: MusicSource.youtubeMusic,
            ),
          ],
        },
      );

      expect(merged.first.id, equals('yt_orig'));
      expect(merged.last.id, equals('sc_remix'));
    });
  });

  group('AntiBlurService filtering & ranking', () {
    test('cleanTrackTitle strips Clean / Radio Edit / Censored tags', () {
      expect(
        AntiBlurService.cleanTrackTitle('Track Name (Clean)'),
        equals('Track Name'),
      );
      expect(
        AntiBlurService.cleanTrackTitle('Track Name [Radio Edit]'),
        equals('Track Name'),
      );
      expect(
        AntiBlurService.cleanTrackTitle('Трек (без мата)'),
        equals('Трек'),
      );
    });

    test(
        'enforces +/-4s duration filter, excludes remixes/slowed/clean, and boosts explicit',
        () {
      final orig = _track(
        id: 'yt_100',
        title: 'Sicko Mode (Clean)',
        artist: 'Travis Scott',
        source: MusicSource.youtubeMusic,
        durationSec: 312,
      );

      final ranked = AntiBlurService.filterAndRankCandidates(
        original: orig,
        candidates: [
          // Too long (+10s) -> must be excluded
          _track(
            id: 'sc_long',
            title: 'Sicko Mode (Explicit)',
            artist: 'Travis Scott',
            source: MusicSource.soundcloud,
            durationSec: 322,
          ),
          // Slowed -> must be excluded
          _track(
            id: 'sc_slowed',
            title: 'Sicko Mode slowed reverb',
            artist: 'Travis Scott',
            source: MusicSource.soundcloud,
            durationSec: 313,
          ),
          // Clean -> must be excluded
          _track(
            id: 'yt_clean',
            title: 'Sicko Mode (Clean)',
            artist: 'Travis Scott',
            source: MusicSource.youtubeMusic,
            durationSec: 312,
          ),
          // Valid normal match (+2s)
          _track(
            id: 'yt_ok',
            title: 'Sicko Mode',
            artist: 'Travis Scott',
            source: MusicSource.youtubeMusic,
            durationSec: 314,
          ),
          // Valid explicit match (+1s) -> should rank #1
          _track(
            id: 'sc_explicit',
            title: 'Sicko Mode (Explicit)',
            artist: 'Travis Scott',
            source: MusicSource.soundcloud,
            durationSec: 313,
          ),
        ],
      );

      expect(ranked.map((t) => t.id).toList(), equals(['sc_explicit', 'yt_ok']));
    });
  });
}
