import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/daily_quest.dart';
import '../services/auth_service.dart';
import '../services/equalizer_service.dart';
import '../services/locale_service.dart';
import '../services/quest_service.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';

class DailyQuestsScreen extends StatelessWidget {
  final AuthService auth;
  final QuestService quests;

  const DailyQuestsScreen({
    super.key,
    required this.auth,
    required this.quests,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([
        auth,
        quests,
        theme,
        LocaleService.instance,
        EqualizerService.instance,
      ]),
      builder: (context, _) {
        final profile = auth.profile;
        final items = quests.quests;
        final total = items.isEmpty ? 3 : items.length;
        final completed = quests.completedCount;
        final eq = EqualizerService.instance;
        final isEn = LocaleService.instance.isEn;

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
                            S.t('Ежедневные задания', 'Daily Quests'),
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

                // Summary card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              S.t(
                                'Выполнено $completed из $total',
                                'Completed $completed of $total',
                              ),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              S.t(
                                'Выполни все 3 задания за день и получи буст Vibe на 24 часа.',
                                'Complete all 3 daily quests to unlock a 24h Vibe boost.',
                              ),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AkoryyColors.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (profile != null) ...[
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AkoryyColors.elevated,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                size: 20,
                                color: Color(0xFFF59E0B),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${profile.streakDays}${S.t('д', 'd')}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AkoryyColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                if (items.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Center(
                      child: TextButton.icon(
                        onPressed:
                            quests.isLoading ? null : quests.loadDailyQuests,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(S.t('Загрузить задания', 'Load quests')),
                      ),
                    ),
                  )
                else
                  ...items.map((q) {
                    final isClaiming = quests.claimingId == q.id;
                    return _FullQuestCard(
                      quest: q,
                      accent: accent,
                      isClaiming: isClaiming,
                      onClaim: () async {
                        final res = await quests.claimQuest(q.id);
                        if (res == null || !context.mounted) return;
                        final msg = res.boosted
                            ? '+${res.rewardXp} XP, +${res.rewardCoins} ${S.t('монет · Буст Vibe на 24ч!', 'coins · 24h Vibe boost!')}'
                            : '+${res.rewardXp} XP, +${res.rewardCoins} ${S.t('монет', 'coins')}';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(msg)),
                        );
                      },
                    );
                  }),

                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        S.t('Достижения эквалайзера', 'Equalizer Achievements'),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AkoryyColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${eq.unlockedAchievementsCount}/${eq.achievements.length}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
                ...eq.achievements.map((a) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: a.canClaim
                            ? accent.withValues(alpha: 0.7)
                            : AkoryyColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AkoryyColors.elevated,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            a.isClaimed
                                ? Icons.verified_rounded
                                : Icons.graphic_eq_rounded,
                            size: 20,
                            color: a.isClaimed
                                ? const Color(0xFF22C55E)
                                : (a.isUnlocked
                                    ? accent
                                    : AkoryyColors.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEn ? a.titleEn : a.titleRu,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${isEn ? a.descEn : a.descRu} (${a.progress}/${a.target})',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (a.canClaim)
                          FilledButton(
                            onPressed: () async {
                              final claimed = await eq.claimAchievement(a.id);
                              if (claimed != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '+${claimed.rewardXp} XP, +${claimed.rewardCoins} ${S.t('монет', 'coins')}',
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Text(S.t('Забрать', 'Claim')),
                          )
                        else
                          Text(
                            a.isClaimed
                                ? S.t('Получено', 'Claimed')
                                : '+${a.rewardXp} XP',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: a.isClaimed
                                  ? const Color(0xFF22C55E)
                                  : AkoryyColors.textSecondary,
                            ),
                          ),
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

class _FullQuestCard extends StatelessWidget {
  final DailyQuest quest;
  final Color accent;
  final bool isClaiming;
  final VoidCallback onClaim;

  const _FullQuestCard({
    required this.quest,
    required this.accent,
    required this.isClaiming,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final hasArtist =
        quest.targetArtist != null && quest.targetArtist!.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: quest.canClaim
              ? accent.withValues(alpha: 0.7)
              : AkoryyColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AkoryyColors.elevated,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  quest.slotLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '+${quest.rewardXp} XP · +${quest.rewardCoins} ${S.t('монет', 'coins')}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Full, non-truncated quest description
          Text(
            quest.localizedTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AkoryyColors.textPrimary,
              height: 1.3,
            ),
          ),
          if (hasArtist) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: quest.targetArtist!));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    duration: const Duration(milliseconds: 1200),
                    content: Text(
                      S.t(
                        'Исполнитель «${quest.targetArtist}» скопирован для поиска',
                        'Artist "${quest.targetArtist}" copied for search',
                      ),
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AkoryyColors.elevated,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.person_rounded,
                      size: 15,
                      color: AkoryyColors.textPrimary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        quest.targetArtist!,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AkoryyColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.copy_rounded,
                      size: 13,
                      color: AkoryyColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: quest.fraction,
                    minHeight: 5,
                    backgroundColor: AkoryyColors.elevated,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      quest.isCompleted ? const Color(0xFF22C55E) : accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                quest.progressLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AkoryyColors.textSecondary,
                ),
              ),
            ],
          ),
          if (quest.isClaimed || quest.canClaim) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: quest.isClaimed
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: Color(0xFF22C55E),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          S.t('Награда получена', 'Claimed'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF22C55E),
                          ),
                        ),
                      ],
                    )
                  : FilledButton(
                      onPressed: isClaiming ? null : onClaim,
                      child: Text(
                        isClaiming
                            ? '...'
                            : S.t('Забрать награду', 'Claim reward'),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
