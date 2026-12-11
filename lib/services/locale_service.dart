import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Persisted RU / EN localization controller.
class LocaleService extends ChangeNotifier {
  static final LocaleService instance = LocaleService._();
  LocaleService._();

  String _lang = 'ru'; // 'ru' | 'en'
  File? _file;
  bool _initialized = false;

  String get lang => _lang;
  bool get isEn => _lang == 'en';
  bool get isRu => _lang == 'ru';

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/akoryy_locale.json');
      if (await _file!.exists()) {
        final data = jsonDecode(await _file!.readAsString());
        if (data is Map && (data['lang'] == 'en' || data['lang'] == 'ru')) {
          _lang = data['lang'] as String;
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('LocaleService init error: $e');
    }
  }

  Future<void> setLang(String code) async {
    final normalized = code == 'en' ? 'en' : 'ru';
    if (_lang == normalized) return;
    _lang = normalized;
    notifyListeners();
    try {
      if (_file == null) {
        final dir = await getApplicationDocumentsDirectory();
        _file = File('${dir.path}/akoryy_locale.json');
      }
      await _file!.writeAsString(jsonEncode({'lang': _lang}));
    } catch (e) {
      debugPrint('LocaleService save error: $e');
    }
  }

  Future<void> toggle() => setLang(isEn ? 'ru' : 'en');
}

/// Concise bilingual string helper: `S.t('Поиск', 'Search')`.
class S {
  static String t(String ru, String en) =>
      LocaleService.instance.isEn ? en : ru;
}
