import 'dart:io';
import 'dart:ui';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/env.dart';
import 'screens/home_screen.dart';
import 'screens/playlists_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'services/admin_service.dart';
import 'services/app_settings_service.dart';
import 'services/audio_handler.dart';
import 'services/auth_service.dart';
import 'services/cover_palette_service.dart';
import 'services/equalizer_service.dart';
import 'services/library_service.dart';
import 'services/locale_service.dart';
import 'services/music_service.dart';
import 'services/player_controller.dart';
import 'services/quest_service.dart';
import 'services/room_service.dart';
import 'services/theme_service.dart';
import 'theme/akoryy_theme.dart';
import 'widgets/desktop_player_bar.dart';
import 'widgets/desktop_titlebar.dart';
import 'widgets/full_player_sheet.dart';
import 'widgets/mini_player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught platform error: $error\n$stack');
    return true;
  };
  if (Env.isSupabaseConfigured) {
    try {
      await Supabase.initialize(
        url: Env.supabaseUrl,
        anonKey: Env.supabaseAnonKey,
      );
    } catch (e) {
      debugPrint('Supabase init failed: $e');
    }
  }
  AkoryyAudioHandler? audioHandler;
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    try {
      audioHandler = await AudioService.init(
        builder: () => AkoryyAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.example.akoryy.channel.audio',
          androidNotificationChannelName: 'akoryy',
          androidNotificationIcon: 'drawable/ic_stat_akoryy',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
          artDownscaleWidth: 600,
          artDownscaleHeight: 600,
        ),
      );
    } catch (e) {
      debugPrint('AudioService init failed: $e');
    }
  }
  await Future.wait([
    LocaleService.instance.init(),
    ThemeService.instance.init(),
    AppSettingsService.instance.init(),
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(AkoryyApp(audioHandler: audioHandler));
}

class AkoryyApp extends StatefulWidget {
  final AkoryyAudioHandler? audioHandler;

  const AkoryyApp({super.key, this.audioHandler});

  @override
  State<AkoryyApp> createState() => _AkoryyAppState();
}

class _AkoryyAppState extends State<AkoryyApp> {
  static const MethodChannel _windowChannel =
      MethodChannel('com.example.akoryy/window');
  final AuthService _authService = AuthService();
  bool? _lastLightOverlay;
  bool _isFullscreen = false;

  void _toggleFullscreen() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      _windowChannel
          .invokeMethod<bool>('toggleFullscreen')
          .then((v) {
            if (mounted && v != null) {
              setState(() => _isFullscreen = v);
            }
          })
          .catchError((_) {});
    }
  }

  @override
  void initState() {
    super.initState();
    _authService.init();
    LocaleService.instance.init();
    ThemeService.instance.init();
    AppSettingsService.instance.init();
  }

  @override
  void dispose() {
    _authService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _authService,
        LocaleService.instance,
        ThemeService.instance,
        AppSettingsService.instance,
        CoverPaletteService.instance,
      ]),
      builder: (context, _) {
        final themeMode = ThemeService.instance.mode;
        final cfg = AppSettingsService.instance;
        final isLight = themeMode == AppThemeMode.light;
        if (_lastLightOverlay != isLight) {
          _lastLightOverlay = isLight;
          SystemChrome.setSystemUIOverlayStyle(
            SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isLight ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: AkoryyColors.bg,
              systemNavigationBarIconBrightness:
                  isLight ? Brightness.dark : Brightness.light,
            ),
          );
        }
        final dynamicActive =
            cfg.dynamicCoverTheme && CoverPaletteService.instance.activePalette != null;
        return MaterialApp(
          title: 'akoryy',
          debugShowCheckedModeBanner: false,
          themeAnimationDuration: dynamicActive
              ? const Duration(milliseconds: 380)
              : const Duration(milliseconds: 160),
          themeAnimationCurve: Curves.easeOutCubic,
          theme: AkoryyTheme.build(
            mode: themeMode,
            accent: dynamicActive
                ? AkoryyColors.accent
                : _authService.profile?.accent,
          ),
          builder: (context, child) {
            final isWindows =
                !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
            final mq = MediaQuery.of(context);
            final topBarInset = (isWindows && !_isFullscreen)
                ? DesktopTitleBarOverlay.height
                : 0.0;
            Widget content = MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(cfg.fontScale),
                padding: mq.padding.copyWith(
                  top: mq.padding.top + topBarInset,
                ),
                viewPadding: mq.viewPadding.copyWith(
                  top: mq.viewPadding.top + topBarInset,
                ),
              ),
              child: child ?? const SizedBox.shrink(),
            );
            if (isWindows) {
              content = CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.f11):
                      _toggleFullscreen,
                },
                child: content,
              );
            }
            Widget withTitleBar(Widget root) {
              if (!isWindows || _isFullscreen) return root;
              return Stack(
                fit: StackFit.expand,
                children: [
                  root,
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: DesktopTitleBarOverlay(
                      windowChannel: _windowChannel,
                      isLight: isLight,
                    ),
                  ),
                ],
              );
            }
            final hasImageBg = !kIsWeb &&
                cfg.customAppBgPath != null &&
                cfg.customAppBgPath!.isNotEmpty &&
                File(cfg.customAppBgPath!).existsSync();
            if (hasImageBg) {
              return withTitleBar(Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: ClipRect(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: cfg.bgBlur,
                          sigmaY: cfg.bgBlur,
                          tileMode: TileMode.clamp,
                        ),
                        child: Image.file(
                          File(cfg.customAppBgPath!),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          alignment: Alignment.center,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: cfg.bgDim),
                    ),
                  ),
                  content,
                ],
              ));
            }
            final presetGrad = _appBgPresetDecoration(cfg.appBgPreset);
            if (presetGrad != null) {
              return withTitleBar(Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    decoration: presetGrad,
                  ),
                  if (cfg.bgDim > 0.01)
                    ColoredBox(
                      color: Colors.black
                          .withValues(alpha: (cfg.bgDim * 0.55).clamp(0.0, 0.6)),
                    ),
                  content,
                ],
              ));
            }
            if (themeMode == AppThemeMode.liquid) {
              final topGlow = Color.lerp(
                cfg.palette.darkElevatedTint,
                cfg.palette.accentColor,
                cfg.palette.isMonochrome ? 0.08 : 0.22,
              )!;
              final mid = Color.lerp(
                cfg.palette.darkBgTint,
                cfg.palette.darkSurfaceTint,
                0.55,
              )!;
              final deep = Color.lerp(
                cfg.palette.darkBgTint,
                const Color(0xFF05070B),
                0.65,
              )!;
              return withTitleBar(AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.75),
                    radius: 1.45,
                    colors: [topGlow, mid, deep],
                  ),
                ),
                child: content,
              ));
            }
            if (dynamicActive) {
              final pal = CoverPaletteService.instance.activePalette!;
              return withTitleBar(AnimatedContainer(
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isLight
                        ? [pal.lightSurface, AkoryyColors.bg]
                        : [
                            Color.lerp(pal.dominant, const Color(0xFF050508), 0.55)!,
                            pal.darkSurface,
                            const Color(0xFF050508),
                          ],
                  ),
                ),
                child: content,
              ));
            }
            return withTitleBar(content);
          },
          home: MainShell(
            audioHandler: widget.audioHandler,
            authService: _authService,
          ),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  final AkoryyAudioHandler? audioHandler;
  final AuthService authService;

  const MainShell({
    super.key,
    this.audioHandler,
    required this.authService,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final AkoryyMusicService _musicService = AkoryyMusicService();
  final LibraryService _libraryService = LibraryService();
  final AdminService _adminService = AdminService();
  late final QuestService _questService;
  late final RoomService _roomService;
  late final PlayerController _playerController;

  int _tabIndex = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _questService = QuestService(
      auth: widget.authService,
      library: _libraryService,
    );
    _roomService = RoomService(auth: widget.authService);
    _playerController = PlayerController(
      musicService: _musicService,
      libraryService: _libraryService,
      audioHandler: widget.audioHandler,
      questService: _questService,
      roomService: _roomService,
    );
    _playerController.addListener(_onPlayerUpdate);
    widget.authService.addListener(_onAuthChanged);
    _activeUserId = widget.authService.profile?.id;
    _libraryService.init(userId: _activeUserId);
    _musicService.warmUp();
  }

  void _onAuthChanged() {
    final nextUid = widget.authService.profile?.id;
    if (nextUid == _activeUserId) return;
    _activeUserId = nextUid;
    _libraryService.switchUser(nextUid);
    ThemeService.instance.switchUser(nextUid);
    AppSettingsService.instance.switchUser(nextUid);
    EqualizerService.instance.switchUser(nextUid);
  }

  void _onPlayerUpdate() {
    final err = _playerController.lastError;
    if (err != null && mounted) {
      _playerController.clearError();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger == null) return;
        messenger.clearSnackBars();
        messenger.showSnackBar(
          SnackBar(content: Text(err)),
        );
      });
    }
  }

  @override
  void dispose() {
    _playerController.removeListener(_onPlayerUpdate);
    widget.authService.removeListener(_onAuthChanged);
    _playerController.dispose();
    _roomService.dispose();
    _questService.dispose();
    _libraryService.dispose();
    _musicService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 840;
    final pages = IndexedStack(
      index: _tabIndex,
      children: [
        HomeScreen(
          library: _libraryService,
          player: _playerController,
          auth: widget.authService,
          quests: _questService,
          rooms: _roomService,
          admin: _adminService,
          onOpenSearchTab: () => setState(() => _tabIndex = 2),
          onOpenProfileTab: () => setState(() => _tabIndex = 3),
          isActiveTab: _tabIndex == 0,
        ),
        PlaylistsScreen(
          library: _libraryService,
          player: _playerController,
          auth: widget.authService,
          onOpenSearchTab: () => setState(() => _tabIndex = 2),
        ),
        SearchScreen(
          musicService: _musicService,
          library: _libraryService,
          player: _playerController,
        ),
        ProfileScreen(
          auth: widget.authService,
          admin: _adminService,
          rooms: _roomService,
          player: _playerController,
          library: _libraryService,
          quests: _questService,
          embedded: true,
        ),
      ],
    );

    if (isDesktop) {
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
              _playerController.playNext,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
              _playerController.playPrevious,
          const SingleActivator(LogicalKeyboardKey.keyP, alt: true):
              _playerController.togglePlayPause,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AkoryyColors.scaffoldBg,
            body: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      _DesktopSidebar(
                        selectedIndex: _tabIndex,
                        onSelect: (idx) => setState(() => _tabIndex = idx),
                      ),
                      Expanded(child: pages),
                    ],
                  ),
                ),
                DesktopPlayerBar(
                  player: _playerController,
                  library: _libraryService,
                  onOpenFullPlayer: () => openFullPlayer(
                    context: context,
                    player: _playerController,
                    library: _libraryService,
                    auth: widget.authService,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AkoryyColors.scaffoldBg,
      body: pages,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: _playerController,
            builder: (context, _) => MiniPlayer(
              player: _playerController,
              library: _libraryService,
              onTap: () => openFullPlayer(
                context: context,
                player: _playerController,
                library: _libraryService,
                auth: widget.authService,
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xCC141416),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _NavPillItem(
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                          label: S.t('Главная', 'Home'),
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                        _NavPillItem(
                          icon: Icons.folder_outlined,
                          activeIcon: Icons.folder_rounded,
                          label: S.t('Медиатека', 'Library'),
                          selected: _tabIndex == 1,
                          onTap: () => setState(() => _tabIndex = 1),
                        ),
                        _NavPillItem(
                          icon: Icons.search_rounded,
                          activeIcon: Icons.search_rounded,
                          label: S.t('Поиск', 'Search'),
                          selected: _tabIndex == 2,
                          onTap: () => setState(() => _tabIndex = 2),
                        ),
                        _NavPillItem(
                          icon: Icons.person_outline_rounded,
                          activeIcon: Icons.person_rounded,
                          label: S.t('Профиль', 'Profile'),
                          selected: _tabIndex == 3,
                          onTap: () => setState(() => _tabIndex = 3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavPillItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavPillItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 14 : 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: selected ? AkoryyColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 20,
              color: selected ? AkoryyColors.bg : AkoryyColors.textSecondary,
            ),
            if (selected) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AkoryyColors.bg,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

BoxDecoration? _appBgPresetDecoration(String? preset) {
  switch (preset) {
    case 'aurora':
      return const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F2942), Color(0xFF1A103D), Color(0xFF08090F)],
        ),
      );
    case 'midnight':
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.35, -0.7),
          radius: 1.5,
          colors: [Color(0xFF1F2A44), Color(0xFF0E1322), Color(0xFF06080E)],
        ),
      );
    case 'sunset':
      return const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3E182E), Color(0xFF22112B), Color(0xFF0A0810)],
        ),
      );
    case 'emerald':
      return const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0C2D25), Color(0xFF0B1C1E), Color(0xFF060A0B)],
        ),
      );
    case 'crimson':
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.5, -0.6),
          radius: 1.4,
          colors: [Color(0xFF3B121D), Color(0xFF1A0A10), Color(0xFF080507)],
        ),
      );
    default:
      return null;
  }
}

