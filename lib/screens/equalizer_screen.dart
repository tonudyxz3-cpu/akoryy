import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../services/auth_service.dart';
import '../services/equalizer_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';

class EqualizerScreen extends StatelessWidget {
  final AuthService? auth;

  const EqualizerScreen({super.key, this.auth});

  Future<void> _showSavePresetDialog(BuildContext context) async {
    final eq = EqualizerService.instance;
    final limit = customEqPresetLimitFor(auth?.profile);
    if (limit != null && eq.customPresets.length >= limit) {
      final allowed = await requireRole(
        context,
        user: auth?.profile,
        requiredRole: AppRole.hifi,
        featureName: S.t(
          'Безлимитные пресеты эквалайзера (лимит $limit)',
          'Unlimited custom EQ presets (limit $limit)',
        ),
      );
      if (!allowed || !context.mounted) return;
    }

    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AkoryyColors.solidSurface,
        title: Text(S.t('Сохранить пресет', 'Save preset')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 24,
          decoration: InputDecoration(
            hintText: S.t('Например: В машину / Ночь', 'e.g. Car Bass / Chill'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: Text(S.t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, ctrl.text),
            child: Text(S.t('Сохранить', 'Save')),
          ),
        ],
      ),
    );

    if (name != null && name.trim().isNotEmpty) {
      await eq.saveCustomPreset(name);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              S.t('Пресет «${name.trim()}» сохранён', 'Preset "${name.trim()}" saved'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eq = EqualizerService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([eq, LocaleService.instance]),
      builder: (context, _) {
        final accent = AkoryyColors.accent;
        final onAccent = accent.computeLuminance() > 0.45
            ? const Color(0xFF09090B)
            : Colors.white;
        final isEn = LocaleService.instance.isEn;
        final gains = eq.gainsDb;
        final freqs = eq.freqsHz;
        final achievements = eq.achievements;

        return Scaffold(
          backgroundColor: AkoryyColors.scaffoldBg,
          appBar: AppBar(
            backgroundColor: AkoryyColors.scaffoldBg,
            title: Text(S.t('Эквалайзер', 'Equalizer')),
            actions: [
              TextButton(
                onPressed: eq.reset,
                child: Text(
                  S.t('Сброс', 'Reset'),
                  style: TextStyle(
                    color: AkoryyColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: ResponsiveCenter(
            maxWidth: DesktopLayout.compactMaxWidth,
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
              // 1. Master Switch Card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: eq.enabled
                            ? accent.withValues(alpha: 0.16)
                            : AkoryyColors.elevated,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        size: 20,
                        color: eq.enabled
                            ? accent
                            : AkoryyColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            S.t('Эквалайзер', 'Equalizer'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            eq.enabled
                                ? (eq.isAttached
                                    ? S.t(
                                        'Активен • ${gains.length} полос DSP',
                                        'Active • ${gains.length}-band DSP',
                                      )
                                    : S.t(
                                        'Активен • применится к аудиопотоку',
                                        'Active • applies to audio stream',
                                      ))
                                : S.t('Отключён', 'Disabled'),
                            style: TextStyle(
                              fontSize: 12,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: eq.enabled,
                      activeThumbColor: onAccent,
                      activeTrackColor: accent,
                      inactiveThumbColor: AkoryyColors.textSecondary,
                      inactiveTrackColor: AkoryyColors.elevated,
                      onChanged: eq.setEnabled,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // 2. Built-in Presets
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    S.t('Пресеты', 'Presets'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _showSavePresetDialog(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AkoryyColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AkoryyColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 15, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            S.t('Сохранить свой', 'Save custom'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: EqualizerService.presets.map((preset) {
                  final selected = eq.enabled && eq.presetId == preset.id;
                  return GestureDetector(
                    onTap: () => eq.selectPreset(preset),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? accent : AkoryyColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? accent : AkoryyColors.border,
                        ),
                      ),
                      child: Text(
                        isEn ? preset.nameEn : preset.nameRu,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? onAccent
                              : AkoryyColors.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              if (eq.customPresets.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  S.t('Мои пресеты', 'My presets'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: eq.customPresets.map((preset) {
                    final selected = eq.enabled && eq.presetId == preset.id;
                    return GestureDetector(
                      onTap: () => eq.selectPreset(preset),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
                        decoration: BoxDecoration(
                          color: selected ? accent : AkoryyColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? accent : AkoryyColors.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              preset.nameRu,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? onAccent
                                    : AkoryyColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => eq.deleteCustomPreset(preset.id),
                              child: Icon(
                                Icons.close_rounded,
                                size: 15,
                                color: selected
                                    ? onAccent.withValues(alpha: 0.75)
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 20),

              // 3. 5-Band Vertical Sliders
              Container(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '+${eq.maxDb.round()} dB',
                          style: TextStyle(
                            fontSize: 11,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        Text(
                          '0 dB',
                          style: TextStyle(
                            fontSize: 11,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${eq.minDb.round()} dB',
                          style: TextStyle(
                            fontSize: 11,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 210,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(gains.length, (i) {
                          final val = gains[i];
                          final freq = i < freqs.length ? freqs[i] : 0;
                          return Expanded(
                            child: Column(
                              children: [
                                Text(
                                  '${val >= 0 ? '+' : ''}${val.toStringAsFixed(1)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: eq.enabled
                                        ? AkoryyColors.textPrimary
                                        : AkoryyColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Expanded(
                                  child: RotatedBox(
                                    quarterTurns: 3,
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 7,
                                        ),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                          overlayRadius: 14,
                                        ),
                                        activeTrackColor: eq.enabled
                                            ? accent
                                            : AkoryyColors.textSecondary,
                                        inactiveTrackColor:
                                            AkoryyColors.elevated,
                                        thumbColor: eq.enabled
                                            ? accent
                                            : AkoryyColors.textSecondary,
                                      ),
                                      child: Slider(
                                        value: val.clamp(eq.minDb, eq.maxDb),
                                        min: eq.minDb,
                                        max: eq.maxDb,
                                        onChanged: (v) => eq.setBandGain(i, v),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  eq.formatFreq(freq),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: AkoryyColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 4. Bass Boost Card
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          S.t('Усиление баса (Bass Boost)', 'Bass Boost'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${(eq.bassBoost * 100).round()}%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                        activeTrackColor: eq.enabled
                            ? accent
                            : AkoryyColors.textSecondary,
                        inactiveTrackColor: AkoryyColors.elevated,
                        thumbColor: eq.enabled
                            ? accent
                            : AkoryyColors.textSecondary,
                      ),
                      child: Slider(
                        value: eq.bassBoost,
                        min: 0.0,
                        max: 1.0,
                        onChanged: eq.setBassBoost,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 5. Gamification: Equalizer Achievements
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    S.t('Награды за эквалайзер', 'Equalizer Rewards'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  Text(
                    '${eq.unlockedAchievementsCount}/${achievements.length}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...achievements.map((a) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: a.canClaim
                          ? accent.withValues(alpha: 0.7)
                          : AkoryyColors.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            a.isClaimed
                                ? Icons.verified_rounded
                                : (a.isUnlocked
                                    ? Icons.emoji_events_rounded
                                    : Icons.lock_outline_rounded),
                            size: 20,
                            color: a.isClaimed
                                ? const Color(0xFF22C55E)
                                : (a.isUnlocked
                                    ? accent
                                    : AkoryyColors.textSecondary),
                          ),
                          const SizedBox(width: 10),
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
                                  isEn ? a.descEn : a.descRu,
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
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () async {
                                final claimed = await eq.claimAchievement(a.id);
                                if (claimed != null && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '+${claimed.rewardXp} XP · +${claimed.rewardCoins} ${S.t('монет', 'coins')}',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                S.t('Забрать', 'Claim'),
                                style: const TextStyle(fontSize: 12),
                              ),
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
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: a.fraction,
                                minHeight: 4,
                                backgroundColor: AkoryyColors.elevated,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  a.isUnlocked
                                      ? const Color(0xFF22C55E)
                                      : accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${a.progress}/${a.target}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
            ),
          ),
        );
      },
    );
  }
}
