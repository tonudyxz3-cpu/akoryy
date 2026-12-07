import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/library_service.dart';
import '../services/music_service.dart';
import '../theme/akoryy_theme.dart';

enum _ImportStep { choose, byLink, byText }

class ImportPlaylistScreen extends StatefulWidget {
  final AkoryyMusicService musicService;
  final LibraryService library;

  const ImportPlaylistScreen({
    super.key,
    required this.musicService,
    required this.library,
  });

  @override
  State<ImportPlaylistScreen> createState() => _ImportPlaylistScreenState();
}

class _ImportPlaylistScreenState extends State<ImportPlaylistScreen> {
  _ImportStep _step = _ImportStep.choose;

  final TextEditingController _linkCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _listCtrl = TextEditingController();

  bool _preferSoundCloud = true;
  int _selectedLinkSource = 0; // 0: SoundCloud, 1: YT Music, 2: Яндекс, 3: Spotify
  bool _isLoading = false;
  String _statusText = '';

  String get _linkHint => switch (_selectedLinkSource) {
        0 => 'https://soundcloud.com/.../sets/...',
        1 => 'https://youtube.com/playlist?list=...',
        2 => 'https://music.yandex.ru/.../playlists/...',
        _ => 'https://open.spotify.com/playlist/...',
      };

  @override
  void dispose() {
    _linkCtrl.dispose();
    _nameCtrl.dispose();
    _listCtrl.dispose();
    super.dispose();
  }

  Future<void> _importByLink() async {
    final raw = _linkCtrl.text.trim();
    if (raw.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _statusText = 'Загрузка плейлиста...';
    });

    try {
      final jsonPl = widget.library.tryParseAkoryyPlaylistJson(raw);
      if (jsonPl != null) {
        await widget.library.importPlaylist(
          name: jsonPl.name,
          tracks: jsonPl.tracks,
        );
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Импортировано ${jsonPl.tracks.length} треков')),
        );
        return;
      }

      List<dynamic> imported = [];
      String? detectedTitle;

      if (raw.contains('soundcloud.com')) {
        final res = await widget.musicService.importSoundCloudPlaylist(raw);
        imported = res.tracks;
        detectedTitle = res.title;
      } else if (raw.contains('youtube.com') || raw.contains('youtu.be')) {
        imported = await widget.musicService.importYouTubePlaylist(raw);
      } else if (raw.contains('music.yandex')) {
        final res = await widget.musicService.importYandexMusicPlaylist(
          raw,
          preferSoundCloud: _preferSoundCloud,
          onProgress: (done, total) {
            if (mounted) {
              setState(() => _statusText = 'Яндекс Музыка: $done / $total');
            }
          },
        );
        imported = res.tracks;
        detectedTitle = res.title;
      } else if (raw.contains('spotify.com')) {
        final res = await widget.musicService.importSpotifyPlaylist(
          raw,
          preferSoundCloud: _preferSoundCloud,
          onProgress: (done, total) {
            if (mounted) {
              setState(() => _statusText = 'Spotify: $done / $total');
            }
          },
        );
        imported = res.tracks;
        detectedTitle = res.title;
      }

      if (!mounted) return;
      if (imported.isEmpty) {
        setState(() {
          _isLoading = false;
          _statusText = 'Не удалось загрузить треки по этой ссылке';
        });
        return;
      }

