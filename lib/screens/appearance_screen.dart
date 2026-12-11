import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/app_role.dart';
import '../services/auth_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/role_badge.dart';

class AppearanceScreen extends StatefulWidget {
  final AuthService auth;

  const AppearanceScreen({super.key, required this.auth});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  final _picker = ImagePicker();
  late final TextEditingController _prefixCtrl;
  bool _uploading = false;
  bool _savingPrefix = false;
  String? _prefixError;

  static final RegExp _prefixRegex = RegExp(r'^[A-Za-zА-Яа-яЁё]{1,4}$');
  static const List<String> _quickPrefixes = ['prem', 'XVII', 'VIP', 'босс'];

  static const List<String?> _accentPalette = [
    null, // Белый по умолчанию
    '#8B5CF6', // Фиолетовый
    '#EC4899', // Розовый
    '#06B6D4', // Бирюзовый
    '#3B82F6', // Синий
    '#22C55E', // Зелёный
    '#F59E0B', // Янтарный
    '#EF4444', // Красный
  ];

  @override
  void initState() {
    super.initState();
    _prefixCtrl = TextEditingController(
      text: widget.auth.profile?.artistTag ?? '',
    );
  }

  @override
  void dispose() {
    _prefixCtrl.dispose();
    super.dispose();
  }

