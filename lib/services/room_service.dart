import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/app_role.dart';
import '../models/track.dart';
import 'auth_service.dart';

class ListeningRoom {
  final String id;
  final String code;
  final String name;
  final String hostId;
  final TrackItem? track;
  final bool isPlaying;
  final int positionMs;
  final DateTime stateUpdatedAt;
  final bool closed;

  const ListeningRoom({
    required this.id,
    required this.code,
    required this.name,
    required this.hostId,
    this.track,
    required this.isPlaying,
    required this.positionMs,
    required this.stateUpdatedAt,
    required this.closed,
  });

  factory ListeningRoom.fromJson(Map<String, dynamic> j) {
    final rawTrack = j['track'];
    TrackItem? parsedTrack;
    if (rawTrack is Map) {
      try {
        parsedTrack = TrackItem.fromJson(Map<String, dynamic>.from(rawTrack));
      } catch (_) {}
    }
    return ListeningRoom(
      id: j['id'] as String,
      code: j['code'] as String,
      name: (j['name'] as String?) ?? 'Комната',
      hostId: j['host_id'] as String,
      track: parsedTrack,
      isPlaying: j['is_playing'] == true,
      positionMs: (j['position_ms'] as num?)?.toInt() ?? 0,
      stateUpdatedAt:
          DateTime.tryParse('${j['state_updated_at']}')?.toUtc() ??
              DateTime.now().toUtc(),
      closed: j['closed'] == true,
    );
  }

  Duration estimatedPosition() {
    if (!isPlaying) return Duration(milliseconds: positionMs);
    final elapsed = DateTime.now().toUtc().difference(stateUpdatedAt);
    final totalMs = positionMs + (elapsed.inMilliseconds > 0 ? elapsed.inMilliseconds : 0);
    return Duration(milliseconds: totalMs);
  }
}

class RoomMember {
  final String userId;
  final String username;
  final String? avatarUrl;
  final AppRole role;

  const RoomMember({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.role,
  });

  factory RoomMember.fromJson(Map<String, dynamic> j) => RoomMember(
        userId: j['user_id'] as String,
        username: (j['username'] as String?) ?? 'user',
        avatarUrl: j['avatar_url'] as String?,
        role: AppRole.parse(j['role'] as String?),
      );
}

class RoomService extends ChangeNotifier {
  final AuthService _auth;

  ListeningRoom? _room;
  List<RoomMember> _members = [];
  bool _isBusy = false;
  RealtimeChannel? _channel;
  DateTime _lastHostPush = DateTime.fromMillisecondsSinceEpoch(0);

  /// Вызывается у гостей комнаты при изменении трека/паузы/позиции хостом.
  Future<void> Function(ListeningRoom room)? onRemoteRoomState;

  RoomService({required AuthService auth}) : _auth = auth {
    _auth.addListener(_onAuthChanged);
  }

  ListeningRoom? get room => _room;
  List<RoomMember> get members => List.unmodifiable(_members);
  bool get isInRoom => _room != null;
  bool get isHost => _room != null && _room!.hostId == _auth.userId;
  bool get isBusy => _isBusy;

  SupabaseClient? get _client {
    if (!Env.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void _onAuthChanged() {
    if (!_auth.isLoggedIn && _room != null) {
      _cleanupLocal();
    }
  }

  Future<String?> createRoom(
    String name, {
    TrackItem? currentTrack,
    bool isPlaying = false,
    Duration position = Duration.zero,
  }) async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn) return 'Требуется вход';

    _isBusy = true;
    notifyListeners();
    try {
      final res = await client.rpc('create_room', params: {'p_name': name});
      final created = ListeningRoom.fromJson(Map<String, dynamic>.from(res as Map));
      _room = created;
      await _subscribeRoom(created.id);
      await _loadMembers(created.id);
      if (currentTrack != null) {
        await pushHostState(
          track: currentTrack,
          isPlaying: isPlaying,
          position: position,
          force: true,
        );
      }
      notifyListeners();
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Не удалось создать комнату';
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<String?> joinRoom(String code) async {
    final client = _client;
    if (client == null || !_auth.isLoggedIn) return 'Требуется вход';

    _isBusy = true;
    notifyListeners();
    try {
      final res = await client.rpc(
        'join_room',
        params: {'p_code': code.trim().toUpperCase()},
      );
      final joined = ListeningRoom.fromJson(Map<String, dynamic>.from(res as Map));
      _room = joined;
      await _subscribeRoom(joined.id);
      await _loadMembers(joined.id);
      notifyListeners();
      if (!isHost && joined.track != null) {
        await onRemoteRoomState?.call(joined);
      }
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Не удалось войти в комнату';
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> leaveRoom() async {
    final client = _client;
    final current = _room;
    _cleanupLocal();
    if (client != null && current != null) {
      try {
        await client.rpc('leave_room', params: {'p_room_id': current.id});
      } catch (e) {
        debugPrint('Leave room error: $e');
      }
    }
  }

  /// Хост отправляет состояние плеера в комнату.
  Future<void> pushHostState({
    required TrackItem? track,
    required bool isPlaying,
    required Duration position,
    bool force = false,
  }) async {
    final client = _client;
    final current = _room;
    if (client == null || current == null || !isHost) return;

    final now = DateTime.now();
    if (!force && now.difference(_lastHostPush).inMilliseconds < 600) return;
    _lastHostPush = now;

    try {
      await client.from('rooms').update({
        'track': track?.toJson(),
        'is_playing': isPlaying,
        'position_ms': position.inMilliseconds,
      }).eq('id', current.id);
    } catch (e) {
      debugPrint('Push room state error: $e');
    }
  }

  Future<void> _subscribeRoom(String roomId) async {
    final client = _client;
    if (client == null) return;
    await _channel?.unsubscribe();

    _channel = client
        .channel('room_$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: roomId,
          ),
          callback: (payload) {
            final updated = ListeningRoom.fromJson(payload.newRecord);
            if (updated.closed) {
              _cleanupLocal();
              return;
            }
            _room = updated;
            notifyListeners();
            if (!isHost) {
              onRemoteRoomState?.call(updated);
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: roomId,
          ),
          callback: (_) => _loadMembers(roomId),
        )
        .subscribe();
  }

  Future<void> _loadMembers(String roomId) async {
    final client = _client;
    if (client == null) return;
    try {
      final res =
          await client.rpc('room_member_list', params: {'p_room_id': roomId});
      if (res is List) {
        _members = res
            .map((e) => RoomMember.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Load room members error: $e');
    }
  }

  void _cleanupLocal() {
    _channel?.unsubscribe();
    _channel = null;
    _room = null;
    _members = [];
    notifyListeners();
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _channel?.unsubscribe();
    super.dispose();
  }
}
