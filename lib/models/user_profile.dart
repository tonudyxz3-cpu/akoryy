import 'package:flutter/material.dart';
import 'app_role.dart';

class UserProfile {
  final String id;
  final int? uid;
  final String username;
  final String? email;
  final String? avatarUrl;
  final String? bannerUrl;
  final String? accentColor;
  final String? artistTag;
  final int? telegramId;
  final String? telegramUsername;
  final AppRole role;
  final AppRole? boostRole;
  final DateTime? boostUntil;
  final int xp;
  final int coins;
  final int streakDays;
  final DateTime createdAt;
  final DateTime? usernameChangedAt;

  const UserProfile({
    required this.id,
    this.uid,
    required this.username,
    this.email,
    this.avatarUrl,
    this.bannerUrl,
    this.accentColor,
    this.artistTag,
    this.telegramId,
    this.telegramUsername,
    this.role = AppRole.listener,
    this.boostRole,
    this.boostUntil,
    this.xp = 0,
    this.coins = 0,
    this.streakDays = 0,
    required this.createdAt,
    this.usernameChangedAt,
  });

  bool get isTelegramLinked => telegramId != null;

  /// Numeric UID (defaults to 1).
  int get displayUid => uid ?? 1;

  /// Display nickname with optional 1-4 letter prefix, e.g. `prem | qwerty`.
  String get formattedUsername {
    final tag = artistTag?.trim();
    if (tag != null && tag.isNotEmpty) {
      return '$tag | $username';
    }
    return username;
  }

  DateTime? get nextUsernameChangeAt =>
      usernameChangedAt?.add(const Duration(days: 7));

  bool get canChangeUsername {
    final next = nextUsernameChangeAt;
    return next == null || DateTime.now().isAfter(next);
  }

  Duration get usernameCooldownRemaining {
    final next = nextUsernameChangeAt;
    if (next == null) return Duration.zero;
    final diff = next.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get isBoostActive =>
      boostRole != null &&
      boostUntil != null &&
      boostUntil!.isAfter(DateTime.now()) &&
      boostRole! > role;

  /// Роль с учётом временного буста (награда за задания).
  AppRole get effectiveRole => isBoostActive ? boostRole! : role;

  /// Уровень по XP: каждые 250 XP — новый уровень.
  int get level => xp ~/ 250 + 1;
  double get levelProgress => (xp % 250) / 250;

  Color? get accent {
    final raw = accentColor;
    if (raw == null || raw.length != 7) return null;
    final value = int.tryParse(raw.substring(1), radix: 16);
    return value == null ? null : Color(0xFF000000 | value);
  }

  factory UserProfile.fromJson(Map<String, dynamic> json, {String? email}) {
    DateTime? parseDate(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
    return UserProfile(
      id: json['id'] as String,
      uid: (json['uid'] as num?)?.toInt(),
      username: (json['username'] as String?) ?? 'user',
      email: email,
      avatarUrl: json['avatar_url'] as String?,
      bannerUrl: json['banner_url'] as String?,
      accentColor: json['accent_color'] as String?,
      artistTag: json['artist_tag'] as String?,
      telegramId: (json['telegram_id'] as num?)?.toInt(),
      telegramUsername: json['telegram_username'] as String?,
      role: AppRole.parse(json['role'] as String?),
      boostRole: json['boost_role'] == null
          ? null
          : AppRole.parse(json['boost_role'] as String?),
      boostUntil: parseDate(json['boost_until']),
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      coins: (json['coins'] as num?)?.toInt() ?? 0,
      streakDays: (json['streak_days'] as num?)?.toInt() ?? 0,
      createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      usernameChangedAt: parseDate(json['username_changed_at']),
    );
  }
}
