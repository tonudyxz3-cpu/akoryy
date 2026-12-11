import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/permissions.dart';
import '../theme/akoryy_theme.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/role_badge.dart';
import '../services/locale_service.dart';

class AdminPanelScreen extends StatefulWidget {
  final AuthService auth;
  final AdminService admin;

  const AdminPanelScreen({
    super.key,
    required this.auth,
    required this.admin,
  });

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _searchCtrl = TextEditingController();
  final _artistCtrl = TextEditingController();

  AdminStats? _stats;
  List<AdminUserRow> _users = [];
  List<TrendingArtistItem> _trending = [];
  bool _loading = true;
  int _tab = 0; // 0: Пользователи, 1: Тренды

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _artistCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      widget.admin.getStats(),
      widget.admin.searchUsers(_searchCtrl.text),
      widget.admin.getTrendingArtists(),
    ]);
    if (!mounted) return;
    setState(() {
      _stats = res[0] as AdminStats?;
      _users = res[1] as List<AdminUserRow>;
      _trending = res[2] as List<TrendingArtistItem>;
      _loading = false;
    });
  }

  Future<void> _searchUsers() async {
    final users = await widget.admin.searchUsers(_searchCtrl.text);
    if (mounted) setState(() => _users = users);
  }

  Future<void> _changeRole(AdminUserRow user, AppRole newRole) async {
    final err = await widget.admin.setRole(user.id, newRole);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${user.username} → ${newRole.label}')),
    );
    await _loadAll();
  }

  Future<void> _addTrending() async {
    final name = _artistCtrl.text.trim();
    if (name.isEmpty) return;
    final err = await widget.admin.upsertTrending(name: name, weight: 4);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    } else {
      _artistCtrl.clear();
      await _loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isAdmin(widget.auth.profile)) {
      return Scaffold(
        appBar: AppBar(title: Text(S.t('Админ-панель', 'Admin Panel'))),
        body: Center(child: Text(S.t('Доступ только для администратора', 'Admin access only'))),
      );
    }

    final stats = _stats;

    return Scaffold(
      appBar: AppBar(
        title: Text(S.t('Админ-панель', 'Admin Panel')),
        actions: [
          IconButton(
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 1040,
        child: RefreshIndicator(
          onRefresh: _loadAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (stats != null) ...[
                GridView.extent(
                  maxCrossAxisExtent: 260,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 2.3,
                  children: [
                  _StatTile(
                    label: S.t('Пользователей', 'Users'),
                    value: '${stats.usersTotal}',
                    sub: '+${stats.usersNew7d} ${S.t('за 7д', 'in 7d')}',
                  ),
                  _StatTile(
                    label: S.t('Активны сегодня', 'Active today'),
                    value: '${stats.activeToday}',
                    sub: '${stats.listensToday} ${S.t('прослуш.', 'plays')}',
                  ),
                  _StatTile(
                    label: S.t('Квестов сегодня', 'Quests today'),
                    value: '${stats.questsDoneToday}',
                    sub: S.t('выполнено', 'completed'),
                  ),
                  _StatTile(
                    label: S.t('Активные комнаты', 'Active rooms'),
                    value: '${stats.activeRooms}',
                    sub: S.t('онлайн', 'online'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Center(child: Text(S.t('Пользователи', 'Users'))),
                    selected: _tab == 0,
                    onSelected: (_) => setState(() => _tab = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: Center(child: Text(S.t('Тренды (квесты)', 'Trending (quests)'))),
                    selected: _tab == 1,
                    onSelected: (_) => setState(() => _tab = 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_tab == 0) ...[
              Container(
                decoration: BoxDecoration(
                  color: AkoryyColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AkoryyColors.border),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _searchUsers(),
                  onChanged: (_) => _searchUsers(),
                  decoration: InputDecoration(
                    hintText: S.t('Поиск по username...', 'Search by username...'),
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_loading && _users.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_users.isEmpty)
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      S.t('Пользователи не найдены', 'No users found'),
                      style: TextStyle(color: AkoryyColors.textSecondary),
                    ),
                  ),
                )
              else
                ..._users.map((u) {
                  final isSelf = u.id == widget.auth.userId;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: AkoryyColors.elevated,
                          backgroundImage: u.avatarUrl != null
                              ? NetworkImage(u.avatarUrl!)
                              : null,
                          child: u.avatarUrl == null
                              ? Text(
                                  u.username.isNotEmpty
                                      ? u.username[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      u.username,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  RoleBadge(role: u.role, compact: true),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${u.xp} XP · ${u.listensTotal} ${S.t('треков', 'tracks')} · ${S.t('стрик', 'streak')} ${u.streakDays}${S.t('д', 'd')}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isSelf)
                          PopupMenuButton<AppRole>(
                            color: AkoryyColors.elevated,
                            onSelected: (role) => _changeRole(u, role),
                            itemBuilder: (_) => AppRole.values
                                .map((r) => PopupMenuItem(
                                      value: r,
                                      child: Row(
                                        children: [
                                          RoleBadge(role: r, compact: true),
                                          const SizedBox(width: 8),
                                          if (r == u.role)
                                            const Icon(Icons.check_rounded,
                                                size: 16),
                                        ],
                                      ),
                                    ))
                                .toList(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AkoryyColors.elevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AkoryyColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    S.t('Роль', 'Role'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Icon(Icons.arrow_drop_down_rounded, size: 18),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AkoryyColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AkoryyColors.border),
                      ),
                      child: TextField(
                        controller: _artistCtrl,
                        onSubmitted: (_) => _addTrending(),
                        decoration: InputDecoration(
                          hintText: S.t('Добавить артиста в тренды...', 'Add trending artist...'),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _addTrending,
                    child: Text(S.t('Добавить', 'Add')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ..._trending.map((t) => Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.name,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: t.active
                                  ? AkoryyColors.textPrimary
                                  : AkoryyColors.textSecondary,
                            ),
                          ),
                        ),
                        Switch(
                          value: t.active,
                          onChanged: (v) async {
                            await widget.admin.upsertTrending(
                              name: t.name,
                              weight: t.weight,
                              active: v,
                            );
                            await _loadAll();
                          },
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;

  const _StatTile({
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AkoryyColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AkoryyColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AkoryyColors.textSecondary,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
