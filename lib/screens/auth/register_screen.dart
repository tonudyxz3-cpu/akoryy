import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/auth_text_field.dart';
import '../../widgets/responsive_layout.dart';
import 'telegram_auth_sheet.dart';
import '../../services/locale_service.dart';

class RegisterScreen extends StatefulWidget {
  final AuthService auth;

  const RegisterScreen({super.key, required this.auth});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _userCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscure = true;
  String? _userErr;
  String? _emailErr;
  String? _passErr;
  String? _confirmErr;
  String? _serverErr;

  static final _usernameRegex = RegExp(r'^[A-Za-zА-Яа-яЁё0-9]{3,24}$');
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _userCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  double get _passwordStrength {
    final p = _passCtrl.text;
    if (p.isEmpty) return 0;
    double score = 0;
    if (p.length >= 6) score += 0.25;
    if (p.length >= 8) score += 0.25;
    if (RegExp(r'[A-Za-zА-Яа-я]').hasMatch(p)) score += 0.25;
    if (RegExp(r'[0-9]').hasMatch(p)) score += 0.25;
    return score;
  }

  Future<void> _submit() async {
    final username = _userCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmCtrl.text;

    String? userErr;
    if (username.isEmpty) {
      userErr = 'Введи логин';
    } else if (!_usernameRegex.hasMatch(username)) {
      userErr = '3–24 символа: только русские/английские буквы и цифры';
    }

    String? emailErr;
    if (email.isEmpty) {
      emailErr = 'Введи email';
    } else if (!_emailRegex.hasMatch(email)) {
      emailErr = 'Некорректный формат email';
    }

    String? passErr;
    if (pass.length < 8 ||
        !RegExp(r'[A-Za-zА-Яа-я]').hasMatch(pass) ||
        !RegExp(r'[0-9]').hasMatch(pass)) {
      passErr = 'Минимум 8 символов, буквы и цифры';
    }

    String? confirmErr;
    if (confirm != pass) {
      confirmErr = 'Пароли не совпадают';
    }

    setState(() {
      _userErr = userErr;
      _emailErr = emailErr;
      _passErr = passErr;
      _confirmErr = confirmErr;
      _serverErr = null;
    });

    if (userErr != null ||
        emailErr != null ||
        passErr != null ||
        confirmErr != null) {
      return;
    }

    final res = await widget.auth.signUp(
      username: username,
      email: email,
      password: pass,
    );
    if (!mounted) return;
    if (res.error != null) {
      setState(() => _serverErr = res.error);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) {
        final strength = _passwordStrength;
        final strengthColor = strength >= 1.0
            ? const Color(0xFF22C55E)
            : strength >= 0.5
                ? const Color(0xFFF59E0B)
                : AkoryyColors.danger;

        return Scaffold(
          appBar: AppBar(title: Text(S.t('Регистрация', 'Sign up'))),
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: 460,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.t('Создать аккаунт', 'Create account'),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    S.t('После регистрации ты получишь роль Listener и доступ к ежедневным заданиям.', 'After signing up you get the Listener role and access to daily quests.'),
                    style: TextStyle(
                      fontSize: 14,
                      color: AkoryyColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: widget.auth.isLoading
                          ? null
                          : () async {
                              final ok = await showTelegramAuthSheet(
                                context: context,
                                auth: widget.auth,
                              );
                              if (ok && context.mounted) {
                                Navigator.of(context).pop(true);
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF229ED9),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.send_rounded, size: 19),
                      label: Text(S.t('Быстрый вход через Telegram', 'Quick sign in with Telegram')),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          S.t('или регистрация по логину', 'or sign up with username'),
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
                    controller: _userCtrl,
                    label: S.t('Логин (никнейм)', 'Username'),
                    hint: 'akoryy_fan',
                    icon: Icons.alternate_email_rounded,
                    errorText: _userErr,
                  ),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _emailCtrl,
                    label: 'Email',
                    hint: 'you@mail.com',
                    icon: Icons.mail_outline_rounded,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _emailErr,
                  ),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _passCtrl,
                    label: S.t('Пароль', 'Password'),
                    hint: S.t('Минимум 8 символов, буквы и цифры', 'At least 8 chars, letters & digits'),
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscure,
                    errorText: _passErr,
                    onChanged: (_) => setState(() {}),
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
                  if (_passCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: strength,
                        minHeight: 4,
                        backgroundColor: AkoryyColors.elevated,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(strengthColor),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _confirmCtrl,
                    label: S.t('Подтверждение пароля', 'Confirm password'),
                    hint: S.t('Повтори пароль', 'Repeat password'),
                    icon: Icons.lock_reset_rounded,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    errorText: _confirmErr,
                    onSubmitted: (_) => _submit(),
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
                          : Text(S.t('Создать аккаунт', 'Create account')),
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
