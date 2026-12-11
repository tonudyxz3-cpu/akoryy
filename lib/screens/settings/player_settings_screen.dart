import 'package:flutter/material.dart';
import '../../services/app_settings_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class PlayerSettingsScreen extends StatelessWidget {
  const PlayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([cfg, theme, LocaleService.instance]),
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
                _HeaderBar(title: S.t('Плеер', 'Player')),
                const SizedBox(height: 18),

                // 1. Player Style
                _Label(S.t('Стиль плеера', 'Player style')),
                const SizedBox(height: 10),
                _GroupCard(
                  children: [
                    _RadioOption(
                      icon: Icons.crop_square_rounded,
                      title: S.t('Стандартный', 'Standard'),
                      selected: cfg.playerStyle == PlayerStyle.standard,
                      onTap: () =>
                          cfg.update(() => cfg.playerStyle = PlayerStyle.standard),
                    ),
                    _RadioOption(
                      icon: Icons.album_rounded,
                      title: S.t('Пластинка', 'Vinyl'),
                      selected: cfg.playerStyle == PlayerStyle.vinyl,
                      onTap: () =>
                          cfg.update(() => cfg.playerStyle = PlayerStyle.vinyl),
                    ),
                    _RadioOption(
                      icon: Icons.aspect_ratio_rounded,
                      title: S.t('Большой', 'Large'),
                      selected: cfg.playerStyle == PlayerStyle.large,
                      onTap: () =>
                          cfg.update(() => cfg.playerStyle = PlayerStyle.large),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // 2. Player Background
                _Label(S.t('Фон плеера', 'Player background')),
                const SizedBox(height: 10),
                _GroupCard(
                  children: [
                    _RadioOption(
                      icon: Icons.block_rounded,
                      title: S.t('Нет', 'None'),
                      selected: cfg.playerBgStyle == PlayerBgStyle.none,
                      onTap: () =>
                          cfg.update(() => cfg.playerBgStyle = PlayerBgStyle.none),
                    ),
                    _RadioOption(
                      icon: Icons.gradient_rounded,
                      title: S.t('Оттенок', 'Tint'),
                      selected: cfg.playerBgStyle == PlayerBgStyle.tint,
                      onTap: () =>
                          cfg.update(() => cfg.playerBgStyle = PlayerBgStyle.tint),
                    ),
                    _RadioOption(
                      icon: Icons.layers_rounded,
                      title: S.t('Объединенный', 'Blended'),
                      selected: cfg.playerBgStyle == PlayerBgStyle.blended,
                      onTap: () => cfg
                          .update(() => cfg.playerBgStyle = PlayerBgStyle.blended),
                    ),
                    _RadioOption(
                      icon: Icons.photo_rounded,
                      title: S.t('Обложка', 'Artwork'),
                      selected: cfg.playerBgStyle == PlayerBgStyle.cover,
                      onTap: () =>
                          cfg.update(() => cfg.playerBgStyle = PlayerBgStyle.cover),
                    ),
                    _RadioOption(
                      icon: Icons.color_lens_outlined,
                      title: S.t('Цвет', 'Color'),
                      selected: cfg.playerBgStyle == PlayerBgStyle.color,
                      onTap: () =>
                          cfg.update(() => cfg.playerBgStyle = PlayerBgStyle.color),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // 3. Elements customization
                _GroupCard(
                  children: [
                    _CycleOption(
                      title: S.t('Заголовок', 'Title alignment'),
                      subtitle: S.t(
                        'Где стоит название трека',
                        'Where the track title sits',
                      ),
                      valueLabel: cfg.playerTitleCentered
                          ? S.t('По центру', 'Center')
                          : S.t('Слева', 'Left'),
                      onTap: () => cfg.update(
                        () => cfg.playerTitleCentered = !cfg.playerTitleCentered,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _CycleOption(
                      title: S.t('Ползунок', 'Seek bar'),
                      subtitle: S.t(
                        'Вид полосы перемотки',
                        'Progress bar style',
                      ),
                      valueLabel: switch (cfg.seekBarStyle) {
                        SeekBarStyle.waveform => S.t('Волна', 'Waveform'),
                        SeekBarStyle.line => S.t('Линия', 'Line'),
                        SeekBarStyle.dots => S.t('Точки', 'Dots'),
                      },
                      onTap: () {
                        final next = SeekBarStyle.values[
                            (cfg.seekBarStyle.index + 1) %
                                SeekBarStyle.values.length];
                        cfg.update(() => cfg.seekBarStyle = next);
                      },
                    ),
                    const SizedBox(height: 14),
                    _CycleOption(
                      title: S.t('Кнопка воспроизведения', 'Play button'),
                      subtitle: S.t(
                        'Форма кнопки воспроизведения',
                        'Play button shape',
                      ),
                      valueLabel: switch (cfg.playButtonShape) {
                        PlayButtonShape.circle => S.t('Круг', 'Circle'),
                        PlayButtonShape.squircle => S.t('Квадрат', 'Squircle'),
                        PlayButtonShape.minimal => S.t('Прозрачная', 'Minimal'),
                      },
                      onTap: () {
                        final next = PlayButtonShape.values[
                            (cfg.playButtonShape.index + 1) %
                                PlayButtonShape.values.length];
                        cfg.update(() => cfg.playButtonShape = next);
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                S.t('Обложка в обложке', 'Cover in cover'),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AkoryyColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                S.t(
                                  'Размытая подложка обложки позади чёткой центральной обложки',
                                  'Blurred cover backdrop behind crisp centered artwork',
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: cfg.coverInCover,
                          activeThumbColor: AkoryyColors.bg,
                          activeTrackColor: AkoryyColors.accent,
                          inactiveThumbColor: AkoryyColors.textSecondary,
                          inactiveTrackColor: AkoryyColors.elevated,
                          onChanged: (v) =>
                              cfg.update(() => cfg.coverInCover = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              S.t('Скругление обложек и карточек',
                                  'Cover & card corner radius'),
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${cfg.miniCornerRadius.round()}px',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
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
                      ],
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

class _HeaderBar extends StatelessWidget {
  final String title;
  const _HeaderBar({required this.title});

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

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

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

class _GroupCard extends StatelessWidget {
  final List<Widget> children;
  const _GroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Column(children: children),
    );
  }
}

class _RadioOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  const _RadioOption({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AkoryyColors.elevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: selected
                    ? AkoryyColors.textPrimary
                    : AkoryyColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? AkoryyColors.textPrimary
                      : AkoryyColors.textSecondary,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 20, color: AkoryyColors.accent),
          ],
        ),
      ),
    );
  }
}

class _CycleOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final String valueLabel;
  final VoidCallback onTap;

  const _CycleOption({
    required this.title,
    required this.subtitle,
    required this.valueLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AkoryyColors.elevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              valueLabel,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AkoryyColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
