import 'package:flutter/material.dart';

/// Renders one or more cover images through a crisp circular dot-matrix
/// pixel grid on pure black `#000000`, matching the point-cloud 3D player.
class DotMatrixArtwork extends StatelessWidget {
  final List<String> coverUrls;
  final IconData fallbackIcon;
  final double dotPitch;
  final double dotRadiusFactor;
  final double borderRadius;

  const DotMatrixArtwork({
    super.key,
    required this.coverUrls,
    this.fallbackIcon = Icons.waves_rounded,
    this.dotPitch = 5.4,
    this.dotRadiusFactor = 0.39,
    this.borderRadius = 16,
  });

  // Slight contrast & vibrancy boost so colored dots pop cleanly on pure black.
  static const ColorFilter _dotPopFilter = ColorFilter.matrix(<double>[
    1.18, 0, 0, 0, 6,
    0, 1.18, 0, 0, 6,
    0, 0, 1.18, 0, 6,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColorFiltered(
                colorFilter: _dotPopFilter,
                child: _buildPixelatedContent(),
              ),
              IgnorePointer(
                child: CustomPaint(
                  painter: _DotMatrixMaskPainter(
                    pitch: dotPitch,
                    radiusFactor: dotRadiusFactor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPixelatedContent() {
    if (coverUrls.isEmpty) {
      return Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 0.95,
            colors: [
              Color(0xFF4A4A52),
              Color(0xFF1A1A1E),
              Color(0xFF060607),
            ],
          ),
        ),
        child: Center(
          child: Icon(
            fallbackIcon,
            size: 54,
            color: const Color(0xCCFFFFFF),
          ),
        ),
      );
    }

    if (coverUrls.length == 1) {
      return _PixelImage(
        url: coverUrls.first,
        pixelWidth: 34,
        fallbackIcon: fallbackIcon,
      );
    }

    // Up to 4 vertical strips collage, each rendered at crisp low-res pixels.
    final strips = coverUrls.take(4).toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final url in strips)
          Expanded(
            child: _PixelImage(
              url: url,
              pixelWidth: 16,
              fallbackIcon: fallbackIcon,
            ),
          ),
      ],
    );
  }
}

class _PixelImage extends StatelessWidget {
  final String url;
  final int pixelWidth;
  final IconData fallbackIcon;

  const _PixelImage({
    required this.url,
    required this.pixelWidth,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Image(
      image: ResizeImage(
        NetworkImage(url),
        width: pixelWidth,
      ),
      fit: BoxFit.cover,
      filterQuality: FilterQuality.none,
      errorBuilder: (_, _, _) => Container(
        color: const Color(0xFF18181B),
        child: Center(
          child: Icon(
            fallbackIcon,
            size: 28,
            color: const Color(0x66FFFFFF),
          ),
        ),
      ),
    );
  }
}

class _DotMatrixMaskPainter extends CustomPainter {
  final double pitch;
  final double radiusFactor;

  _DotMatrixMaskPainter({
    required this.pitch,
    required this.radiusFactor,
  });

  Size? _cachedSize;
  Path? _cachedPath;

  static final Paint _maskPaint = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  Path _getMaskPath(Size size) {
    if (_cachedSize == size && _cachedPath != null) {
      return _cachedPath!;
    }
    final path = Path()..fillType = PathFillType.evenOdd;
    path.addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final r = pitch * radiusFactor;
    final cols = (size.width / pitch).floor();
    final rows = (size.height / pitch).floor();
    final offsetX = (size.width - cols * pitch) * 0.5 + pitch * 0.5;
    final offsetY = (size.height - rows * pitch) * 0.5 + pitch * 0.5;

    for (int row = 0; row < rows; row++) {
      final cy = offsetY + row * pitch;
      for (int col = 0; col < cols; col++) {
        final cx = offsetX + col * pitch;
        path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      }
    }

    _cachedSize = size;
    _cachedPath = path;
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawPath(_getMaskPath(size), _maskPaint);
  }

  @override
  bool shouldRepaint(covariant _DotMatrixMaskPainter oldDelegate) =>
      oldDelegate.pitch != pitch || oldDelegate.radiusFactor != radiusFactor;
}
