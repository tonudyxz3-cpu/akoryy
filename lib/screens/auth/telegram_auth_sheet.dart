import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/auth_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../services/locale_service.dart';

/// Открывает модальное окно авторизации или привязки через Telegram-бота.
/// Возвращает true при успешном входе/привязке.
Future<bool> showTelegramAuthSheet({
  required BuildContext context,
  required AuthService auth,
  bool isLinking = false,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AkoryyColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TelegramAuthSheet(auth: auth, isLinking: isLinking),
  );
  return result == true;
}

class _TelegramAuthSheet extends StatefulWidget {
  final AuthService auth;
  final bool isLinking;

  const _TelegramAuthSheet({required this.auth, this.isLinking = false});

  @override
  State<_TelegramAuthSheet> createState() => _TelegramAuthSheetState();
}

class _TelegramAuthSheetState extends State<_TelegramAuthSheet> {
  String? _token;
  String? _botUrl;
  String? _error;
  bool _starting = true;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    final res = widget.isLinking
        ? await widget.auth.startTelegramLink()
        : await widget.auth.startTelegramAuth();
    if (!mounted) return;
    if (res.error != null || res.token == null || res.botUrl == null) {
      setState(() {
        _starting = false;
        _error = res.error ??
            (widget.isLinking
                ? S.t('Не удалось запустить привязку', 'Failed to start linking')
                : S.t('Не удалось запустить вход', 'Failed to start sign in'));
      });
      return;
    }

    setState(() {
      _starting = false;
      _token = res.token;
      _botUrl = res.botUrl;
    });

    await _openTelegram();
    _startPolling();
  }

  Future<void> _openTelegram() async {
    final url = _botUrl;
    if (url == null) return;
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (t) async {
      final tok = _token;
      if (!mounted || tok == null) {
        t.cancel();
        return;
      }
      final status = widget.isLinking
          ? await widget.auth.pollTelegramLink(tok)
          : await widget.auth.pollTelegramAuth(tok);
      if (!mounted) {
        t.cancel();
        return;
      }
      if (status == 'approved' || status == 'linked') {
        t.cancel();
        Navigator.of(context).pop(true);
      } else if (status == 'conflict') {
        t.cancel();
        setState(
          () => _error = S.t('Этот Telegram уже привязан к другому аккаунту akoryy.', 'This Telegram account is already linked to another akoryy account.'),
        );
      } else if (status == 'expired') {
        t.cancel();
        setState(() => _error = S.t('Время ожидания истекло. Попробуй ещё раз.', 'Timed out. Please try again.'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: AkoryyColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: const Color(0xFF229ED9).withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.send_rounded,
                color: Color(0xFF229ED9),
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.isLinking ? S.t('Привязка Telegram', 'Link Telegram') : S.t('Вход через Telegram', 'Sign in with Telegram'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            if (_starting) ...[
              Text(
                S.t('Подготавливаем ссылку для бота...', 'Preparing bot link...'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AkoryyColors.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 20),
              const CircularProgressIndicator(strokeWidth: 2.5),
            ] else if (_error != null) ...[
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AkoryyColors.danger, fontSize: 14),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _start,
                  child: Text(S.t('Попробовать снова', 'Try again')),
                ),
              ),
            ] else ...[
              Text(
                widget.isLinking
                    ? S.t('Нажми «Запустить» (Start) в открывшемся Telegram-боте и вернись в akoryy — Telegram привяжется к текущему аккаунту.', 'Tap Start in the opened Telegram bot and return to akoryy — Telegram will be linked to your account.')
                    : S.t('Нажми «Запустить» (Start) в открывшемся Telegram-боте и вернись в akoryy — вход произойдёт автоматически.', 'Tap Start in the opened Telegram bot and return to akoryy — you will be signed in automatically.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AkoryyColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    S.t('Ожидаем подтверждение в Telegram...', 'Waiting for confirmation in Telegram...'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _openTelegram,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF229ED9),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(S.t('Открыть Telegram', 'Open Telegram')),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(S.t('Отмена', 'Cancel')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
