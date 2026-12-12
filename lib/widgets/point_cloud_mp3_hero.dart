import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../services/theme_service.dart';
import '../theme/akoryy_theme.dart';

class _Pt3 {
  final double x;
  final double y;
  final double z;
  final double weight;

  const _Pt3(this.x, this.y, this.z, [this.weight = 1.0]);
}

/// Hyper-dense frameless interactive 3D point-cloud MP3 player with wired Apple EarPods
/// (~15,000 evenly distributed round white micro-pixels on pure #000000, GPU-batched).
class PointCloudMp3Hero extends StatefulWidget {
  final bool isPlaying;
  final double height;
  final bool isVisible;

  const PointCloudMp3Hero({
    super.key,
    required this.isPlaying,
    this.height = 400,
    this.isVisible = true,
  });

  @override
  State<PointCloudMp3Hero> createState() => _PointCloudMp3HeroState();
}

class _PointCloudMp3HeroState extends State<PointCloudMp3Hero>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Pt3> _points;
  Ticker? _desktopSmoothTicker;

  double _userYaw = 0.0;
  double _userPitch = 0.0;
  double _hoverYaw = 0.0;
  double _hoverPitch = 0.0;
  double _targetHoverYaw = 0.0;
  double _targetHoverPitch = 0.0;

  bool get _isDesktopPlatform =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    _points = _buildUltraDenseCloud();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    );
    if (_isDesktopPlatform) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
      _desktopSmoothTicker = createTicker(_onDesktopTick);
    } else if (widget.isVisible) {
      _controller.repeat();
    }
  }

  void _onGlobalPointer(PointerEvent event) {
    if (!mounted || !widget.isVisible) return;
    if (event is PointerHoverEvent || event is PointerMoveEvent) {
      final size = MediaQuery.maybeSizeOf(context);
      if (size == null || size.width <= 0 || size.height <= 0) return;
      final nx = ((event.position.dx / size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
      final ny = ((event.position.dy / size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
      _targetHoverYaw = nx * 0.65;
      _targetHoverPitch = -ny * 0.36;
      if (_desktopSmoothTicker != null && !_desktopSmoothTicker!.isActive) {
        _desktopSmoothTicker!.start();
      }
    }
  }

  void _onDesktopTick(Duration elapsed) {
    if (!mounted) return;
    const double lerpFactor = 0.14;
    final dy = _targetHoverYaw - _hoverYaw;
    final dp = _targetHoverPitch - _hoverPitch;
    if (dy.abs() < 0.0008 && dp.abs() < 0.0008) {
      _hoverYaw = _targetHoverYaw;
      _hoverPitch = _targetHoverPitch;
      _desktopSmoothTicker?.stop();
      setState(() {});
      return;
    }
    setState(() {
      _hoverYaw += dy * lerpFactor;
      _hoverPitch += dp * lerpFactor;
    });
  }

  @override
  void didUpdateWidget(covariant PointCloudMp3Hero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isDesktopPlatform) {
      if (!widget.isVisible && (_desktopSmoothTicker?.isActive ?? false)) {
        _desktopSmoothTicker?.stop();
      }
      return;
    }
    if (widget.isVisible && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isVisible && _controller.isAnimating) {
      _controller.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    if (_isDesktopPlatform) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    }
    _desktopSmoothTicker?.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Generates ~15,000 evenly distributed 3D micro-pixels:
  /// - MP3 player body (front/back faces, 11-layer beveled sides, screen, click-wheel)
  /// - 3.5mm plug, dense flowing cubic-Bezier cable, Y-splitter
  /// - Pair of classic wired Apple EarPods (tapered stems + sculpted acoustic heads)
  static List<_Pt3> _buildUltraDenseCloud() {
    final pts = <_Pt3>[];

    const double px = -0.34;
    const double py = -0.05;
    const double halfW = 0.56;
    const double halfH = 0.94;
    const double halfD = 0.125;
    const double cornerR = 0.135;

    bool insideRoundedRect(double x, double y, double hw, double hh, double r) {
      final ax = x.abs() - (hw - r);
      final ay = y.abs() - (hh - r);
      if (ax <= 0 && ay <= 0) return true;
      final dx = math.max(ax, 0.0);
      final dy = math.max(ay, 0.0);
      return dx * dx + dy * dy <= r * r;
    }

    // 1. Hyper-dense front & back faces of MP3 player (~6,800 pixels)
    const double step = 0.023;
    for (double y = -halfH + 0.015; y <= halfH - 0.015; y += step) {
      for (double x = -halfW + 0.015; x <= halfW - 0.015; x += step) {
        if (!insideRoundedRect(x, y, halfW, halfH, cornerR)) continue;

        // Back face
        pts.add(_Pt3(px + x, py + y, -halfD, 0.68));

        // Front face: clean dark recess for screen & click-wheel
        final inScreen = x.abs() < 0.42 && y > -0.80 && y < -0.10;
        final wheelDy = y - 0.38;
        final wheelDist = math.sqrt(x * x + wheelDy * wheelDy);
        final inWheel = wheelDist < 0.375;

        if (!inScreen && !inWheel) {
          pts.add(_Pt3(px + x, py + y, halfD, 0.94));
        }
      }
    }

    // 2. Dense beveled perimeter & 11 depth layers on side walls (~2,800 pixels)
    final perimeter = <Offset>[];
    const int topBottomSteps = 48;
    const int sideSteps = 76;
    const int cornerSteps = 18;
    final innerW = halfW - cornerR;
    final innerH = halfH - cornerR;

    void addArc(double cx, double cy, double startA, double endA) {
      for (int i = 0; i < cornerSteps; i++) {
        final a = startA + (endA - startA) * (i / cornerSteps);
        perimeter.add(
          Offset(cx + math.cos(a) * cornerR, cy + math.sin(a) * cornerR),
        );
      }
    }

    for (int i = 0; i < topBottomSteps; i++) {
      final t = i / topBottomSteps;
      perimeter.add(Offset(-innerW + t * (2 * innerW), -halfH));
    }
    addArc(innerW, -innerH, -math.pi / 2, 0);
    for (int i = 0; i < sideSteps; i++) {
      final t = i / sideSteps;
      perimeter.add(Offset(halfW, -innerH + t * (2 * innerH)));
    }
    addArc(innerW, innerH, 0, math.pi / 2);
    for (int i = 0; i < topBottomSteps; i++) {
      final t = i / topBottomSteps;
      perimeter.add(Offset(innerW - t * (2 * innerW), halfH));
    }
    addArc(-innerW, innerH, math.pi / 2, math.pi);
    for (int i = 0; i < sideSteps; i++) {
      final t = i / sideSteps;
      perimeter.add(Offset(-halfW, innerH - t * (2 * innerH)));
    }
    addArc(-innerW, -innerH, math.pi, 3 * math.pi / 2);

    const depthLayers = [
      -1.0,
      -0.8,
      -0.6,
      -0.4,
      -0.2,
      0.0,
      0.2,
      0.4,
      0.6,
      0.8,
      1.0,
    ];
    for (final p in perimeter) {
      for (final dl in depthLayers) {
        final isFrontRim = dl == 1.0;
        pts.add(_Pt3(
          px + p.dx,
          py + p.dy,
          halfD * dl,
          isFrontRim ? 1.18 : 0.78,
        ));
      }
    }

    // 3. Crisp recessed Display Screen bezel + subtle display UI (~750 pixels)
    const double sx = 0.425;
    const double syTop = -0.805;
    const double syBot = -0.095;
    for (int i = 0; i <= 52; i++) {
      final t = i / 52;
      final x = -sx + t * (2 * sx);
      pts.add(_Pt3(px + x, py + syTop, halfD + 0.012, 1.24));
      pts.add(_Pt3(px + x, py + syBot, halfD + 0.012, 1.24));
    }
    for (int i = 1; i < 42; i++) {
      final t = i / 42;
      final y = syTop + t * (syBot - syTop);
      pts.add(_Pt3(px - sx, py + y, halfD + 0.012, 1.24));
      pts.add(_Pt3(px + sx, py + y, halfD + 0.012, 1.24));
    }
    // Inner album square & progress bar on screen
    for (double y = -0.72; y <= -0.36; y += 0.026) {
      for (double x = -0.34; x <= -0.01; x += 0.026) {
        final onEdge =
            (x <= -0.32 || x >= -0.03 || y <= -0.70 || y >= -0.38);
        pts.add(_Pt3(px + x, py + y, halfD + 0.010, onEdge ? 1.0 : 0.62));
      }
    }
    for (int i = 0; i < 18; i++) {
      pts.add(_Pt3(px + 0.05 + i * 0.019, py - 0.61, halfD + 0.010, 1.08));
    }
    for (int i = 0; i < 14; i++) {
      pts.add(_Pt3(px + 0.05 + i * 0.019, py - 0.51, halfD + 0.010, 0.74));
    }
    for (int i = 0; i < 38; i++) {
      final x = -0.35 + i * 0.019;
      pts.add(_Pt3(px + x, py - 0.22, halfD + 0.012, i < 24 ? 1.20 : 0.56));
    }

    // 4. Hyper-dense Classic Click-Wheel + Center Select Button (~960 pixels)
    const double wheelCy = 0.38;
    const ringRadii = [
      0.37,
      0.345,
      0.32,
      0.295,
      0.27,
      0.245,
      0.22,
      0.195,
      0.17,
      0.145,
    ];
    const ringCounts = [116, 108, 100, 92, 84, 76, 68, 60, 52, 46];
    for (int rIdx = 0; rIdx < ringRadii.length; rIdx++) {
      final rad = ringRadii[rIdx];
      final count = ringCounts[rIdx];
      final isEdge = rIdx == 0 || rIdx == ringRadii.length - 1;
      final w = isEdge ? 1.26 : 0.78;
      for (int i = 0; i < count; i++) {
        final a = (i / count) * 2 * math.pi;
        pts.add(_Pt3(
          px + math.cos(a) * rad,
          py + wheelCy + math.sin(a) * rad,
          halfD + 0.014,
          w,
        ));
      }
    }
    for (final centerRing in const [
      (0.105, 32, 0.90),
      (0.072, 22, 0.94),
      (0.038, 14, 0.98),
    ]) {
      final rad = centerRing.$1;
      final cnt = centerRing.$2;
      final w = centerRing.$3;
      for (int i = 0; i < cnt; i++) {
        final a = (i / cnt) * 2 * math.pi;
        pts.add(_Pt3(
          px + math.cos(a) * rad,
          py + wheelCy + math.sin(a) * rad,
          halfD + 0.016,
          w,
        ));
      }
    }
    pts.add(_Pt3(px, py + wheelCy, halfD + 0.018, 1.12));

    // 5. 3.5mm Headphone Plug at bottom of MP3 player (~240 pixels)
    const double jackX = px + 0.20;
    const double jackY = py + halfH;
    for (int k = 0; k < 15; k++) {
      final y = jackY + 0.018 + k * 0.016;
      final r = k < 10 ? 0.044 : 0.032;
      for (int a = 0; a < 16; a++) {
        final ang = (a / 16) * 2 * math.pi;
        pts.add(_Pt3(
          jackX + math.cos(ang) * r,
          y,
          math.sin(ang) * r,
          1.06,
        ));
      }
    }

    // Helper: hyper-dense 3D cubic-Bezier cylindrical cable
    void addBezierCable(
      _Pt3 p0,
      _Pt3 p1,
      _Pt3 p2,
      _Pt3 p3,
      int samples, {
      double radius = 0.017,
      int ringPts = 7,
      double weight = 0.96,
    }) {
      for (int i = 0; i <= samples; i++) {
        final t = i / samples;
        final u = 1.0 - t;
        final x = u * u * u * p0.x +
            3 * u * u * t * p1.x +
            3 * u * t * t * p2.x +
            t * t * t * p3.x;
        final y = u * u * u * p0.y +
            3 * u * u * t * p1.y +
            3 * u * t * t * p2.y +
            t * t * t * p3.y;
        final z = u * u * u * p0.z +
            3 * u * u * t * p1.z +
            3 * u * t * t * p2.z +
            t * t * t * p3.z;
        for (int k = 0; k < ringPts; k++) {
          final ang = (k / ringPts) * 2 * math.pi + i * 0.35;
          pts.add(_Pt3(
            x + math.cos(ang) * radius,
            y,
            z + math.sin(ang) * radius,
            weight,
          ));
        }
      }
    }

    // 6. Dense flowing cable loop from jack -> Y-splitter (~850 pixels)
    const jackEnd = _Pt3(jackX, jackY + 0.25, 0.0);
    const splitter = _Pt3(0.70, 0.28, 0.12);
    addBezierCable(
      jackEnd,
      const _Pt3(jackX + 0.05, jackY + 0.62, 0.18),
      const _Pt3(0.78, 0.98, 0.25),
      splitter,
      120,
      radius: 0.017,
      ringPts: 7,
      weight: 0.96,
    );

    // Y-splitter capsule (~180 pixels)
    for (int k = 0; k < 12; k++) {
      final y = splitter.y - k * 0.014;
      for (int a = 0; a < 16; a++) {
        final ang = (a / 16) * 2 * math.pi;
        pts.add(_Pt3(
          splitter.x + math.cos(ang) * 0.044,
          y,
          splitter.z + math.sin(ang) * 0.044,
          1.12,
        ));
      }
    }

    // 7. Left & Right EarPod branch cables (~550 pixels)
    const leftStemBottom = _Pt3(0.48, -0.14, 0.24);
    const rightStemBottom = _Pt3(0.96, -0.06, -0.14);

    addBezierCable(
      const _Pt3(0.70, 0.15, 0.12),
      const _Pt3(0.57, 0.04, 0.24),
      const _Pt3(0.46, -0.03, 0.28),
      leftStemBottom,
      54,
      radius: 0.013,
      ringPts: 5,
      weight: 0.92,
    );
    addBezierCable(
      const _Pt3(0.70, 0.15, 0.12),
      const _Pt3(0.86, 0.06, 0.02),
      const _Pt3(0.98, 0.01, -0.10),
      rightStemBottom,
      54,
      radius: 0.013,
      ringPts: 5,
      weight: 0.92,
    );

    // 8. Hyper-Dense Classic Wired Apple EarPods (~2,500 pixels total)
    void addEarPod({
      required _Pt3 stemBase,
      required double tiltZ,
      required double facingX,
    }) {
      const double stemLen = 0.44;
      const double stemR = 0.043;
      final cosT = math.cos(tiltZ);
      final sinT = math.sin(tiltZ);

      _Pt3 transform(double lx, double ly, double lz, double w) {
        final rx = lx * cosT - ly * sinT;
        final ry = lx * sinT + ly * cosT;
        return _Pt3(stemBase.x + rx, stemBase.y + ry, stemBase.z + lz, w);
      }

      // Cylindrical stem (34 rings x 18 dots)
      for (int s = 0; s <= 33; s++) {
        final ly = -(s / 33) * stemLen;
        final r = stemR * (0.94 + 0.10 * (s / 33));
        for (int a = 0; a < 18; a++) {
          final ang = (a / 18) * 2 * math.pi;
          pts.add(transform(
            math.cos(ang) * r,
            ly,
            math.sin(ang) * r,
            1.04,
          ));
        }
      }

      // Sculpted EarPod acoustic head (24 lat x up to 38 lon)
      const double headCenterY = -stemLen - 0.115;
      final double headCenterX = facingX * 0.085;
      const double rx = 0.19;
      const double ry = 0.15;
      const double rz = 0.135;

      for (int lat = 1; lat <= 23; lat++) {
        final phi = (lat / 24) * math.pi;
        final sinPhi = math.sin(phi);
        final cosPhi = math.cos(phi);
        final ringCount = math.max(12, (38 * sinPhi).round());
        for (int lon = 0; lon < ringCount; lon++) {
          final theta = (lon / ringCount) * 2 * math.pi;
          final lx = headCenterX + rx * sinPhi * math.cos(theta);
          final ly = headCenterY + ry * cosPhi;
          final lz = rz * sinPhi * math.sin(theta);
          pts.add(transform(lx, ly, lz, 1.14));
        }
      }

      // Acoustic nozzle grille (3 concentric rings)
      final tipX = headCenterX + facingX * 0.20;
      for (int ring = 1; ring <= 3; ring++) {
        final rr = ring * 0.024;
        final cnt = 8 + ring * 8;
        for (int a = 0; a < cnt; a++) {
          final ang = (a / cnt) * 2 * math.pi;
          pts.add(transform(
            tipX,
            headCenterY + math.cos(ang) * rr,
            math.sin(ang) * rr,
            1.28,
          ));
        }
      }
    }

    addEarPod(stemBase: leftStemBottom, tiltZ: -0.18, facingX: -1.0);
    addEarPod(stemBase: rightStemBottom, tiltZ: 0.22, facingX: 1.0);

    return pts;
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = _isDesktopPlatform;
    return GestureDetector(
      onPanUpdate: (details) {
        setState(() {
          _userYaw += details.delta.dx * 0.011;
          _userPitch =
              (_userPitch - details.delta.dy * 0.008).clamp(-0.55, 0.55);
        });
      },
      child: Container(
        height: widget.height,
        width: double.infinity,
        color: AkoryyColors.scaffoldBg,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value * 2 * math.pi;
            final autoYaw =
                isDesktop ? 0.0 : t * (widget.isPlaying ? 1.3 : 1.0);
            final autoPitch =
                isDesktop ? 0.0 : (0.13 * math.sin(t * 2.0) - 0.07);
            final bobY = isDesktop ? 0.0 : (0.025 * math.sin(t * 2.0));

            return RepaintBoundary(
              child: CustomPaint(
                painter: _HighDensityPointCloudPainter(
                  points: _points,
                  yaw: autoYaw + _userYaw + _hoverYaw,
                  pitch: autoPitch + _userPitch + _hoverPitch,
                  bobY: bobY,
                  isLight: ThemeService.instance.isLight,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HighDensityPointCloudPainter extends CustomPainter {
  static const int _bucketCount = 12;
  // Reusable zero-GC buffers shared across frames on the UI thread.
  static List<Float32List>? _bucketBuffers;
  static int _allocatedPerBucket = 0;

  final List<_Pt3> points;
  final double yaw;
  final double pitch;
  final double bobY;
  final bool isLight;

  const _HighDensityPointCloudPainter({
    required this.points,
    required this.yaw,
    required this.pitch,
    required this.bobY,
    this.isLight = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.52;
    final scale = math.min(size.width, size.height) * 0.45;
    const double cameraDist = 4.3;

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosX = math.cos(pitch);
    final sinX = math.sin(pitch);

    final neededPerBucket = points.length * 2;
    if (_bucketBuffers == null || _allocatedPerBucket < neededPerBucket) {
      _allocatedPerBucket = neededPerBucket;
      _bucketBuffers = List<Float32List>.generate(
        _bucketCount,
        (_) => Float32List(neededPerBucket),
      );
    }
    final buffers = _bucketBuffers!;
    final counts = Int32List(_bucketCount);

    for (final pt in points) {
      final x1 = pt.x * cosY + pt.z * sinY;
      final z1 = -pt.x * sinY + pt.z * cosY;
      final y1 = pt.y + bobY;

      final y2 = y1 * cosX - z1 * sinX;
      final z2 = y1 * sinX + z1 * cosX;

      final perspective = cameraDist / (cameraDist - z2);
      final sx = cx + x1 * scale * perspective;
      final sy = cy + y2 * scale * perspective;

      final depthNorm = ((z2 + 1.35) / 2.7).clamp(0.0, 1.0);
      final weightNorm = ((pt.weight - 0.55) / 0.75).clamp(0.0, 1.0);
      final score = (depthNorm * 0.78 + weightNorm * 0.22).clamp(0.0, 1.0);
      final b = (score * (_bucketCount - 1)).round();

      final idx = counts[b];
      final buf = buffers[b];
      buf[idx] = sx;
      buf[idx + 1] = sy;
      counts[b] = idx + 2;
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = false;

    for (int b = 0; b < _bucketCount; b++) {
      final count = counts[b];
      if (count == 0) continue;
      final frac = b / (_bucketCount - 1);
      final alpha = (0.12 + frac * 0.88).clamp(0.12, 1.0);
      final sizeFactor = (size.height / 368.0).clamp(1.0, 1.45);
      paint
        ..color = isLight
            ? Color.fromRGBO(14, 14, 18, alpha)
            : Color.fromRGBO(250, 250, 248, alpha)
        ..strokeWidth = (1.05 + frac * 1.40) * sizeFactor;

      canvas.drawRawPoints(
        PointMode.points,
        Float32List.sublistView(buffers[b], 0, count),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HighDensityPointCloudPainter oldDelegate) =>
      oldDelegate.yaw != yaw ||
      oldDelegate.pitch != pitch ||
      oldDelegate.bobY != bobY ||
      oldDelegate.isLight != isLight;
}
