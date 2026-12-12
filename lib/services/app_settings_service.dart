import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'locale_service.dart';
import 'theme_service.dart';

enum AppColorPalette {
  obsidian,
  carbon,
  liquid,
  cobalt,
  emerald,
  amethyst,
  sakura,
  amber,
  lagoon,
  crimson,
  copper,
  slate;

  static AppColorPalette parse(String? raw) {
    for (final v in AppColorPalette.values) {
      if (v.name == raw) return v;
    }
    return AppColorPalette.obsidian;
  }

  String label(bool isEn) => switch (this) {
        AppColorPalette.obsidian => isEn ? 'Obsidian' : 'Обсидиан',
        AppColorPalette.carbon => isEn ? 'Carbon' : 'Карбон',
        AppColorPalette.liquid => isEn ? 'Liquid' : 'Ликвид',
        AppColorPalette.cobalt => isEn ? 'Cobalt' : 'Кобальт',
        AppColorPalette.emerald => isEn ? 'Emerald' : 'Изумруд',
        AppColorPalette.amethyst => isEn ? 'Amethyst' : 'Аметист',
        AppColorPalette.sakura => isEn ? 'Sakura' : 'Сакура',
        AppColorPalette.amber => isEn ? 'Amber' : 'Янтарь',
        AppColorPalette.lagoon => isEn ? 'Lagoon' : 'Лагуна',
        AppColorPalette.crimson => isEn ? 'Crimson' : 'Рубин',
        AppColorPalette.copper => isEn ? 'Copper' : 'Терракота',
        AppColorPalette.slate => isEn ? 'Slate' : 'Сталь',
      };

  Color get accentColor => switch (this) {
        AppColorPalette.obsidian => const Color(0xFFFFFFFF),
        AppColorPalette.carbon => const Color(0xFFE4E4E7),
        AppColorPalette.liquid => const Color(0xFFFFFFFF),
        AppColorPalette.cobalt => const Color(0xFF60A5FA),
        AppColorPalette.emerald => const Color(0xFF34D399),
        AppColorPalette.amethyst => const Color(0xFFA78BFA),
        AppColorPalette.sakura => const Color(0xFFF472B6),
        AppColorPalette.amber => const Color(0xFFFBBF24),
        AppColorPalette.lagoon => const Color(0xFF2DD4BF),
        AppColorPalette.crimson => const Color(0xFFFB7185),
        AppColorPalette.copper => const Color(0xFFFB923C),
        AppColorPalette.slate => const Color(0xFF94A3B8),
      };

