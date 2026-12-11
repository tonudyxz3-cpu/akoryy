import 'package:flutter/material.dart';
import '../../services/library_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class BlacklistScreen extends StatefulWidget {
  final LibraryService library;

  const BlacklistScreen({
    super.key,
    required this.library,
  });

  @override
  State<BlacklistScreen> createState() => _BlacklistScreenState();
}

class _BlacklistScreenState extends State<BlacklistScreen> {
  int _folderIndex = 0; // 0: Авторы, 1: Песни

  @override
  Widget build(BuildContext context) {
    final theme = ThemeService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.library,
        theme,
        LocaleService.instance,
      ]),
      builder: (context, _) {
        final artists = widget.library.blacklistedArtists;
        final tracks = widget.library.blacklistedTracks;

        return Scaffold(
          backgroundColor: AkoryyColors.scaffoldBg,
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.compactMaxWidth,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                // Pill header
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: Icon(
                          Icons.chevron_left_rounded,
                          color: AkoryyColors.textPrimary,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: Center(
                          child: Text(
                            S.t('Чёрный список', 'Blacklist'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AkoryyColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // 2 Folders selector: Авторы | Песни
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _folderIndex = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _folderIndex == 0
                                  ? AkoryyColors.accent
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.person_off_outlined,
                                  size: 16,
                                  color: _folderIndex == 0
                                      ? AkoryyColors.bg
                                      : AkoryyColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${S.t('Авторы', 'Artists')} (${artists.length})',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _folderIndex == 0
                                        ? AkoryyColors.bg
                                        : AkoryyColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _folderIndex = 1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _folderIndex == 1
                                  ? AkoryyColors.accent
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.music_off_outlined,
                                  size: 16,
                                  color: _folderIndex == 1
                                      ? AkoryyColors.bg
                                      : AkoryyColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${S.t('Песни', 'Songs')} (${tracks.length})',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _folderIndex == 1
                                        ? AkoryyColors.bg
                                        : AkoryyColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                if (_folderIndex == 0) ...[
                  if (artists.isEmpty)
                    _EmptyFolderCard(
                      icon: Icons.person_off_outlined,
                      text: S.t(
                        'В чёрном списке нет авторов',
                        'No blocked artists',
                      ),
                    )
                  else
                    ...artists.map(
                      (artist) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AkoryyColors.elevated,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.person_rounded,
                                size: 20,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                artist.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AkoryyColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () async {
                                await widget.library
                                    .undislikeArtist(artist.key);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        S.t(
                                          'Автор «${artist.name}» возвращён',
                                          'Artist "${artist.name}" restored',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                S.t('Вернуть', 'Restore'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AkoryyColors.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ] else ...[
                  if (tracks.isEmpty)
                    _EmptyFolderCard(
                      icon: Icons.music_off_outlined,
                      text: S.t(
                        'В чёрном списке нет песен',
                        'No blocked songs',
                      ),
                    )
                  else
                    ...tracks.map(
                      (track) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AkoryyColors.border),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: track.artworkUrl != null &&
                                      track.artworkUrl!.isNotEmpty
                                  ? Image.network(
                                      track.artworkUrl!,
                                      width: 42,
                                      height: 42,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          _trackFallback(),
                                    )
                                  : _trackFallback(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: AkoryyColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () async {
                                await widget.library.undislikeTrack(track);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        S.t(
                                          'Песня «${track.title}» возвращена',
                                          'Song "${track.title}" restored',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                S.t('Вернуть', 'Restore'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AkoryyColors.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _trackFallback() => Container(
        width: 42,
        height: 42,
        color: AkoryyColors.elevated,
        child: Icon(
          Icons.music_note_rounded,
          size: 20,
          color: AkoryyColors.textSecondary,
        ),
      );
}

class _EmptyFolderCard extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyFolderCard({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: AkoryyColors.textSecondary),
          const SizedBox(height: 10),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: AkoryyColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
