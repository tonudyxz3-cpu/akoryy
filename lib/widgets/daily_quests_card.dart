import 'package:flutter/material.dart';
import '../models/daily_quest.dart';
import '../screens/daily_quests_screen.dart';
import '../services/auth_service.dart';
import '../services/quest_service.dart';
import '../theme/akoryy_theme.dart';
import '../services/locale_service.dart';

class DailyQuestsCard extends StatelessWidget {
  final AuthService auth;
  final QuestService quests;
  final VoidCallback onOpenAuth;
  final ValueChanged<String> onOpenArtist;

  const DailyQuestsCard({
    super.key,
    required this.auth,
    required this.quests,
    required this.onOpenAuth,
    required this.onOpenArtist,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([auth, quests]),
      builder: (context, _) {
        final accent = Theme.of(context).colorScheme.primary;
        final profile = auth.profile;

        if (profile == null) {
          return InkWell(
            onTap: onOpenAuth,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AkoryyColors.elevated,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.local_fire_department_rounded,
                        color: accent, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.t('Ежедневные задания', 'Daily Quests'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          S.t('Войди, чтобы получать XP, монеты и буст Vibe на 24ч', 'Sign in to earn XP, coins & a 24h Vibe boost'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: AkoryyColors.textSecondary),
                ],
              ),
            ),
          );
        }

        final items = quests.quests;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AkoryyColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DailyQuestsScreen(
                        auth: auth,
                        quests: quests,
                      ),
                    ),
                  );
                },
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        S.t('Ежедневные задания', 'Daily Quests'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (profile.streakDays > 0)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AkoryyColors.elevated,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.local_fire_department_rounded,
                                size: 13, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 3),
                            Text(
                              '${profile.streakDays}${S.t('д', 'd')}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AkoryyColors.elevated,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${quests.completedCount}/${items.isEmpty ? 3 : items.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AkoryyColors.textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (quests.isLoading && items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (items.isEmpty)
                TextButton.icon(
                  onPressed: quests.loadDailyQuests,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(S.t('Загрузить задания', 'Load quests')),
                )
              else
                Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _QuestRow(
                        quest: items[i],
                        accent: accent,
                        isClaiming: quests.claimingId == items[i].id,
                        onTap: items[i].targetArtist != null
                            ? () => onOpenArtist(items[i].targetArtist!)
                            : null,
                        onClaim: () async {
                          final res = await quests.claimQuest(items[i].id);
                          if (res != null && context.mounted) {
                            final msg = res.boosted
                                ? '+${res.rewardXp} XP, +${res.rewardCoins} ${S.t('монет · Буст Vibe на 24ч!', 'coins · 24h Vibe boost!')}'
                                : '+${res.rewardXp} XP, +${res.rewardCoins} ${S.t('монет', 'coins')}';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _QuestRow extends StatelessWidget {
  final DailyQuest quest;
  final Color accent;
  final bool isClaiming;
  final VoidCallback? onTap;
  final VoidCallback onClaim;

  const _QuestRow({
    required this.quest,
    required this.accent,
    required this.isClaiming,
    this.onTap,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: quest.canClaim ? onClaim : onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AkoryyColors.bg,
          borderRadius: BorderRadius.circular(14),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AkoryyColors.elevated,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    quest.slotLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    quest.localizedTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (quest.isClaimed)
                  const Icon(Icons.check_circle_rounded,
                      size: 18, color: Color(0xFF22C55E))
                else if (quest.canClaim)
                  SizedBox(
                    height: 26,
                    child: FilledButton(
                      onPressed: isClaiming ? null : onClaim,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: Text(isClaiming ? '...' : S.t('Забрать', 'Claim')),
                    ),
                  )
                else if (onTap != null)
                  Icon(Icons.play_circle_outline_rounded,
                      size: 18, color: AkoryyColors.textSecondary),
              ],
            ),
            const SizedBox(height: 8),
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
                const SizedBox(width: 8),
                Text(
                  quest.progressLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '+${quest.rewardXp} XP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
