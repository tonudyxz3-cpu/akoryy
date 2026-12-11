import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

enum AppThemeMode {
  black,
  liquid,
  light;

  static AppThemeMode parse(String? raw) {
    for (final m in AppThemeMode.values) {
      if (m.name == raw) return m;
    }
    return AppThemeMode.black;
  }

  String label({required bool isEn}) => switch (this) {
        AppThemeMode.black => isEn ? 'Black' : 'Чёрная',
        AppThemeMode.liquid => isEn ? 'Liquid' : 'Ликвид',
        AppThemeMode.light => isEn ? 'Light' : 'Светлая',
      };
}

/// Persisted Black / Liquid / Light theme controller.
class ThemeService extends ChangeNotifier {
  static final ThemeService instance = ThemeService._();
  ThemeService._();

  AppThemeMode _mode = AppThemeMode.black;
  String? _currentUserId;
  File? _file;
  bool _initialized = false;

  AppThemeMode get mode => _mode;
  bool get isBlack => _mode == AppThemeMode.black;
  bool get isLiquid => _mode == AppThemeMode.liquid;
  bool get isLight => _mode == AppThemeMode.light;

  Future<void> init({String? userId}) async {
    if (_initialized) return;
    _initialized = true;
    await switchUser(userId, force: true);
  }

  Future<void> switchUser(String? userId, {bool force = false}) async {
    if (!force && _currentUserId == userId && _file != null) return;
    _currentUserId = userId;
    _mode = AppThemeMode.black;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final scope = (userId != null && userId.isNotEmpty) ? userId : 'guest';
      _file = File('${dir.path}/akoryy_theme_$scope.json');
      if (await _file!.exists()) {
        final data = jsonDecode(await _file!.readAsString());
        if (data is Map && data['mode'] is String) {
          _mode = AppThemeMode.parse(data['mode'] as String);
        }
      }
    } catch (e) {
      debugPrint('ThemeService switchUser error: $e');
    }
    notifyListeners();
  }

  Future<void> setMode(AppThemeMode next) async {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    try {
      if (_file == null) {
        final dir = await getApplicationDocumentsDirectory();
        _file = File('${dir.path}/akoryy_theme.json');
      }
      await _file!.writeAsString(jsonEncode({'mode': _mode.name}));
    } catch (e) {
      debugPrint('ThemeService save error: $e');
    }
  }

  Future<void> cycle() {
    final nextIdx = (_mode.index + 1) % AppThemeMode.values.length;
    return setMode(AppThemeMode.values[nextIdx]);
  }
}
