import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_role.dart';
import '../services/auth_service.dart';
import '../services/permissions.dart';
import '../services/player_controller.dart';
import '../services/room_service.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/role_badge.dart';
import '../widgets/track_artwork.dart';
import 'auth/login_screen.dart';
import '../services/locale_service.dart';

class RoomsScreen extends StatefulWidget {
  final AuthService auth;
  final RoomService rooms;
  final PlayerController player;

  const RoomsScreen({
    super.key,
    required this.auth,
    required this.rooms,
    required this.player,
  });

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAuth() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LoginScreen(auth: widget.auth)),
    );
  }

  Future<void> _createRoom() async {
    final allowed = await requireRole(
      context,
      user: widget.auth.profile,
      requiredRole: AppRole.hifi,
      featureName: S.t('Приватные комнаты прослушивания', 'Private listening rooms'),
      onOpenAuth: _openAuth,
    );
    if (!allowed || !mounted) return;

    final roomName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : S.t('Комната', 'Room');
    final err = await widget.rooms.createRoom(
      roomName,
      currentTrack: widget.player.currentTrack,
      isPlaying: widget.player.isPlaying,
      position: widget.player.position,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _joinRoom() async {
    if (!widget.auth.isLoggedIn) {
      await _openAuth();
      return;
    }
    final code = _codeCtrl.text.trim();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.t('Введи 6-значный код комнаты', 'Enter the 6-character room code'))),
      );
      return;
    }
    final err = await widget.rooms.joinRoom(code);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.auth, widget.rooms, widget.player, LocaleService.instance]),
      builder: (context, _) {
        final room = widget.rooms.room;
        final accent = Theme.of(context).colorScheme.primary;

        return Scaffold(
          appBar: AppBar(
            title: Text(S.t('Совместное прослушивание', 'Listening Rooms')),
          ),
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.compactMaxWidth,
              child: room != null
                  ? _buildActiveRoom(context, room, accent)
                  : _buildLobby(context, accent),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLobby(BuildContext context, Color accent) {
    final canCreate = hasMinRole(widget.auth.profile, AppRole.hifi);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AkoryyColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      S.t('Создать комнату', 'Create room'),
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const RoleBadge(role: AppRole.hifi, compact: true),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                S.t('Включай треки у себя — друзья в комнате будут слушать их синхронно в реальном времени.', 'Play tracks on your device — friends in the room hear them synced in real time.'),
                style: TextStyle(
                  fontSize: 13,
                  color: AkoryyColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: AkoryyColors.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    hintText: S.t('Название комнаты', 'Room name'),
                    border: InputBorder.none,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton.icon(
                  onPressed: widget.rooms.isBusy ? null : _createRoom,
                  icon: Icon(
                    canCreate ? Icons.podcasts_rounded : Icons.lock_outline_rounded,
                    size: 18,
                  ),
                  label: Text(canCreate ? S.t('Создать комнату', 'Create room') : S.t('Доступно с Hi-Fi', 'Requires Hi-Fi')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AkoryyColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                S.t('Войти по коду', 'Join by code'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                S.t('Присоединиться к комнате друга может любой авторизованный пользователь.', 'Any signed-in user can join a friend\'s room.'),
                style: TextStyle(
                  fontSize: 13,
                  color: AkoryyColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AkoryyColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AkoryyColors.border),
                      ),
                      child: TextField(
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          hintText: S.t('Код, например K7M9P2', 'Code, e.g. K7M9P2'),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: widget.rooms.isBusy ? null : _joinRoom,
                      child: Text(S.t('Войти', 'Join')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveRoom(
      BuildContext context, ListeningRoom room, Color accent) {
    final isHost = widget.rooms.isHost;
    final members = widget.rooms.members;
    final track = isHost ? widget.player.currentTrack : room.track;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AkoryyColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.podcasts_rounded, color: accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      room.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AkoryyColors.elevated,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isHost ? S.t('Хост', 'Host') : S.t('Слушатель', 'Listener'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: room.code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(S.t('Код ${room.code} скопирован', 'Code ${room.code} copied'))),
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AkoryyColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AkoryyColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            S.t('Код приглашения', 'Invite code'),
                            style: TextStyle(
                              fontSize: 11,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                          Text(
                            room.code,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                            ),
                          ),
                        ],
                      ),
                      const Icon(Icons.copy_rounded, size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (track != null)
                Row(
                  children: [
                    TrackArtwork(track: track, size: 48, borderRadius: 10),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isHost)
                      IconButton(
                        onPressed: widget.player.togglePlayPause,
                        icon: Icon(
                          widget.player.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          size: 36,
                          color: accent,
                        ),
                      ),
                  ],
                )
              else
                Text(
                  S.t('Включи любой трек в поиске или плейлисте — он заиграет у всех участников.', 'Play any track from search or a playlist — it will play for everyone.'),
                  style: TextStyle(
                    fontSize: 13,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          S.t('Участники (${members.length})', 'Members (${members.length})'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AkoryyColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        ...members.map((m) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AkoryyColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AkoryyColors.border),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AkoryyColors.elevated,
                    backgroundImage:
                        m.avatarUrl != null ? NetworkImage(m.avatarUrl!) : null,
                    child: m.avatarUrl == null
                        ? Text(
                            m.username.isNotEmpty
                                ? m.username[0].toUpperCase()
                                : '?',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      m.username,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (m.userId == room.hostId)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(Icons.star_rounded,
                          size: 16, color: Color(0xFFF59E0B)),
                    ),
                  RoleBadge(role: m.role, compact: true),
                ],
              ),
            )),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: widget.rooms.leaveRoom,
          style: OutlinedButton.styleFrom(
            foregroundColor: AkoryyColors.danger,
            side: const BorderSide(color: AkoryyColors.danger),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: Text(isHost ? S.t('Закрыть комнату', 'Close room') : S.t('Выйти из комнаты', 'Leave room')),
        ),
      ],
    );
  }
}
