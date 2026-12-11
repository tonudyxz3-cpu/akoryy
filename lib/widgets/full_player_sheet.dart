import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../screens/artist_screen.dart';
import '../services/app_settings_service.dart';
import '../services/auth_service.dart';
import '../services/cover_palette_service.dart';
import '../services/library_service.dart';
import '../services/locale_service.dart';
import '../services/music_service.dart';
import '../services/player_controller.dart';
import '../theme/akoryy_theme.dart';
import 'track_artwork.dart';
import 'track_options_sheet.dart';

void openFullPlayer({
  required BuildContext context,
  required PlayerController player,
  required LibraryService library,
  AuthService? auth,
}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, _, _) => FullPlayerScreen(
        player: player,
        library: library,
        auth: auth,
      ),
      transitionsBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutExpo,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    ),
  );
}

class FullPlayerScreen extends StatefulWidget {
  final PlayerController player;
  final LibraryService library;
  final AuthService? auth;

  const FullPlayerScreen({
    super.key,
    required this.player,
    required this.library,
    this.auth,
  });

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen>
    with TickerProviderStateMixin {
  double _dragOffset = 0.0;
  double? _scrubProgress;
  bool _lastHeartWasLike = true;

  late final AnimationController _heartCtrl;
  late final Animation<double> _heartScale;
  late final Animation<double> _heartOpacity;
  late final AnimationController _vinylCtrl;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    _heartScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.42, end: 1.18)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.18, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 25,
      ),
      TweenSequenceItem(
        tween: ConstantTween(1.0),
        weight: 30,
      ),
    ]).animate(_heartCtrl);
    _heartOpacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: ConstantTween(1.0),
        weight: 38,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 40,
      ),
    ]).animate(_heartCtrl);

    _vinylCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (widget.player.isPlaying) {
      _vinylCtrl.repeat();
    }
    widget.player.addListener(_syncVinylSpin);
  }

  void _syncVinylSpin() {
    if (!mounted) return;
    if (widget.player.isPlaying &&
        AppSettingsService.instance.playerStyle == PlayerStyle.vinyl) {
      if (!_vinylCtrl.isAnimating) _vinylCtrl.repeat();
    } else {
      if (_vinylCtrl.isAnimating) _vinylCtrl.stop();
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_syncVinylSpin);
    _heartCtrl.dispose();
    _vinylCtrl.dispose();
    super.dispose();
  }

  void _onArtworkDoubleTap(TrackItem track) {
    final wasLiked = widget.library.isLiked(track.id);
    HapticFeedback.mediumImpact();
    widget.library.toggleLike(track);
    setState(() {
      _lastHeartWasLike = !wasLiked;
    });
    _heartCtrl.forward(from: 0.0);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final next = _dragOffset + details.delta.dy;
    setState(() {
      _dragOffset = next < 0 ? 0.0 : next;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffset > 120 || velocity > 500) {
      Navigator.of(context).pop();
    } else {
      setState(() => _dragOffset = 0.0);
    }
  }

  String _formatSpeed(double speed) {
    if (speed == speed.roundToDouble()) return '${speed.toStringAsFixed(1)}x';
    final s = speed.toStringAsFixed(2);
    if (s.endsWith('0')) return '${s.substring(0, s.length - 1)}x';
    return '${s}x';
  }

  Widget _buildTrackFlipSwitcher({
    required String trackKey,
    required Widget child,
    double slideFraction = 0.22,
    bool scale = false,
    AlignmentGeometry alignment = Alignment.center,
  }) {
    final dir = widget.player.lastSkipDirection.toDouble();
    final targetKey = ValueKey<String>(trackKey);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: alignment,
        clipBehavior: Clip.none,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      transitionBuilder: (widgetChild, animation) {
        final isIncoming = widgetChild.key == targetKey;
        final offsetTween = Tween<Offset>(
          begin: Offset(
            isIncoming ? dir * slideFraction : -dir * slideFraction,
            0,
          ),
          end: Offset.zero,
        );
        Widget animated = SlideTransition(
          position: offsetTween.animate(animation),
          child: FadeTransition(
            opacity: animation,
            child: widgetChild,
          ),
        );
        if (scale) {
          animated = ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(animation),
            child: animated,
          );
        }
        return animated;
      },
      child: KeyedSubtree(
        key: targetKey,
        child: child,
      ),
    );
  }

  void _openSpeedSheet(BuildContext context, Color accent) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AkoryyColors.solidSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: widget.player,
          builder: (context, _) {
            final current = widget.player.playbackSpeed;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AkoryyColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Icon(Icons.speed_rounded, color: accent, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            S.t('Скорость воспроизведения', 'Playback speed'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _formatSpeed(current),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: PlayerController.speedPresets.map((preset) {
                        final selected = (current - preset).abs() < 0.02;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.player.setPlaybackSpeed(preset);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? accent : AkoryyColors.elevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected ? accent : AkoryyColors.border,
                              ),
                            ),
                            child: Text(
                              _formatSpeed(preset),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? (accent.computeLuminance() > 0.45
                                        ? const Color(0xFF09090B)
                                        : Colors.white)
                                    : AkoryyColors.textPrimary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 8,
                        ),
                        activeTrackColor: accent,
                        inactiveTrackColor: AkoryyColors.elevated,
                        thumbColor: accent,
                      ),
                      child: Slider(
                        value: current.clamp(0.5, 2.0),
                        min: 0.5,
                        max: 2.0,
                        divisions: 30,
                        label: _formatSpeed(current),
                        onChanged: (v) => widget.player.setPlaybackSpeed(v),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '0.5x',
                          style: TextStyle(
                            fontSize: 12,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                        if ((current - 1.0).abs() >= 0.02)
                          TextButton(
                            onPressed: () => widget.player.setPlaybackSpeed(1.0),
                            child: Text(
                              S.t('Сбросить (1.0x)', 'Reset (1.0x)'),
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        Text(
                          '2.0x',
                          style: TextStyle(
                            fontSize: 12,
                            color: AkoryyColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBackground(
    AppSettingsService cfg,
    TrackItem track,
    CoverPalette pal,
  ) {
    final hasCustomPlayerBg = cfg.customPlayerBgPath != null &&
        cfg.customPlayerBgPath!.isNotEmpty &&
        File(cfg.customPlayerBgPath!).existsSync();

    if (hasCustomPlayerBg) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: cfg.bgBlur.clamp(0.0, 38.0),
              sigmaY: cfg.bgBlur.clamp(0.0, 38.0),
            ),
            child: Image.file(
              File(cfg.customPlayerBgPath!),
              fit: BoxFit.cover,
            ),
          ),
          ColoredBox(
            color: Colors.black.withValues(alpha: cfg.bgDim.clamp(0.15, 0.85)),
          ),
        ],
      );
    }

    final hasArt = track.artworkUrl != null && track.artworkUrl!.isNotEmpty;

    if (cfg.coverInCover && hasArt) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Transform.scale(
              scale: 1.25,
              child: Image.network(
                track.artworkUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(color: pal.dominant),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.15),
                radius: 1.15,
                colors: [
                  Color(0x28000000),
                  Color(0x88000000),
                  Color(0xD8000000),
                ],
                stops: [0.0, 0.58, 1.0],
              ),
            ),
          ),
        ],
      );
    }

    switch (cfg.playerBgStyle) {
      case PlayerBgStyle.none:
        return const ColoredBox(color: Color(0xFF000000));

      case PlayerBgStyle.tint:
        return AnimatedContainer(
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(pal.accent, const Color(0xFF0A0A0F), 0.42)!,
                pal.dominant,
                Color.lerp(pal.secondary, const Color(0xFF060609), 0.55)!,
                const Color(0xFF07070A),
              ],
              stops: const [0.0, 0.34, 0.72, 1.0],
            ),
          ),
        );

      case PlayerBgStyle.blended:
        return Stack(
          fit: StackFit.expand,
          children: [
            if (hasArt)
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Transform.scale(
                  scale: 1.24,
                  child: Image.network(
                    track.artworkUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(color: pal.dominant),
                  ),
                ),
              )
            else
              ColoredBox(color: pal.dominant),
            AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -0.35),
                  radius: 1.25,
                  colors: [
                    pal.accent.withValues(alpha: 0.40),
                    pal.secondary.withValues(alpha: 0.52),
                    const Color(0xD6050508),
                  ],
                  stops: const [0.0, 0.52, 1.0],
                ),
              ),
            ),
          ],
        );

      case PlayerBgStyle.cover:
        return Stack(
          fit: StackFit.expand,
          children: [
            if (hasArt)
              ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: cfg.bgBlur.clamp(10.0, 36.0),
                  sigmaY: cfg.bgBlur.clamp(10.0, 36.0),
                ),
                child: Transform.scale(
                  scale: 1.16,
                  child: Image.network(
                    track.artworkUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: Color(0xFF0C0C10)),
                  ),
                ),
              )
            else
              const ColoredBox(color: Color(0xFF0C0C10)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x66000000),
                    Color(0x4A000000),
                    Color(0x8A000000),
                    Color(0xC9000000),
                  ],
                  stops: [0.0, 0.35, 0.72, 1.0],
                ),
              ),
            ),
          ],
        );

      case PlayerBgStyle.color:
        final baseColor = cfg.dynamicCoverTheme
            ? Color.lerp(pal.dominant, pal.accent, 0.25)!
            : (cfg.palette.isMonochrome
                ? Color.lerp(pal.dominant, const Color(0xFF1E2233), 0.35)!
                : Color.lerp(cfg.palette.darkSurfaceTint,
                    cfg.palette.accentColor, 0.18)!);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                baseColor,
                Color.lerp(baseColor, const Color(0xFF060609), 0.55)!,
              ],
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.player,
        widget.library,
        LocaleService.instance,
        AppSettingsService.instance,
        CoverPaletteService.instance,
      ]),
      builder: (context, _) {
        final cfg = AppSettingsService.instance;
        final track = widget.player.currentTrack;
        if (track == null) {
          return Scaffold(
            body: Center(
              child: Text(S.t('Нет активного трека', 'No active track')),
            ),
          );
        }

        final pal =
            CoverPaletteService.instance.activePalette ?? CoverPalette.fallback;
        final playerAccent = cfg.dynamicCoverTheme ? pal.accent : Colors.white;
        final onPlayerAccent = playerAccent.computeLuminance() > 0.45
            ? const Color(0xFF0A0A0D)
            : Colors.white;

        final isLarge = cfg.playerStyle == PlayerStyle.large;
        final isVinyl = cfg.playerStyle == PlayerStyle.vinyl;
        final isLiked = widget.library.isLiked(track.id);
        final next = widget.player.nextTrack;
        final contextTitle = widget.player.queueContextTitle ?? track.source;
        final isLikedCtx = widget.player.isLikedContext;
        final effectiveDurMs = widget.player.duration.inMilliseconds > 0
            ? widget.player.duration.inMilliseconds
            : (track.durationSec * 1000);
        final displayProgress = _scrubProgress ?? widget.player.progress;
        final displayPosition = _scrubProgress != null
            ? Duration(
                milliseconds: (effectiveDurMs * _scrubProgress!).round(),
              )
            : widget.player.position;
        final displayDuration = widget.player.duration.inMilliseconds > 0
            ? widget.player.duration
            : Duration(seconds: track.durationSec);

        final speed = widget.player.playbackSpeed;
        final speedModified = (speed - 1.0).abs() >= 0.02;
        final isDesktopWide = MediaQuery.sizeOf(context).width >= 900;

        if (isDesktopWide) {
          return _buildDesktopFullPlayer(
            context: context,
            cfg: cfg,
            track: track,
            pal: pal,
            playerAccent: playerAccent,
            onPlayerAccent: onPlayerAccent,
            isVinyl: isVinyl,
            isLiked: isLiked,
            contextTitle: contextTitle,
            isLikedCtx: isLikedCtx,
            displayProgress: displayProgress,
            displayPosition: displayPosition,
            displayDuration: displayDuration,
            speed: speed,
            speedModified: speedModified,
          );
        }

        return GestureDetector(
          onVerticalDragUpdate: _onVerticalDragUpdate,
          onVerticalDragEnd: _onVerticalDragEnd,
          child: Transform.translate(
            offset: Offset(0, _dragOffset),
            child: Scaffold(
              backgroundColor: const Color(0xFF0A0A0D),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. RepaintBoundary-cached Player Background
                  RepaintBoundary(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 420),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        fit: StackFit.expand,
                        children: [
                          ...previousChildren,
                          ?currentChild,
                        ],
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(
                          'bg_${track.id}_${cfg.playerBgStyle.name}_${cfg.coverInCover}',
                        ),
                        child: _buildBackground(cfg, track, pal),
                      ),
                    ),
                  ),

                  // 2. Foreground Player Content (Mobile / Narrow)
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isLarge ? 14 : 22,
                        6,
                        isLarge ? 14 : 22,
                        isLarge ? 16 : 20,
                      ),
                      child: Column(
                        children: [
                          // Top bar: Back | Playlist Pill | Menu
                          SizedBox(
                            height: 52,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: IconButton(
                                    onPressed: () => Navigator.pop(context),
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 32,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(26),
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: 18,
                                          sigmaY: 18,
                                        ),
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            maxWidth: 184,
                                          ),
                                          padding: const EdgeInsets.fromLTRB(
                                              12, 6, 6, 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0x33FFFFFF),
                                            borderRadius:
                                                BorderRadius.circular(26),
                                            border: Border.all(
                                              color: const Color(0x38FFFFFF),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                isLikedCtx
                                                    ? Icons.favorite_rounded
                                                    : Icons.queue_music_rounded,
                                                size: 15,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  contextTitle,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              GestureDetector(
                                                onTap:
                                                    widget.player.toggleShuffle,
                                                child: Container(
                                                  width: 25,
                                                  height: 25,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        widget.player.isShuffle
                                                            ? playerAccent
                                                            : const Color(
                                                                0x33FFFFFF),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Icon(
                                                    Icons.shuffle_rounded,
                                                    size: 13,
                                                    color:
                                                        widget.player.isShuffle
                                                            ? onPlayerAccent
                                                            : Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: IconButton(
                                    tooltip: S.t('Меню трека', 'Track menu'),
                                    onPressed: () => showTrackOptionsSheet(
                                      context: context,
                                      track: track,
                                      library: widget.library,
                                      player: widget.player,
                                      auth: widget.auth,
                                    ),
                                    icon: const Icon(
                                      Icons.more_vert_rounded,
                                      size: 24,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3. Track Artwork (Standard / Large / Vinyl + Cover-in-Cover + Double-Tap Like/Unlike)
                          Expanded(
                            child: Center(
                              child: LayoutBuilder(
                                builder: (context, box) {
                                  final minSide = box.maxWidth < box.maxHeight
                                      ? box.maxWidth
                                      : box.maxHeight;
                                  final double artSize = isLarge
                                      ? (minSide * 0.98).clamp(210.0, 440.0)
                                      : (minSide * 0.84).clamp(160.0, 296.0);
                                  final double artRadius = isVinyl
                                      ? artSize * 0.5
                                      : cfg.coverBorderRadius;

                                  Widget artworkBody;
                                  if (isVinyl) {
                                    artworkBody = RotationTransition(
                                      turns: _vinylCtrl,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Container(
                                            width: artSize,
                                            height: artSize,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: const Color(0x44FFFFFF),
                                                width: 2.5,
                                              ),
                                            ),
                                            child: TrackArtwork(
                                              track: track,
                                              size: artSize,
                                              borderRadius: artSize * 0.5,
                                            ),
                                          ),
                                          Container(
                                            width: artSize * 0.24,
                                            height: artSize * 0.24,
                                            decoration: BoxDecoration(
                                              color: const Color(0xCC0A0A0D),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: const Color(0x55FFFFFF),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Center(
                                              child: Container(
                                                width: 14,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: playerAccent,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  } else {
                                    artworkBody = TrackArtwork(
                                      track: track,
                                      size: artSize,
                                      borderRadius: artRadius,
                                    );
                                  }

                                  return GestureDetector(
                                    onDoubleTap: () =>
                                        _onArtworkDoubleTap(track),
                                    onHorizontalDragEnd: (details) {
                                      final vx = details.primaryVelocity ?? 0;
                                      if (vx < -220) {
                                        widget.player.playNext();
                                      } else if (vx > 220) {
                                        widget.player.playPrevious();
                                      }
                                    },
                                    child: _buildTrackFlipSwitcher(
                                      trackKey: 'mob_art_${track.id}',
                                      scale: true,
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 260),
                                        curve: Curves.easeOutCubic,
                                        width: artSize,
                                        height: artSize,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(artRadius),
                                          boxShadow: [
                                            BoxShadow(
                                              color: cfg.coverInCover
                                                  ? const Color(0xAA000000)
                                                  : (cfg.dynamicCoverTheme
                                                      ? pal.accent.withValues(
                                                          alpha: 0.24)
                                                      : const Color(0x66000000)),
                                              blurRadius: cfg.coverInCover
                                                  ? 44
                                                  : (isLarge ? 40 : 28),
                                              spreadRadius:
                                                  cfg.coverInCover ? 4 : 0,
                                              offset: const Offset(0, 14),
                                            ),
                                          ],
                                        ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            artworkBody,
                                            IgnorePointer(
                                              child: AnimatedBuilder(
                                                animation: _heartCtrl,
                                                builder: (context, _) {
                                                  if (_heartCtrl.isDismissed ||
                                                      _heartOpacity.value <=
                                                          0.01) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return Opacity(
                                                    opacity: _heartOpacity.value,
                                                    child: Transform.scale(
                                                      scale: _heartScale.value,
                                                      child: Icon(
                                                        _lastHeartWasLike
                                                            ? Icons
                                                                .favorite_rounded
                                                            : Icons
                                                                .heart_broken_rounded,
                                                        size: 92,
                                                        color: _lastHeartWasLike
                                                            ? const Color(
                                                                0xFFFF4D6D)
                                                            : Colors.white
                                                                .withValues(
                                                                    alpha: 0.9),
                                                        shadows: const [
                                                          Shadow(
                                                            color:
                                                                Color(0xAA000000),
                                                            blurRadius: 26,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),

                          SizedBox(height: isLarge ? 16 : 10),

                          // 4. Track Title & Artist
                          _buildTrackFlipSwitcher(
                            trackKey: 'mob_meta_${track.id}',
                            slideFraction: 0.10,
                            alignment: cfg.playerTitleCentered
                                ? Alignment.center
                                : Alignment.centerLeft,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Align(
                                  alignment: cfg.playerTitleCentered
                                      ? Alignment.center
                                      : Alignment.centerLeft,
                                  child: Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: cfg.playerTitleCentered
                                        ? TextAlign.center
                                        : TextAlign.left,
                                    style: TextStyle(
                                      fontSize: isLarge ? 26 : 21,
                                      fontWeight: isLarge
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: isLarge ? -0.5 : -0.3,
                                    ),
                                  ),
                                ),
                                SizedBox(height: isLarge ? 8 : 5),
                                Align(
                                  alignment: cfg.playerTitleCentered
                                      ? Alignment.center
                                      : Alignment.centerLeft,
                                  child: GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ArtistScreen(
                                            artistName: track.artist,
                                            artistId: track.artistId,
                                            musicService:
                                                widget.player.musicService,
                                            library: widget.library,
                                            player: widget.player,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (track.artworkUrl != null &&
                                            track.artworkUrl!.isNotEmpty) ...[
                                          CircleAvatar(
                                            radius: isLarge ? 11 : 9,
                                            backgroundImage: NetworkImage(
                                                track.artworkUrl!),
                                            backgroundColor:
                                                const Color(0x33FFFFFF),
                                          ),
                                          const SizedBox(width: 7),
                                        ],
                                        Flexible(
                                          child: Text(
                                            track.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: isLarge ? 16.5 : 14.5,
                                              color: const Color(0xD8FFFFFF),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          SizedBox(height: isLarge ? 22 : 16),

                          // 5. Seek Bar (Waveform / Line / Dots)
                          if (cfg.seekBarStyle == SeekBarStyle.line)
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: isLarge ? 4.5 : 3.5,
                                thumbShape: RoundSliderThumbShape(
                                  enabledThumbRadius: isLarge ? 7.5 : 6,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 16,
                                ),
                                activeTrackColor: playerAccent,
                                inactiveTrackColor: const Color(0x44FFFFFF),
                                thumbColor: playerAccent,
                              ),
                              child: Slider(
                                value: displayProgress.clamp(0.0, 1.0),
                                onChanged: (v) =>
                                    setState(() => _scrubProgress = v),
                                onChangeEnd: (v) {
                                  setState(() => _scrubProgress = null);
                                  widget.player.seekToFraction(v);
                                },
                              ),
                            )
                          else
                            _WaveformSeekBar(
                              seedKey: track.id,
                              progress: displayProgress.clamp(0.0, 1.0),
                              dotted: cfg.seekBarStyle == SeekBarStyle.dots,
                              activeColor: playerAccent,
                              onScrubUpdate: (v) {
                                setState(() => _scrubProgress = v);
                              },
                              onScrubEnd: (v) {
                                setState(() => _scrubProgress = null);
                                widget.player.seekToFraction(v);
                              },
                            ),

                          const SizedBox(height: 8),

                          // 6. Time + Next Track Pill + Duration
                          Row(
                            children: [
                              Text(
                                AkoryyMusicService.formatDuration(
                                    displayPosition),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xCCFFFFFF),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: next != null
                                    ? Center(
                                        child: GestureDetector(
                                          onTap: widget.player.playNext,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            child: BackdropFilter(
                                              filter: ImageFilter.blur(
                                                sigmaX: 14,
                                                sigmaY: 14,
                                              ),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0x2EFFFFFF),
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                  border: Border.all(
                                                    color:
                                                        const Color(0x2EFFFFFF),
                                                    width: 0.7,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    if (next.artworkUrl !=
                                                            null &&
                                                        next.artworkUrl!
                                                            .isNotEmpty) ...[
                                                      ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                        child: Image.network(
                                                          next.artworkUrl!,
                                                          width: 18,
                                                          height: 18,
                                                          fit: BoxFit.cover,
                                                          errorBuilder:
                                                              (_, _, _) =>
                                                                  const SizedBox
                                                                      .shrink(),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 7),
                                                    ],
                                                    Flexible(
                                                      child: Text(
                                                        '${S.t('Далее', 'Next')}: ${next.title}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                AkoryyMusicService.formatDuration(
                                    displayDuration),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xCCFFFFFF),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),

                          SizedBox(height: isLarge ? 20 : 14),

                          // 7. Transport Controls
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: () =>
                                    widget.library.toggleLike(track),
                                icon: Icon(
                                  isLiked
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: isLiked
                                      ? const Color(0xFFFF4D6D)
                                      : const Color(0xB8FFFFFF),
                                  size: isLarge ? 28 : 25,
                                ),
                              ),
                              IconButton(
                                onPressed: widget.player.playPrevious,
                                icon: Icon(
                                  Icons.skip_previous_rounded,
                                  size: isLarge ? 42 : 36,
                                  color: Colors.white,
                                ),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: isLarge ? 74 : 64,
                                height: isLarge ? 74 : 64,
                                decoration: BoxDecoration(
                                  color: cfg.playButtonShape ==
                                          PlayButtonShape.minimal
                                      ? Colors.transparent
                                      : playerAccent,
                                  shape: cfg.playButtonShape ==
                                          PlayButtonShape.squircle
                                      ? BoxShape.rectangle
                                      : BoxShape.circle,
                                  borderRadius: cfg.playButtonShape ==
                                          PlayButtonShape.squircle
                                      ? BorderRadius.circular(isLarge ? 22 : 18)
                                      : null,
                                  boxShadow: (isLarge &&
                                          cfg.playButtonShape !=
                                              PlayButtonShape.minimal)
                                      ? [
                                          BoxShadow(
                                            color: playerAccent
                                                .withValues(alpha: 0.34),
                                            blurRadius: 20,
                                            offset: const Offset(0, 6),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: widget.player.isLoadingAudio
                                    ? Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: cfg.playButtonShape ==
                                                  PlayButtonShape.minimal
                                              ? Colors.white
                                              : onPlayerAccent,
                                        ),
                                      )
                                    : IconButton(
                                        onPressed:
                                            widget.player.togglePlayPause,
                                        icon: Icon(
                                          widget.player.isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          color: cfg.playButtonShape ==
                                                  PlayButtonShape.minimal
                                              ? Colors.white
                                              : onPlayerAccent,
                                          size: isLarge ? 40 : 34,
                                        ),
                                      ),
                              ),
                              IconButton(
                                onPressed: widget.player.playNext,
                                icon: Icon(
                                  Icons.skip_next_rounded,
                                  size: isLarge ? 42 : 36,
                                  color: Colors.white,
                                ),
                              ),
                              IconButton(
                                onPressed: widget.player.cycleRepeat,
                                icon: Icon(
                                  widget.player.repeatMode == 2
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  color: widget.player.repeatMode > 0
                                      ? playerAccent
                                      : const Color(0x99FFFFFF),
                                  size: isLarge ? 28 : 25,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          // 8. Bottom Playback Speed Control Pill
                          Center(
                            child: GestureDetector(
                              onTap: () =>
                                  _openSpeedSheet(context, playerAccent),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 13, vertical: 5),
                                decoration: BoxDecoration(
                                  color: speedModified
                                      ? playerAccent
                                      : const Color(0x24FFFFFF),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: speedModified
                                        ? playerAccent
                                        : const Color(0x30FFFFFF),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.speed_rounded,
                                      size: 14,
                                      color: speedModified
                                          ? onPlayerAccent
                                          : const Color(0xCCFFFFFF),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _formatSpeed(speed),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: speedModified
                                            ? onPlayerAccent
                                            : Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildDesktopFullPlayer({
    required BuildContext context,
    required AppSettingsService cfg,
    required TrackItem track,
    required CoverPalette pal,
    required Color playerAccent,
    required Color onPlayerAccent,
    required bool isVinyl,
    required bool isLiked,
    required String contextTitle,
    required bool isLikedCtx,
    required double displayProgress,
    required Duration displayPosition,
    required Duration displayDuration,
    required double speed,
    required bool speedModified,
  }) {
    final upNext = widget.player.getUpcomingTracks(limit: 5);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                fit: StackFit.expand,
                children: [
                  ...previousChildren,
                  ?currentChild,
                ],
              ),
              child: KeyedSubtree(
                key: ValueKey(
                  'desk_bg_${track.id}_${cfg.playerBgStyle.name}_${cfg.coverInCover}',
                ),
                child: _buildBackground(cfg, track, pal),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(36, 18, 36, 28),
              child: Column(
                children: [
                  // Desktop Top Bar
                  Row(
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0x28FFFFFF),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0x38FFFFFF),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  S.t('Свернуть', 'Minimize'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0x24FFFFFF),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: const Color(0x30FFFFFF),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isLikedCtx
                                      ? Icons.favorite_rounded
                                      : Icons.queue_music_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  contextTitle,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => _openSpeedSheet(context, playerAccent),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: speedModified
                                  ? playerAccent
                                  : const Color(0x28FFFFFF),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: speedModified
                                    ? playerAccent
                                    : const Color(0x38FFFFFF),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.speed_rounded,
                                  size: 16,
                                  color: speedModified
                                      ? onPlayerAccent
                                      : Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _formatSpeed(speed),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: speedModified
                                        ? onPlayerAccent
                                        : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: S.t('Меню трека', 'Track menu'),
                        onPressed: () => showTrackOptionsSheet(
                          context: context,
                          track: track,
                          library: widget.library,
                          player: widget.player,
                          auth: widget.auth,
                        ),
                        icon: const Icon(
                          Icons.more_horiz_rounded,
                          size: 26,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Widescreen 2-Column Main Stage
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1220),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // LEFT: Giant Artwork
                            Expanded(
                              flex: 5,
                              child: Center(
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    final side = math
                                        .min(box.maxWidth, box.maxHeight)
                                        .clamp(280.0, 460.0);
                                    final radius = isVinyl
                                        ? side * 0.5
                                        : cfg.coverBorderRadius
                                            .clamp(12.0, 32.0);

                                    final art = isVinyl
                                        ? RotationTransition(
                                            turns: _vinylCtrl,
                                            child: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                TrackArtwork(
                                                  track: track,
                                                  size: side,
                                                  borderRadius: side * 0.5,
                                                ),
                                                Container(
                                                  width: side * 0.22,
                                                  height: side * 0.22,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xCC0A0A0D),
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: const Color(
                                                          0x55FFFFFF),
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : TrackArtwork(
                                            track: track,
                                            size: side,
                                            borderRadius: radius,
                                          );

                                    return GestureDetector(
                                      onDoubleTap: () =>
                                          _onArtworkDoubleTap(track),
                                      child: _buildTrackFlipSwitcher(
                                        trackKey: 'desk_art_${track.id}',
                                        scale: true,
                                        child: Container(
                                          width: side,
                                          height: side,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(radius),
                                            boxShadow: [
                                              BoxShadow(
                                                color: cfg.dynamicCoverTheme
                                                    ? pal.accent
                                                        .withValues(alpha: 0.28)
                                                    : const Color(0x99000000),
                                                blurRadius: 48,
                                                offset: const Offset(0, 20),
                                              ),
                                            ],
                                          ),
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              art,
                                              IgnorePointer(
                                                child: AnimatedBuilder(
                                                  animation: _heartCtrl,
                                                  builder: (context, _) {
                                                    if (_heartCtrl.isDismissed ||
                                                        _heartOpacity.value <=
                                                            0.01) {
                                                      return const SizedBox
                                                          .shrink();
                                                    }
                                                    return Opacity(
                                                      opacity:
                                                          _heartOpacity.value,
                                                      child: Transform.scale(
                                                        scale:
                                                            _heartScale.value,
                                                        child: Icon(
                                                          _lastHeartWasLike
                                                              ? Icons
                                                                  .favorite_rounded
                                                              : Icons
                                                                  .heart_broken_rounded,
                                                          size: 110,
                                                          color: _lastHeartWasLike
                                                              ? const Color(
                                                                  0xFFFF4D6D)
                                                              : Colors.white,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),

                            const SizedBox(width: 52),

                            // RIGHT: Title, Seek Bar, Transport Controls & Up Next Queue
                            Expanded(
                              flex: 6,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildTrackFlipSwitcher(
                                    trackKey: 'desk_meta_${track.id}',
                                    slideFraction: 0.08,
                                    alignment: Alignment.centerLeft,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 34,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: -0.7,
                                            height: 1.15,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: GestureDetector(
                                            onTap: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) => ArtistScreen(
                                                    artistName: track.artist,
                                                    artistId: track.artistId,
                                                    musicService: widget
                                                        .player.musicService,
                                                    library: widget.library,
                                                    player: widget.player,
                                                  ),
                                                ),
                                              );
                                            },
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (track.artworkUrl != null &&
                                                    track.artworkUrl!
                                                        .isNotEmpty) ...[
                                                  CircleAvatar(
                                                    radius: 13,
                                                    backgroundImage:
                                                        NetworkImage(
                                                            track.artworkUrl!),
                                                  ),
                                                  const SizedBox(width: 10),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    track.artist,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 19,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Color(0xDDFFFFFF),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 28),

                                  // Seek bar
                                  if (cfg.seekBarStyle == SeekBarStyle.line)
                                    SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 4.5,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 7,
                                        ),
                                        activeTrackColor: playerAccent,
                                        inactiveTrackColor:
                                            const Color(0x44FFFFFF),
                                        thumbColor: playerAccent,
                                      ),
                                      child: Slider(
                                        value: displayProgress.clamp(0.0, 1.0),
                                        onChanged: (v) =>
                                            setState(() => _scrubProgress = v),
                                        onChangeEnd: (v) {
                                          setState(() => _scrubProgress = null);
                                          widget.player.seekToFraction(v);
                                        },
                                      ),
                                    )
                                  else
                                    _WaveformSeekBar(
                                      seedKey: track.id,
                                      progress: displayProgress.clamp(0.0, 1.0),
                                      dotted:
                                          cfg.seekBarStyle == SeekBarStyle.dots,
                                      activeColor: playerAccent,
                                      onScrubUpdate: (v) =>
                                          setState(() => _scrubProgress = v),
                                      onScrubEnd: (v) {
                                        setState(() => _scrubProgress = null);
                                        widget.player.seekToFraction(v);
                                      },
                                    ),

                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        AkoryyMusicService.formatDuration(
                                            displayPosition),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xCCFFFFFF),
                                        ),
                                      ),
                                      Text(
                                        AkoryyMusicService.formatDuration(
                                            displayDuration),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xCCFFFFFF),
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 22),

                                  // Transport Controls Row
                                  Row(
                                    children: [
                                      IconButton(
                                        onPressed: () =>
                                            widget.library.toggleLike(track),
                                        icon: Icon(
                                          isLiked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          color: isLiked
                                              ? const Color(0xFFFF4D6D)
                                              : const Color(0xCCFFFFFF),
                                          size: 26,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        onPressed: widget.player.toggleShuffle,
                                        icon: Icon(
                                          Icons.shuffle_rounded,
                                          color: widget.player.isShuffle
                                              ? playerAccent
                                              : const Color(0x99FFFFFF),
                                          size: 24,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      IconButton(
                                        onPressed: widget.player.playPrevious,
                                        icon: const Icon(
                                          Icons.skip_previous_rounded,
                                          size: 40,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Container(
                                        width: 68,
                                        height: 68,
                                        decoration: BoxDecoration(
                                          color: playerAccent,
                                          shape: BoxShape.circle,
                                        ),
                                        child: widget.player.isLoadingAudio
                                            ? Padding(
                                                padding:
                                                    const EdgeInsets.all(20),
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: onPlayerAccent,
                                                ),
                                              )
                                            : IconButton(
                                                onPressed: widget
                                                    .player.togglePlayPause,
                                                icon: Icon(
                                                  widget.player.isPlaying
                                                      ? Icons.pause_rounded
                                                      : Icons
                                                          .play_arrow_rounded,
                                                  color: onPlayerAccent,
                                                  size: 38,
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 14),
                                      IconButton(
                                        onPressed: widget.player.playNext,
                                        icon: const Icon(
                                          Icons.skip_next_rounded,
                                          size: 40,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      IconButton(
                                        onPressed: widget.player.cycleRepeat,
                                        icon: Icon(
                                          widget.player.repeatMode == 2
                                              ? Icons.repeat_one_rounded
                                              : Icons.repeat_rounded,
                                          color: widget.player.repeatMode > 0
                                              ? playerAccent
                                              : const Color(0x99FFFFFF),
                                          size: 24,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Listener(
                                          onPointerSignal: (event) {
                                            if (event is PointerScrollEvent) {
                                              final delta =
                                                  event.scrollDelta.dy < 0
                                                      ? 0.05
                                                      : -0.05;
                                              widget.player.setVolume(
                                                (widget.player.volume + delta)
                                                    .clamp(0.0, 1.0),
                                              );
                                            }
                                          },
                                          child: Row(
                                            children: [
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 34,
                                                  minHeight: 34,
                                                ),
                                                tooltip: widget.player.isMuted
                                                    ? S.t('Включить звук',
                                                        'Unmute')
                                                    : '${S.t('Громкость', 'Volume')}: ${(widget.player.volume * 100).round()}%',
                                                onPressed:
                                                    widget.player.toggleMute,
                                                icon: Icon(
                                                  widget.player.isMuted
                                                      ? Icons.volume_off_rounded
                                                      : widget.player.volume <
                                                              0.5
                                                          ? Icons
                                                              .volume_down_rounded
                                                          : Icons
                                                              .volume_up_rounded,
                                                  color: widget.player.isMuted
                                                      ? const Color(0x88FFFFFF)
                                                      : Colors.white,
                                                  size: 22,
                                                ),
                                              ),
                                              Expanded(
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                    maxWidth: 120,
                                                  ),
                                                  child: SliderTheme(
                                                    data: SliderTheme.of(
                                                            context)
                                                        .copyWith(
                                                      trackHeight: 3.5,
                                                      thumbShape:
                                                          const RoundSliderThumbShape(
                                                        enabledThumbRadius: 5.5,
                                                      ),
                                                      overlayShape:
                                                          const RoundSliderOverlayShape(
                                                        overlayRadius: 11,
                                                      ),
                                                      activeTrackColor:
                                                          playerAccent,
                                                      inactiveTrackColor:
                                                          const Color(
                                                              0x33FFFFFF),
                                                      thumbColor: Colors.white,
                                                    ),
                                                    child: Slider(
                                                      value: widget
                                                          .player.volume
                                                          .clamp(0.0, 1.0),
                                                      onChanged: (v) => widget
                                                          .player
                                                          .setVolume(v,
                                                              persist: false),
                                                      onChangeEnd: (v) => widget
                                                          .player
                                                          .setVolume(v,
                                                              persist: true),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  if (upNext.isNotEmpty) ...[
                                    const SizedBox(height: 28),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(20),
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                            sigmaX: 16, sigmaY: 16),
                                        child: Container(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 14, 16, 10),
                                          decoration: BoxDecoration(
                                            color: const Color(0x26000000),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                              color: const Color(0x26FFFFFF),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    S.t('Далее в очереди',
                                                        'Up Next'),
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Color(0xAAFFFFFF),
                                                    ),
                                                  ),
                                                  if (widget
                                                      .player.isShuffle) ...[
                                                    const SizedBox(width: 6),
                                                    Icon(
                                                      Icons.shuffle_rounded,
                                                      size: 13,
                                                      color: playerAccent,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              const SizedBox(height: 10),
                                              AnimatedSwitcher(
                                                duration: const Duration(
                                                    milliseconds: 240),
                                                switchInCurve:
                                                    Curves.easeOutCubic,
                                                switchOutCurve:
                                                    Curves.easeInCubic,
                                                transitionBuilder:
                                                    (child, anim) =>
                                                        FadeTransition(
                                                  opacity: anim,
                                                  child: SlideTransition(
                                                    position: Tween<Offset>(
                                                      begin: const Offset(
                                                          0, 0.05),
                                                      end: Offset.zero,
                                                    ).animate(anim),
                                                    child: child,
                                                  ),
                                                ),
                                                child: Column(
                                                  key: ValueKey(
                                                    upNext
                                                        .map((t) => t.id)
                                                        .join('|'),
                                                  ),
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: upNext.map((t) {
                                                    return InkWell(
                                                      onTap: () => widget.player
                                                          .playTrack(t),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                vertical: 6),
                                                        child: Row(
                                                          children: [
                                                            TrackArtwork(
                                                              track: t,
                                                              size: 38,
                                                              borderRadius: 8,
                                                            ),
                                                            const SizedBox(
                                                                width: 12),
                                                            Expanded(
                                                              child: Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  Text(
                                                                    t.title,
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style:
                                                                        const TextStyle(
                                                                      fontSize:
                                                                          13.5,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                      color: Colors
                                                                          .white,
                                                                    ),
                                                                  ),
                                                                  Text(
                                                                    t.artist,
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style:
                                                                        const TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      color: Color(
                                                                          0xAAFFFFFF),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            Text(
                                                              t.duration,
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 12,
                                                                color: Color(
                                                                    0x99FFFFFF),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    );
                                                  }).toList(),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive audio-waveform / dots seek bar with accurate drag & tap seeking.
class _WaveformSeekBar extends StatefulWidget {
  final String seedKey;
  final double progress;
  final bool dotted;
  final Color activeColor;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;

  const _WaveformSeekBar({
    required this.seedKey,
    required this.progress,
    this.dotted = false,
    this.activeColor = Colors.white,
    required this.onScrubUpdate,
    required this.onScrubEnd,
  });

  @override
  State<_WaveformSeekBar> createState() => _WaveformSeekBarState();
}

class _WaveformSeekBarState extends State<_WaveformSeekBar> {
  double? _dragFraction;

  List<double> _generateBars(int count) {
    int hash = 2166136261;
    for (final code in widget.seedKey.codeUnits) {
      hash ^= code;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    final rng = math.Random(hash);
    final bars = <double>[];
    for (int i = 0; i < count; i++) {
      final t = i / (count - 1);
      final env = 0.45 + 0.55 * math.sin(t * math.pi).clamp(0.15, 1.0);
      final wave = 0.25 + 0.75 * rng.nextDouble();
      bars.add((0.20 + env * wave * 0.80).clamp(0.18, 1.0));
    }
    return bars;
  }

  double _fractionFromLocalX(double dx, double width) {
    if (width <= 0) return 0.0;
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.dotted ? 24 : 44;
    final bars = _generateBars(count);
    final effectiveProgress = _dragFraction ?? widget.progress;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final f = _fractionFromLocalX(d.localPosition.dx, width);
            widget.onScrubEnd(f);
          },
          onHorizontalDragStart: (d) {
            final f = _fractionFromLocalX(d.localPosition.dx, width);
            _dragFraction = f;
            widget.onScrubUpdate(f);
          },
          onHorizontalDragUpdate: (d) {
            final f = _fractionFromLocalX(d.localPosition.dx, width);
            _dragFraction = f;
            widget.onScrubUpdate(f);
          },
          onHorizontalDragEnd: (_) {
            final target = _dragFraction ?? widget.progress;
            _dragFraction = null;
            widget.onScrubEnd(target);
          },
          onHorizontalDragCancel: () {
            _dragFraction = null;
          },
          child: SizedBox(
            height: 44,
            width: double.infinity,
            child: CustomPaint(
              painter: _WaveformPainter(
                bars: bars,
                progress: effectiveProgress,
                dotted: widget.dotted,
                activeColor: widget.activeColor,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final List<double> bars;
  final double progress;
  final bool dotted;
  final Color activeColor;

  const _WaveformPainter({
    required this.bars,
    required this.progress,
    this.dotted = false,
    this.activeColor = Colors.white,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty || size.isEmpty) return;
    final n = bars.length;
    final slotW = size.width / n;
    final midY = size.height * 0.5;
    final activeCutoff = (progress * n).clamp(0.0, n.toDouble());

    final playedPaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.fill;
    final unplayedPaint = Paint()
      ..color = const Color(0x52FFFFFF)
      ..style = PaintingStyle.fill;

    if (dotted) {
      final dotRadius = (slotW * 0.24).clamp(2.8, 4.4);
      final headIdx = (progress * (n - 1)).round().clamp(0, n - 1);
      for (int i = 0; i < n; i++) {
        final cx = i * slotW + slotW * 0.5;
        final isHead = i == headIdx && progress > 0.0;
        final isPlayed = i <= headIdx && progress > 0.0;
        final r = isHead ? dotRadius * 1.65 : dotRadius;
        canvas.drawCircle(
          Offset(cx, midY),
          r,
          isPlayed ? playedPaint : unplayedPaint,
        );
      }
      return;
    }

    final barW = (slotW * 0.48).clamp(2.4, 4.0);
    final maxH = size.height * 0.86;

    for (int i = 0; i < n; i++) {
      final h = (bars[i] * maxH).clamp(6.0, maxH);
      final cx = i * slotW + slotW * 0.5;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, midY), width: barW, height: h),
        Radius.circular(barW * 0.5),
      );
      final isPlayed = i < activeCutoff || (i == 0 && progress <= 0.001);
      canvas.drawRRect(rect, isPlayed ? playedPaint : unplayedPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.bars != bars ||
      oldDelegate.dotted != dotted ||
      oldDelegate.activeColor != activeColor;
}
