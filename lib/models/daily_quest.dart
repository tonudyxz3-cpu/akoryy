import '../services/locale_service.dart';
class DailyQuest {
  final String id;
  final String slot; // activity | personal | trending
  final String kind; // tracks_count | listen_seconds | artist_tracks
  final String title;
  final String? targetArtist;
  final int targetValue;
  final int progress;
  final int rewardXp;
  final int rewardCoins;
  final DateTime? completedAt;
  final DateTime? claimedAt;

  const DailyQuest({
    required this.id,
    required this.slot,
    required this.kind,
    required this.title,
    this.targetArtist,
    required this.targetValue,
    required this.progress,
    required this.rewardXp,
    required this.rewardCoins,
    this.completedAt,
    this.claimedAt,
  });

  bool get isCompleted => completedAt != null;
  bool get isClaimed => claimedAt != null;
  bool get canClaim => isCompleted && !isClaimed;
  double get fraction =>
      targetValue <= 0 ? 0 : (progress / targetValue).clamp(0.0, 1.0);

  String get progressLabel {
    if (kind == 'listen_seconds') {
      return '${progress ~/ 60} / ${targetValue ~/ 60} ${S.t('мин', 'min')}';
    }
    return '$progress / $targetValue';
  }

  String get slotLabel => switch (slot) {
        'activity' => S.t('Активность', 'Activity'),
        'personal' => S.t('Для тебя', 'For you'),
        _ => S.t('В тренде', 'Trending'),
      };

  String get localizedTitle {
    if (!LocaleService.instance.isEn) return title;
    if (kind == 'listen_seconds') {
      final mins = (targetValue / 60).round();
      return 'Listen for $mins min';
    }
    if (kind == 'artist_tracks' && targetArtist != null && targetArtist!.isNotEmpty) {
      return slot == 'trending'
          ? 'Trending: listen to $targetValue tracks by $targetArtist'
          : 'Listen to $targetValue tracks by $targetArtist';
    }
    if (kind == 'tracks_count') {
      return 'Listen to $targetValue tracks';
    }
    return title;
  }

  factory DailyQuest.fromJson(Map<String, dynamic> j) {
    DateTime? d(dynamic v) => v == null ? null : DateTime.tryParse('$v');
    return DailyQuest(
      id: j['id'] as String,
      slot: j['slot'] as String,
      kind: j['kind'] as String,
      title: j['title'] as String,
      targetArtist: j['target_artist'] as String?,
      targetValue: (j['target_value'] as num).toInt(),
      progress: (j['progress'] as num?)?.toInt() ?? 0,
      rewardXp: (j['reward_xp'] as num?)?.toInt() ?? 0,
      rewardCoins: (j['reward_coins'] as num?)?.toInt() ?? 0,
      completedAt: d(j['completed_at']),
      claimedAt: d(j['claimed_at']),
    );
  }
}
