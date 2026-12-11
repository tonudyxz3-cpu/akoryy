import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../services/auth_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/music_service.dart';
import '../services/permissions.dart';
import '../theme/akoryy_theme.dart';

enum _ImportStep { choose, byLink, byText }

enum _ImportPlatform {
  yandex(
    shortLabel: 'Яндекс',
    hint: 'https://music.yandex.ru/.../playlists/...',
    badgeColor: Color(0xFFFFCC00),
    icon: Icons.music_note_rounded,
  ),
  youtubeMusic(
    shortLabel: 'YT Music',
    hint: 'https://music.youtube.com/playlist?list=...',
    badgeColor: Color(0xFFFF4E45),
    icon: Icons.play_circle_filled_rounded,
  ),
  spotify(
    shortLabel: 'Spotify',
    hint: 'https://open.spotify.com/playlist/...',
    badgeColor: Color(0xFF1DB954),
    icon: Icons.album_rounded,
  ),
  deezer(
    shortLabel: 'Deezer',
    hint: 'https://www.deezer.com/playlist/...',
    badgeColor: Color(0xFFA238FF),
    icon: Icons.equalizer_rounded,
  ),
  vkMusic(
    shortLabel: 'VK',
    hint: 'https://vk.com/music/playlist/...',
    badgeColor: Color(0xFF0077FF),
    icon: Icons.audiotrack_rounded,
  ),
  soundcloud(
    shortLabel: 'SoundCloud',
    hint: 'https://soundcloud.com/.../sets/...',
    badgeColor: Color(0xFFFF6B2B),
    icon: Icons.cloud_rounded,
  );

  final String shortLabel;
  final String hint;
  final Color badgeColor;
  final IconData icon;

  const _ImportPlatform({
    required this.shortLabel,
    required this.hint,
    required this.badgeColor,
    required this.icon,
  });
}

class ImportPlaylistScreen extends StatefulWidget {
  final AkoryyMusicService musicService;
  final LibraryService library;
  final AuthService? auth;

  const ImportPlaylistScreen({
    super.key,
    required this.musicService,
    required this.library,
    this.auth,
  });

  @override
  State<ImportPlaylistScreen> createState() => _ImportPlaylistScreenState();
}

class _ImportPlaylistScreenState extends State<ImportPlaylistScreen> {
  _ImportStep _step = _ImportStep.choose;

  final TextEditingController _linkCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _listCtrl = TextEditingController();

  _ImportPlatform _selectedLinkSource = _ImportPlatform.soundcloud;
  MusicSource _selectedTextSource = MusicSource.soundcloud;
  bool _isLoading = false;
  String _statusText = '';

  String get _linkHint => _selectedLinkSource.hint;

