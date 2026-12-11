import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EqPreset {
  final String id;
  final String nameRu;
  final String nameEn;
  final List<double> gainsDb;
  final double bassBoost;
  final bool isCustom;

  const EqPreset({
    required this.id,
    required this.nameRu,
    required this.nameEn,
    required this.gainsDb,
    this.bassBoost = 0.0,
    this.isCustom = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameRu': nameRu,
        'nameEn': nameEn,
        'gainsDb': gainsDb,
        'bassBoost': bassBoost,
        'isCustom': isCustom,
      };

  factory EqPreset.fromJson(Map<String, dynamic> map) => EqPreset(
        id: (map['id'] as String?) ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
        nameRu: (map['nameRu'] as String?) ?? 'Мой пресет',
        nameEn: (map['nameEn'] as String?) ?? (map['nameRu'] as String?) ?? 'Custom',
        gainsDb: ((map['gainsDb'] as List?) ?? const [0, 0, 0, 0, 0])
            .map((e) => (e as num).toDouble())
            .toList(),
        bassBoost: ((map['bassBoost'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
        isCustom: true,
      );
}

class EqAchievement {
  final String id;
  final String titleRu;
  final String titleEn;
  final String descRu;
  final String descEn;
  final int progress;
  final int target;
  final int rewardXp;
  final int rewardCoins;
  final bool isClaimed;

  const EqAchievement({
    required this.id,
    required this.titleRu,
    required this.titleEn,
    required this.descRu,
    required this.descEn,
    required this.progress,
    required this.target,
    required this.rewardXp,
    required this.rewardCoins,
    required this.isClaimed,
  });

  bool get isUnlocked => progress >= target;
  bool get canClaim => isUnlocked && !isClaimed;
  double get fraction => target <= 0 ? 1.0 : (progress / target).clamp(0.0, 1.0);
}

/// Crash-safe native Android 5-band Equalizer + BassBoost controller
/// with built-in/custom presets and gamification achievements.
class EqualizerService extends ChangeNotifier {
  EqualizerService._();
  static final EqualizerService instance = EqualizerService._();

  static const _channel = MethodChannel('com.example.akoryy/equalizer');
  static const _prefsKey = 'akoryy_eq_state_v1';

  static const List<EqPreset> presets = [
    EqPreset(
      id: 'flat',
      nameRu: 'По умолчанию',
      nameEn: 'Flat',
      gainsDb: [0.0, 0.0, 0.0, 0.0, 0.0],
      bassBoost: 0.0,
    ),
    EqPreset(
      id: 'bass',
      nameRu: 'Bass Boost',
      nameEn: 'Bass Boost',
      gainsDb: [6.5, 4.0, 0.0, 1.0, 2.0],
      bassBoost: 0.65,
    ),
    EqPreset(
      id: 'vocal',
      nameRu: 'Вокал',
      nameEn: 'Vocal',
      gainsDb: [-2.0, 1.0, 4.5, 3.5, 1.0],
      bassBoost: 0.0,
    ),
    EqPreset(
      id: 'rock',
      nameRu: 'Rock',
      nameEn: 'Rock',
      gainsDb: [4.0, 1.5, -1.0, 3.0, 4.0],
      bassBoost: 0.20,
    ),
    EqPreset(
      id: 'pop',
      nameRu: 'Pop',
      nameEn: 'Pop',
      gainsDb: [2.0, 3.5, 1.5, 2.5, 1.5],
      bassBoost: 0.15,
    ),
    EqPreset(
      id: 'electronic',
      nameRu: 'Electronic',
      nameEn: 'Electronic',
      gainsDb: [5.0, 2.0, -1.5, 3.0, 4.5],
      bassBoost: 0.35,
    ),
    EqPreset(
      id: 'acoustic',
      nameRu: 'Акустика',
      nameEn: 'Acoustic',
      gainsDb: [2.5, 1.5, 2.0, 2.5, 1.0],
      bassBoost: 0.05,
    ),
    EqPreset(
      id: 'night',
      nameRu: 'Ночной режим',
      nameEn: 'Night Mode',
      gainsDb: [2.5, 1.0, -1.0, -1.5, -2.5],
      bassBoost: 0.15,
    ),
    EqPreset(
      id: 'hiphop',
      nameRu: 'Hip-Hop',
      nameEn: 'Hip-Hop',
      gainsDb: [5.5, 3.0, -1.0, 2.0, 3.5],
      bassBoost: 0.45,
    ),
  ];

  bool _loaded = false;
  String? _currentUserId;
  bool _enabled = false;
  String _presetId = 'flat';
  List<double> _gainsDb = [0.0, 0.0, 0.0, 0.0, 0.0];
  double _bassBoost = 0.0;
  List<EqPreset> _customPresets = [];

  // Gamification tracking
  bool _everEnabled = false;
  Set<String> _triedPresetIds = {};
  int _customPresetsCreated = 0;
  bool _bassMasterReached = false;
  Set<String> _claimedAchievementIds = {};
  int _earnedBonusXp = 0;
  int _earnedBonusCoins = 0;

  int _sessionId = 0;
  bool _isAttached = false;
  double _minDb = -12.0;
  double _maxDb = 12.0;
  List<int> _freqsHz = [60, 230, 910, 3600, 14000];

  bool get enabled => _enabled;
  String get presetId => _presetId;
  List<double> get gainsDb => List.unmodifiable(_gainsDb);
  double get bassBoost => _bassBoost;
  List<EqPreset> get customPresets => List.unmodifiable(_customPresets);
  List<EqPreset> get allPresets => [...presets, ..._customPresets];
  bool get isAttached => _isAttached;
  int get sessionId => _sessionId;
  double get minDb => _minDb;
  double get maxDb => _maxDb;
  List<int> get freqsHz => List.unmodifiable(_freqsHz);
  int get earnedBonusXp => _earnedBonusXp;
  int get earnedBonusCoins => _earnedBonusCoins;

  List<EqAchievement> get achievements => [
        EqAchievement(
          id: 'eq_first_enable',
          titleRu: 'Первая настройка',
          titleEn: 'First Tune',
          descRu: 'Включите эквалайзер впервые',
          descEn: 'Enable the equalizer for the first time',
          progress: _everEnabled ? 1 : 0,
          target: 1,
          rewardXp: 25,
          rewardCoins: 15,
          isClaimed: _claimedAchievementIds.contains('eq_first_enable'),
        ),
        EqAchievement(
          id: 'eq_presets_3',
          titleRu: 'Исследователь звука',
          titleEn: 'Sound Explorer',
          descRu: 'Протестируйте 3 разных пресета',
          descEn: 'Try 3 different EQ presets',
          progress: _triedPresetIds.length.clamp(0, 3),
          target: 3,
          rewardXp: 40,
          rewardCoins: 25,
          isClaimed: _claimedAchievementIds.contains('eq_presets_3'),
        ),
        EqAchievement(
          id: 'eq_presets_6',
          titleRu: 'Аудиофил',
          titleEn: 'Audiophile',
          descRu: 'Протестируйте 6 разных пресетов',
          descEn: 'Try 6 different EQ presets',
          progress: _triedPresetIds.length.clamp(0, 6),
          target: 6,
          rewardXp: 75,
          rewardCoins: 50,
          isClaimed: _claimedAchievementIds.contains('eq_presets_6'),
        ),
        EqAchievement(
          id: 'eq_custom_1',
          titleRu: 'Звукорежиссёр',
          titleEn: 'Sound Engineer',
          descRu: 'Создайте и сохраните свой пресет',
          descEn: 'Create and save a custom preset',
          progress: _customPresetsCreated > 0 ? 1 : 0,
          target: 1,
          rewardXp: 60,
          rewardCoins: 40,
          isClaimed: _claimedAchievementIds.contains('eq_custom_1'),
        ),
        EqAchievement(
          id: 'eq_bass_master',
          titleRu: 'Бас-мастер',
          titleEn: 'Bass Master',
          descRu: 'Настройте Bass Boost выше 50%',
          descEn: 'Set Bass Boost above 50%',
          progress: _bassMasterReached ? 1 : 0,
          target: 1,
          rewardXp: 35,
          rewardCoins: 20,
          isClaimed: _claimedAchievementIds.contains('eq_bass_master'),
        ),
      ];

  int get unlockedAchievementsCount =>
      achievements.where((a) => a.isUnlocked).length;
  int get unclaimedAchievementsCount =>
      achievements.where((a) => a.canClaim).length;

  Future<EqAchievement?> claimAchievement(String id) async {
    final target = achievements.where((a) => a.id == id).firstOrNull;
    if (target == null || !target.canClaim) return null;
    _claimedAchievementIds.add(id);
    _earnedBonusXp += target.rewardXp;
    _earnedBonusCoins += target.rewardCoins;
    notifyListeners();
    await _save();
    return target;
  }

  String formatFreq(int hz) {
    if (hz >= 1000) {
      final khz = hz / 1000.0;
      return khz == khz.roundToDouble()
          ? '${khz.round()}k'
          : '${khz.toStringAsFixed(1)}k';
    }
    return '$hz';
  }

  String activeLabel({bool isEn = false}) {
    if (!_enabled) return isEn ? 'Off' : 'Выкл';
    for (final p in allPresets) {
      if (p.id == _presetId) return isEn ? p.nameEn : p.nameRu;
    }
    return isEn ? 'Custom' : 'Свой';
  }

  String get _scopedPrefsKey {
    final scope = (_currentUserId != null && _currentUserId!.isNotEmpty)
        ? _currentUserId!
        : 'guest';
    return '${_prefsKey}_$scope';
  }

  Future<void> load({String? userId}) async {
    if (_loaded && userId == _currentUserId) return;
    _loaded = true;
    await switchUser(userId, force: true);
  }

  Future<void> switchUser(String? userId, {bool force = false}) async {
    if (!force && _currentUserId == userId) return;
    _currentUserId = userId;
    _enabled = false;
    _presetId = 'flat';
    _gainsDb = List<double>.filled(_freqsHz.length, 0.0);
    _bassBoost = 0.0;
    _customPresets = [];
    _everEnabled = false;
    _triedPresetIds = {};
    _customPresetsCreated = 0;
    _bassMasterReached = false;
    _claimedAchievementIds = {};
    _earnedBonusXp = 0;
    _earnedBonusCoins = 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_scopedPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _enabled = map['enabled'] == true;
        _presetId = (map['presetId'] as String?) ?? 'flat';
        _bassBoost = ((map['bassBoost'] as num?)?.toDouble() ?? 0.0)
            .clamp(0.0, 1.0);
        final list = (map['gainsDb'] as List?)
            ?.map((e) => (e as num).toDouble().clamp(-12.0, 12.0))
            .toList();
        if (list != null && list.length >= _gainsDb.length) {
          _gainsDb = list.take(_gainsDb.length).toList();
        }
        final customRaw = (map['customPresets'] as List?) ?? const [];
        _customPresets = customRaw
            .whereType<Map>()
            .map((m) => EqPreset.fromJson(Map<String, dynamic>.from(m)))
            .toList();

        _everEnabled = map['everEnabled'] == true || _enabled;
        _triedPresetIds = ((map['triedPresetIds'] as List?) ?? const [])
            .map((e) => e.toString())
            .toSet();
        _customPresetsCreated =
            (map['customPresetsCreated'] as num?)?.toInt() ??
                _customPresets.length;
        _bassMasterReached =
            map['bassMasterReached'] == true || _bassBoost > 0.5;
        _claimedAchievementIds =
            ((map['claimedAchievementIds'] as List?) ?? const [])
                .map((e) => e.toString())
                .toSet();
        _earnedBonusXp = (map['earnedBonusXp'] as num?)?.toInt() ?? 0;
        _earnedBonusCoins = (map['earnedBonusCoins'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    notifyListeners();
    if (_sessionId > 0) {
      await _applyNative();
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _scopedPrefsKey,
        jsonEncode({
          'enabled': _enabled,
          'presetId': _presetId,
          'gainsDb': _gainsDb,
          'bassBoost': _bassBoost,
          'customPresets': _customPresets.map((p) => p.toJson()).toList(),
          'everEnabled': _everEnabled,
          'triedPresetIds': _triedPresetIds.toList(),
          'customPresetsCreated': _customPresetsCreated,
          'bassMasterReached': _bassMasterReached,
          'claimedAchievementIds': _claimedAchievementIds.toList(),
          'earnedBonusXp': _earnedBonusXp,
          'earnedBonusCoins': _earnedBonusCoins,
        }),
      );
    } catch (_) {}
  }

  Future<void> bindAudioSession(int? sessionId) async {
    if (sessionId == null || sessionId <= 0) return;
    if (sessionId == _sessionId && _isAttached) {
      await _applyNative();
      return;
    }
    _sessionId = sessionId;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'attach',
        {'sessionId': sessionId},
      );
      if (res != null && res['supported'] == true) {
        _isAttached = true;
        final minMb = (res['minMb'] as num?)?.toInt() ?? -1200;
        final maxMb = (res['maxMb'] as num?)?.toInt() ?? 1200;
        _minDb = (minMb / 100.0).clamp(-15.0, -6.0);
        _maxDb = (maxMb / 100.0).clamp(6.0, 15.0);
        final freqs = (res['freqsHz'] as List?)
            ?.map((e) => (e as num).toInt())
            .toList();
        if (freqs != null && freqs.isNotEmpty) {
          _freqsHz = freqs;
          if (_gainsDb.length != freqs.length) {
            final resized = List<double>.filled(freqs.length, 0.0);
            for (int i = 0; i < resized.length && i < _gainsDb.length; i++) {
              resized[i] = _gainsDb[i];
            }
            _gainsDb = resized;
          }
        }
        await _applyNative();
        notifyListeners();
      } else {
        _isAttached = false;
      }
    } catch (_) {
      _isAttached = false;
    }
  }

  Future<void> _applyNative() async {
    if (_sessionId <= 0) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final bandsMb = _gainsDb
          .map((db) => (db * 100).round())
          .toList(growable: false);
      final bassStrength = (_bassBoost * 1000).round().clamp(0, 1000);
      final ok = await _channel.invokeMethod<bool>('apply', {
        'sessionId': _sessionId,
        'enabled': _enabled,
        'bandsMb': bandsMb,
        'bassStrength': bassStrength,
      });
      if (ok == true) _isAttached = true;
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (value) _everEnabled = true;
    notifyListeners();
    await _save();
    await _applyNative();
  }

  Future<void> selectPreset(EqPreset preset) async {
    _presetId = preset.id;
    _enabled = true;
    _everEnabled = true;
    _triedPresetIds.add(preset.id);
    final next = List<double>.filled(_gainsDb.length, 0.0);
    for (int i = 0; i < next.length && i < preset.gainsDb.length; i++) {
      next[i] = preset.gainsDb[i].clamp(_minDb, _maxDb);
    }
    _gainsDb = next;
    _bassBoost = preset.bassBoost;
    if (_bassBoost > 0.5) _bassMasterReached = true;
    notifyListeners();
    await _save();
    await _applyNative();
  }

  Future<EqPreset> saveCustomPreset(String rawName) async {
    final clean = rawName.trim().isEmpty ? 'Мой пресет' : rawName.trim();
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final preset = EqPreset(
      id: id,
      nameRu: clean,
      nameEn: clean,
      gainsDb: List<double>.from(_gainsDb),
      bassBoost: _bassBoost,
      isCustom: true,
    );
    _customPresets.add(preset);
    _presetId = id;
    _enabled = true;
    _everEnabled = true;
    _customPresetsCreated++;
    _triedPresetIds.add(id);
    notifyListeners();
    await _save();
    await _applyNative();
    return preset;
  }

  Future<void> deleteCustomPreset(String id) async {
    _customPresets.removeWhere((p) => p.id == id);
    if (_presetId == id) {
      _presetId = 'custom';
    }
    notifyListeners();
    await _save();
  }

  Future<void> setBandGain(int index, double db) async {
    if (index < 0 || index >= _gainsDb.length) return;
    _gainsDb[index] = db.clamp(_minDb, _maxDb);
    _presetId = 'custom';
    if (!_enabled) {
      _enabled = true;
      _everEnabled = true;
    }
    notifyListeners();
    await _save();
    await _applyNative();
  }

  Future<void> setBassBoost(double value) async {
    _bassBoost = value.clamp(0.0, 1.0);
    _presetId = 'custom';
    if (!_enabled && _bassBoost > 0) {
      _enabled = true;
      _everEnabled = true;
    }
    if (_bassBoost > 0.5) _bassMasterReached = true;
    notifyListeners();
    await _save();
    await _applyNative();
  }

  Future<void> reset() async {
    _presetId = 'flat';
    _gainsDb = List<double>.filled(_gainsDb.length, 0.0);
    _bassBoost = 0.0;
    notifyListeners();
    await _save();
    await _applyNative();
  }
}