class _DesktopSidebar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _DesktopSidebar({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AkoryyColors.accent;
    final onAccent =
        accent.computeLuminance() > 0.45 ? const Color(0xFF09090B) : Colors.white;
    final items = [
      (Icons.home_outlined, Icons.home_rounded, S.t('Главная', 'Home')),
      (Icons.folder_outlined, Icons.folder_rounded, S.t('Медиатека', 'Library')),
      (Icons.search_rounded, Icons.search_rounded, S.t('Поиск', 'Search')),
      (Icons.person_outline_rounded, Icons.person_rounded, S.t('Профиль', 'Profile')),
    ];

    final screenW = MediaQuery.sizeOf(context).width;
    final sidebarWidth = screenW >= 2400
        ? 280.0
        : (screenW >= 1800
            ? 256.0
            : (screenW >= 1280 ? 232.0 : 204.0));

    final hasTranslucentBg = AppSettingsService.instance.hasCustomAppBg ||
        ThemeService.instance.mode == AppThemeMode.liquid;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: hasTranslucentBg ? 18 : 0,
          sigmaY: hasTranslucentBg ? 18 : 0,
        ),
        child: Container(
          width: sidebarWidth,
          decoration: BoxDecoration(
            color: AkoryyColors.solidSurface
                .withValues(alpha: hasTranslucentBg ? 0.45 : 0.92),
            border: Border(
              right: BorderSide(color: AkoryyColors.border, width: 1),
            ),
          ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        size: 17,
                        color: onAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'akoryy',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        color: AkoryyColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              for (int i = 0; i < items.length; i++) ...[
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelect(i),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        color:
                            selectedIndex == i ? accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selectedIndex == i ? items[i].$2 : items[i].$1,
                            size: 20,
                            color: selectedIndex == i
                                ? onAccent
                                : AkoryyColors.textSecondary,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            items[i].$3,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: selectedIndex == i
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: selectedIndex == i
                                  ? onAccent
                                  : AkoryyColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AkoryyColors.bg.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Text(
                  'F11 — Весь экран\nAlt+P — Play/Pause\nCtrl+← / → — Трек',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
        ),
      ),
    );
  }
}
