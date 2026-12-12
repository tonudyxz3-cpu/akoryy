import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/akoryy_theme.dart';

/// Transparent frameless Windows titlebar overlay:
/// - Full draggable top strip + double-click to maximize/restore
/// - Minimalist — / □ / × controls that blend into any theme or custom background
class DesktopTitleBarOverlay extends StatefulWidget {
  final MethodChannel windowChannel;
  final bool isLight;

  const DesktopTitleBarOverlay({
    super.key,
    required this.windowChannel,
    required this.isLight,
  });

  static const double height = 32.0;

  @override
  State<DesktopTitleBarOverlay> createState() => _DesktopTitleBarOverlayState();
}

class _DesktopTitleBarOverlayState extends State<DesktopTitleBarOverlay> {
  bool _isMaximized = false;

  Future<void> _startDrag() async {
    try {
      await widget.windowChannel.invokeMethod('startDrag');
    } catch (_) {}
  }

  Future<void> _minimize() async {
    try {
      await widget.windowChannel.invokeMethod('minimize');
    } catch (_) {}
  }

  Future<void> _toggleMaximize() async {
    try {
      final res = await widget.windowChannel.invokeMethod('toggleMaximize');
      if (mounted && res is bool) {
        setState(() => _isMaximized = res);
      }
    } catch (_) {}
  }

  Future<void> _close() async {
    try {
      await widget.windowChannel.invokeMethod('close');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isLight
        ? const Color(0xCC111114)
        : const Color(0xD9FFFFFF);
    final hoverBg = widget.isLight
        ? Colors.black.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.12);

    return SizedBox(
      height: DesktopTitleBarOverlay.height,
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => _startDrag(),
                onDoubleTap: _toggleMaximize,
                child: const SizedBox.expand(),
              ),
            ),
            _WinCaptionButton(
              icon: Icons.remove_rounded,
              iconSize: 15,
              color: fg,
              hoverColor: hoverBg,
              onTap: _minimize,
            ),
            _WinCaptionButton(
              icon: _isMaximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              iconSize: _isMaximized ? 12 : 14,
              color: fg,
              hoverColor: hoverBg,
              onTap: _toggleMaximize,
            ),
            _WinCaptionButton(
              icon: Icons.close_rounded,
              iconSize: 15,
              color: fg,
              hoverColor: const Color(0xFFE81123),
              hoverIconColor: Colors.white,
              onTap: _close,
            ),
          ],
        ),
      ),
    );
  }
}

class _WinCaptionButton extends StatefulWidget {
  final IconData icon;
  final double iconSize;
  final Color color;
  final Color hoverColor;
  final Color? hoverIconColor;
  final VoidCallback onTap;

  const _WinCaptionButton({
    required this.icon,
    required this.iconSize,
    required this.color,
    required this.hoverColor,
    this.hoverIconColor,
    required this.onTap,
  });

  @override
  State<_WinCaptionButton> createState() => _WinCaptionButtonState();
}

class _WinCaptionButtonState extends State<_WinCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 44,
          height: DesktopTitleBarOverlay.height,
          color: _hovered ? widget.hoverColor : Colors.transparent,
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: _hovered
                ? (widget.hoverIconColor ?? AkoryyColors.textPrimary)
                : widget.color,
          ),
        ),
      ),
    );
  }
}
