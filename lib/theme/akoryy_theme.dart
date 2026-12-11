import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/app_settings_service.dart';
import '../services/cover_palette_service.dart';
import '../services/theme_service.dart';

class AkoryyColors {
  static AppThemeMode get _mode => ThemeService.instance.mode;
  static AppSettingsService get _cfg => AppSettingsService.instance;
  static CoverPalette? get _dynamicPalette =>
      _cfg.dynamicCoverTheme ? CoverPaletteService.instance.activePalette : null;

  static Color get bg {
    final dyn = _dynamicPalette;
    if (dyn != null) {
      return switch (_mode) {
        AppThemeMode.light => dyn.lightSurface,
        AppThemeMode.liquid => dyn.darkSurface,
        AppThemeMode.black => dyn.darkSurface,
      };
    }
    return switch (_mode) {
      AppThemeMode.black => _cfg.palette.darkBgTint,
      AppThemeMode.liquid => const Color(0xFF07090F),
      AppThemeMode.light => _cfg.palette.lightBgTint,
    };
  }

  /// Transparent when Liquid theme OR custom/preset app background is active
  /// so root background layers in MaterialApp.builder remain visible.
  static Color get scaffoldBg =>
      (_mode == AppThemeMode.liquid || _cfg.hasCustomAppBg)
          ? Colors.transparent
          : bg;

  static Color get surface {
    if (_mode == AppThemeMode.light) return _cfg.palette.lightSurfaceTint;
    if (_mode == AppThemeMode.liquid || _cfg.glassEnabled) {
      final a = (0.08 + _cfg.glassOpacity * 0.14).clamp(0.08, 0.24);
      return Colors.white.withValues(alpha: a);
    }
    return _cfg.palette.darkSurfaceTint;
  }

  static Color get elevated {
    if (_mode == AppThemeMode.light) return _cfg.palette.lightElevatedTint;
    if (_mode == AppThemeMode.liquid || _cfg.glassEnabled) {
      final a = (0.12 + _cfg.glassOpacity * 0.16).clamp(0.12, 0.30);
      return Colors.white.withValues(alpha: a);
    }
    return _cfg.palette.darkElevatedTint;
  }

  static Color get border {
    if (_mode == AppThemeMode.light) {
      return Colors.black.withValues(alpha: 0.08);
    }
    if (_mode == AppThemeMode.liquid || _cfg.glassEnabled) {
      return const Color(0x36FFFFFF);
    }
    return Colors.white.withValues(alpha: 0.08);
  }

  static Color get accent {
    final dyn = _dynamicPalette;
    if (dyn != null) {
      if (_mode == AppThemeMode.light) {
        final hsl = HSLColor.fromColor(dyn.accent);
        return hsl.withLightness(hsl.lightness.clamp(0.32, 0.46)).toColor();
      }
      return dyn.accent;
    }
    return switch (_mode) {
      AppThemeMode.light => _cfg.palette.isMonochrome
          ? const Color(0xFF111114)
          : _cfg.palette.accentColor,
      _ => _cfg.palette.accentColor,
    };
  }

  /// Always opaque surface color for dialogs, sheets, and banner scrims.
  static Color get solidSurface => switch (_mode) {
        AppThemeMode.light => _cfg.palette.lightSurfaceTint,
        AppThemeMode.liquid => const Color(0xFF151924),
        AppThemeMode.black => _cfg.palette.darkSurfaceTint,
      };

  static Color get accentSoft => switch (_mode) {
        AppThemeMode.black => const Color(0xFFD4D4D8),
        AppThemeMode.liquid => const Color(0xFFE4E8F0),
        AppThemeMode.light => const Color(0xFF3A3A40),
      };

  static const Color mint = Color(0xFF34D399);

  static Color get textPrimary => switch (_mode) {
        AppThemeMode.black => const Color(0xFFFFFFFF),
        AppThemeMode.liquid => const Color(0xFFFFFFFF),
        AppThemeMode.light => const Color(0xFF0B0B0F),
      };

  static Color get textSecondary => switch (_mode) {
        AppThemeMode.black => const Color(0xFF8A8A93),
        AppThemeMode.liquid => const Color(0xB8E2E8F0),
        AppThemeMode.light => const Color(0xFF6B6B73),
      };

  static const Color danger = Color(0xFFE05252);
}

class AkoryyTheme {
  static final String? _interFontFamily = GoogleFonts.inter().fontFamily;

  static ThemeData build({
    required AppThemeMode mode,
    Color? accent,
  }) {
    final isLight = mode == AppThemeMode.light;
    final primary = accent ?? AkoryyColors.accent;
    final onPrimary = primary.computeLuminance() > 0.5
        ? const Color(0xFF09090B)
        : Colors.white;
    final base = isLight
        ? ThemeData.light(useMaterial3: true)
        : ThemeData.dark(useMaterial3: true);
    final opaqueCard = AkoryyColors.solidSurface;

    return base.copyWith(
      scaffoldBackgroundColor: AkoryyColors.scaffoldBg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _FastFadeTransitionsBuilder(),
          TargetPlatform.iOS: _FastFadeTransitionsBuilder(),
          TargetPlatform.windows: _FastFadeTransitionsBuilder(),
        },
      ),
      colorScheme: (isLight
          ? ColorScheme.light(
              primary: primary,
              onPrimary: onPrimary,
              secondary: AkoryyColors.accentSoft,
              surface: opaqueCard,
              error: AkoryyColors.danger,
            )
          : ColorScheme.dark(
              primary: primary,
              onPrimary: onPrimary,
              secondary: AkoryyColors.accentSoft,
              surface: opaqueCard,
              error: AkoryyColors.danger,
            )),
      dialogTheme: DialogThemeData(
        backgroundColor: opaqueCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AkoryyColors.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: opaqueCard,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 560),
      ),
      textTheme: base.textTheme.apply(
        fontFamily: _interFontFamily,
        bodyColor: AkoryyColors.textPrimary,
        displayColor: AkoryyColors.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AkoryyColors.scaffoldBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AkoryyColors.textPrimary,
      ),
      dividerColor: AkoryyColors.border,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AkoryyColors.textPrimary,
          side: BorderSide(color: AkoryyColors.border),
          shape: const StadiumBorder(),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight
            ? const Color(0xFF18181B)
            : const Color(0xFF1A1A1E),
        contentTextStyle: GoogleFonts.inter(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: AkoryyColors.border),
        ),
      ),
    );
  }

  static ThemeData dark({Color? accent}) =>
      build(mode: ThemeService.instance.mode, accent: accent);
}

/// Ultra-lightweight 120Hz page transition: only animates the incoming page
/// (fade + subtle 0.97->1.0 scale) without dragging heavy background layers.
class _FastFadeTransitionsBuilder extends PageTransitionsBuilder {
  const _FastFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}
