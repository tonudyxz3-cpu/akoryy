import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/auth_text_field.dart';
import '../../widgets/responsive_layout.dart';
import 'register_screen.dart';
import 'telegram_auth_sheet.dart';
import '../../services/locale_service.dart';

class LoginScreen extends StatefulWidget {
  final AuthService auth;

  const LoginScreen({super.key, required this.auth});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  String? _loginErr;
  String? _passErr;
  String? _serverErr;

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final login = _loginCtrl.text.trim();
    final pass = _passCtrl.text;

    setState(() {
      _loginErr = login.isEmpty ? 'Введи логин или email' : null;
      _passErr = pass.isEmpty ? 'Введи пароль' : null;
      _serverErr = null;
    });
    if (_loginErr != null || _passErr != null) return;

    final err = await widget.auth.signIn(
      loginOrEmail: login,
      password: pass,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _serverErr = err);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _loginWithTelegram() async {
    final ok = await showTelegramAuthSheet(
      context: context,
      auth: widget.auth,
    );
    if (ok && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(S.t('Вход', 'Sign in'))),
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: 460,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.t('С возвращением', 'Welcome back'),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    S.t(
                      'Войди по логину или email, чтобы сохранять прогресс заданий, роли и комнаты.',
                      'Sign in with username or email to sync quests, roles, and rooms.',
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  if (!widget.auth.isConfigured) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AkoryyColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AkoryyColors.danger),
                      ),
                      child: const Text(
                        'Supabase не подключён. Заполни SUPABASE_URL и SUPABASE_ANON_KEY в .env (см. docs/SUPABASE_SETUP.md) и пересобери приложение с --dart-define-from-file=.env.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: widget.auth.isLoading ? null : _loginWithTelegram,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF229ED9),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.send_rounded, size: 19),
                      label: Text(S.t('Войти через Telegram', 'Sign in with Telegram')),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          S.t('или по логину и паролю', 'or with username & password'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 18),
                  AuthTextField(
                    controller: _loginCtrl,
                    label: S.t('Логин или Email', 'Username or Email'),
                    hint: S.t('username или you@mail.com', 'username or you@mail.com'),
                    icon: Icons.person_outline_rounded,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _loginErr,
                  ),
                  const SizedBox(height: 16),
                  AuthTextField(
                    controller: _passCtrl,
                    label: S.t('Пароль', 'Password'),
                    hint: '••••••••',
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    errorText: _passErr,
                    onSubmitted: (_) => _submit(),
                    suffix: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                        color: AkoryyColors.textSecondary,
                      ),
                    ),
                  ),
                  if (_serverErr != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AkoryyColors.danger.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AkoryyColors.danger),
                      ),
                      child: Text(
                        _serverErr!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AkoryyColors.danger,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: widget.auth.isLoading ? null : _submit,
                      child: widget.auth.isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AkoryyColors.bg,
                              ),
                            )
                          : Text(S.t('Войти', 'Sign in')),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        final ok = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (_) => RegisterScreen(auth: widget.auth),
                          ),
                        );
                        if (ok == true &&
                            context.mounted &&
                            Navigator.of(context).canPop()) {
                          Navigator.of(context).pop(true);
                        }
                      },
                      child: Text(
                        S.t(
                          'Нет аккаунта? Зарегистрироваться',
                          'No account? Sign up',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        );
      },
    );
  }
}
