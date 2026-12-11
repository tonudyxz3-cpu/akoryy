import 'package:flutter/material.dart';
import '../../services/app_settings_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class ViewSettingsScreen extends StatelessWidget {
  const ViewSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([cfg, theme, LocaleService.instance]),
      builder: (context, _) {
        final isEn = LocaleService.instance.isEn;
        return Scaffold(
          backgroundColor: AkoryyColors.scaffoldBg,
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.compactMaxWidth,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  DesktopLayout.horizontalPadding(context),
                  12,
                  DesktopLayout.horizontalPadding(context),
                  36,
                ),
                children: [
                _PillHeader(title: S.t('Вид', 'Appearance')),
                const SizedBox(height: 18),

                // 1. Theme mode (Black / Liquid / Light)
                _SectionLabel(S.t('Режим темы', 'Theme mode')),
                const SizedBox(height: 10),
                Row(
                  children: AppThemeMode.values.map((m) {
                    final active = theme.mode == m;
                    final previewBg = switch (m) {
                      AppThemeMode.black => cfg.palette.darkBgTint,
                      AppThemeMode.liquid => const Color(0xFF172033),
                      AppThemeMode.light => cfg.palette.lightBgTint,
                    };
                    final previewInner = switch (m) {
                      AppThemeMode.black => cfg.palette.darkSurfaceTint,
                      AppThemeMode.liquid => const Color(0xFF23304A),
                      AppThemeMode.light => cfg.palette.lightSurfaceTint,
                    };
                    final barColor = m == AppThemeMode.light
                        ? (cfg.palette.isMonochrome
                            ? const Color(0xFF111114)
                            : cfg.palette.accentColor)
                        : cfg.palette.accentColor;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => theme.setMode(m),
                        child: Column(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              height: 62,
                              margin: EdgeInsets.only(
                                right: m == AppThemeMode.light ? 0 : 10,
                              ),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: previewBg,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: active
                                      ? AkoryyColors.accent
                                      : AkoryyColors.border,
                                  width: active ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 14,
                                    decoration: BoxDecoration(
                                      color: previewInner,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 5,
                                          width: 34,
                                          decoration: BoxDecoration(
                                            color: barColor
                                                .withValues(alpha: 0.35),
                                            borderRadius:
                                                BorderRadius.circular(3),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          height: 5,
                                          width: 24,
                                          decoration: BoxDecoration(
                                            color: barColor,
                                            borderRadius:
                                                BorderRadius.circular(3),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              m.label(isEn: isEn),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                                color: active
                                    ? AkoryyColors.textPrimary
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 22),

                // 2. Color palettes grid (11 themes — adapts to Dark & Light mode!)
                _SectionLabel(S.t('Тема', 'Palette')),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: AppColorPalette.values.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 120,
                    mainAxisExtent: 108,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 10,
                  ),
                  itemBuilder: (context, i) {
                    final p = AppColorPalette.values[i];
                    final selected = cfg.palette == p;
                    final isLightMode = theme.isLight;
                    final cardBg =
                        isLightMode ? p.lightSurfaceTint : p.darkSurfaceTint;
                    final sidebarBg =
                        isLightMode ? p.lightElevatedTint : p.darkElevatedTint;
                    final barAccent = isLightMode && p.isMonochrome
                        ? const Color(0xFF111114)
                        : p.accentColor;
                    return GestureDetector(
                      onTap: () => cfg.setPalette(p),
                      child: Column(
                        children: [
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              width: double.infinity,
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: selected
                                      ? barAccent
                                      : AkoryyColors.border,
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 11,
                                    decoration: BoxDecoration(
                                      color: sidebarBg,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 4,
                                          width: 24,
                                          decoration: BoxDecoration(
                                            color: barAccent
                                                .withValues(alpha: 0.35),
                                            borderRadius:
                                                BorderRadius.circular(2),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Container(
                                          height: 4,
                                          width: 18,
                                          decoration: BoxDecoration(
                                            color: barAccent,
                                            borderRadius:
                                                BorderRadius.circular(2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            p.label(isEn),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected
                                  ? AkoryyColors.textPrimary
                                  : AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 20),

                // 3. Display toggles & font size
                _SettingsCard(
                  children: [
                    _ToggleRow(
                      title: S.t('Динамическая тема из обложки',
                          'Dynamic cover theme'),
                      subtitle: S.t(
                        'Адаптирует акценты интерфейса под обложку трека',
                        'Adapts UI accents to current track artwork',
                      ),
                      value: cfg.dynamicCoverTheme,
                      onChanged: (v) =>
                          cfg.update(() => cfg.dynamicCoverTheme = v),
                    ),
                    const SizedBox(height: 14),
                    _ToggleRow(
                      title: S.t('Показывать площадки', 'Show platforms'),
                      subtitle: S.t(
                        'Отображает площадки трека в плеере и карточке',
                        'Shows track source badges on cards and player',
                      ),
                      value: cfg.showPlatformBadges,
                      onChanged: (v) =>
                          cfg.update(() => cfg.showPlatformBadges = v),
                    ),
                    const SizedBox(height: 14),
                    _SliderRow(
                      title: S.t('Размер шрифта', 'Font size'),
                      valueLabel: '${(16 * cfg.fontScale).round()}px',
                      value: cfg.fontScale,
                      min: 0.88,
                      max: 1.15,
                      onChanged: (v) => cfg.update(() => cfg.fontScale = v),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 4. Glass & Transparency
                _SettingsCard(
                  children: [
                    _ToggleRow(
                      title: S.t('Прозрачность (стекло)', 'Glass transparency'),
                      subtitle: cfg.glassEnabled
                          ? '${S.t('Включено', 'Enabled')} (${(cfg.glassOpacity * 100).round()}%)'
                          : S.t('Выключено', 'Disabled'),
                      value: cfg.glassEnabled,
                      onChanged: (v) => cfg.update(() => cfg.glassEnabled = v),
                    ),
                    const SizedBox(height: 14),
                    _SliderRow(
                      title: S.t('Уровень прозрачности', 'Transparency level'),
                      valueLabel: '${(cfg.glassOpacity * 100).round()}%',
                      value: cfg.glassOpacity,
                      min: 0.15,
                      max: 1.0,
                      onChanged: (v) => cfg.update(() => cfg.glassOpacity = v),
                    ),
                    const SizedBox(height: 12),
                    _SliderRow(
                      title: S.t('Размытие стекла', 'Glass blur'),
                      valueLabel: '${cfg.glassBlur.round()}px',
                      value: cfg.glassBlur,
                      min: 0.0,
                      max: 28.0,
                      onChanged: (v) => cfg.update(() => cfg.glassBlur = v),
                    ),
                    const SizedBox(height: 12),
                    _SliderRow(
                      title: S.t('Размытие фона', 'Background blur'),
                      valueLabel: '${cfg.bgBlur.round()}px',
                      value: cfg.bgBlur,
                      min: 0.0,
                      max: 40.0,
                      onChanged: (v) => cfg.update(() => cfg.bgBlur = v),
                    ),
                    const SizedBox(height: 12),
                    _SliderRow(
                      title: S.t('Затемнение фона', 'Background dim'),
                      valueLabel: '${(cfg.bgDim * 100).round()}%',
                      value: cfg.bgDim,
                      min: 0.0,
                      max: 0.85,
                      onChanged: (v) => cfg.update(() => cfg.bgDim = v),
                    ),
                  ],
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

class _PillHeader extends StatelessWidget {
  final String title;
  const _PillHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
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
                title,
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
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AkoryyColors.textSecondary,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AkoryyColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: AkoryyColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Switch(
          value: value,
          activeThumbColor: AkoryyColors.bg,
          activeTrackColor: AkoryyColors.accent,
          inactiveThumbColor: AkoryyColors.textSecondary,
          inactiveTrackColor: AkoryyColors.elevated,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String title;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AkoryyColors.textPrimary,
              ),
            ),
            Text(
              valueLabel,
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
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            activeTrackColor: AkoryyColors.accent,
            inactiveTrackColor: AkoryyColors.elevated,
            thumbColor: AkoryyColors.accent,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