  Future<void> _savePrefix(String? raw) async {
    final profile = widget.auth.profile;
    if (profile == null || _savingPrefix) return;

    final clean = raw?.trim() ?? '';
    if (clean.isNotEmpty) {
      final ok = await requireRole(
        context,
        user: profile,
        requiredRole: AppRole.vibe,
        featureName: S.t(
          'Приписка перед ником (до 4 букв)',
          'Nickname prefix (up to 4 letters)',
        ),
      );
      if (!ok || !mounted) return;

      if (!_prefixRegex.hasMatch(clean)) {
        setState(() {
          _prefixError = S.t(
            'Только 1–4 русские или английские буквы',
            'Only 1–4 English or Russian letters',
          );
        });
        return;
      }
    }

    setState(() {
      _savingPrefix = true;
      _prefixError = null;
    });

    try {
      final err =
          await widget.auth.updateArtistTag(clean.isEmpty ? null : clean);
      if (!mounted) return;
      if (err != null) {
        setState(() => _prefixError = err);
      } else {
        _prefixCtrl.text = clean;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              clean.isEmpty
                  ? S.t('Приписка убрана', 'Prefix removed')
                  : S.t(
                      'Приписка сохранена: $clean | ${profile.username}',
                      'Prefix saved: $clean | ${profile.username}',
                    ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPrefix = false);
    }
  }

  Future<void> _selectAccent(String? hex) async {
    final ok = await requireRole(
      context,
      user: widget.auth.profile,
      requiredRole: AppRole.vibe,
      featureName: S.t(
        'Кастомные акцентные цвета плеера',
        'Custom player accent colors',
      ),
    );
    if (!ok || !mounted) return;

    final err = await widget.auth.updateAccentColor(hex);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _pickAndUpload({required bool isBanner}) async {
    final profile = widget.auth.profile;
    if (profile == null) return;

    if (isBanner) {
      final ok = await requireRole(
        context,
        user: profile,
        requiredRole: AppRole.legend,
        featureName: S.t('Баннер профиля', 'Profile banner'),
      );
      if (!ok || !mounted) return;
    }

    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: isBanner ? 1400 : 800,
    );
    if (file == null || !mounted) return;

    final ext = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : 'jpg';
    if (ext == 'gif') {
      final ok = await requireRole(
        context,
        user: profile,
        requiredRole: AppRole.legend,
        featureName: S.t('Анимированный GIF-аватар', 'Animated GIF avatar'),
      );
      if (!ok || !mounted) return;
    }

    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final err = await widget.auth.uploadMedia(
        bytes: bytes,
        extension: ext,
        isBanner: isBanner,
      );
      if (err != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err)));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.auth,
        LocaleService.instance,
        ThemeService.instance,
      ]),
      builder: (context, _) {
        final profile = widget.auth.profile;
        if (profile == null) {
          return Scaffold(
            body: Center(
              child: Text(S.t('Требуется вход', 'Sign in required')),
            ),
          );
        }

        final isLegend = hasMinRole(profile, AppRole.legend);
        final draftPrefix = _prefixCtrl.text.trim();
        final previewName = draftPrefix.isNotEmpty
            ? '$draftPrefix | ${profile.username}'
            : profile.username;

        return Scaffold(
          appBar: AppBar(title: Text(S.t('Оформление', 'Appearance'))),
          body: ResponsiveCenter(
            maxWidth: DesktopLayout.compactMaxWidth,
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
              // 1. Live profile preview card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AkoryyColors.border),
                      ),
                      child: CircleAvatar(
                        radius: 28,
                        backgroundColor: AkoryyColors.elevated,
                        backgroundImage: profile.avatarUrl != null
                            ? NetworkImage(profile.avatarUrl!)
                            : null,
                        child: profile.avatarUrl == null
                            ? Text(
                                profile.username.isNotEmpty
                                    ? profile.username[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RoleBadge(
                            role: profile.effectiveRole,
                            isBoost: profile.isBoostActive,
                            compact: true,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            previewName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '@${profile.username} • UID: ${profile.displayUid}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AkoryyColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 2. Custom 1-4 letter RU/EN prefix before nickname (Vibe+)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      S.t('Приписка перед ником', 'Nickname prefix'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const RoleBadge(role: AppRole.vibe, compact: true),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                S.t(
                  'До 4 букв (только RU/EN), например: prem | ${profile.username}',
                  'Up to 4 letters (EN/RU only), e.g. prem | ${profile.username}',
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: AkoryyColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: AkoryyColors.elevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AkoryyColors.border),
                            ),
                            child: TextField(
                              controller: _prefixCtrl,
                              maxLength: 4,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[A-Za-zА-Яа-яЁё]'),
                                ),
                                LengthLimitingTextInputFormatter(4),
                              ],
                              onChanged: (_) => setState(() {
                                _prefixError = null;
                              }),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: 'prem',
                                hintStyle: TextStyle(
                                  color: AkoryyColors.textSecondary,
                                ),
                                suffixText: '${_prefixCtrl.text.length}/4',
                                suffixStyle: TextStyle(
                                  fontSize: 11,
                                  color: AkoryyColors.textSecondary,
                                ),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: _savingPrefix
                                ? null
                                : () => _savePrefix(_prefixCtrl.text),
                            style: FilledButton.styleFrom(
                              backgroundColor: AkoryyColors.accent,
                              foregroundColor: AkoryyColors.bg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              _savingPrefix
                                  ? '...'
                                  : S.t('Сохранить', 'Save'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_prefixError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _prefixError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AkoryyColors.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final sample in _quickPrefixes)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _prefixCtrl.text = sample;
                                _prefixError = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AkoryyColors.elevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AkoryyColors.border),
                              ),
                              child: Text(
                                '$sample | ...',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        if ((profile.artistTag ?? '').isNotEmpty ||
                            _prefixCtrl.text.isNotEmpty)
                          GestureDetector(
                            onTap: () => _savePrefix(null),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AkoryyColors.danger
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AkoryyColors.danger
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                S.t('Убрать', 'Clear'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AkoryyColors.danger,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 3. Accent color palette
              Row(
                children: [
                  Expanded(
                    child: Text(
                      S.t('Цвет профиля и плеера', 'Profile & player accent'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const RoleBadge(role: AppRole.vibe, compact: true),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _accentPalette.map((hex) {
                    final c = hex == null
                        ? AkoryyColors.accent
                        : Color(
                            0xFF000000 | int.parse(hex.substring(1), radix: 16),
                          );
                    final selected = profile.accentColor == hex;
                    return GestureDetector(
                      onTap: () => _selectAccent(hex),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                selected ? Colors.white : AkoryyColors.border,
                            width: selected ? 3 : 1,
                          ),
                        ),
                        child: selected
                            ? Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: hex == null
                                    ? AkoryyColors.bg
                                    : Colors.white,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 22),

              // 4. Avatar & Banner as separate rounded cards
              Text(
                S.t('Изображения', 'Media'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              _AppearanceCard(
                icon: Icons.account_circle_outlined,
                title: S.t('Сменить аватар', 'Change avatar'),
                trailing: _uploading ? '...' : null,
                onTap: _uploading ? null : () => _pickAndUpload(isBanner: false),
              ),
              const SizedBox(height: 8),
              _AppearanceCard(
                icon: Icons.wallpaper_rounded,
                title: S.t('Сменить баннер профиля', 'Change profile banner'),
                badge: isLegend
                    ? null
                    : const RoleBadge(role: AppRole.legend, compact: true),
                trailing: _uploading ? '...' : null,
                onTap: _uploading ? null : () => _pickAndUpload(isBanner: true),
              ),
            ],
            ),
          ),
        );
      },
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final Widget? badge;
  final VoidCallback? onTap;

  const _AppearanceCard({
    required this.icon,
    required this.title,
    this.trailing,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AkoryyColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AkoryyColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AkoryyColors.textPrimary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              badge!,
            ],
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Text(
                trailing!,
                style: TextStyle(
                  fontSize: 13,
                  color: AkoryyColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AkoryyColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