  _ImportPlatform? _detectSourceFromUrl(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('soundcloud.com')) return _ImportPlatform.soundcloud;
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return _ImportPlatform.youtubeMusic;
    }
    if (lower.contains('music.yandex') ||
        lower.contains('yandex.ru/music') ||
        lower.contains('ya.cc') ||
        lower.contains('clck.ru')) {
      return _ImportPlatform.yandex;
    }
    if (lower.contains('spotify.com')) return _ImportPlatform.spotify;
    if (lower.contains('deezer.com') ||
        lower.contains('deezer.page.link') ||
        lower.contains('dzr.page.link')) {
      return _ImportPlatform.deezer;
    }
    if (lower.contains('vk.com/music') ||
        lower.contains('vk.com/audio') ||
        lower.contains('vk.ru/music')) {
      return _ImportPlatform.vkMusic;
    }
    return null;
  }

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
      _statusText = S.t('Загрузка плейлиста...', 'Loading playlist...');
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
          SnackBar(
            content: Text(S.t('Импортировано ${jsonPl.tracks.length} треков',
                'Imported ${jsonPl.tracks.length} tracks')),
          ),
        );
        return;
      }

      List<TrackItem> imported = [];
      String? detectedTitle;
      String? errorMessage;

      final source = _detectSourceFromUrl(raw) ?? _selectedLinkSource;
      if (source != _selectedLinkSource) {
        setState(() => _selectedLinkSource = source);
      }

      switch (source) {
        case _ImportPlatform.soundcloud:
          final res = await widget.musicService.importSoundCloudPlaylist(raw);
          imported = res.tracks;
          detectedTitle = res.title;
          errorMessage = res.error;
        case _ImportPlatform.youtubeMusic:
          imported = await widget.musicService.importYouTubePlaylist(raw);
        case _ImportPlatform.yandex:
          final res = await widget.musicService.importYandexMusicPlaylist(
            raw,
            preferSoundCloud: true,
            onProgress: (done, total) {
              if (mounted) {
                setState(() => _statusText =
                    '${S.t('Яндекс Музыка', 'Yandex Music')}: $done / $total');
              }
            },
          );
          imported = res.tracks;
          detectedTitle = res.title;
          errorMessage = res.error;
        case _ImportPlatform.spotify:
          final res = await widget.musicService.importSpotifyPlaylist(
            raw,
            preferSoundCloud: true,
            onProgress: (done, total) {
              if (mounted) {
                setState(() => _statusText = 'Spotify: $done / $total');
              }
            },
          );
          imported = res.tracks;
          detectedTitle = res.title;
          errorMessage = res.error;
        case _ImportPlatform.deezer:
          final res = await widget.musicService.importDeezerPlaylist(
            raw,
            onProgress: (done, total) {
              if (mounted) {
                setState(() => _statusText = 'Deezer: $done / $total');
              }
            },
          );
          imported = res.tracks;
          detectedTitle = res.title;
          errorMessage = res.error;
        case _ImportPlatform.vkMusic:
          final res = await widget.musicService.importVkMusicPlaylist(
            raw,
            onProgress: (done, total) {
              if (mounted) {
                setState(() => _statusText = 'VK Музыка: $done / $total');
              }
            },
          );
          imported = res.tracks;
          detectedTitle = res.title;
          errorMessage = res.error;
      }

      if (!mounted) return;
      if (imported.isEmpty) {
        setState(() {
          _isLoading = false;
          _statusText = errorMessage ??
              S.t('Не удалось загрузить треки по этой ссылке',
                  'Could not load tracks from this link');
        });
        return;
      }

      final batchLimit = importBatchLimitFor(widget.auth?.profile);
      final wasTrimmed = batchLimit != null && imported.length > batchLimit;
      final finalTracks =
          wasTrimmed ? imported.take(batchLimit).toList() : imported;

      await widget.library.importPlaylist(
        name: detectedTitle ??
            S.t('Импортированный плейлист', 'Imported playlist'),
        tracks: finalTracks,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasTrimmed
                ? S.t(
                    'Импортировано ${finalTracks.length} треков (лимит Listener: $batchLimit, Vibe снимает лимит)',
                    'Imported ${finalTracks.length} tracks (Listener limit: $batchLimit, upgrade to Vibe for unlimited)',
                  )
                : S.t('Импортировано ${finalTracks.length} треков',
                    'Imported ${finalTracks.length} tracks'),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusText = S.t('Ошибка загрузки', 'Loading error');
        });
      }
    }
  }

  Future<void> _importByText() async {
    final raw = _listCtrl.text.trim();
    if (raw.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _statusText = S.t('Поиск треков...', 'Searching tracks...');
    });

    try {
      final batchLimit = importBatchLimitFor(widget.auth?.profile);
      var lines = raw
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final wasTrimmed = batchLimit != null && lines.length > batchLimit;
      if (wasTrimmed) {
        lines = lines.take(batchLimit).toList();
      }

      final imported = await widget.musicService.importFromTextLines(
        lines,
        preferredSource: _selectedTextSource,
        onProgress: (done, total) {
          if (mounted) {
            setState(() => _statusText =
                '${_selectedTextSource.shortLabel}: $done / $total');
          }
        },
      );

      if (!mounted) return;
      if (imported.isEmpty) {
        setState(() {
          _isLoading = false;
          _statusText = S.t('Треки не найдены', 'No tracks found');
        });
        return;
      }

      final name = _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : S.t('Мой плейлист', 'My playlist');

      await widget.library.importPlaylist(name: name, tracks: imported);

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasTrimmed
                ? S.t(
                    'Импортировано ${imported.length} треков (лимит Listener: $batchLimit)',
                    'Imported ${imported.length} tracks (Listener limit: $batchLimit)',
                  )
                : S.t('Импортировано ${imported.length} треков',
                    'Imported ${imported.length} tracks'),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusText = S.t('Ошибка импорта', 'Import error');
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
      backgroundColor: AkoryyColors.scaffoldBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (constraints.maxHeight - 38).clamp(0.0, double.infinity),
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
        Column(
          children: [
            Text(
              S.t('Импорт', 'Import'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              S.t('Поддерживается импорт со всех 6 площадок',
                  'Supports importing from all 6 platforms'),
              style: TextStyle(fontSize: 14, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _ImportPlatform.values.map((src) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(src.icon, size: 15, color: src.badgeColor),
                    const SizedBox(width: 6),
                    Text(
                      src.shortLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        Column(
          children: [
            _ImportModeCard(
              icon: Icons.link_rounded,
              title: S.t('Импорт плейлиста', 'Import playlist'),
              subtitle: S.t('Вставьте ссылку с любой из 6 площадок',
                  'Paste a playlist link from any of the 6 platforms'),
              onTap: () => setState(() => _step = _ImportStep.byLink),
            ),
            const SizedBox(height: 10),
            _ImportModeCard(
              icon: Icons.format_list_bulleted_rounded,
              title: S.t('Импорт списка', 'Import list'),
              subtitle: S.t('Вставьте список треков и выберите площадку поиска',
                  'Paste a track list and choose target platform'),
              onTap: () => setState(() => _step = _ImportStep.byText),
            ),
            const SizedBox(height: 14),
            _SecondaryPillButton(label: S.t('Назад', 'Back'), onTap: _goBack),
          ],
        ),
      ],
    );
  }

  Widget _buildLinkStep() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          children: [
            Text(
              S.t('Импорт плейлиста', 'Import playlist'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Яндекс • YT Music • Spotify • Deezer • VK • SoundCloud',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Icon(
            _selectedLinkSource.icon,
            size: 72,
            color: _selectedLinkSource.badgeColor.withValues(alpha: 0.85),
          ),
        ),
        Column(
          children: [
            if (_statusText.isNotEmpty) ...[
              Text(
                _statusText,
                textAlign: TextAlign.center,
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
                onChanged: (val) {
                  final detected = _detectSourceFromUrl(val);
                  if (detected != null && detected != _selectedLinkSource) {
                    setState(() => _selectedLinkSource = detected);
                  }
                },
                decoration: InputDecoration(
                  hintText: _linkHint,
                  hintStyle: TextStyle(color: AkoryyColors.textSecondary),
                  prefixIcon: Icon(
                    Icons.link_rounded,
                    color: AkoryyColors.textSecondary,
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      Icons.content_paste_rounded,
                      size: 18,
                      color: AkoryyColors.textSecondary,
                    ),
                    onPressed: () async {
                      final clip = await Clipboard.getData('text/plain');
                      if (clip?.text != null) {
                        _linkCtrl.text = clip!.text!;
                        final detected = _detectSourceFromUrl(clip.text!);
                        if (detected != null) {
                          setState(() => _selectedLinkSource = detected);
                        }
                      }
                    },
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _ImportPlatformPickerGrid(
              selected: _selectedLinkSource,
              onSelected: (src) => setState(() => _selectedLinkSource = src),
            ),
            const SizedBox(height: 14),
            _PrimaryPillButton(
              label: S.t('Загрузить', 'Load'),
              isLoading: _isLoading,
              onTap: _importByLink,
            ),
            const SizedBox(height: 10),
            _SecondaryPillButton(label: S.t('Назад', 'Back'), onTap: _goBack),
          ],
        ),
      ],
    );
  }

  Widget _buildTextStep() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          children: [
            Text(
              S.t('Импорт списка', 'Import list'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              S.t('Вставьте список треков и выберите площадку поиска',
                  'Paste a track list and choose preferred platform'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: AkoryyColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 14),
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
                decoration: InputDecoration(
                  hintText: S.t('Мой плейлист', 'My playlist'),
                  hintStyle: TextStyle(color: AkoryyColors.textSecondary),
                  prefixIcon: Icon(
                    Icons.title_rounded,
                    color: AkoryyColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: S.t(
                      'Вставьте список треков (каждый с новой строки)\nФормат: Исполнитель - Название',
                      'Paste track list (one per line)\nFormat: Artist - Title'),
                  hintStyle: TextStyle(
                    color: AkoryyColors.textSecondary,
                    fontSize: 13,
                  ),
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(bottom: 64),
                    child: Icon(
                      Icons.format_list_bulleted_rounded,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  S.t('Приоритетная площадка поиска', 'Preferred search source'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
            ),
            _PlatformPickerGrid(
              selected: _selectedTextSource,
              onSelected: (src) => setState(() => _selectedTextSource = src),
            ),
            if (_statusText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                _statusText,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 14),
            _PrimaryPillButton(
              label: S.t('Подтвердить', 'Confirm'),
              isLoading: _isLoading,
              onTap: _importByText,
            ),
            const SizedBox(height: 10),
            _SecondaryPillButton(label: S.t('Назад', 'Back'), onTap: _goBack),
          ],
        ),
      ],
    );
  }
}

class _ImportPlatformPickerGrid extends StatelessWidget {
  final _ImportPlatform selected;
  final ValueChanged<_ImportPlatform> onSelected;

  const _ImportPlatformPickerGrid({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AkoryyColors.accent;
    final onAccent =
        accent.computeLuminance() > 0.45 ? const Color(0xFF09090B) : Colors.white;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: _ImportPlatform.values.map((src) {
          final isSel = src == selected;
          return GestureDetector(
            onTap: () => onSelected(src),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: isSel ? accent : AkoryyColors.elevated,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: isSel ? accent : AkoryyColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    src.icon,
                    size: 14,
                    color: isSel ? onAccent : src.badgeColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    src.shortLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSel ? onAccent : AkoryyColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlatformPickerGrid extends StatelessWidget {
  final MusicSource selected;
  final ValueChanged<MusicSource> onSelected;

  const _PlatformPickerGrid({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AkoryyColors.accent;
    final onAccent =
        accent.computeLuminance() > 0.45 ? const Color(0xFF09090B) : Colors.white;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: MusicSource.values.map((src) {
          final isSel = src == selected;
          return GestureDetector(
            onTap: () => onSelected(src),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: isSel ? accent : AkoryyColors.elevated,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: isSel ? accent : AkoryyColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    src.icon,
                    size: 14,
                    color: isSel ? onAccent : src.badgeColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    src.shortLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSel ? onAccent : AkoryyColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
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
                    style: TextStyle(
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
            ? SizedBox(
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
          side: BorderSide(color: AkoryyColors.border),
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
