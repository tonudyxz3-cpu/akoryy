import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/app_settings_service.dart';
import '../../services/locale_service.dart';
import '../../services/music_service.dart';
import '../../theme/akoryy_theme.dart';
import '../../widgets/responsive_layout.dart';

class YandexMusicSettingsScreen extends StatefulWidget {
  const YandexMusicSettingsScreen({super.key});

  @override
  State<YandexMusicSettingsScreen> createState() =>
      _YandexMusicSettingsScreenState();
}

class _YandexMusicSettingsScreenState extends State<YandexMusicSettingsScreen> {
  final TextEditingController _tokenCtrl = TextEditingController();
  bool _obscure = true;
  bool _isChecking = false;
  String? _statusError;
  String? _statusSuccess;
  late int _guideTab; // 0 = PC, 1 = Phone

  @override
  void initState() {
    super.initState();
    final existing = AppSettingsService.instance.yandexMusicToken;
    if (existing != null && existing.isNotEmpty) {
      _tokenCtrl.text = existing;
    }
    final isMobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    _guideTab = isMobile ? 1 : 0;
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAuthLink() async {
    final uri = Uri.parse(AkoryyMusicService.yandexOAuthUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            S.t(
              'Не удалось открыть браузер. Скопируйте ссылку кнопкой рядом.',
              'Could not open browser. Use the Copy Link button instead.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _copyAuthLink() async {
    await Clipboard.setData(
      const ClipboardData(text: AkoryyMusicService.yandexOAuthUrl),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          S.t('Ссылка для авторизации скопирована', 'Authorization link copied'),
        ),
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text?.trim();
    if (raw == null || raw.isEmpty) return;
    final extracted = AkoryyMusicService.extractYandexToken(raw);
    setState(() {
      _tokenCtrl.text = extracted;
      _statusError = null;
      _statusSuccess = null;
    });
  }

  Future<void> _verifyAndSave() async {
    final raw = _tokenCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _statusError = S.t(
          'Вставьте токен или ссылку с access_token=...',
          'Paste a token or redirect URL containing access_token=...',
        );
        _statusSuccess = null;
      });
      return;
    }

    final cleanToken = AkoryyMusicService.extractYandexToken(raw);
    if (cleanToken != raw) {
      _tokenCtrl.text = cleanToken;
    }

    setState(() {
      _isChecking = true;
      _statusError = null;
      _statusSuccess = null;
    });

    final res = await AkoryyMusicService.verifyYandexMusicToken(cleanToken);
    if (!mounted) return;

    if (!res.ok) {
      setState(() {
        _isChecking = false;
        _statusError = res.error ??
            S.t('Не удалось проверить токен', 'Failed to verify token');
      });
      return;
    }

    final label = res.hasPlus
        ? '${res.accountName} (Plus)'
        : (res.accountName ?? 'Яндекс');
    await AppSettingsService.instance.update(() {
      AppSettingsService.instance.yandexMusicToken = cleanToken;
      AppSettingsService.instance.yandexMusicAccount = label;
    });

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _statusSuccess = res.hasPlus
          ? S.t(
              'Яндекс Музыка подключена ($label). Источник уже доступен в поиске!',
              'Yandex Music connected ($label). The source is now available in Search!',
            )
          : S.t(
              'Яндекс Музыка подключена ($label). Без Яндекс Плюса часть треков может играть не полностью.',
              'Yandex Music connected ($label). Without Yandex Plus some tracks may play as previews.',
            );
    });
  }

  Future<void> _disconnect() async {
    await AppSettingsService.instance.update(() {
      AppSettingsService.instance.yandexMusicToken = null;
      AppSettingsService.instance.yandexMusicAccount = null;
    });
    if (!mounted) return;
    setState(() {
      _tokenCtrl.clear();
      _statusError = null;
      _statusSuccess = S.t(
        'Яндекс Музыка отключена и скрыта из поиска.',
        'Yandex Music disconnected and hidden from Search.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    const ymYellow = Color(0xFFFFCC00);
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppSettingsService.instance,
        LocaleService.instance,
      ]),
      builder: (context, _) {
        final cfg = AppSettingsService.instance;
        final connected = cfg.isYandexMusicEnabled;
        final account = cfg.yandexMusicAccount;

        return Scaffold(
          backgroundColor: AkoryyColors.scaffoldBg,
          body: SafeArea(
            child: ResponsiveCenter(
              maxWidth: DesktopLayout.compactMaxWidth,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                  // Header
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: AkoryyColors.border),
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            color: AkoryyColors.textPrimary,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: AkoryyColors.surface,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AkoryyColors.border),
                          ),
                          child: Center(
                            child: Text(
                              S.t('Яндекс Музыка', 'Yandex Music'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Status card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: connected
                            ? ymYellow.withValues(alpha: 0.45)
                            : AkoryyColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: ymYellow.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.music_note_rounded,
                            color: ymYellow,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: connected
                                          ? const Color(0xFF34D399)
                                          : AkoryyColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    connected
                                        ? S.t('Подключено', 'Connected')
                                        : S.t('Не подключено', 'Not connected'),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AkoryyColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                connected
                                    ? (account != null && account.isNotEmpty
                                        ? S.t(
                                            'Аккаунт: $account • Поиск и прослушивание активны',
                                            'Account: $account • Search & playback active',
                                          )
                                        : S.t(
                                            'Поиск и прослушивание треков с Я.Музыки активны',
                                            'Yandex Music search & playback active',
                                          ))
                                    : S.t(
                                        'Введите OAuth-токен, чтобы открыть поиск и треки с Яндекс Музыки',
                                        'Enter your OAuth token to unlock Yandex Music search & playback',
                                      ),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AkoryyColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (connected) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _disconnect,
                            style: TextButton.styleFrom(
                              foregroundColor: AkoryyColors.danger,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            child: Text(
                              S.t('Отключить', 'Disconnect'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Token input card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.t('OAuth-токен Яндекс Музыки', 'Yandex Music OAuth Token'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AkoryyColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          S.t(
                            'Можно вставить сам токен (y0_...) или всю ссылку после авторизации — приложение само извлечёт токен.',
                            'Paste either the token (y0_...) or the full redirect URL — the app will extract the token automatically.',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: AkoryyColors.elevated,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: AkoryyColors.border),
                          ),
                          child: TextField(
                            controller: _tokenCtrl,
                            obscureText: _obscure,
                            autocorrect: false,
                            enableSuggestions: false,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AkoryyColors.textPrimary,
                              fontFamily: 'monospace',
                            ),
                            decoration: InputDecoration(
                              hintText: 'y0_AgAAAA...  /  https://music.yandex.ru/#access_token=...',
                              hintStyle: TextStyle(
                                fontSize: 12.5,
                                color: AkoryyColors.textSecondary
                                    .withValues(alpha: 0.7),
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: S.t('Вставить', 'Paste'),
                                    icon: Icon(
                                      Icons.content_paste_rounded,
                                      size: 18,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                    onPressed: _pasteFromClipboard,
                                  ),
                                  IconButton(
                                    tooltip: _obscure
                                        ? S.t('Показать', 'Show')
                                        : S.t('Скрыть', 'Hide'),
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      size: 18,
                                      color: AkoryyColors.textSecondary,
                                    ),
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        if (_statusError != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AkoryyColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: AkoryyColors.danger.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              _statusError!,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                        if (_statusSuccess != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: const Color(0xFF34D399)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: const Color(0xFF34D399)
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              _statusSuccess!,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AkoryyColors.textPrimary,
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: ElevatedButton(
                            onPressed: _isChecking ? null : _verifyAndSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ymYellow,
                              foregroundColor: const Color(0xFF111114),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              elevation: 0,
                            ),
                            child: _isChecking
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF111114),
                                    ),
                                  )
                                : Text(
                                    S.t('Проверить и подключить', 'Verify & Connect'),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _openAuthLink,
                                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                label: Text(
                                  S.t('Открыть авторизацию', 'Open Auth Page'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AkoryyColors.textPrimary,
                                  side: BorderSide(color: AkoryyColors.border),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 10,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _copyAuthLink,
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: Text(
                                S.t('Ссылка', 'Link'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AkoryyColors.textPrimary,
                                side: BorderSide(color: AkoryyColors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                  horizontal: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Guide section
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      S.t('Как получить токен', 'How to get a token'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AkoryyColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Platform segmented switcher: PC | Phone
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _GuideTabButton(
                            icon: Icons.computer_rounded,
                            label: S.t('На ПК', 'On PC'),
                            active: _guideTab == 0,
                            onTap: () => setState(() => _guideTab = 0),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _GuideTabButton(
                            icon: Icons.smartphone_rounded,
                            label: S.t('На телефоне', 'On Phone'),
                            active: _guideTab == 1,
                            onTap: () => setState(() => _guideTab = 1),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Step-by-step instructions
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: _guideTab == 0
                        ? _PcInstructions()
                        : _MobileInstructions(),
                  ),

                  const SizedBox(height: 14),

                  // Privacy note
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AkoryyColors.surface.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AkoryyColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: AkoryyColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            S.t(
                              'Токен хранится только локально на вашем устройстве и используется исключительно для прямых запросов к api.music.yandex.net.',
                              'Your token is stored locally on your device only and is used solely for direct requests to api.music.yandex.net.',
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: AkoryyColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GuideTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _GuideTabButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AkoryyColors.accent;
    final onAccent =
        accent.computeLuminance() > 0.45 ? const Color(0xFF09090B) : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? onAccent : AkoryyColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? onAccent : AkoryyColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PcInstructions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepItem(
          num: '1',
          title: S.t('Открой ссылку авторизации', 'Open the authorization link'),
          body: S.t(
            'Нажми кнопку «Открыть авторизацию» выше (или скопируй ссылку и открой её в Chrome, Edge или Яндекс Браузере).',
            'Tap "Open Auth Page" above (or copy the link and open it in Chrome, Edge, or Firefox).',
          ),
        ),
        _StepItem(
          num: '2',
          title: S.t('Войди в аккаунт Яндекса', 'Sign in to your Yandex account'),
          body: S.t(
            'Авторизуйся в аккаунте с Яндекс Музыкой (с подпиской Яндекс Плюс треки будут играть полностью и в высоком качестве).',
            'Log in to your Yandex account (with Yandex Plus, tracks play in full length and high quality).',
          ),
        ),
        _StepItem(
          num: '3',
          title: S.t('Нажми «Разрешить» и скопируй адрес', 'Click Allow and copy the URL'),
          body: S.t(
            'После нажатия «Разрешить» в адресной строке появится ссылка вида:\nhttps://music.yandex.ru/#access_token=y0_AgAAA...&token_type=bearer\nСкопируй всю адресную строку (Ctrl+L → Ctrl+C).',
            'After clicking Allow, the address bar will show:\nhttps://music.yandex.ru/#access_token=y0_AgAAA...&token_type=bearer\nCopy the entire URL (Ctrl+L → Ctrl+C).',
          ),
        ),
        _StepItem(
          num: '4',
          title: S.t('Вставь в поле выше и подключи', 'Paste above and connect'),
          body: S.t(
            'Вставь скопированную ссылку в поле «OAuth-токен» — akoryy сам вырежет нужный токен. Нажми «Проверить и подключить», и в поиске сразу появится Яндекс Музыка.',
            'Paste the URL into the token field — akoryy extracts the token automatically. Click "Verify & Connect" and Yandex Music will appear in Search.',
          ),
          isLast: true,
        ),
      ],
    );
  }
}

class _MobileInstructions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepItem(
          num: '1',
          title: S.t('Скопируй ссылку и открой в инкогнито', 'Copy link & open in Incognito'),
          body: S.t(
            'Нажми кнопку «Ссылка» выше и открой её в браузере (Chrome / Safari / Яндекс Браузер) в режиме инкогнито — так телефон не перекинет тебя в приложение Яндекс Музыки.',
            'Tap "Link" above and open it in an Incognito/Private browser tab so the Yandex Music app does not intercept the redirect.',
          ),
        ),
        _StepItem(
          num: '2',
          title: S.t('Войди в аккаунт Яндекса', 'Sign in to Yandex'),
          body: S.t(
            'Авторизуйся в своём аккаунте Яндекса на открывшейся странице.',
            'Log into your Yandex account on the page that opens.',
          ),
        ),
        _StepItem(
          num: '3',
          title: S.t('Поймай ссылку после «Разрешить»', 'Capture the URL after clicking Allow'),
          body: S.t(
            'Нажми «Разрешить» — браузер перейдёт на адрес вида:\nhttps://music.yandex.ru/#access_token=y0_...&token_type=bearer\nСразу нажми на адресную строку и скопируй её целиком.\n\nСовет: если страница переадресовывает слишком быстро, нажми «Поделиться → Копировать» или открой историю браузера — там часто сохраняется полная ссылка.',
            'Tap Allow — the browser redirects to:\nhttps://music.yandex.ru/#access_token=y0_...&token_type=bearer\nTap the address bar right away and copy the full URL.\n\nTip: if it redirects too fast, check your browser history or share menu to copy the URL.',
          ),
        ),
        _StepItem(
          num: '4',
          title: S.t('Вставь ссылку в akoryy', 'Paste the URL into akoryy'),
          body: S.t(
            'Вернись в это окно настроек, нажми иконку вставки в поле выше (токен выделится из ссылки автоматически) и нажми «Проверить и подключить».',
            'Return here, tap the paste icon in the field above (the token is extracted automatically), and tap "Verify & Connect".',
          ),
          isLast: true,
        ),
      ],
    );
  }
}

class _StepItem extends StatelessWidget {
  final String num;
  final String title;
  final String body;
  final bool isLast;

  const _StepItem({
    required this.num,
    required this.title,
    required this.body,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: const Color(0xFFFFCC00).withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFFFCC00).withValues(alpha: 0.45),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              num,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFFFFCC00),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AkoryyColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 12.2,
                    height: 1.45,
                    color: AkoryyColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
