import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../services/auth_service.dart';
import '../services/equalizer_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/role_badge.dart';

class PrivilegesScreen extends StatelessWidget {
  final AuthService auth;

  const PrivilegesScreen({super.key, required this.auth});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        auth,
        LocaleService.instance,
        EqualizerService.instance,
      ]),
      builder: (context, _) {
        final profile = auth.profile;
        final currentRole = profile?.effectiveRole ?? AppRole.listener;
        final eq = EqualizerService.instance;
        final tiers = <AppRole>[
          AppRole.listener,
          AppRole.vibe,
          AppRole.hifi,
          AppRole.legend,
          if (isAdmin(profile)) AppRole.admin,
        ];

        return Scaffold(
          backgroundColor: AkoryyColors.scaffoldBg,
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.compactMaxWidth,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                // Header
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
                            S.t('Привилегии и уровни', 'Privileges & Tiers'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AkoryyColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Current status card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: currentRole.accentTint.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          RoleBadge(
                            role: currentRole,
                            isBoost: profile?.isBoostActive == true,
                          ),
                          const Spacer(),
                          if (profile != null)
                            Text(
                              '${S.t('Уровень', 'Level')} ${profile.level} · ${profile.xp + eq.earnedBonusXp} XP',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        S.t(
                          'Ваш текущий статус: ${currentRole.label}',
                          'Your current tier: ${currentRole.label}',
                        ),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currentRole.tagline,
                        style: TextStyle(
                          fontSize: 13,
                          color: AkoryyColors.textSecondary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AkoryyColors.elevated,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: AkoryyColors.accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                S.t(
                                  'Выполняйте 3/3 ежедневных задания для бесплатного буста Vibe на 24ч или повышайте постоянный статус.',
                                  'Complete 3/3 daily quests for a free 24h Vibe boost, or upgrade your permanent tier.',
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AkoryyColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    S.t('Уровни и открываемые функции', 'Tiers & Unlocked Features'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),

                ...tiers.map((role) {
                  final unlocked = hasMinRole(profile, role);
                  final isCurrent = currentRole == role;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isCurrent
                            ? role.accentTint.withValues(alpha: 0.75)
                            : AkoryyColors.border,
                        width: isCurrent ? 1.4 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            RoleBadge(role: role),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                role.tagline,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: unlocked
                                    ? const Color(0xFF22C55E)
                                        .withValues(alpha: 0.16)
                                    : AkoryyColors.elevated,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                isCurrent
                                    ? S.t('Активен', 'Active')
                                    : (unlocked
                                        ? S.t('Открыт', 'Unlocked')
                                        : S.t('Закрыт', 'Locked')),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: unlocked
                                      ? const Color(0xFF22C55E)
                                      : AkoryyColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ...role.detailedPerks.map((perk) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: role.accentTint
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Icon(
                                    perk.icon,
                                    size: 16,
                                    color: role.accentTint,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        perk.title,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        perk.subtitle,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AkoryyColors.textSecondary,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                }),
              ],
              ),
            ),
          ),
        );
      },
    );
  }
}
