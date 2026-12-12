import 'package:flutter/material.dart';
import '../../services/app_settings_service.dart';
import '../../services/equalizer_service.dart';
import '../../services/library_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';
import '../equalizer_screen.dart';
import 'about_screen.dart';
import 'blacklist_screen.dart';
import 'customization_screen.dart';
import 'gestures_settings_screen.dart';
import 'mini_player_settings_screen.dart';
import 'player_settings_screen.dart';
import 'view_settings_screen.dart';
import 'yandex_music_settings_screen.dart';

class SettingsScreen extends StatelessWidget {
  final LibraryService library;

  const SettingsScreen({
    super.key,
    required this.library,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ThemeService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        library,
        theme,
        LocaleService.instance,
        EqualizerService.instance,
        AppSettingsService.instance,
      ]),
      builder: (context, _) {
        final blockedTotal = library.blacklistCount;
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
                            S.t('Настройки', 'Settings'),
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

                const SizedBox(height: 18),

                _SectionTitle(S.t('Интерфейс', 'Interface')),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.web_asset_rounded,
                  title: S.t('Вид', 'View'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ViewSettingsScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.grid_view_rounded,
                  title: S.t('Плеер', 'Player'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PlayerSettingsScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.view_agenda_outlined,
                  title: S.t('Мини плеер', 'Mini player'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MiniPlayerSettingsScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.touch_app_outlined,
                  title: S.t('Жесты', 'Gestures'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const GesturesSettingsScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.color_lens_outlined,
                  title: S.t('Кастомизация', 'Customization'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const CustomizationScreen(),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                _SectionTitle(S.t('Источники музыки', 'Music Sources')),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.music_note_rounded,
                  title: S.t('Яндекс Музыка', 'Yandex Music'),
                  trailingText: AppSettingsService.instance.isYandexMusicEnabled
                      ? S.t('Подключено', 'Connected')
                      : S.t('Не подключено', 'Not connected'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const YandexMusicSettingsScreen(),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                _SectionTitle(S.t('Звук и фильтры', 'Audio & Filters')),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.graphic_eq_rounded,
                  title: S.t('Эквалайзер', 'Equalizer'),
                  trailingText: EqualizerService.instance.activeLabel(
                    isEn: LocaleService.instance.isEn,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const EqualizerScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.block_rounded,
                  title: S.t('Чёрный список', 'Blacklist'),
                  trailingText: blockedTotal > 0 ? '$blockedTotal' : null,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BlacklistScreen(library: library),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                _SectionTitle(S.t('Прочее', 'Other')),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.language_rounded,
                  title: S.t('Язык / Language', 'Language / Язык'),
                  trailingText:
                      LocaleService.instance.isEn ? 'English' : 'Русский',
                  onTap: () => LocaleService.instance.toggle(),
                ),
                const SizedBox(height: 8),
                _SettingsRow(
                  icon: Icons.info_outline_rounded,
                  title: S.t('О приложении', 'About'),
                  trailingText: AppSettingsService.appVersion,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AboutScreen(),
                    ),
                  ),
                ),
              ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AkoryyColors.textSecondary,
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailingText;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.icon,
    required this.title,
    this.trailingText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AkoryyColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AkoryyColors.textPrimary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AkoryyColors.textPrimary,
                ),
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Text(
                trailingText!,
                style: TextStyle(
                  fontSize: 13,
                  color: AkoryyColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: AkoryyColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
