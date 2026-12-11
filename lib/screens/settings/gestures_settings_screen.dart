import 'package:flutter/material.dart';
import '../../services/app_settings_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class GesturesSettingsScreen extends StatefulWidget {
  const GesturesSettingsScreen({super.key});

  @override
  State<GesturesSettingsScreen> createState() => _GesturesSettingsScreenState();
}

class _GesturesSettingsScreenState extends State<GesturesSettingsScreen> {
  bool _libLeftTab = true;
  bool _miniLeftTab = true;

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;
    final theme = ThemeService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([cfg, theme, LocaleService.instance]),
      builder: (context, _) {
        final libAction = _libLeftTab ? cfg.libSwipeLeft : cfg.libSwipeRight;
        final miniAction =
            _miniLeftTab ? cfg.miniSwipeLeft : cfg.miniSwipeRight;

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
                            S.t('Жесты', 'Gestures'),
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

                // 1. Library swipe gestures
                _GestureSection(
                  sectionTitle: S.t('Библиотека', 'Library'),
                  isLeftSelected: _libLeftTab,
                  onTabChanged: (left) => setState(() => _libLeftTab = left),
                  currentAction: libAction,
                  options: const [
                    SwipeAction.disabled,
                    SwipeAction.like,
                    SwipeAction.addToQueue,
                  ],
                  onSelectAction: (a) => cfg.update(() {
                    if (_libLeftTab) {
                      cfg.libSwipeLeft = a;
                    } else {
                      cfg.libSwipeRight = a;
                    }
                  }),
                ),

                const SizedBox(height: 20),

                // 2. Mini player swipe gestures
                _GestureSection(
                  sectionTitle: S.t('Мини плеер', 'Mini player'),
                  isLeftSelected: _miniLeftTab,
                  onTabChanged: (left) => setState(() => _miniLeftTab = left),
                  currentAction: miniAction,
                  options: const [
                    SwipeAction.disabled,
                    SwipeAction.nextTrack,
                    SwipeAction.prevTrack,
                    SwipeAction.like,
                  ],
                  onSelectAction: (a) => cfg.update(() {
                    if (_miniLeftTab) {
                      cfg.miniSwipeLeft = a;
                    } else {
                      cfg.miniSwipeRight = a;
                    }
                  }),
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

class _GestureSection extends StatelessWidget {
  final String sectionTitle;
  final bool isLeftSelected;
  final ValueChanged<bool> onTabChanged;
  final SwipeAction currentAction;
  final List<SwipeAction> options;
  final ValueChanged<SwipeAction> onSelectAction;

  const _GestureSection({
    required this.sectionTitle,
    required this.isLeftSelected,
    required this.onTabChanged,
    required this.currentAction,
    required this.options,
    required this.onSelectAction,
  });

  IconData _iconFor(SwipeAction a) => switch (a) {
        SwipeAction.disabled => Icons.block_rounded,
        SwipeAction.like => Icons.favorite_border_rounded,
        SwipeAction.addToQueue => Icons.add_rounded,
        SwipeAction.playNext => Icons.queue_play_next_rounded,
        SwipeAction.nextTrack => Icons.skip_next_rounded,
        SwipeAction.prevTrack => Icons.skip_previous_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            sectionTitle,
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
              // Segmented toggle: Свайп влево | Свайп вправо
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AkoryyColors.elevated,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onTabChanged(true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: isLeftSelected
                                ? AkoryyColors.accent
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(
                            child: Text(
                              S.t('Свайп влево', 'Swipe left'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isLeftSelected
                                    ? AkoryyColors.bg
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onTabChanged(false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: !isLeftSelected
                                ? AkoryyColors.accent
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(
                            child: Text(
                              S.t('Свайп вправо', 'Swipe right'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: !isLeftSelected
                                    ? AkoryyColors.bg
                                    : AkoryyColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Visual swipe preview mockup
              Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: ThemeService.instance.isLight
                      ? AkoryyColors.bg
                      : AkoryyColors.bg.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Row(
                  children: [
                    if (!isLeftSelected) ...[
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_iconFor(currentAction),
                              size: 20, color: AkoryyColors.textPrimary),
                          const SizedBox(height: 2),
                          Text(
                            AppSettingsService.swipeLabel(currentAction),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 6,
                            width: 110,
                            decoration: BoxDecoration(
                              color: AkoryyColors.textSecondary
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 5,
                            width: 68,
                            decoration: BoxDecoration(
                              color: AkoryyColors.textSecondary
                                  .withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isLeftSelected) ...[
                      const SizedBox(width: 14),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_iconFor(currentAction),
                              size: 20, color: AkoryyColors.textPrimary),
                          const SizedBox(height: 2),
                          Text(
                            AppSettingsService.swipeLabel(currentAction),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Action chips
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: options.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final opt = options[i];
                    final selected = opt == currentAction;
                    return GestureDetector(
                      onTap: () => onSelectAction(opt),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: selected
                              ? AkoryyColors.accent
                              : AkoryyColors.elevated,
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _iconFor(opt),
                              size: 15,
                              color: selected
                                  ? AkoryyColors.bg
                                  : AkoryyColors.textPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppSettingsService.swipeLabel(opt),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? AkoryyColors.bg
                                    : AkoryyColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
