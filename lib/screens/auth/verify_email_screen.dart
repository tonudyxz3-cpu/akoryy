import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';
import '../../services/locale_service.dart';

class VerifyEmailScreen extends StatefulWidget {
  final AuthService auth;
  final String email;

  const VerifyEmailScreen({
    super.key,
    required this.auth,
    required this.email,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _codeCtrl = TextEditingController();
  Timer? _cooldownTimer;
  int _cooldownSec = 60;
  bool _resending = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSec = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSec <= 1) {
        t.cancel();
        setState(() => _cooldownSec = 0);
      } else {
        setState(() => _cooldownSec--);
      }
    });
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _error = S.t('Введи 6-значный код из письма', 'Enter the 6-digit code from email'));
      return;
    }

    setState(() {
      _error = null;
      _info = null;
    });

    final err = await widget.auth.verifySignupCode(
      email: widget.email,
      code: code,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _resend() async {
    if (_cooldownSec > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    final err = await widget.auth.resendSignupCode(widget.email);
    if (!mounted) return;
    setState(() => _resending = false);
    if (err != null) {
      setState(() => _error = err);
    } else {
      setState(() => _info = S.t('Новый код отправлен на ${widget.email}', 'New code sent to ${widget.email}'));
      _startCooldown();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) {
        final accent = Theme.of(context).colorScheme.primary;
        return Scaffold(
          appBar: AppBar(title: Text(S.t('Подтверждение почты', 'Verify email'))),
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: 460,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Icon(Icons.mark_email_read_outlined,
                        color: accent, size: 26),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    S.t('Проверь почту', 'Check your email'),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    S.t('Мы отправили 6-значный код подтверждения на ${widget.email}. Введи его ниже, чтобы завершить регистрацию.', 'We sent a 6-digit verification code to ${widget.email}. Enter it below to finish signing up.'),
                    style: TextStyle(
                      fontSize: 14,
                      color: AkoryyColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _error != null
                            ? AkoryyColors.danger
                            : AkoryyColors.border,
                      ),
                    ),
                    child: TextField(
                      controller: _codeCtrl,
                      autofocus: true,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 10,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '000000',
                        hintStyle: TextStyle(
                          color: AkoryyColors.border,
                          letterSpacing: 10,
                        ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 16),
                      ),
                      onChanged: (v) {
                        if (_error != null) setState(() => _error = null);
                        if (v.length == 6) _verify();
                      },
                      onSubmitted: (_) => _verify(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AkoryyColors.danger.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AkoryyColors.danger),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AkoryyColors.danger,
                        ),
                      ),
                    ),
                  ],
                  if (_info != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF22C55E)),
                      ),
                      child: Text(
                        _info!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF22C55E),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: widget.auth.isLoading ? null : _verify,
                      child: widget.auth.isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AkoryyColors.bg,
                              ),
                            )
                          : Text(S.t('Подтвердить', 'Confirm')),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: TextButton(
                      onPressed:
                          (_cooldownSec > 0 || _resending) ? null : _resend,
                      child: Text(
                        _resending
                            ? S.t('Отправка...', 'Sending...')
                            : _cooldownSec > 0
                                ? S.t('Отправить код повторно ($_cooldownSec с)', 'Resend code (${_cooldownSec}s)')
                                : S.t('Отправить код повторно', 'Resend code'),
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