      await widget.library.importPlaylist(
        name: detectedTitle ?? 'Импортированный плейлист',
        tracks: imported.cast(),
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Импортировано ${imported.length} треков')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusText = 'Ошибка загрузки';
        });
      }
    }
  }

  Future<void> _importByText() async {
    final raw = _listCtrl.text.trim();
    if (raw.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _statusText = 'Поиск треков...';
    });

    try {
      final lines = raw.split('\n');
      final imported = await widget.musicService.importFromTextLines(
        lines,
        preferSoundCloud: _preferSoundCloud,
        onProgress: (done, total) {
          if (mounted) {
            setState(() => _statusText = 'Поиск треков: $done / $total');
          }
        },
      );

      if (!mounted) return;
      if (imported.isEmpty) {
        setState(() {
          _isLoading = false;
          _statusText = 'Треки не найдены';
        });
        return;
      }

      final name = _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : 'Мой плейлист';

      await widget.library.importPlaylist(name: name, tracks: imported);

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Импортировано ${imported.length} треков')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusText = 'Ошибка импорта';
        });
      }
    }
  }

  void _goBack() {
    if (_isLoading) return;
    if (_step == _ImportStep.choose) {
      Navigator.pop(context);
    } else {
      setState(() {
        _statusText = '';
        _step = _ImportStep.choose;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AkoryyColors.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 38).clamp(0.0, double.infinity),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: switch (_step) {
                      _ImportStep.choose => _buildChooseStep(),
                      _ImportStep.byLink => _buildLinkStep(),
                      _ImportStep.byText => _buildTextStep(),
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildChooseStep() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          children: [
            Text(
              'Импорт',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'Выберите способ импорта',
              style: TextStyle(fontSize: 14, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Icon(
            Icons.swap_horiz_rounded,
            size: 84,
            color: AkoryyColors.border,
          ),
        ),
        Column(
          children: [
            _ImportModeCard(
              icon: Icons.link_rounded,
              title: 'Импорт плейлиста',
              subtitle: 'Вставьте ссылку на плейлист',
              onTap: () => setState(() => _step = _ImportStep.byLink),
            ),
            const SizedBox(height: 10),
            _ImportModeCard(
              icon: Icons.format_list_bulleted_rounded,
              title: 'Импорт списка',
              subtitle: 'Вставьте список треков в виде текста',
              onTap: () => setState(() => _step = _ImportStep.byText),
            ),
            const SizedBox(height: 14),
            _SecondaryPillButton(label: 'Назад', onTap: _goBack),
          ],
        ),
      ],
    );
  }

  Widget _buildLinkStep() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          children: [
            Text(
              'Импорт плейлиста',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'SoundCloud • YouTube • Яндекс Музыка • Spotify',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Icon(
            Icons.playlist_play_rounded,
            size: 88,
            color: AkoryyColors.border,
          ),
        ),
        Column(
          children: [
            if (_statusText.isNotEmpty) ...[
              Text(
                _statusText,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
            ],
            Container(
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: TextField(
                controller: _linkCtrl,
                decoration: InputDecoration(
                  hintText: _linkHint,
                  hintStyle: const TextStyle(color: AkoryyColors.textSecondary),
                  prefixIcon: const Icon(
                    Icons.link_rounded,
                    color: AkoryyColors.textSecondary,
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(
                      Icons.content_paste_rounded,
                      size: 18,
                      color: AkoryyColors.textSecondary,
                    ),
                    onPressed: () async {
                      final clip = await Clipboard.getData('text/plain');
                      if (clip?.text != null) {
                        _linkCtrl.text = clip!.text!;
                      }
                    },
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SourceToggle(
                      label: 'SoundCloud',
                      selected: _selectedLinkSource == 0,
                      onTap: () => setState(() {
                        _selectedLinkSource = 0;
                        _preferSoundCloud = true;
                      }),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _SourceToggle(
                      label: 'YT Music',
                      selected: _selectedLinkSource == 1,
                      onTap: () => setState(() {
                        _selectedLinkSource = 1;
                        _preferSoundCloud = false;
                      }),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _SourceToggle(
                      label: 'Яндекс',
                      selected: _selectedLinkSource == 2,
                      onTap: () => setState(() {
                        _selectedLinkSource = 2;
                        _preferSoundCloud = true;
                      }),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _SourceToggle(
                      label: 'Spotify',
                      selected: _selectedLinkSource == 3,
                      onTap: () => setState(() {
                        _selectedLinkSource = 3;
                        _preferSoundCloud = true;
                      }),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _PrimaryPillButton(
              label: 'Загрузить',
              isLoading: _isLoading,
              onTap: _importByLink,
            ),
            const SizedBox(height: 10),
            _SecondaryPillButton(label: 'Назад', onTap: _goBack),
          ],
        ),
      ],
    );
  }

  Widget _buildTextStep() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          children: [
            Text(
              'Импорт списка',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'Вставьте список треков в виде текста',
              style: TextStyle(fontSize: 14, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: AkoryyColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AkoryyColors.border),
            ),
            child: const Icon(
              Icons.queue_music_rounded,
              size: 38,
              color: AkoryyColors.textPrimary,
            ),
          ),
        ),
        Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  hintText: 'Мой плейлист',
                  hintStyle: TextStyle(color: AkoryyColors.textSecondary),
                  prefixIcon: Icon(
                    Icons.title_rounded,
                    color: AkoryyColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: TextField(
                controller: _listCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText:
                      'Вставьте список треков (каждый с новой строки)\nФормат: Исполнитель - Название',
                  hintStyle: TextStyle(
                    color: AkoryyColors.textSecondary,
                    fontSize: 13,
                  ),
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(bottom: 48),
                    child: Icon(
                      Icons.format_list_bulleted_rounded,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  border: InputBorder.none,
                  contentPadding:
                      EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SourceToggle(
                      label: 'SoundCloud',
                      selected: _preferSoundCloud,
                      onTap: () => setState(() => _preferSoundCloud = true),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _SourceToggle(
                      label: 'YT Music',
                      selected: !_preferSoundCloud,
                      onTap: () => setState(() => _preferSoundCloud = false),
                    ),
                  ),
                ],
              ),
            ),
            if (_statusText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                _statusText,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 12),
            _PrimaryPillButton(
              label: 'Подтвердить',
              isLoading: _isLoading,
              onTap: _importByText,
            ),
            const SizedBox(height: 10),
            _SecondaryPillButton(label: 'Назад', onTap: _goBack),
          ],
        ),
      ],
    );
  }
}

class _ImportModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ImportModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: AkoryyColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AkoryyColors.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceToggle extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SourceToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AkoryyColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? AkoryyColors.bg : AkoryyColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryPillButton extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onTap;

  const _PrimaryPillButton({
    required this.label,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: isLoading ? null : onTap,
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AkoryyColors.bg,
                ),
              )
            : Text(label, style: const TextStyle(fontSize: 15)),
      ),
    );
  }
}

class _SecondaryPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SecondaryPillButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: AkoryyColors.surface,
          side: const BorderSide(color: AkoryyColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: onTap,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
