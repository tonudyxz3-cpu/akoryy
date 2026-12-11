import 'package:flutter/material.dart';

/// Breakpoints and layout helpers for desktop / PC resolutions
/// (1280×720, 1366×768, 1440×900, 1920×1080, 2560×1440, 3840×2160).
class DesktopLayout {
  DesktopLayout._();

  static const double desktopBreakpoint = 900;
  static const double wideDesktopBreakpoint = 1440;

  /// Max width for settings, forms, auth, equalizer, quests, profile.
  static const double compactMaxWidth = 820;

  /// Max width for browse / media screens (Home, Library, Search, Artist, Playlist).
  static const double contentMaxWidth = 1360;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktopBreakpoint;

  static bool isWideDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideDesktopBreakpoint;

  /// Horizontal page padding scaled smoothly for mobile vs laptop vs 1080p/2K/4K.
  static double horizontalPadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 1600) return 32;
    if (w >= 1200) return 24;
    if (w >= 900) return 20;
    return 16;
  }
}

/// Centers its [child] on desktop/wide screens within [maxWidth] while leaving
/// mobile screens full-width. Works seamlessly around ListView, Column, or
/// CustomScrollView.
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? desktopPadding;

  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = DesktopLayout.compactMaxWidth,
    this.desktopPadding,
  });

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < DesktopLayout.desktopBreakpoint) {
      return child;
    }
    Widget inner = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );
    if (desktopPadding != null) {
      inner = Padding(padding: desktopPadding!, child: inner);
    }
    return Align(
      alignment: Alignment.topCenter,
      child: inner,
    );
  }
}
