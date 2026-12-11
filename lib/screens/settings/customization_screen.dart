import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../services/app_settings_service.dart';
import '../../services/cover_palette_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class _BgPresetOption {
  final String? id;
  final String nameRu;
  final String nameEn;
  final List<Color> colors;

  const _BgPresetOption({
    required this.id,
    required this.nameRu,
    required this.nameEn,
    required this.colors,
  });
}

const List<_BgPresetOption> _kAppBgPresets = [
  _BgPresetOption(
    id: null,
    nameRu: 'По умолчанию',
    nameEn: 'Default',
    colors: [Color(0xFF0A0A0D), Color(0xFF141418)],
  ),
  _BgPresetOption(
    id: 'aurora',
    nameRu: 'Аврора',
    nameEn: 'Aurora',
    colors: [Color(0xFF0F2942), Color(0xFF1A103D)],
  ),
  _BgPresetOption(
    id: 'midnight',
    nameRu: 'Полночь',
    nameEn: 'Midnight',
    colors: [Color(0xFF1F2A44), Color(0xFF06080E)],
  ),
  _BgPresetOption(
    id: 'sunset',
    nameRu: 'Закат',
    nameEn: 'Sunset',
    colors: [Color(0xFF3E182E), Color(0xFF22112B)],
  ),
  _BgPresetOption(
    id: 'emerald',
    nameRu: 'Изумруд',
    nameEn: 'Emerald',
    colors: [Color(0xFF0C2D25), Color(0xFF060A0B)],
  ),
  _BgPresetOption(
    id: 'crimson',
    nameRu: 'Рубин',
    nameEn: 'Crimson',
    colors: [Color(0xFF3B121D), Color(0xFF080507)],
  ),
];

class CustomizationScreen extends StatelessWidget {
  const CustomizationScreen({super.key});

  Future<void> _pickImage(
    BuildContext context, {
    required bool isPlayerBg,
  }) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;

      // Copy into persistent application documents dir so image survives restarts
      final docsDir = await getApplicationDocumentsDirectory();
      final ext = picked.path.contains('.')
          ? picked.path.substring(picked.path.lastIndexOf('.'))
          : '.jpg';
      final fileName = isPlayerBg
          ? 'akoryy_custom_player_bg_${DateTime.now().millisecondsSinceEpoch}$ext'
          : 'akoryy_custom_app_bg_${DateTime.now().millisecondsSinceEpoch}$ext';
      final savedFile = await File(picked.path).copy('${docsDir.path}/$fileName');

      final cfg = AppSettingsService.instance;
      await cfg.update(() {
        if (isPlayerBg) {
          cfg.customPlayerBgPath = savedFile.path;
        } else {
          cfg.customAppBgPath = savedFile.path;
          cfg.appBgPreset = null;
        }
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([
        cfg,
        theme,
        LocaleService.instance,
        CoverPaletteService.instance,
      ]),
      builder: (context, _) {
        final isEn = LocaleService.instance.isEn;
        final hasAppBg = cfg.customAppBgPath != null &&
            cfg.customAppBgPath!.isNotEmpty &&
            File(cfg.customAppBgPath!).existsSync();
        final hasPlayerBg = cfg.customPlayerBgPath != null &&
            cfg.customPlayerBgPath!.isNotEmpty &&
            File(cfg.customPlayerBgPath!).existsSync();
        final pal = CoverPaletteService.instance.activePalette;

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
                            S.t('Кастомизация', 'Customization'),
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

                // Dynamic Cover Theme Card
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    S.t('Динамическая тема', 'Dynamic Theme'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AkoryyColors.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 20,
                              color: AkoryyColors.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  S.t('Цвета из обложки трека',
                                      'Adapt to track artwork'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AkoryyColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  S.t(
                                    'Плавно подстраивает акценты, кнопки и градиенты под текущий трек',
                                    'Smoothly tints accents, buttons & gradients from current cover',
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
                            value: cfg.dynamicCoverTheme,
                            activeThumbColor: AkoryyColors.bg,
                            activeTrackColor: AkoryyColors.accent,
                            inactiveThumbColor: AkoryyColors.textSecondary,
                            inactiveTrackColor: AkoryyColors.elevated,
                            onChanged: (v) =>
                                cfg.update(() => cfg.dynamicCoverTheme = v),
                          ),
                        ],
                      ),
                      if (pal != null) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              S.t('Палитра текущего трека:',
                                  'Current track palette:'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AkoryyColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            for (final c in [
                              pal.accent,
                              pal.dominant,
                              pal.secondary,
                            ])
                              Container(
                                width: 18,
                                height: 18,
                                margin: const EdgeInsets.only(left: 6),
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Built-in App Background Presets
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    S.t('Фон приложения', 'App Background'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _kAppBgPresets.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisExtent: 100,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemBuilder: (context, i) {
                    final item = _kAppBgPresets[i];
                    final selected = !hasAppBg && cfg.appBgPreset == item.id;
                    return GestureDetector(
                      onTap: () => cfg.update(() {
                        cfg.appBgPreset = item.id;
                        cfg.customAppBgPath = null;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: item.colors,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected
                                ? AkoryyColors.accent
                                : AkoryyColors.border,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isEn ? item.nameEn : item.nameRu,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (selected)
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 15,
                                  color: AkoryyColors.accent,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 18),

                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    S.t('Свои изображения', 'Custom Images'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                ),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AkoryyColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Column(
                    children: [
                      _CustomSlotRow(
                        icon: Icons.smartphone_rounded,
                        title: S.t('Свой фон приложения', 'Custom app background'),
                        subtitle: hasAppBg
                            ? S.t('Выбрано изображение (сохранено)',
                                'Custom image active (saved)')
                            : S.t('Выбрать фото из галереи', 'Pick photo from gallery'),
                        previewPath: hasAppBg ? cfg.customAppBgPath : null,
                        hasValue: hasAppBg,
                        onPick: () => _pickImage(context, isPlayerBg: false),
                        onClear: () =>
                            cfg.update(() => cfg.customAppBgPath = null),
                      ),
                      const SizedBox(height: 14),
                      _CustomSlotRow(
                        icon: Icons.grid_view_rounded,
                        title: S.t('Свой фон плеера', 'Custom player background'),
                        subtitle: hasPlayerBg
                            ? S.t('Выбрано изображение (сохранено)',
                                'Custom image active (saved)')
                            : S.t('Используется стиль из настроек плеера',
                                'Uses style from player settings'),
                        previewPath: hasPlayerBg ? cfg.customPlayerBgPath : null,
                        hasValue: hasPlayerBg,
                        onPick: () => _pickImage(context, isPlayerBg: true),
                        onClear: () =>
                            cfg.update(() => cfg.customPlayerBgPath = null),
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

class _CustomSlotRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? previewPath;
  final bool hasValue;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _CustomSlotRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.previewPath,
    required this.hasValue,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (previewPath != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(previewPath!),
              width: 38,
              height: 38,
              fit: BoxFit.cover,
            ),
          )
        else
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AkoryyColors.elevated,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: AkoryyColors.textSecondary),
          ),
        const SizedBox(width: 12),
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
        if (hasValue)
          IconButton(
            onPressed: onClear,
            icon: Icon(Icons.close_rounded,
                size: 20, color: AkoryyColors.textSecondary),
          ),
        IconButton(
          onPressed: onPick,
          icon: Icon(Icons.add_photo_alternate_outlined,
              size: 22, color: AkoryyColors.textPrimary),
        ),
      ],
    );
  }
}
