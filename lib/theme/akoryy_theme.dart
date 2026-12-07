import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AkoryyColors {
  static const Color bg = Color(0xFF090909);
  static const Color surface = Color(0xFF141414);
  static const Color elevated = Color(0xFF1F1F22);
  static const Color border = Color(0xFF262629);
  static const Color accent = Color(0xFFFFFFFF);
  static const Color accentSoft = Color(0xFFD4D4D8);
  static const Color mint = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF8A8A8E);
  static const Color danger = Color(0xFFD9534F);
}

class AkoryyTheme {
  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AkoryyColors.bg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothSlideTransitionsBuilder(),
          TargetPlatform.iOS: _SmoothSlideTransitionsBuilder(),
          TargetPlatform.windows: _SmoothSlideTransitionsBuilder(),
        },
      ),
      colorScheme: const ColorScheme.dark(
        primary: AkoryyColors.accent,
        onPrimary: AkoryyColors.bg,
        secondary: AkoryyColors.accentSoft,
        surface: AkoryyColors.surface,
        error: AkoryyColors.danger,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: GoogleFonts.nunito().fontFamily,
        bodyColor: AkoryyColors.textPrimary,
        displayColor: AkoryyColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AkoryyColors.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AkoryyColors.textPrimary,
      ),
      dividerColor: AkoryyColors.border,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AkoryyColors.accent,
          foregroundColor: AkoryyColors.bg,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AkoryyColors.textPrimary,
          side: const BorderSide(color: AkoryyColors.border),
          shape: const StadiumBorder(),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AkoryyColors.elevated,
        contentTextStyle: GoogleFonts.nunito(
          color: AkoryyColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AkoryyColors.border),
        ),
      ),
    );
  }
}

class _SmoothSlideTransitionsBuilder extends PageTransitionsBuilder {
  const _SmoothSlideTransitionsBuilder();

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
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.08, 0),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: curved,
        child: child,
      ),
    );
  }
}
