import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../models/user_profile.dart';
import '../widgets/upgrade_sheet.dart';

/// Базовый лимит личных плейлистов для роли listener (и гостей).
const int kListenerPlaylistLimit = 5;

/// Базовый лимит треков за один импорт для роли listener (и гостей).
const int kListenerImportBatchLimit = 50;

/// Базовый лимит пользовательских пресетов эквалайзера до роли Hi-Fi.
const int kBaseCustomEqPresetLimit = 2;

/// Проверяет, обладает ли пользователь как минимум ролью [requiredRole]
/// (с учётом активного временного буста).
bool hasMinRole(UserProfile? user, AppRole requiredRole) {
  if (requiredRole == AppRole.listener) return true;
  if (user == null) return false;
  return user.effectiveRole >= requiredRole;
}

/// Проверяет, является ли пользователь владельцем (admin).
/// Временный буст не даёт прав администратора.
bool isAdmin(UserProfile? user) {
  return user != null && user.role == AppRole.admin;
}

/// Лимит личных плейлистов: 5 для listener/гостя, null (без лимита) для vibe+.
int? playlistLimitFor(UserProfile? user) {
  return hasMinRole(user, AppRole.vibe) ? null : kListenerPlaylistLimit;
}

/// Лимит треков за один импорт: 50 для listener/гостя, null (без лимита) для vibe+.
int? importBatchLimitFor(UserProfile? user) {
  return hasMinRole(user, AppRole.vibe) ? null : kListenerImportBatchLimit;
}

/// Лимит пользовательских пресетов эквалайзера: 2 для listener/vibe, null (без лимита) для hifi+.
int? customEqPresetLimitFor(UserProfile? user) {
  return hasMinRole(user, AppRole.hifi) ? null : kBaseCustomEqPresetLimit;
}

/// Доступ к созданию приватных комнат совместного прослушивания (Hi-Fi+).
bool canCreateListeningRooms(UserProfile? user) =>
    hasMinRole(user, AppRole.hifi);

/// Доступ к приписке перед ником и кастомному цвету профиля (Vibe+).
bool canCustomizeProfileColors(UserProfile? user) =>
    hasMinRole(user, AppRole.vibe);

/// Доступ к GIF-аватару и баннеру профиля (Legend+).
bool canUseGifProfileMedia(UserProfile? user) =>
    hasMinRole(user, AppRole.legend);

/// Проверяет доступ и при нехватке прав показывает экран-предложение повысить роль.
/// Возвращает true, если доступ разрешён.
Future<bool> requireRole(
  BuildContext context, {
  required UserProfile? user,
  required AppRole requiredRole,
  required String featureName,
  VoidCallback? onOpenAuth,
}) async {
  if (hasMinRole(user, requiredRole)) return true;

  await showUpgradeRoleSheet(
    context: context,
    currentUser: user,
    requiredRole: requiredRole,
    featureName: featureName,
    onOpenAuth: onOpenAuth,
  );
  return false;
}
