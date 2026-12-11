import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../models/user_profile.dart';
import '../theme/akoryy_theme.dart';
import 'role_badge.dart';
import '../services/locale_service.dart';

Future<void> showUpgradeRoleSheet({
  required BuildContext context,
  required UserProfile? currentUser,
  required AppRole requiredRole,
  required String featureName,
  VoidCallback? onOpenAuth,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AkoryyColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final isGuest = currentUser == null;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AkoryyColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  RoleBadge(role: requiredRole),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      S.t('Доступно с ${requiredRole.label}', 'Requires ${requiredRole.label}'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                isGuest
                    ? S.t('Функция «$featureName» доступна пользователям с ролью ${requiredRole.label} и выше. Войди в аккаунт, чтобы получать награды и повышать уровень.', '"$featureName" requires ${requiredRole.label} or higher. Sign in to earn rewards and level up.')
                    : S.t('Функция «$featureName» открывается с уровня ${requiredRole.label}. Выполняй ежедневные задания (3/3 дают буст Vibe на 24ч) или обратись к администратору для выдачи роли.', '"$featureName" unlocks at ${requiredRole.label}. Complete daily quests (3/3 grants a 24h Vibe boost) or ask an admin.'),
                style: TextStyle(
                  fontSize: 13,
                  color: AkoryyColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AkoryyColors.bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      S.t('Что даёт ${requiredRole.label}:', '${requiredRole.label} includes:'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final perk in requiredRole.perks)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AkoryyColors.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                perk,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (isGuest && onOpenAuth != null) ...[
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onOpenAuth();
                        },
                        child: Text(S.t('Войти / Регистрация', 'Sign in / Register')),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: isGuest && onOpenAuth != null
                        ? OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(S.t('Позже', 'Later')),
                          )
                        : FilledButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(S.t('Понятно', 'Got it')),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
