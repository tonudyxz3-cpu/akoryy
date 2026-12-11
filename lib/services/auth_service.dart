import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/user_profile.dart';

class SignUpResult {
  final String? error;
  final bool needsEmailVerification;

  const SignUpResult({
    this.error,
    this.needsEmailVerification = false,
  });

  bool get isOk => error == null;
}

class AuthService extends ChangeNotifier {
  UserProfile? _profile;
  bool _isLoading = false;
  bool _initialized = false;
  StreamSubscription<AuthState>? _authSub;

  UserProfile? get profile => _profile;
  bool get isLoggedIn => _profile != null;
  bool get isLoading => _isLoading;
  bool get isConfigured => Env.isSupabaseConfigured;
  String? get userId => _profile?.id;

  SupabaseClient? get _client =>
      Env.isSupabaseConfigured ? Supabase.instance.client : null;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final client = _client;
    if (client == null) return;

    _authSub = client.auth.onAuthStateChange.listen((data) {
      if (data.session != null) {
        refreshProfile();
      } else {
        _profile = null;
        notifyListeners();
      }
    });

    if (client.auth.currentSession != null) {
      await refreshProfile();
    }
  }

  Future<void> refreshProfile() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      _profile = null;
      notifyListeners();
      return;
    }

    try {
      final row = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (row != null) {
        _profile = UserProfile.fromJson(row, email: user.email);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Profile load error: $e');
    }
  }

  Future<bool> isUsernameAvailable(String username) async {
    final client = _client;
    if (client == null) return false;
    try {
      final res = await client.rpc(
        'username_available',
        params: {'p_username': username.trim()},
      );
      return res == true;
    } catch (_) {
      return true;
    }
  }

  /// Регистрация. Если в Supabase включено подтверждение email,
  /// автоматически отправляется письмо с кодом и возвращается needsEmailVerification = true.
  Future<SignUpResult> signUp({
    required String username,
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      return const SignUpResult(
        error: 'Supabase не настроен. Добавь SUPABASE_URL и SUPABASE_ANON_KEY в .env',
      );
    }

    final cleanUser = username.trim();
    final cleanEmail = email.trim().toLowerCase();

    _isLoading = true;
    notifyListeners();
    try {
      final available = await isUsernameAvailable(cleanUser);
      if (!available) {
        return SignUpResult(error: 'Логин «$cleanUser» уже занят');
      }

      final res = await client.auth.signUp(
        email: cleanEmail,
        password: password,
        data: {'username': cleanUser},
      );

      if (res.user == null) {
        return const SignUpResult(error: 'Не удалось создать аккаунт');
      }

      // Если включено подтверждение почты, сессия ещё не выдана — ждём ввод 6-значного кода
      if (res.session == null) {
        return const SignUpResult(needsEmailVerification: true);
      }

      // Ждём триггер создания профиля и подгружаем его
      for (int i = 0; i < 4; i++) {
        await refreshProfile();
        if (_profile != null) break;
        await Future.delayed(const Duration(milliseconds: 250));
      }
      return const SignUpResult();
    } on AuthException catch (e) {
      return SignUpResult(error: _mapError(e.message));
    } on PostgrestException catch (e) {
      return SignUpResult(error: _mapError(e.message));
    } on SocketException {
      return const SignUpResult(error: 'Нет подключения к интернету');
    } catch (e) {
      return SignUpResult(error: _mapError(e.toString()));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Подтверждение регистрации 6-значным кодом из письма.
  Future<String?> verifySignupCode({
    required String email,
    required String code,
  }) async {
    final client = _client;
    if (client == null) return 'Supabase не настроен';

    _isLoading = true;
    notifyListeners();
    try {
      await client.auth.verifyOTP(
        type: OtpType.signup,
        email: email.trim().toLowerCase(),
        token: code.trim(),
      );
      for (int i = 0; i < 4; i++) {
        await refreshProfile();
        if (_profile != null) break;
        await Future.delayed(const Duration(milliseconds: 250));
      }
      return null;
    } on AuthException catch (e) {
      return _mapError(e.message);
    } on SocketException {
      return 'Нет подключения к интернету';
    } catch (e) {
      return _mapError(e.toString());
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Повторная отправка письма с кодом подтверждения.
  Future<String?> resendSignupCode(String email) async {
    final client = _client;
    if (client == null) return 'Supabase не настроен';
    try {
      await client.auth.resend(
        type: OtpType.signup,
        email: email.trim().toLowerCase(),
      );
      return null;
    } on AuthException catch (e) {
      return _mapError(e.message);
    } on SocketException {
      return 'Нет подключения к интернету';
    } catch (e) {
      return _mapError(e.toString());
    }
  }

  /// Резолвит email по логину (для экрана подтверждения, если пользователь ввёл логин).
  Future<String?> resolveEmail(String loginOrEmail) async {
    final input = loginOrEmail.trim();
    if (input.contains('@')) return input.toLowerCase();
    final client = _client;
    if (client == null) return null;
    try {
      final res = await client.rpc('email_for_login', params: {'p_login': input});
      return res is String && res.isNotEmpty ? res.toLowerCase() : null;
    } catch (_) {
      return null;
    }
  }

  /// Вход по логину или email. Возвращает текст ошибки или null при успехе.
  Future<String?> signIn({
    required String loginOrEmail,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      return 'Supabase не настроен. Добавь SUPABASE_URL и SUPABASE_ANON_KEY в .env';
    }

    final input = loginOrEmail.trim();
    _isLoading = true;
    notifyListeners();
    try {
      String email = input;
      if (!input.contains('@')) {
        final resolved = await client.rpc(
          'email_for_login',
          params: {'p_login': input},
        );
        if (resolved == null || (resolved as String).isEmpty) {
          return 'Неверный логин или пароль';
        }
        email = resolved;
      }

      await client.auth.signInWithPassword(
        email: email.toLowerCase(),
        password: password,
      );
      await refreshProfile();
      return null;
    } on AuthException catch (e) {
      return _mapError(e.message);
    } on PostgrestException catch (e) {
      return _mapError(e.message);
    } on SocketException {
      return 'Нет подключения к интернету';
    } catch (e) {
      return _mapError(e.toString());
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Запускает сессию входа через Telegram-бота (Edge Function `telegram-auth`).
  Future<({String? token, String? botUrl, String? error})>
      startTelegramAuth() async {
    if (!Env.isSupabaseConfigured) {
      return (token: null, botUrl: null, error: 'Supabase не настроен');
    }
    try {
      final res = await http
          .post(
            Uri.parse('${Env.supabaseUrl}/functions/v1/telegram-auth'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': Env.supabaseAnonKey,
            },
            body: jsonEncode({'action': 'start'}),
          )
          .timeout(const Duration(seconds: 12));

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['token'] == null) {
        return (
          token: null,
          botUrl: null,
          error: (data['error'] as String?) ?? 'Не удалось запустить вход через Telegram',
        );
      }
      return (
        token: data['token'] as String,
        botUrl: data['bot_url'] as String,
        error: null,
      );
    } on SocketException {
      return (token: null, botUrl: null, error: 'Нет подключения к интернету');
    } catch (e) {
      return (token: null, botUrl: null, error: 'Ошибка соединения: $e');
    }
  }

  /// Проверяет статус входа через Telegram-бота.
  /// Возвращает: 'approved' | 'pending' | 'expired'
  Future<String> pollTelegramAuth(String token) async {
    final client = _client;
    if (client == null) return 'expired';
    try {
      final res = await http
          .post(
            Uri.parse('${Env.supabaseUrl}/functions/v1/telegram-auth'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': Env.supabaseAnonKey,
            },
            body: jsonEncode({'action': 'poll', 'token': token}),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return 'pending';
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final status = (data['status'] as String?) ?? 'pending';
      if (status == 'approved' && data['token_hash'] is String) {
        await client.auth.verifyOTP(
          type: OtpType.magiclink,
          tokenHash: data['token_hash'] as String,
        );
        for (int i = 0; i < 4; i++) {
          await refreshProfile();
          if (_profile != null) break;
          await Future.delayed(const Duration(milliseconds: 250));
        }
        return 'approved';
      }
      return status;
    } catch (_) {
      return 'pending';
    }
  }

  /// Запускает сессию привязки Telegram к уже созданному аккаунту (логин/пароль).
  Future<({String? token, String? botUrl, String? error})>
      startTelegramLink() async {
    final client = _client;
    final accessToken = client?.auth.currentSession?.accessToken;
    if (!Env.isSupabaseConfigured || accessToken == null) {
      return (token: null, botUrl: null, error: 'Требуется вход в аккаунт');
    }
    try {
      final res = await http
          .post(
            Uri.parse('${Env.supabaseUrl}/functions/v1/telegram-auth'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': Env.supabaseAnonKey,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({'action': 'start', 'mode': 'link'}),
          )
          .timeout(const Duration(seconds: 12));

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['token'] == null) {
        return (
          token: null,
          botUrl: null,
          error: (data['error'] as String?) ??
              'Не удалось запустить привязку Telegram',
        );
      }
      return (
        token: data['token'] as String,
        botUrl: data['bot_url'] as String,
        error: null,
      );
    } on SocketException {
      return (token: null, botUrl: null, error: 'Нет подключения к интернету');
    } catch (e) {
      return (token: null, botUrl: null, error: 'Ошибка соединения: $e');
    }
  }

  /// Проверяет статус привязки Telegram.
  /// Возвращает: 'linked' | 'conflict' | 'pending' | 'expired'
  Future<String> pollTelegramLink(String token) async {
    final client = _client;
    if (client == null) return 'expired';
    try {
      final res = await http
          .post(
            Uri.parse('${Env.supabaseUrl}/functions/v1/telegram-auth'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': Env.supabaseAnonKey,
            },
            body: jsonEncode({'action': 'poll', 'token': token}),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return 'pending';
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final status = (data['status'] as String?) ?? 'pending';
      if (status == 'linked') {
        await refreshProfile();
        return 'linked';
      }
      return status;
    } catch (_) {
      return 'pending';
    }
  }

  Future<void> signOut() async {
    final client = _client;
    _profile = null;
    notifyListeners();
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (e) {
        debugPrint('Sign out error: $e');
      }
    }
  }

  Future<String?> changeUsername(String newUsername) async {
    final client = _client;
    if (client == null || !isLoggedIn) return 'Требуется вход';
    try {
      await client.rpc('change_username', params: {
        'p_new_username': newUsername.trim(),
      });
      await refreshProfile();
      return null;
    } on PostgrestException catch (e) {
      return _mapError(e.message);
    } on SocketException {
      return 'Нет подключения к интернету';
    } catch (e) {
      return _mapError(e.toString());
    }
  }

  Future<String?> updateAccentColor(String? hexColor) async {
    final client = _client;
    final uid = userId;
    if (client == null || uid == null) return 'Требуется вход';
    try {
      await client
          .from('profiles')
          .update({'accent_color': hexColor})
          .eq('id', uid);
      await refreshProfile();
      return null;
    } on PostgrestException catch (e) {
      return _mapError(e.message);
    } catch (e) {
      return 'Не удалось сохранить цвет';
    }
  }

  Future<String?> updateArtistTag(String? tag) async {
    final client = _client;
    final uid = userId;
    if (client == null || uid == null) return 'Требуется вход';
    final clean = tag?.trim();
    final value = (clean == null || clean.isEmpty) ? null : clean;
    try {
      await client
          .from('profiles')
          .update({'artist_tag': value})
          .eq('id', uid);
      await refreshProfile();
      return null;
    } on PostgrestException catch (e) {
      return _mapError(e.message);
    } catch (e) {
      return 'Не удалось сохранить приписку';
    }
  }

  Future<String?> uploadMedia({
    required Uint8List bytes,
    required String extension,
    required bool isBanner,
  }) async {
    final client = _client;
    final uid = userId;
    if (client == null || uid == null) return 'Требуется вход';

    final ext = extension.toLowerCase().replaceAll('.', '');
    final fileName =
        '${isBanner ? 'banner' : 'avatar'}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final path = '$uid/$fileName';

    try {
      await client.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: _mimeForExt(ext),
            ),
          );
      final publicUrl = client.storage.from('avatars').getPublicUrl(path);
      final field = isBanner ? 'banner_url' : 'avatar_url';
      await client.from('profiles').update({field: publicUrl}).eq('id', uid);
      await refreshProfile();
      return null;
    } on StorageException catch (e) {
      return _mapError(e.message);
    } on PostgrestException catch (e) {
      return _mapError(e.message);
    } catch (e) {
      return 'Не удалось загрузить файл';
    }
  }

  String _mimeForExt(String ext) => switch (ext) {
        'png' => 'image/png',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

  String _mapError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Неверный логин или пароль';
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists')) {
      return 'Этот email уже зарегистрирован';
    }
    if (lower.contains('profiles_username_lower_idx') ||
        lower.contains('duplicate key') && lower.contains('username')) {
      return 'Этот логин уже занят';
    }
    if (lower.contains('password should be at least')) {
      return 'Пароль слишком короткий (минимум 6 символов)';
    }
    if (lower.contains('email not confirmed')) {
      return 'Почта не подтверждена. Введи код из письма';
    }
    if (lower.contains('token has expired') ||
        lower.contains('otp_expired') ||
        lower.contains('invalid') && lower.contains('token')) {
      return 'Неверный или просроченный код';
    }
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return 'Слишком много попыток. Подожди немного';
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network')) {
      return 'Нет подключения к интернету';
    }
    return raw;
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
