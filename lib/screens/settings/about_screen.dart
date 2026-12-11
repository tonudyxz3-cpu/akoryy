import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/app_settings_service.dart';
import '../../services/equalizer_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmReset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(S.t('Сбросить настройки?', 'Reset settings?')),
        content: Text(
          S.t(
            'Все настройки вида, плеера, мини-плеера, жестов и эквалайзера вернутся к стандартным.',
            'All appearance, player, mini player, gesture, and equalizer settings will return to defaults.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(S.t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(S.t('Сбросить', 'Reset')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await AppSettingsService.instance.resetAll();
      await EqualizerService.instance.reset();
      await EqualizerService.instance.setEnabled(false);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(S.t('Настройки сброшены', 'Settings reset')),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([theme, LocaleService.instance]),
      builder: (context, _) {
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
                            S.t('О приложении', 'About'),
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

                const SizedBox(height: 24),

                // App Brand Logo
                Column(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AkoryyColors.accent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.headphones_rounded,
                        size: 36,
                        color: AkoryyColors.bg,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'akoryy',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: AkoryyColors.textPrimary,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                // Version Card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 22,
                        color: AkoryyColors.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          S.t('Версия', 'Version'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AkoryyColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        AppSettingsService.appVersion,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w300,
                          letterSpacing: 3,
                          color: AkoryyColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Invites card
                Container(
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: _AboutRow(
                    icon: Icons.person_add_alt_1_outlined,
                    title: S.t('Пригласить друзей', 'Invite friends'),
                    isExternal: false,
                    onTap: () {
                      Clipboard.setData(
                        const ClipboardData(text: 'https://t.me/akoryy_bot'),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            S.t('Ссылка-приглашение скопирована',
                                'Invite link copied'),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 14),

                // Links group
                Container(
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    children: [
                      _AboutRow(
                        icon: Icons.send_outlined,
                        title: S.t('Канал в Telegram', 'Telegram channel'),
                        onTap: () => _openUrl('https://t.me/akoryy_bot'),
                      ),
                      _AboutRow(
                        icon: Icons.chat_bubble_outline_rounded,
                        title: S.t('Поддержка', 'Support'),
                        onTap: () => _openUrl('https://t.me/akoryy_bot'),
                      ),
                      _AboutRow(
                        icon: Icons.shield_outlined,
                        title: S.t('Конфиденциальность', 'Privacy'),
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                S.t(
                                  'akoryy хранит настройки локально и синхронизирует профиль через Supabase',
                                  'akoryy stores preferences locally and syncs profile via Supabase',
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Reset settings button
                GestureDetector(
                  onTap: () => _confirmReset(context),
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Center(
                      child: Text(
                        S.t('Сбросить настройки', 'Reset settings'),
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
            ),
          ),
        );
      },
    );
  }
}

class _AboutRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isExternal;
  final VoidCallback onTap;

  const _AboutRow({
    required this.icon,
    required this.title,
    this.isExternal = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 21, color: AkoryyColors.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AkoryyColors.textPrimary,
                ),
              ),
            ),
            Icon(
              isExternal
                  ? Icons.north_east_rounded
                  : Icons.chevron_right_rounded,
              size: 19,
              color: AkoryyColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
