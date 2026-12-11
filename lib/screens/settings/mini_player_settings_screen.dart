import 'package:flutter/material.dart';
import '../../services/app_settings_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class MiniPlayerSettingsScreen extends StatelessWidget {
  const MiniPlayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([cfg, theme, LocaleService.instance]),
      builder: (context, _) {
        final radius = cfg.miniCornerRadius.clamp(4.0, 32.0);
        final squareCoverRadius = (radius * 0.42).clamp(4.0, 14.0);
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
                            S.t('Мини плеер', 'Mini player'),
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

                // Live Preview (accurately reflects style, bg, cover shape, radius & progress)
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Builder(
                    builder: (context) {
                      final st = cfg.miniPlayerStyle;
                      final isStandard = st == MiniPlayerStyle.standard;
                      final isMinimal = st == MiniPlayerStyle.minimal;
                      final isDeck = st == MiniPlayerStyle.deck;
                      final isGlass = cfg.miniPlayerBg == MiniPlayerBg.glass;
                      final isCoverBg =
                          cfg.miniPlayerBg == MiniPlayerBg.coverColor;

                      final double previewMargin = switch (st) {
                        MiniPlayerStyle.capsule => 10.0,
                        MiniPlayerStyle.standard => 0.0,
                        MiniPlayerStyle.minimal => 22.0,
                        MiniPlayerStyle.deck => 8.0,
                      };
                      final double coverSize = isMinimal
                          ? 28.0
                          : (isDeck ? 40.0 : 34.0);

                      return Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: previewMargin),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (isDeck)
                              Positioned(
                                top: -5,
                                left: 12,
                                right: 12,
                                height: 14,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AkoryyColors.elevated
                                        .withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(
                                          (radius - 4).clamp(4.0, 24.0)),
                                    ),
                                    border: Border.all(
                                      color: AkoryyColors.border,
                                      width: 0.8,
                                    ),
                                  ),
                                ),
                              ),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              decoration: BoxDecoration(
                                color: isGlass
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : (isCoverBg ? null : AkoryyColors.elevated),
                                gradient: isCoverBg
                                    ? LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          AkoryyColors.accent
                                              .withValues(alpha: 0.34),
                                          const Color(0xFF1A1A26),
                                        ],
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(radius),
                                border: Border.all(
                                  color: isGlass
                                      ? const Color(0x44FFFFFF)
                                      : isDeck
                                          ? AkoryyColors.accent
                                              .withValues(alpha: 0.5)
                                          : AkoryyColors.border,
                                  width: isDeck ? 1.2 : 0.9,
                                ),
                                boxShadow: isDeck
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x66000000),
                                          blurRadius: 16,
                                          offset: Offset(0, 6),
                                        ),
                                      ]
                                    : null,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isMinimal ? 9 : 12,
                                      vertical: isMinimal
                                          ? 6
                                          : (isDeck ? 11 : 9),
                                    ),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 200),
                                          width: coverSize,
                                          height: coverSize,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                AkoryyColors.accent
                                                    .withValues(alpha: 0.55),
                                                AkoryyColors.textSecondary
                                                    .withValues(alpha: 0.35),
                                              ],
                                            ),
                                            shape: cfg.miniCoverCircle
                                                ? BoxShape.circle
                                                : BoxShape.rectangle,
                                            borderRadius: cfg.miniCoverCircle
                                                ? null
                                                : BorderRadius.circular(
                                                    squareCoverRadius),
                                            border: cfg.miniProgressStyle ==
                                                    MiniProgressStyle.coverRing
                                                ? Border.all(
                                                    color: AkoryyColors.accent,
                                                    width: 2)
                                                : null,
                                          ),
                                          child: Icon(
                                            Icons.music_note_rounded,
                                            size: coverSize * 0.45,
                                            color: Colors.white
                                                .withValues(alpha: 0.85),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                height: isMinimal ? 5.5 : 6,
                                                width: isMinimal ? 78 : 96,
                                                decoration: BoxDecoration(
                                                  color: AkoryyColors.textPrimary
                                                      .withValues(alpha: 0.85),
                                                  borderRadius:
                                                      BorderRadius.circular(3),
                                                ),
                                              ),
                                              if (!isMinimal) ...[
                                                const SizedBox(height: 5),
                                                Container(
                                                  height: 5,
                                                  width: 58,
                                                  decoration: BoxDecoration(
                                                    color: AkoryyColors
                                                        .textSecondary
                                                        .withValues(alpha: 0.55),
                                                    borderRadius:
                                                        BorderRadius.circular(3),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (isStandard) ...[
                                          Icon(
                                            Icons.skip_previous_rounded,
                                            color: AkoryyColors.textSecondary,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 4),
                                        ],
                                        Icon(
                                          Icons.play_arrow_rounded,
                                          color: AkoryyColors.textPrimary,
                                          size: isMinimal ? 20 : 22,
                                        ),
                                        if (!isMinimal) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.skip_next_rounded,
                                            color: AkoryyColors.textSecondary,
                                            size: 18,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (cfg.miniProgressStyle ==
                                      MiniProgressStyle.bottomLine)
                                    LinearProgressIndicator(
                                      value: 0.45,
                                      minHeight: 2.5,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.14),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AkoryyColors.accent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 18),

                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    S.t('Стиль', 'Style'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    children: [
                      for (final st in MiniPlayerStyle.values)
                        InkWell(
                          onTap: () =>
                              cfg.update(() => cfg.miniPlayerStyle = st),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    switch (st) {
                                      MiniPlayerStyle.capsule =>
                                        S.t('Капсула', 'Capsule'),
                                      MiniPlayerStyle.standard =>
                                        S.t('Стандартный', 'Standard'),
                                      MiniPlayerStyle.minimal =>
                                        S.t('Минимализм', 'Minimal'),
                                      MiniPlayerStyle.deck =>
                                        S.t('Колода', 'Deck'),
                                    },
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: cfg.miniPlayerStyle == st
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: cfg.miniPlayerStyle == st
                                          ? AkoryyColors.textPrimary
                                          : AkoryyColors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (cfg.miniPlayerStyle == st)
                                  Icon(Icons.check_rounded,
                                      size: 20, color: AkoryyColors.accent),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    children: [
                      _RowCycle(
                        title: S.t('Фон', 'Background'),
                        subtitle:
                            S.t('Фон мини-плеера', 'Mini player backdrop'),
                        value: switch (cfg.miniPlayerBg) {
                          MiniPlayerBg.surface =>
                            S.t('По умолчанию', 'Default'),
                          MiniPlayerBg.coverColor =>
                            S.t('Цвет обложки', 'Cover tint'),
                          MiniPlayerBg.glass => S.t('Стекло', 'Glass'),
                        },
                        onTap: () {
                          final next = MiniPlayerBg.values[
                              (cfg.miniPlayerBg.index + 1) %
                                  MiniPlayerBg.values.length];
                          cfg.update(() => cfg.miniPlayerBg = next);
                        },
                      ),
                      const SizedBox(height: 14),
                      _RowCycle(
                        title: S.t('Форма обложки', 'Cover shape'),
                        subtitle:
                            S.t('Форма обложки в нём', 'Artwork shape inside'),
                        value: cfg.miniCoverCircle
                            ? S.t('Круг', 'Circle')
                            : S.t('Квадрат', 'Square'),
                        onTap: () => cfg.update(
                            () => cfg.miniCoverCircle = !cfg.miniCoverCircle),
                      ),
                      const SizedBox(height: 14),
                      _RowCycle(
                        title: S.t('Скругление границ', 'Corner radius'),
                        subtitle: S.t('Применяется к мини-плееру и обложкам',
                            'Applies to mini-player & covers'),
                        value: '${cfg.miniCornerRadius.round()}px',
                        onTap: () {
                          final next = cfg.miniCornerRadius >= 24
                              ? 16.0
                              : cfg.miniCornerRadius >= 12
                                  ? 6.0
                                  : 28.0;
                          cfg.update(() => cfg.miniCornerRadius = next);
                        },
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                          activeTrackColor: AkoryyColors.accent,
                          inactiveTrackColor: AkoryyColors.elevated,
                          thumbColor: AkoryyColors.accent,
                        ),
                        child: Slider(
                          value: cfg.miniCornerRadius.clamp(4.0, 32.0),
                          min: 4.0,
                          max: 32.0,
                          onChanged: (v) =>
                              cfg.update(() => cfg.miniCornerRadius = v),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _RowCycle(
                        title: S.t('Индикатор прогресса', 'Progress indicator'),
                        subtitle:
                            S.t('Где виден прогресс', 'Where progress shows'),
                        value: switch (cfg.miniProgressStyle) {
                          MiniProgressStyle.bottomLine =>
                            S.t('Линия снизу', 'Bottom bar'),
                          MiniProgressStyle.coverRing =>
                            S.t('Кольцо на обложке', 'Cover ring'),
                          MiniProgressStyle.hidden => S.t('Скрыт', 'Hidden'),
                        },
                        onTap: () {
                          final next = MiniProgressStyle.values[
                              (cfg.miniProgressStyle.index + 1) %
                                  MiniProgressStyle.values.length];
                          cfg.update(() => cfg.miniProgressStyle = next);
                        },
                      ),
                    ],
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

class _RowCycle extends StatelessWidget {
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback onTap;

  const _RowCycle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AkoryyColors.textPrimary,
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
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AkoryyColors.textSecondary,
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
    );
  }
}
