import 'package:flutter_test/flutter_test.dart';
import 'package:akoryy/services/lyrics_service.dart';

void main() {
  group('LyricsResult.buildEstimatedLines', () {
    test('distributes timestamps proportionally across track duration', () {
      const lines = [
        'Я точно знаю',
        'То, что она не виновата',
        'Меня кормит музыка, не нужна зарплата',
        'Ей нужна большая сумма, сумка от Prada',
        'Всё, что я сказал тебе, это не правда',
      ];
      final estimated = LyricsResult.buildEstimatedLines(
        lines,
        const Duration(seconds: 108),
      );

      expect(estimated.length, lines.length);
      expect(estimated.first.time.inSeconds, greaterThanOrEqualTo(3));
      expect(estimated.last.time.inSeconds, lessThan(108));

      // Timestamps are strictly increasing
      for (int i = 1; i < estimated.length; i++) {
        expect(
          estimated[i].time.inMilliseconds,
          greaterThan(estimated[i - 1].time.inMilliseconds),
        );
      }

      // activeIndexFor tracks playback position monotonically
      final res = LyricsResult(
        syncedLines: estimated,
        plainLines: lines,
        isEstimatedSync: true,
      );
      expect(res.isSynced, isTrue);
      expect(res.activeIndexFor(Duration.zero), -1);
      expect(res.activeIndexFor(estimated.first.time), 0);
      expect(res.activeIndexFor(estimated.last.time), lines.length - 1);
    });

    test('returns empty when track duration is too short', () {
      final estimated = LyricsResult.buildEstimatedLines(
        const ['Line 1', 'Line 2'],
        const Duration(seconds: 5),
      );
      expect(estimated, isEmpty);
    });
  });
}
