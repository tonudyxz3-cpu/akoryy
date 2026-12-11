import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/app_role.dart';

class AdminUserRow {
  final String id;
  final String username;
  final String? avatarUrl;
  final AppRole role;
  final AppRole? boostRole;
  final DateTime? boostUntil;
  final int xp;
  final int coins;
  final int streakDays;
  final DateTime createdAt;
  final int listensTotal;
  final DateTime? lastActive;

  const AdminUserRow({
    required this.id,
    required this.username,
    this.avatarUrl,
    required this.role,
    this.boostRole,
    this.boostUntil,
    required this.xp,
    required this.coins,
    required this.streakDays,
    required this.createdAt,
    required this.listensTotal,
    this.lastActive,
  });

  factory AdminUserRow.fromJson(Map<String, dynamic> j) {
    DateTime? d(dynamic v) =>
        v == null ? null : DateTime.tryParse('$v')?.toLocal();
    return AdminUserRow(
      id: j['id'] as String,
      username: (j['username'] as String?) ?? 'user',
      avatarUrl: j['avatar_url'] as String?,
      role: AppRole.parse(j['role'] as String?),
      boostRole: j['boost_role'] == null
          ? null
          : AppRole.parse(j['boost_role'] as String?),
      boostUntil: d(j['boost_until']),
      xp: (j['xp'] as num?)?.toInt() ?? 0,
      coins: (j['coins'] as num?)?.toInt() ?? 0,
      streakDays: (j['streak_days'] as num?)?.toInt() ?? 0,
      createdAt: d(j['created_at']) ?? DateTime.now(),
      listensTotal: (j['listens_total'] as num?)?.toInt() ?? 0,
      lastActive: d(j['last_active']),
    );
  }
}

class AdminStats {
  final int usersTotal;
  final int usersNew7d;
  final Map<AppRole, int> byRole;
  final int activeToday;
  final int listensToday;
  final int questsDoneToday;
  final int activeRooms;

  const AdminStats({
    required this.usersTotal,
    required this.usersNew7d,
    required this.byRole,
    required this.activeToday,
    required this.listensToday,
    required this.questsDoneToday,
    required this.activeRooms,
  });

  factory AdminStats.fromJson(Map<String, dynamic> j) {
    final map = <AppRole, int>{};
    final rawByRole = j['by_role'];
    if (rawByRole is Map) {
      for (final entry in rawByRole.entries) {
        map[AppRole.parse(entry.key.toString())] =
            (entry.value as num?)?.toInt() ?? 0;
      }
    }
    return AdminStats(
      usersTotal: (j['users_total'] as num?)?.toInt() ?? 0,
      usersNew7d: (j['users_new_7d'] as num?)?.toInt() ?? 0,
      byRole: map,
      activeToday: (j['active_today'] as num?)?.toInt() ?? 0,
      listensToday: (j['listens_today'] as num?)?.toInt() ?? 0,
      questsDoneToday: (j['quests_done_today'] as num?)?.toInt() ?? 0,
      activeRooms: (j['active_rooms'] as num?)?.toInt() ?? 0,
    );
  }
}

class TrendingArtistItem {
  final String name;
  final int weight;
  final bool active;

  const TrendingArtistItem({
    required this.name,
    required this.weight,
    required this.active,
  });

  factory TrendingArtistItem.fromJson(Map<String, dynamic> j) =>
      TrendingArtistItem(
        name: j['name'] as String,
        weight: (j['weight'] as num?)?.toInt() ?? 3,
        active: j['active'] == true,
      );
}

class AdminService {
  SupabaseClient? get _client =>
      Env.isSupabaseConfigured ? Supabase.instance.client : null;

  Future<AdminStats?> getStats() async {
    final client = _client;
    if (client == null) return null;
    try {
      final res = await client.rpc('admin_stats');
      if (res is Map) {
        return AdminStats.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (e) {
      debugPrint('Admin stats error: $e');
    }
    return null;
  }

  Future<List<AdminUserRow>> searchUsers(String query) async {
    final client = _client;
    if (client == null) return [];
    try {
      final res = await client.rpc('admin_search_users', params: {
        'p_query': query.trim(),
        'p_limit': 50,
      });
      if (res is List) {
        return res
            .map((e) =>
                AdminUserRow.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Admin search error: $e');
    }
    return [];
  }

  Future<String?> setRole(String userId, AppRole role) async {
    final client = _client;
    if (client == null) return 'Supabase не настроен';
    try {
      await client.rpc('admin_set_role', params: {
        'p_user_id': userId,
        'p_role': role.name,
      });
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Не удалось изменить роль';
    }
  }

  Future<List<TrendingArtistItem>> getTrendingArtists() async {
    final client = _client;
    if (client == null) return [];
    try {
      final res = await client
          .from('trending_artists')
          .select()
          .order('weight', ascending: false);
      return (res as List)
          .map((e) =>
              TrendingArtistItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Trending load error: $e');
      return [];
    }
  }

  Future<String?> upsertTrending({
    required String name,
    int weight = 3,
    bool active = true,
  }) async {
    final client = _client;
    if (client == null) return 'Supabase не настроен';
    try {
      await client.rpc('admin_upsert_trending', params: {
        'p_name': name.trim(),
        'p_weight': weight,
        'p_active': active,
      });
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (_) {
      return 'Не удалось обновить артиста';
    }
  }
}