  Color get darkBgTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFF000000),
        AppColorPalette.carbon => const Color(0xFF0E0E10),
        AppColorPalette.liquid => const Color(0xFF07090F),
        AppColorPalette.cobalt => const Color(0xFF0B1220),
        AppColorPalette.emerald => const Color(0xFF081510),
        AppColorPalette.amethyst => const Color(0xFF110B1C),
        AppColorPalette.sakura => const Color(0xFF170B12),
        AppColorPalette.amber => const Color(0xFF161108),
        AppColorPalette.lagoon => const Color(0xFF081518),
        AppColorPalette.crimson => const Color(0xFF18090C),
        AppColorPalette.copper => const Color(0xFF170D09),
        AppColorPalette.slate => const Color(0xFF10131A),
      };

  Color get darkSurfaceTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFF101012),
        AppColorPalette.carbon => const Color(0xFF18181C),
        AppColorPalette.liquid => const Color(0x1CFFFFFF),
        AppColorPalette.cobalt => const Color(0xFF152034),
        AppColorPalette.emerald => const Color(0xFF12241D),
        AppColorPalette.amethyst => const Color(0xFF1E162D),
        AppColorPalette.sakura => const Color(0xFF25141E),
        AppColorPalette.amber => const Color(0xFF241D11),
        AppColorPalette.lagoon => const Color(0xFF122428),
        AppColorPalette.crimson => const Color(0xFF271317),
        AppColorPalette.copper => const Color(0xFF261712),
        AppColorPalette.slate => const Color(0xFF1B2029),
      };

  Color get darkElevatedTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFF1B1B1F),
        AppColorPalette.carbon => const Color(0xFF24242A),
        AppColorPalette.liquid => const Color(0x2BFFFFFF),
        AppColorPalette.cobalt => const Color(0xFF20304B),
        AppColorPalette.emerald => const Color(0xFF1B342A),
        AppColorPalette.amethyst => const Color(0xFF2B2141),
        AppColorPalette.sakura => const Color(0xFF351E2C),
        AppColorPalette.amber => const Color(0xFF342B1B),
        AppColorPalette.lagoon => const Color(0xFF1B353B),
        AppColorPalette.crimson => const Color(0xFF381D23),
        AppColorPalette.copper => const Color(0xFF36221B),
        AppColorPalette.slate => const Color(0xFF272E3B),
      };

  Color get lightBgTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFFF5F5F7),
        AppColorPalette.carbon => const Color(0xFFF6F6F8),
        AppColorPalette.liquid => const Color(0xFFF1F5FA),
        AppColorPalette.cobalt => const Color(0xFFF2F6FC),
        AppColorPalette.emerald => const Color(0xFFF1F8F5),
        AppColorPalette.amethyst => const Color(0xFFF6F3FB),
        AppColorPalette.sakura => const Color(0xFFFBF3F6),
        AppColorPalette.amber => const Color(0xFFFAF7F0),
        AppColorPalette.lagoon => const Color(0xFFF1F9FA),
        AppColorPalette.crimson => const Color(0xFFFBF2F3),
        AppColorPalette.copper => const Color(0xFFFAF4F1),
        AppColorPalette.slate => const Color(0xFFF3F5F8),
      };

  Color get lightSurfaceTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFFFFFFFF),
        AppColorPalette.carbon => const Color(0xFFFFFFFF),
        AppColorPalette.liquid => const Color(0xEBFFFFFF),
        AppColorPalette.cobalt => const Color(0xFFE7EFFA),
        AppColorPalette.emerald => const Color(0xFFE5F2EC),
        AppColorPalette.amethyst => const Color(0xFFEDE7F7),
        AppColorPalette.sakura => const Color(0xFFF6E7EE),
        AppColorPalette.amber => const Color(0xFFF4EDE0),
        AppColorPalette.lagoon => const Color(0xFFE4F2F4),
        AppColorPalette.crimson => const Color(0xFFF7E5E8),
        AppColorPalette.copper => const Color(0xFFF5EAE4),
        AppColorPalette.slate => const Color(0xFFE8ECF2),
      };

  Color get lightElevatedTint => switch (this) {
        AppColorPalette.obsidian => const Color(0xFFE9E9EE),
        AppColorPalette.carbon => const Color(0xFFEBEBF0),
        AppColorPalette.liquid => const Color(0xFFE3EAF4),
        AppColorPalette.cobalt => const Color(0xFFD8E5F7),
        AppColorPalette.emerald => const Color(0xFFD5EAE0),
        AppColorPalette.amethyst => const Color(0xFFE2D8F2),
        AppColorPalette.sakura => const Color(0xFFEFDAE4),
        AppColorPalette.amber => const Color(0xFFECE2CE),
        AppColorPalette.lagoon => const Color(0xFFD4E9EC),
        AppColorPalette.crimson => const Color(0xFFF0D5DA),
        AppColorPalette.copper => const Color(0xFFEDDDD5),
        AppColorPalette.slate => const Color(0xFFDCE2EB),
      };

  bool get isMonochrome =>
      this == AppColorPalette.obsidian ||
      this == AppColorPalette.carbon ||
      this == AppColorPalette.liquid;
}

enum PlayerStyle { standard, vinyl, large }

enum PlayerBgStyle { none, tint, blended, cover, color }

enum SeekBarStyle { waveform, line, dots }

enum PlayButtonShape { circle, squircle, minimal }

enum MiniPlayerStyle { capsule, standard, minimal, deck }

enum MiniPlayerBg { surface, coverColor, glass }

enum MiniProgressStyle { bottomLine, coverRing, hidden }

enum SwipeAction { disabled, like, addToQueue, playNext, nextTrack, prevTrack }

enum LyricsFontStyle { standard, light, serif, mono }

enum LyricsSyncMode { byWords, byLines, off }

enum LyricsTextStyle { normal, scale, shift, blur, cinema }

enum LyricsAnimationStyle {
  normal,
  fade,
  floatUp,
  drift,
  depth,
  blur,
  flip3d,
  bounce,
  wave,
}

/// Central persisted customization & UI settings service for akoryy.
class AppSettingsService extends ChangeNotifier {
  static final AppSettingsService instance = AppSettingsService._();
  AppSettingsService._();

  static const String appVersion = '1.4.2';

  File? _file;
  String? _currentUserId;
  bool _initialized = false;

