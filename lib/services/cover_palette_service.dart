import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/track.dart';

class CoverPalette {
  final Color dominant;
  final Color accent;
  final Color secondary;
  final Color darkSurface;
  final Color lightSurface;
  final Color onAccent;

  const CoverPalette({
    required this.dominant,
    required this.accent,
    required this.secondary,
    required this.darkSurface,
    required this.lightSurface,
    required this.onAccent,
  });

  static const CoverPalette fallback = CoverPalette(
    dominant: Color(0xFF18181F),
    accent: Color(0xFF60A5FA),
    secondary: Color(0xFF312E81),
    darkSurface: Color(0xFF11131C),
    lightSurface: Color(0xFFF0F4FA),
    onAccent: Color(0xFF09090B),
  );
}

/// Extracts and caches dominant/accent colors from track artwork URLs.
/// Uses lightweight 24x24 downscaled decoding via `dart:ui` (no extra deps)
/// and enforces WCAG contrast for readable foregrounds.
class CoverPaletteService extends ChangeNotifier {
  CoverPaletteService._();
  static final CoverPaletteService instance = CoverPaletteService._();

  static const int _maxCacheEntries = 64;
  final LinkedHashMap<String, CoverPalette> _cache = LinkedHashMap();
  final Map<String, Future<CoverPalette>> _inFlight = {};

  String? _activeUrl;
  CoverPalette? _activePalette;

  CoverPalette? get activePalette => _activePalette;
  String? get activeUrl => _activeUrl;

  CoverPalette? getCached(String? url) {
    if (url == null || url.isEmpty) return null;
    return _cache[url];
  }

  /// Ensures [activePalette] matches [track]'s artwork.
  Future<void> updateForTrack(TrackItem? track) async {
    final url = track?.artworkUrl?.trim();
    if (url == null || url.isEmpty) {
      if (_activeUrl != null || _activePalette != null) {
        _activeUrl = null;
        _activePalette = null;
        notifyListeners();
      }
      return;
    }

    if (_activeUrl == url && _activePalette != null) return;
    _activeUrl = url;

    final cached = _cache[url];
    if (cached != null) {
      // Refresh LRU order
      _cache.remove(url);
      _cache[url] = cached;
      _activePalette = cached;
      notifyListeners();
      return;
    }

    final palette = await extractForUrl(url);
    if (_activeUrl == url) {
      _activePalette = palette;
      notifyListeners();
    }
  }

