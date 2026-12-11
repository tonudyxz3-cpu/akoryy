import 'package:flutter/material.dart';

/// Fluid breakpoints and layout helpers for mobile, laptop, Full HD (1920×1080),
/// QHD (2560×1440), Ultrawide (3440×1440), and 4K (3840×2160) monitors.
class DesktopLayout {
  DesktopLayout._();

  static const double desktopBreakpoint = 840;
  static const double wideDesktopBreakpoint = 1440;
  static const double ultraWideBreakpoint = 2200;

  /// Base width for settings, profile, quests, equalizer, rooms, admin.
  /// [ResponsiveCenter] scales this fluidly to match the monitor width without
  /// leaving huge empty black side margins on 1920×1080 / 2K / Ultrawide displays.
  static const double compactMaxWidth = 1600;

  /// Max width for browse / media screens (Home, Library, Search, Artist, Playlist).
  /// Fills 100% of 1280p / 1366p / 1440p / 1920p screens and softly caps on 4K/Ultrawide.
  static const double contentMaxWidth = 2400;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktopBreakpoint;

  static bool isWideDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideDesktopBreakpoint;

  /// Horizontal page padding scaled smoothly across monitor resolutions.
  static double horizontalPadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 2400) return 56;
    if (w >= 1800) return 40;
    if (w >= 1400) return 32;
    if (w >= 1000) return 24;
    return 16;
  }

  /// Adaptive sidebar width across desktop monitor resolutions.
  static double sidebarWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 2400) return 280;
    if (w >= 1800) return 256;
    if (w >= 1280) return 232;
    return 204;
  }

  /// Computes a fluid content max width for the current available container width.
  static double resolveMaxWidth(double availableWidth, double requestedMaxWidth) {
    // Narrow form screens (auth login/register/verify) keep their exact cap.
    if (requestedMaxWidth <= 600) {
      return requestedMaxWidth;
    }

    // Browse / media screens: fill full monitor width up to 2400px.
    if (requestedMaxWidth >= contentMaxWidth) {
      return availableWidth <= contentMaxWidth
          ? availableWidth
          : contentMaxWidth;
    }

    // Profile / Settings / Customization / Admin screens:
    // Fill 100% on smaller laptops, ~94% on 1440p/1920p, and softly cap on 2K/Ultrawide/4K.
    if (availableWidth <= 1280) {
      return availableWidth;
    }
    if (availableWidth <= 2000) {
      return (availableWidth * 0.94).clamp(1200.0, 1840.0);
    }
    return 1960.0;
  }
}

/// Adapts its [child] smoothly to any horizontal monitor resolution using
/// [LayoutBuilder] so it works both full-screen and beside the desktop sidebar.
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final avail = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        if (avail < DesktopLayout.desktopBreakpoint) {
          return child;
        }
        final resolvedMax = DesktopLayout.resolveMaxWidth(avail, maxWidth);
        Widget inner = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: resolvedMax),
          child: child,
        );
        if (desktopPadding != null) {
          inner = Padding(padding: desktopPadding!, child: inner);
        }
        return Align(
          alignment: Alignment.topCenter,
          child: inner,
        );
      },
    );
  }
}