  // --- Вид (Appearance / View) ---
  AppColorPalette palette = AppColorPalette.obsidian;
  bool dynamicCoverTheme = false;
  bool showPlatformBadges = true;
  double fontScale = 1.0; // 0.88 .. 1.15
  bool glassEnabled = false;
  double glassOpacity = 0.66;
  double glassBlur = 12.0;
  double bgBlur = 24.0;
  double bgDim = 0.45;

  // --- Плеер (Full Player) ---
  PlayerStyle playerStyle = PlayerStyle.standard;
  PlayerBgStyle playerBgStyle = PlayerBgStyle.cover;
  bool playerTitleCentered = true;
  SeekBarStyle seekBarStyle = SeekBarStyle.waveform;
  PlayButtonShape playButtonShape = PlayButtonShape.circle;
  bool showMiniCoverInPlayer = true;
  bool coverInCover = false;
  double playbackSpeed = 1.0; // 0.5 .. 2.0
  double volume = 1.0; // 0.0 .. 1.0

  // --- Мини плеер (Mini Player) ---
  MiniPlayerStyle miniPlayerStyle = MiniPlayerStyle.capsule;
  MiniPlayerBg miniPlayerBg = MiniPlayerBg.coverColor;
  bool miniCoverCircle = true;
  double miniCornerRadius = 24.0; // 6 .. 32, synced with cards/covers
  MiniProgressStyle miniProgressStyle = MiniProgressStyle.coverRing;

  // --- Жесты (Gestures) ---
  SwipeAction libSwipeLeft = SwipeAction.addToQueue;
  SwipeAction libSwipeRight = SwipeAction.like;
  SwipeAction miniSwipeLeft = SwipeAction.nextTrack;
  SwipeAction miniSwipeRight = SwipeAction.prevTrack;

  // --- Кастомизация (Custom Images & Presets) ---
  String? customAppBgPath;
  String? customPlayerBgPath;
  String? appBgPreset; // null | 'aurora' | 'midnight' | 'sunset' | 'emerald' | 'crimson'

  // --- Текст песни (Lyrics) ---
  LyricsFontStyle lyricsFontStyle = LyricsFontStyle.standard;
  LyricsSyncMode lyricsSyncMode = LyricsSyncMode.byWords;
  LyricsTextStyle lyricsTextStyle = LyricsTextStyle.normal;
  LyricsAnimationStyle lyricsAnimationStyle = LyricsAnimationStyle.normal;
  double lyricsOffsetSec = 0.0; // -5.0 .. 5.0
  bool lyricsDimInactive = true;
  bool lyricsCentered = true;

  // --- Яндекс Музыка (OAuth token) ---
  String? yandexMusicToken;
  String? yandexMusicAccount;

  bool get isYandexMusicEnabled =>
      yandexMusicToken != null && yandexMusicToken!.trim().isNotEmpty;

