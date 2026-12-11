import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/daily_quest.dart';
import '../models/track.dart';
import 'auth_service.dart';
import 'library_service.dart';

class QuestClaimResult {
  final int rewardXp;
  final int rewardCoins;
  final bool allDone;
  final bool boosted;
  final int streakDays;

  const QuestClaimResult({
    required this.rewardXp,
    required this.rewardCoins,
    required this.allDone,
    required this.boosted,
    required this.streakDays,
  });
}

class QuestService extends ChangeNotifier {
  final AuthService _auth;
  final LibraryService? _library;

  List<DailyQuest> _quests = [];
  bool _isLoading = false;
  String? _claimingId;
  int _lastDislikedArtistCount = 0;

  QuestService({
    required AuthService auth,
    LibraryService? library,
  })  : _auth = auth,
        _library = library {
    _auth.addListener(_onAuthChanged);
    _library?.addListener(_onLibraryChanged);
  }

  List<String> _blockedArtistsList() {
    final lib = _library;
    if (lib == null) return const [];
    final out = <String>{};
    for (final a in lib.blacklistedArtists) {
      if (a.name.trim().isNotEmpty) out.add(a.name.trim());
      if (a.key.trim().isNotEmpty) out.add(a.key.trim());
    }
    out.addAll(lib.dislikedArtists);
    return out.toList(growable: false);
  }

  void _onLibraryChanged() {
    final lib = _library;
    if (lib == null || !_auth.isLoggedIn) return;
    final count = lib.dislikedArtists.length;
    if (count == _lastDislikedArtistCount) return;
    _lastDislikedArtistCount = count;

    final hasBlockedQuest = _quests.any(
      (q) =>
          q.targetArtist != null &&
          !q.isClaimed &&
          lib.isArtistDisliked(q.targetArtist!),
    );
    if (hasBlockedQuest) {
      rerollBlockedArtistQuests();
    }
  }

  List<DailyQuest> get quests => List.unmodifiable(_quests);
  bool get isLoading => _isLoading;
  String? get claimingId => _claimingId;

  int get completedCount => _quests.where((q) => q.isCompleted).length;
  int get unclaimedCount => _quests.where((q) => q.canClaim).length;

  SupabaseClient? get _client {
    if (!Env.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void _onAuthChanged() {
    if (_auth.isLoggedIn) {
      if (_quests.isEmpty && !_isLoading) {
        loadDailyQuests();
      }
    } else {
      _quests = [];
      notifyListeners();
    }
  }

  Future<void> loadDailyQuests() async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn) return;

    _isLoading = true;
    notifyListeners();
    try {
      final blocked = _blockedArtistsList();
      final res = await client.rpc(
        'ensure_daily_quests_v2',
        params: {'p_blocked_artists': blocked},
      );
      if (res is List) {
        _quests = res
            .map((e) => DailyQuest.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      // If any already-generated quest targets a newly blacklisted artist, reroll it immediately.
      if (_library != null &&
          _quests.any((q) =>
              q.targetArtist != null &&
              !q.isClaimed &&
              _library.isArtistDisliked(q.targetArtist!))) {
        await rerollBlockedArtistQuests();
      }
    } catch (e) {
      debugPrint('Load daily quests error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> rerollBlockedArtistQuests() async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn) return;
    final blocked = _blockedArtistsList();
    if (blocked.isEmpty) return;
    try {
      final res = await client.rpc(
        'reroll_blocked_artist_quests',
        params: {'p_blocked_artists': blocked},
      );
      if (res is List) {
        _quests = res
            .map((e) => DailyQuest.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Reroll blocked quests error: $e');
    }
  }

  /// Отправляет прогресс прослушивания на сервер.
  /// Сервер засчитывает трек только после >= 55% длительности (античит).
  Future<void> reportListen({
    required String sessionId,
    required TrackItem track,
    required int durationSec,
    required int listenedSec,
  }) async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn) return;
    if (durationSec <= 0) return;

    try {
      final counted = await client.rpc('report_listen', params: {
        'p_session': sessionId,
        'p_track_id': track.id,
        'p_title': track.title,
        'p_artist': track.artist,
        'p_source': track.source,
        'p_duration_sec': durationSec,
        'p_listened_sec': listenedSec,
      });
      if (counted == true || listenedSec % 30 == 0) {
        await loadDailyQuests();
      }
    } catch (e) {
      debugPrint('Report listen error: $e');
    }
  }

  Future<QuestClaimResult?> claimQuest(String questId) async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn || _claimingId != null) return null;

    _claimingId = questId;
    notifyListeners();
    try {
      final res = await client.rpc('claim_quest', params: {
        'p_quest_id': questId,
      });
      await Future.wait([
        loadDailyQuests(),
        _auth.refreshProfile(),
      ]);
      if (res is Map) {
        final m = Map<String, dynamic>.from(res);
        return QuestClaimResult(
          rewardXp: (m['reward_xp'] as num?)?.toInt() ?? 0,
          rewardCoins: (m['reward_coins'] as num?)?.toInt() ?? 0,
          allDone: m['all_done'] == true,
          boosted: m['boosted'] == true,
          streakDays: (m['streak_days'] as num?)?.toInt() ?? 0,
        );
      }
      return null;
    } catch (e) {
      debugPrint('Claim quest error: $e');
      return null;
    } finally {
      _claimingId = null;
      notifyListeners();
    }
  }

  /// Генерирует UUID v4 для сессии прослушивания трека.
  static String generateUuidV4() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final h = bytes.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _library?.removeListener(_onLibraryChanged);
    super.dispose();
  }
}
