import 'package:flutter/material.dart';
import '../services/locale_service.dart';

class RolePerk {
  final IconData icon;
  final String title;
  final String subtitle;

  const RolePerk({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}

/// Иерархия ролей по возрастанию доступа. Порядок совпадает с enum в БД.
enum AppRole {
  listener,
  vibe,
  hifi,
  legend,
  admin;

  static AppRole parse(String? raw) {
    for (final r in AppRole.values) {
      if (r.name == raw) return r;
    }
    return AppRole.listener;
  }

  bool operator >=(AppRole other) => index >= other.index;
  bool operator >(AppRole other) => index > other.index;
  bool operator <(AppRole other) => index < other.index;

  String get label => switch (this) {
        AppRole.listener => 'Listener',
        AppRole.vibe => 'Vibe',
        AppRole.hifi => 'Hi-Fi',
        AppRole.legend => 'Legend',
        AppRole.admin => 'Admin',
      };

  String get tagline => switch (this) {
        AppRole.listener => S.t(
            'Базовый уровень — всё необходимое для прослушивания',
            'Base tier — everything essential for listening',
          ),
        AppRole.vibe => S.t(
            'Свобода библиотеки, импорта и стиля профиля',
            'Unlimited library, imports & profile styling',
          ),
        AppRole.hifi => S.t(
            'Расширенный звук, безлимитные пресеты EQ и комнаты',
            'Pro audio, unlimited EQ presets & private rooms',
          ),
        AppRole.legend => S.t(
            'Максимум персонализации и ранний доступ к новинкам',
            'Maximum personalization & early feature access',
          ),
        AppRole.admin => S.t(
            'Полный доступ ко всем функциям и управлению',
            'Full access to all features & admin controls',
          ),
      };

  /// Спокойный матовый цвет без переливов и радужных градиентов.
  Color get solidColor => switch (this) {
        AppRole.listener => const Color(0xFF1F1F23),
        AppRole.vibe => const Color(0xFF27272C),
        AppRole.hifi => const Color(0xFF323238),
        AppRole.legend => const Color(0xFF3F3F46),
        AppRole.admin => const Color(0xFFF4F4F5),
      };

  Color get accentTint => switch (this) {
        AppRole.listener => const Color(0xFF94A3B8),
        AppRole.vibe => const Color(0xFF60A5FA),
        AppRole.hifi => const Color(0xFF34D399),
        AppRole.legend => const Color(0xFFFBBF24),
        AppRole.admin => const Color(0xFFF472B6),
      };

  Color get foregroundColor => switch (this) {
        AppRole.admin => const Color(0xFF09090B),
        AppRole.listener => const Color(0xFFA1A1AA),
        _ => const Color(0xFFF4F4F5),
      };

  List<Color> get gradient => [solidColor, solidColor];

  /// Структурированный список бонусов с описаниями (для экрана привилегий).
  List<RolePerk> get detailedPerks => switch (this) {
        AppRole.listener => [
            RolePerk(
              icon: Icons.play_circle_outline_rounded,
              title: S.t('Полноценный плеер и 6 площадок', 'Full player & 6 platforms'),
              subtitle: S.t(
                'Поиск, скорость воспроизведения, базовый эквалайзер и 2 своих пресета',
                'Search, playback speed, built-in EQ & up to 2 custom presets',
              ),
            ),
            RolePerk(
              icon: Icons.queue_music_rounded,
              title: S.t('До 5 личных плейлистов', 'Up to 5 personal playlists'),
              subtitle: S.t(
                'Импорт плейлистов и списков до 50 треков за один раз',
                'Import playlists and text lists up to 50 tracks per batch',
              ),
            ),
          ],
        AppRole.vibe => [
            RolePerk(
              icon: Icons.all_inclusive_rounded,
              title: S.t('Безлимитные плейлисты и импорт', 'Unlimited playlists & imports'),
              subtitle: S.t(
                'Снимает лимит в 5 плейлистов и ограничение на размер импорта',
                'Removes the 5-playlist cap and batch import size limit',
              ),
            ),
            RolePerk(
              icon: Icons.palette_outlined,
              title: S.t('Приписка перед ником и акцентный цвет', 'Nickname prefix & custom accent'),
              subtitle: S.t(
                'Индивидуальное оформление профиля и бейдж Vibe в комнатах',
                'Personal profile styling and Vibe badge across rooms',
              ),
            ),
          ],
        AppRole.hifi => [
            RolePerk(
              icon: Icons.graphic_eq_rounded,
              title: S.t('Безлимитные пресеты эквалайзера', 'Unlimited custom EQ presets'),
              subtitle: S.t(
                'Сохраняйте сколько угодно собственных профилей звучания + Bass Boost',
                'Save unlimited custom frequency profiles + Bass Boost',
              ),
            ),
            RolePerk(
              icon: Icons.podcasts_rounded,
              title: S.t('Приватные комнаты прослушивания', 'Private listening rooms'),
              subtitle: S.t(
                'Создавайте комнаты и слушайте треки синхронно с друзьями',
                'Host synced listening sessions with friends in real time',
              ),
            ),
            RolePerk(
              icon: Icons.verified_outlined,
              title: S.t('Всё из Vibe + бейдж Hi-Fi', 'Everything in Vibe + Hi-Fi badge'),
              subtitle: S.t(
                'Полный набор возможностей Vibe плюс статус аудиофила',
                'All Vibe perks included plus the Hi-Fi status badge',
              ),
            ),
          ],
        AppRole.legend => [
            RolePerk(
              icon: Icons.gif_box_outlined,
              title: S.t('GIF-аватар и анимированный баннер', 'GIF avatar & profile banner'),
              subtitle: S.t(
                'Устанавливайте анимированные аватары и обложки в профиле',
                'Upload animated avatars and custom banners in your profile',
              ),
            ),
            RolePerk(
              icon: Icons.bolt_rounded,
              title: S.t('Ранний доступ к новым функциям', 'Early access to new features'),
              subtitle: S.t(
                'Первыми получайте новые темы, режимы плеера и бейдж Legend',
                'First access to experimental themes, player modes & Legend badge',
              ),
            ),
          ],
        AppRole.admin => [
            RolePerk(
              icon: Icons.admin_panel_settings_rounded,
              title: S.t('Полный доступ и админ-панель', 'Full access & admin panel'),
              subtitle: S.t(
                'Все привилегии Legend и управление ролями пользователей',
                'All Legend perks plus user role management',
              ),
            ),
          ],
      };

  /// Плоский перечень бонусов уровня (для компактного UpgradeSheet).
  List<String> get perks => detailedPerks.map((p) => p.title).toList();
}