  bool get hasCustomAppBg {
    if (appBgPreset != null && appBgPreset!.isNotEmpty) return true;
    final p = customAppBgPath;
    if (p == null || p.isEmpty) return false;
    try {
      return File(p).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Normalized artwork/card border radius derived from [miniCornerRadius].
  double get coverBorderRadius => (miniCornerRadius * 0.85).clamp(4.0, 28.0);

  void _applyDefaults() {
    palette = AppColorPalette.obsidian;
    dynamicCoverTheme = false;
    showPlatformBadges = true;
    fontScale = 1.0;
    glassEnabled = false;
    glassOpacity = 0.66;
    glassBlur = 12.0;
    bgBlur = 24.0;
    bgDim = 0.45;
    playerStyle = PlayerStyle.standard;
    playerBgStyle = PlayerBgStyle.cover;
    playerTitleCentered = true;
    seekBarStyle = SeekBarStyle.waveform;
    playButtonShape = PlayButtonShape.circle;
    showMiniCoverInPlayer = true;
    coverInCover = false;
    playbackSpeed = 1.0;
    volume = 1.0;
    miniPlayerStyle = MiniPlayerStyle.capsule;
    miniPlayerBg = MiniPlayerBg.coverColor;
    miniCoverCircle = true;
    miniCornerRadius = 24.0;
    miniProgressStyle = MiniProgressStyle.coverRing;
    libSwipeLeft = SwipeAction.addToQueue;
    libSwipeRight = SwipeAction.like;
    miniSwipeLeft = SwipeAction.nextTrack;
    miniSwipeRight = SwipeAction.prevTrack;
    customAppBgPath = null;
    customPlayerBgPath = null;
    appBgPreset = null;
    lyricsFontStyle = LyricsFontStyle.standard;
    lyricsSyncMode = LyricsSyncMode.byWords;
    lyricsTextStyle = LyricsTextStyle.normal;
    lyricsAnimationStyle = LyricsAnimationStyle.normal;
    lyricsOffsetSec = 0.0;
    lyricsDimInactive = true;
    lyricsCentered = false;
    yandexMusicToken = null;
    yandexMusicAccount = null;
  }

  Future<void> init({String? userId}) async {
    if (_initialized) return;
    _initialized = true;
    await switchUser(userId, force: true);
  }

  Future<void> switchUser(String? userId, {bool force = false}) async {
    if (!force && _currentUserId == userId && _file != null) return;
    _currentUserId = userId;
    _applyDefaults();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final scope = (userId != null && userId.isNotEmpty) ? userId : 'guest';
      _file = File('${dir.path}/akoryy_app_settings_$scope.json');
      if (await _file!.exists()) {
        final map = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        palette = AppColorPalette.parse(map['palette'] as String?);
        dynamicCoverTheme = map['dynamicCoverTheme'] as bool? ?? false;
        showPlatformBadges = map['showPlatformBadges'] as bool? ?? true;
        fontScale = ((map['fontScale'] as num?)?.toDouble() ?? 1.0).clamp(0.88, 1.15);
        glassEnabled = map['glassEnabled'] as bool? ?? false;
        glassOpacity = ((map['glassOpacity'] as num?)?.toDouble() ?? 0.66).clamp(0.15, 1.0);
        glassBlur = ((map['glassBlur'] as num?)?.toDouble() ?? 12.0).clamp(0.0, 28.0);
        bgBlur = ((map['bgBlur'] as num?)?.toDouble() ?? 24.0).clamp(0.0, 40.0);
        bgDim = ((map['bgDim'] as num?)?.toDouble() ?? 0.45).clamp(0.0, 0.85);

        playerStyle = _enumByName(PlayerStyle.values, map['playerStyle'], PlayerStyle.standard);
        playerBgStyle = _enumByName(PlayerBgStyle.values, map['playerBgStyle'], PlayerBgStyle.cover);
        playerTitleCentered = map['playerTitleCentered'] as bool? ?? true;
        seekBarStyle = _enumByName(SeekBarStyle.values, map['seekBarStyle'], SeekBarStyle.waveform);
        playButtonShape = _enumByName(PlayButtonShape.values, map['playButtonShape'], PlayButtonShape.circle);
        showMiniCoverInPlayer = map['showMiniCoverInPlayer'] as bool? ?? true;
        coverInCover = map['coverInCover'] as bool? ?? false;
        playbackSpeed = ((map['playbackSpeed'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0);
        volume = ((map['volume'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0);

        miniPlayerStyle = _enumByName(MiniPlayerStyle.values, map['miniPlayerStyle'], MiniPlayerStyle.capsule);
        miniPlayerBg = _enumByName(MiniPlayerBg.values, map['miniPlayerBg'], MiniPlayerBg.coverColor);
        miniCoverCircle = map['miniCoverCircle'] as bool? ?? true;
        miniCornerRadius = ((map['miniCornerRadius'] as num?)?.toDouble() ?? 24.0).clamp(4.0, 32.0);
        miniProgressStyle = _enumByName(MiniProgressStyle.values, map['miniProgressStyle'], MiniProgressStyle.coverRing);

        libSwipeLeft = _enumByName(SwipeAction.values, map['libSwipeLeft'], SwipeAction.addToQueue);
        libSwipeRight = _enumByName(SwipeAction.values, map['libSwipeRight'], SwipeAction.like);
        miniSwipeLeft = _enumByName(SwipeAction.values, map['miniSwipeLeft'], SwipeAction.nextTrack);
        miniSwipeRight = _enumByName(SwipeAction.values, map['miniSwipeRight'], SwipeAction.prevTrack);

        customAppBgPath = map['customAppBgPath'] as String?;
        customPlayerBgPath = map['customPlayerBgPath'] as String?;
        appBgPreset = map['appBgPreset'] as String?;
        lyricsFontStyle = _enumByName(LyricsFontStyle.values, map['lyricsFontStyle'], LyricsFontStyle.standard);
        lyricsSyncMode = _enumByName(LyricsSyncMode.values, map['lyricsSyncMode'], LyricsSyncMode.byWords);
        lyricsTextStyle = _enumByName(LyricsTextStyle.values, map['lyricsTextStyle'], LyricsTextStyle.normal);
        lyricsAnimationStyle = _enumByName(LyricsAnimationStyle.values, map['lyricsAnimationStyle'], LyricsAnimationStyle.normal);
        lyricsOffsetSec = ((map['lyricsOffsetSec'] as num?)?.toDouble() ?? 0.0).clamp(-5.0, 5.0);
        lyricsDimInactive = map['lyricsDimInactive'] as bool? ?? true;
        lyricsCentered = map['lyricsCentered'] as bool? ?? true;
        yandexMusicToken = map['yandexMusicToken'] as String?;
        yandexMusicAccount = map['yandexMusicAccount'] as String?;
      }
    } catch (e) {
      debugPrint('AppSettingsService switchUser error: $e');
    }
    notifyListeners();
  }

  static T _enumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return fallback;
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      if (_file == null) {
        final dir = await getApplicationDocumentsDirectory();
        final scope = (_currentUserId != null && _currentUserId!.isNotEmpty)
            ? _currentUserId!
            : 'guest';
        _file = File('${dir.path}/akoryy_app_settings_$scope.json');
      }
      await _file!.writeAsString(jsonEncode({
        'palette': palette.name,
        'dynamicCoverTheme': dynamicCoverTheme,
        'showPlatformBadges': showPlatformBadges,
        'fontScale': fontScale,
        'glassEnabled': glassEnabled,
        'glassOpacity': glassOpacity,
        'glassBlur': glassBlur,
        'bgBlur': bgBlur,
        'bgDim': bgDim,
        'playerStyle': playerStyle.name,
        'playerBgStyle': playerBgStyle.name,
        'playerTitleCentered': playerTitleCentered,
        'seekBarStyle': seekBarStyle.name,
        'playButtonShape': playButtonShape.name,
        'showMiniCoverInPlayer': showMiniCoverInPlayer,
        'coverInCover': coverInCover,
        'playbackSpeed': playbackSpeed,
        'volume': volume,
        'miniPlayerStyle': miniPlayerStyle.name,
        'miniPlayerBg': miniPlayerBg.name,
        'miniCoverCircle': miniCoverCircle,
        'miniCornerRadius': miniCornerRadius,
        'miniProgressStyle': miniProgressStyle.name,
        'libSwipeLeft': libSwipeLeft.name,
        'libSwipeRight': libSwipeRight.name,
        'miniSwipeLeft': miniSwipeLeft.name,
        'miniSwipeRight': miniSwipeRight.name,
        'customAppBgPath': customAppBgPath,
        'customPlayerBgPath': customPlayerBgPath,
        'appBgPreset': appBgPreset,
        'lyricsFontStyle': lyricsFontStyle.name,
        'lyricsSyncMode': lyricsSyncMode.name,
        'lyricsTextStyle': lyricsTextStyle.name,
        'lyricsAnimationStyle': lyricsAnimationStyle.name,
        'lyricsOffsetSec': lyricsOffsetSec,
        'lyricsDimInactive': lyricsDimInactive,
        'lyricsCentered': lyricsCentered,
        'yandexMusicToken': yandexMusicToken,
        'yandexMusicAccount': yandexMusicAccount,
      }));
    } catch (e) {
      debugPrint('AppSettingsService save error: $e');
    }
  }

  Future<void> update(VoidCallback mutate) async {
    mutate();
    await _save();
  }

  Future<void> setPalette(AppColorPalette next) async {
    palette = next;
    if (next == AppColorPalette.liquid) {
      glassEnabled = true;
      await ThemeService.instance.setMode(AppThemeMode.liquid);
    } else if (next == AppColorPalette.obsidian) {
      glassEnabled = false;
      await ThemeService.instance.setMode(AppThemeMode.black);
    }
    await _save();
  }

  Future<void> resetAll() async {
    _applyDefaults();
    await ThemeService.instance.setMode(AppThemeMode.black);
    await _save();
  }

  static String swipeLabel(SwipeAction a) => switch (a) {
        SwipeAction.disabled => S.t('Отключено', 'Disabled'),
        SwipeAction.like => S.t('Лайк', 'Like'),
        SwipeAction.addToQueue => S.t('Добавить в очередь', 'Add to queue'),
        SwipeAction.playNext => S.t('Следующим', 'Play next'),
        SwipeAction.nextTrack => S.t('Следующий', 'Next track'),
        SwipeAction.prevTrack => S.t('Предыдущий', 'Previous track'),
      };
}
