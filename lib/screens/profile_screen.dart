import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/app_role.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/permissions.dart';
import '../services/player_controller.dart';
import '../services/quest_service.dart';
import '../services/room_service.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/daily_quests_card.dart';
import '../widgets/role_badge.dart';
import '../widgets/responsive_layout.dart';
import 'admin_panel_screen.dart';
import 'appearance_screen.dart';
import 'auth/login_screen.dart';
import 'auth/telegram_auth_sheet.dart';
import 'privileges_screen.dart';
import 'rooms_screen.dart';
import 'settings/settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  final AuthService auth;
  final AdminService admin;
  final RoomService rooms;
  final PlayerController player;
  final LibraryService? library;
  final QuestService? quests;
  final bool embedded;

  const ProfileScreen({
    super.key,
    required this.auth,
    required this.admin,
    required this.rooms,
    required this.player,
    this.library,
    this.quests,
    this.embedded = false,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _picker = ImagePicker();
  bool _uploading = false;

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

  String _formatDate(DateTime dt) {
    if (LocaleService.instance.isEn) {
      const monthsEn = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${monthsEn[dt.month - 1]} ${dt.day}, ${dt.year}';
    }
    const monthsRu = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    return '${dt.day} ${monthsRu[dt.month - 1]} ${dt.year} г.';
  }

  String _formatCooldown(Duration d) {
    final days = d.inDays;
    final hours = d.inHours.remainder(24);
    if (days > 0) return '$days ${S.t('дн.', 'd')} $hours ${S.t('ч.', 'h')}';
    if (hours > 0) return '$hours ${S.t('ч.', 'h')}';
    return '${d.inMinutes.clamp(1, 59)} ${S.t('мин.', 'm')}';
  }

  Future<void> _showChangeUsernameDialog() async {
    final profile = widget.auth.profile;
    if (profile == null) return;

    if (!profile.canChangeUsername) {
      final rem = _formatCooldown(profile.usernameCooldownRemaining);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(S.t('Менять ник можно раз в неделю. Осталось: $rem', 'Username can be changed once a week. Remaining: $rem')),
        ),
      );
      return;
    }

    final ctrl = TextEditingController(text: profile.username);
    String? errText;
    bool saving = false;

    final updated = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            Future<void> submit() async {
              final next = ctrl.text.trim();
              if (!RegExp(r'^[A-Za-zА-Яа-яЁё0-9]{3,24}$').hasMatch(next)) {
                setDlgState(() => errText =
                    S.t('3–24 символа: только русские/английские буквы и цифры', '3-24 chars: letters and digits only'));
                return;
              }
              setDlgState(() {
                saving = true;
                errText = null;
              });
              final err = await widget.auth.changeUsername(next);
              if (!ctx.mounted) return;
              if (err != null) {
                setDlgState(() {
                  saving = false;
                  errText = err;
                });
              } else {
                Navigator.pop(dlgCtx, true);
              }
            }

            return AlertDialog(
              backgroundColor: AkoryyColors.surface,
              title: Text(S.t('Сменить никнейм', 'Change username')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.t('Ник можно менять не чаще одного раза в 7 дней.', 'You can change your username once every 7 days.'),
                    style: TextStyle(
                      fontSize: 12,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: S.t('Новый никнейм', 'New username'),
                      errorText: errText,
                    ),
                    onSubmitted: (_) => submit(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dlgCtx, false),
                  child: Text(S.t('Отмена', 'Cancel')),
                ),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(saving ? '...' : S.t('Сохранить', 'Save')),
                ),
              ],
            );
          },
        );
      },
    );

    ctrl.dispose();
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.t('Никнейм обновлён', 'Username updated'))),
      );
    }
  }

  Future<void> _linkTelegram() async {
    final linked = await showTelegramAuthSheet(
      context: context,
      auth: widget.auth,
      isLinking: true,
    );
    if (linked && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.t('Telegram успешно привязан к аккаунту', 'Telegram linked successfully'))),
      );
    }
  }

  void _openAppearance() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AppearanceScreen(auth: widget.auth),
      ),
    );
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
          return LoginScreen(auth: widget.auth);
        }

        final accent = Theme.of(context).colorScheme.primary;
        final uidLabel = profile.displayUid > 0
            ? 'UID: ${profile.displayUid}'
            : '#${profile.id.substring(0, 5).toUpperCase()}';

        final content = ResponsiveCenter(
          maxWidth: DesktopLayout.compactMaxWidth,
          child: RefreshIndicator(
            onRefresh: widget.auth.refreshProfile,
            color: AkoryyColors.accent,
            backgroundColor: AkoryyColors.surface,
            child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              DesktopLayout.horizontalPadding(context),
              12,
              DesktopLayout.horizontalPadding(context),
              36,
            ),
            children: [
              // 1. Banner + Avatar + Role Badge + Artist Tag + UID
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      bottom: 64,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF141418),
                          image: profile.bannerUrl != null
                              ? DecorationImage(
                                  image: NetworkImage(profile.bannerUrl!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.22),
                              AkoryyColors.solidSurface.withValues(alpha: 0.88),
                              AkoryyColors.solidSurface,
                            ],
                            stops: const [0.0, 0.56, 0.72],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              GestureDetector(
                                onTap: _uploading
                                    ? null
                                    : () => _pickAndUpload(isBanner: false),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AkoryyColors.border,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: CircleAvatar(
                                    radius: 34,
                                    backgroundColor: AkoryyColors.elevated,
                                    backgroundImage: profile.avatarUrl != null
                                        ? NetworkImage(profile.avatarUrl!)
                                        : null,
                                    child: profile.avatarUrl == null
                                        ? Text(
                                            profile.username.isNotEmpty
                                                ? profile.username[0]
                                                    .toUpperCase()
                                                : '?',
                                            style: TextStyle(
                                              fontSize: 26,
                                              fontWeight: FontWeight.w900,
                                              color: AkoryyColors.textPrimary,
                                            ),
                                          )
                                        : null,
                                  ),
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
                                      profile.formattedUsername,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '@${profile.username} • $uidLabel',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AkoryyColors.accentSoft,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 12,
                                          color: AkoryyColors.textSecondary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _formatDate(profile.createdAt),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AkoryyColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: FilledButton.icon(
                                    onPressed: _openAppearance,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AkoryyColors.accent,
                                      foregroundColor: AkoryyColors.bg,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.palette_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      S.t('Оформление', 'Appearance'),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 46,
                                child: OutlinedButton(
                                  onPressed: _showChangeUsernameDialog,
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: AkoryyColors.elevated,
                                    side: BorderSide(
                                      color: AkoryyColors.border,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: AkoryyColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 2. Level / XP / Coins / Streak card
              Container(
                padding: const EdgeInsets.all(14),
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
                        color: AkoryyColors.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          '${profile.level}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AkoryyColors.bg,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${profile.xp} XP · ${profile.coins} ${S.t('монет', 'coins')}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '🔥 ${profile.streakDays} ${S.t('дн.', 'd')}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AkoryyColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: profile.levelProgress,
                              minHeight: 4,
                              backgroundColor: AkoryyColors.elevated,
                              valueColor: AlwaysStoppedAnimation<Color>(accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (widget.quests != null) ...[
                const SizedBox(height: 14),
                DailyQuestsCard(
                  auth: widget.auth,
                  quests: widget.quests!,
                  onOpenAuth: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LoginScreen(auth: widget.auth),
                      ),
                    );
                  },
                  onOpenArtist: (_) {},
                ),
              ],

              const SizedBox(height: 20),

              // 3. Section: Профиль (separate rounded cards, NO white dividers)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  S.t('Профиль', 'Profile'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
              _SettingsBlock(
                icon: Icons.palette_outlined,
                title: S.t('Оформление', 'Appearance'),
                trailingText: profile.artistTag != null &&
                        profile.artistTag!.isNotEmpty
                    ? '${profile.artistTag} | ...'
                    : S.t('Приписка и цвета', 'Prefix & colors'),
                onTap: _openAppearance,
              ),
              const SizedBox(height: 8),
              _SettingsBlock(
                icon: Icons.send_rounded,
                iconColor: const Color(0xFF229ED9),
                title: profile.isTelegramLinked
                    ? S.t('Telegram привязан', 'Telegram linked')
                    : S.t('Привязать Telegram', 'Link Telegram'),
                trailingText: profile.isTelegramLinked
                    ? (profile.telegramUsername != null
                        ? '@${profile.telegramUsername}'
                        : S.t('Подключён', 'Connected'))
                    : S.t('Привязать', 'Link'),
                showChevron: !profile.isTelegramLinked,
                onTap: profile.isTelegramLinked ? () {} : _linkTelegram,
              ),
              const SizedBox(height: 8),
              _SettingsBlock(
                icon: Icons.diamond_outlined,
                title: S.t('Привилегии и роль', 'Perks & Role'),
                badge: RoleBadge(
                  role: profile.effectiveRole,
                  isBoost: profile.isBoostActive,
                  compact: true,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PrivilegesScreen(auth: widget.auth),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              _SettingsBlock(
                icon: Icons.podcasts_rounded,
                title: S.t('Приватные комнаты', 'Listening Rooms'),
                badge: const RoleBadge(role: AppRole.hifi, compact: true),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RoomsScreen(
                        auth: widget.auth,
                        rooms: widget.rooms,
                        player: widget.player,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              _SettingsBlock(
                icon: Icons.bar_chart_rounded,
                title: S.t('Статистика', 'Stats'),
                trailingText:
                    '$uidLabel · ${S.t('Ур.', 'Lvl')} ${profile.level}',
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '$uidLabel • ${S.t('Уровень', 'Level')} ${profile.level} • ${profile.xp} XP • ${profile.coins} ${S.t('монет', 'coins')}',
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              // 4. Section: Приложение
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  S.t('Приложение', 'App'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
              if (widget.library != null) ...[
                _SettingsBlock(
                  icon: Icons.settings_outlined,
                  title: S.t('Настройки', 'Settings'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            SettingsScreen(library: widget.library!),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
              if (isAdmin(profile)) ...[
                _SettingsBlock(
                  icon: Icons.admin_panel_settings_rounded,
                  title: S.t('Админ-панель', 'Admin Panel'),
                  badge: const RoleBadge(role: AppRole.admin, compact: true),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AdminPanelScreen(
                          auth: widget.auth,
                          admin: widget.admin,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
              _SettingsBlock(
                icon: Icons.logout_rounded,
                title: S.t('Выйти из аккаунта', 'Sign out'),
                color: AkoryyColors.danger,
                showChevron: false,
                onTap: () async {
                  await widget.rooms.leaveRoom();
                  await widget.auth.signOut();
                  if (context.mounted && !widget.embedded) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          ),
        );

        if (widget.embedded) {
          return SafeArea(child: content);
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Профиль')),
          body: content,
        );
      },
    );
  }
}

class _SettingsBlock extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? trailingText;
  final Widget? badge;
  final Color? color;
  final bool showChevron;
  final VoidCallback onTap;

  const _SettingsBlock({
    required this.icon,
    this.iconColor,
    required this.title,
    this.trailingText,
    this.badge,
    this.color,
    this.showChevron = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AkoryyColors.textPrimary;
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
            Icon(icon, size: 20, color: iconColor ?? c),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: c,
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              badge!,
            ],
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Text(
                  trailingText!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13,
                    color: AkoryyColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            if (showChevron) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AkoryyColors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
