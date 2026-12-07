import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'screens/playlists_screen.dart';
import 'screens/search_screen.dart';
import 'services/audio_handler.dart';
import 'services/library_service.dart';
import 'services/music_service.dart';
import 'services/player_controller.dart';
import 'theme/akoryy_theme.dart';
import 'widgets/full_player_sheet.dart';
import 'widgets/mini_player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AkoryyAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: () => AkoryyAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.akoryy.channel.audio',
        androidNotificationChannelName: 'akoryy',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } catch (e) {
    debugPrint('AudioService init failed: $e');
  }
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(AkoryyApp(audioHandler: audioHandler));
}

class AkoryyApp extends StatelessWidget {
  final AkoryyAudioHandler? audioHandler;

  const AkoryyApp({super.key, this.audioHandler});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'akoryy',
      debugShowCheckedModeBanner: false,
      theme: AkoryyTheme.dark(),
      home: MainShell(audioHandler: audioHandler),
    );
  }
}

class MainShell extends StatefulWidget {
  final AkoryyAudioHandler? audioHandler;

  const MainShell({super.key, this.audioHandler});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final AkoryyMusicService _musicService = AkoryyMusicService();
  final LibraryService _libraryService = LibraryService();
  late final PlayerController _playerController;

  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _playerController = PlayerController(
      musicService: _musicService,
      libraryService: _libraryService,
      audioHandler: widget.audioHandler,
    );
    _playerController.addListener(_onPlayerUpdate);
    _libraryService.init();
    _musicService.warmUp();
  }

  void _onPlayerUpdate() {
    final err = _playerController.lastError;
    if (err != null && mounted) {
      _playerController.clearError();
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  @override
  void dispose() {
    _playerController.removeListener(_onPlayerUpdate);
    _playerController.dispose();
    _libraryService.dispose();
    _musicService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          HomeScreen(
            library: _libraryService,
            player: _playerController,
            onOpenSearchTab: () => setState(() => _tabIndex = 1),
          ),
          SearchScreen(
            musicService: _musicService,
            library: _libraryService,
            player: _playerController,
          ),
          PlaylistsScreen(
            library: _libraryService,
            player: _playerController,
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: _playerController,
            builder: (context, _) => MiniPlayer(
              player: _playerController,
              onTap: () => openFullPlayer(
                context: context,
                player: _playerController,
                library: _libraryService,
              ),
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: AkoryyColors.surface,
              border: Border(
                top: BorderSide(color: AkoryyColors.border, width: 0.8),
              ),
            ),
            child: BottomNavigationBar(
              backgroundColor: AkoryyColors.surface,
              elevation: 0,
              type: BottomNavigationBarType.fixed,
              currentIndex: _tabIndex,
              onTap: (idx) => setState(() => _tabIndex = idx),
              selectedItemColor: AkoryyColors.accent,
              unselectedItemColor: AkoryyColors.textSecondary,
              selectedFontSize: 11,
              unselectedFontSize: 11,
              selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.home_outlined),
                  activeIcon: Icon(Icons.home_rounded),
                  label: 'Главная',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.search_rounded),
                  activeIcon: Icon(Icons.search_rounded),
                  label: 'Поиск',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.folder_outlined),
                  activeIcon: Icon(Icons.folder_rounded),
                  label: 'Плейлисты',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
