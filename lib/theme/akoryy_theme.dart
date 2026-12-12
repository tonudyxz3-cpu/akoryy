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
    if (_mode == AppThemeMode.light) {
      if (_cfg.glassEnabled) {
        final a = (0.48 + _cfg.glassOpacity * 0.44).clamp(0.45, 0.92);
        return _cfg.palette.lightSurfaceTint.withValues(alpha: a);
      }
      return _cfg.palette.lightSurfaceTint;
    }
    if (_cfg.glassEnabled) {
      final a = (0.36 + _cfg.glassOpacity * 0.50).clamp(0.32, 0.88);
      return _cfg.palette.darkSurfaceTint.withValues(alpha: a);
    }
    if (_mode == AppThemeMode.liquid) {
      return _cfg.palette.darkSurfaceTint.withValues(alpha: 0.72);
    }
    return _cfg.palette.darkSurfaceTint;
  }

  static Color get elevated {
    if (_mode == AppThemeMode.light) {
      if (_cfg.glassEnabled) {
        final a = (0.55 + _cfg.glassOpacity * 0.40).clamp(0.50, 0.95);
        return _cfg.palette.lightElevatedTint.withValues(alpha: a);
      }
      return _cfg.palette.lightElevatedTint;
    }
    if (_cfg.glassEnabled) {
      final a = (0.48 + _cfg.glassOpacity * 0.44).clamp(0.42, 0.92);
      return _cfg.palette.darkElevatedTint.withValues(alpha: a);
    }
    if (_mode == AppThemeMode.liquid) {
      return _cfg.palette.darkElevatedTint.withValues(alpha: 0.80);
    }
    return _cfg.palette.darkElevatedTint;
  }

  static Color get border {
    if (_mode == AppThemeMode.light) {
      return Colors.black.withValues(alpha: 0.09);
    }
    if (_mode == AppThemeMode.liquid || _cfg.glassEnabled) {
      final tint = Color.lerp(Colors.white, _cfg.palette.accentColor, 0.22)!;
      return tint.withValues(alpha: 0.16);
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
        AppThemeMode.liquid =>
          Color.lerp(_cfg.palette.darkSurfaceTint, const Color(0xFF141B29), 0.35)!,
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

/// Clean 120Hz page transition that fades out the outgoing route before fading
/// in the incoming route, preventing double-exposure overlap when transparent
/// glass / custom-background Scaffolds are pushed on top of each other.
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
    final fadeIn = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.22, 1.0, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.0, 0.65, curve: Curves.easeInCubic),
    );
    final scaleIn = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final fadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: secondaryAnimation,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
        reverseCurve: const Interval(0.45, 1.0, curve: Curves.easeInCubic),
      ),
    );

    return FadeTransition(
      opacity: fadeOut,
      child: FadeTransition(
        opacity: fadeIn,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1.0).animate(scaleIn),
          child: child,
        ),
      ),
    );
  }
}