  Future<CoverPalette> extractForUrl(String url) async {
    final cached = _cache[url];
    if (cached != null) return cached;

    final existing = _inFlight[url];
    if (existing != null) return existing;

    final future = _computePalette(url);
    _inFlight[url] = future;
    try {
      final result = await future;
      if (_cache.length >= _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[url] = result;
      return result;
    } finally {
      _inFlight.remove(url);
    }
  }

  Future<CoverPalette> _computePalette(String url) async {
    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        return _seededFallback(url);
      }
      return await _extractFromBytes(res.bodyBytes, url);
    } catch (e) {
      debugPrint('CoverPalette extract error: $e');
      return _seededFallback(url);
    }
  }

  Future<CoverPalette> _extractFromBytes(Uint8List bytes, String seed) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return _seededFallback(seed);

      final data = byteData.buffer.asUint8List();
      // Bucket colors by quantized hue (12 buckets x 30 deg) + track average
      final bucketCount = List<int>.filled(12, 0);
      final bucketR = List<double>.filled(12, 0);
      final bucketG = List<double>.filled(12, 0);
      final bucketB = List<double>.filled(12, 0);
      final bucketSatSum = List<double>.filled(12, 0);

      double totalR = 0;
      double totalG = 0;
      double totalB = 0;
      int validPixels = 0;

      for (int i = 0; i + 3 < data.length; i += 4) {
        final a = data[i + 3];
        if (a < 140) continue;
        final r = data[i];
        final g = data[i + 1];
        final b = data[i + 2];

        totalR += r;
        totalG += g;
        totalB += b;
        validPixels++;

        final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
        // Ignore near-black / near-white / very desaturated pixels for vibrant accent
        if (hsl.lightness < 0.12 || hsl.lightness > 0.90 || hsl.saturation < 0.14) {
          continue;
        }
        final bIdx = ((hsl.hue / 30.0).floor()) % 12;
        bucketCount[bIdx]++;
        bucketR[bIdx] += r;
        bucketG[bIdx] += g;
        bucketB[bIdx] += b;
        bucketSatSum[bIdx] += hsl.saturation;
      }

      if (validPixels == 0) return _seededFallback(seed);

      final avgColor = Color.fromARGB(
        255,
        (totalR / validPixels).round().clamp(0, 255),
        (totalG / validPixels).round().clamp(0, 255),
        (totalB / validPixels).round().clamp(0, 255),
      );

      // Find top two hue buckets scored by count * saturation
      int bestIdx = -1;
      double bestScore = -1;
      int secondIdx = -1;
      double secondScore = -1;

      for (int i = 0; i < 12; i++) {
        if (bucketCount[i] == 0) continue;
        final avgSat = bucketSatSum[i] / bucketCount[i];
        final score = bucketCount[i] * (0.45 + avgSat * 1.4);
        if (score > bestScore) {
          secondScore = bestScore;
          secondIdx = bestIdx;
          bestScore = score;
          bestIdx = i;
        } else if (score > secondScore) {
          secondScore = score;
          secondIdx = i;
        }
      }

      Color rawAccent;
      if (bestIdx >= 0) {
        final c = bucketCount[bestIdx];
        rawAccent = Color.fromARGB(
          255,
          (bucketR[bestIdx] / c).round().clamp(0, 255),
          (bucketG[bestIdx] / c).round().clamp(0, 255),
          (bucketB[bestIdx] / c).round().clamp(0, 255),
        );
      } else {
        rawAccent = avgColor;
      }

      Color rawSecondary;
      if (secondIdx >= 0) {
        final c = bucketCount[secondIdx];
        rawSecondary = Color.fromARGB(
          255,
          (bucketR[secondIdx] / c).round().clamp(0, 255),
          (bucketG[secondIdx] / c).round().clamp(0, 255),
          (bucketB[secondIdx] / c).round().clamp(0, 255),
        );
      } else {
        final hsl = HSLColor.fromColor(rawAccent);
        rawSecondary = hsl
            .withHue((hsl.hue + 38) % 360)
            .withLightness((hsl.lightness * 0.65).clamp(0.14, 0.45))
            .toColor();
      }

      return _buildAccessiblePalette(
        dominantRaw: avgColor,
        accentRaw: rawAccent,
        secondaryRaw: rawSecondary,
      );
    } catch (e) {
      debugPrint('CoverPalette decode error: $e');
      return _seededFallback(seed);
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  CoverPalette _buildAccessiblePalette({
    required Color dominantRaw,
    required Color accentRaw,
    required Color secondaryRaw,
  }) {
    final accentHsl = HSLColor.fromColor(accentRaw);
    // Boost saturation & keep lightness readable on dark surfaces (0.56..0.72)
    final safeAccent = accentHsl
        .withSaturation(accentHsl.saturation.clamp(0.38, 0.85))
        .withLightness(accentHsl.lightness.clamp(0.56, 0.72))
        .toColor();

    final domHsl = HSLColor.fromColor(dominantRaw);
    final safeDominant = domHsl
        .withSaturation(domHsl.saturation.clamp(0.22, 0.65))
        .withLightness(domHsl.lightness.clamp(0.16, 0.30))
        .toColor();

    final secHsl = HSLColor.fromColor(secondaryRaw);
    final safeSecondary = secHsl
        .withSaturation(secHsl.saturation.clamp(0.28, 0.72))
        .withLightness(secHsl.lightness.clamp(0.20, 0.38))
        .toColor();

    final darkSurface = HSLColor.fromColor(safeAccent)
        .withSaturation((accentHsl.saturation * 0.35).clamp(0.10, 0.32))
        .withLightness(0.08)
        .toColor();

    final lightSurface = HSLColor.fromColor(safeAccent)
        .withSaturation((accentHsl.saturation * 0.30).clamp(0.08, 0.28))
        .withLightness(0.95)
        .toColor();

    // WCAG contrast check for foreground on accent
    final onAccent = safeAccent.computeLuminance() > 0.42
        ? const Color(0xFF09090B)
        : Colors.white;

    return CoverPalette(
      dominant: safeDominant,
      accent: safeAccent,
      secondary: safeSecondary,
      darkSurface: darkSurface,
      lightSurface: lightSurface,
      onAccent: onAccent,
    );
  }

  CoverPalette _seededFallback(String seed) {
    final hash = seed.hashCode.abs();
    final hue = (hash % 360).toDouble();
    final accent = HSLColor.fromAHSL(1.0, hue, 0.62, 0.62).toColor();
    final dom = HSLColor.fromAHSL(1.0, hue, 0.42, 0.22).toColor();
    final sec = HSLColor.fromAHSL(1.0, (hue + 42) % 360, 0.48, 0.26).toColor();
    return _buildAccessiblePalette(
      dominantRaw: dom,
      accentRaw: accent,
      secondaryRaw: sec,
    );
  }
}
