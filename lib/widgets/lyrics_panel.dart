import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/track.dart';
import '../services/app_settings_service.dart';
import '../services/cover_palette_service.dart';
import '../services/locale_service.dart';
import '../services/lyrics_service.dart';
import '../services/player_controller.dart';

/// Silky 120fps synced lyrics view with:
/// - Word-by-word karaoke sweep & word fade animations (interpolated via Ticker)
/// - 5 text styles: Обычный, Масштаб, Сдвиг, Размытие, Кино
/// - 4 typography presets, timing offset (-5s..+5s), and translation
class LyricsPanel extends StatefulWidget {
  final TrackItem track;
  final PlayerController player;
  final Color accent;
  final bool isDesktop;
  final bool compactCard;
  final bool expandedFullscreen;
  final bool showTranslation;
  final VoidCallback? onSecondaryTap;

  const LyricsPanel({
    super.key,
    required this.track,
    required this.player,
    required this.accent,
    this.isDesktop = true,
    this.compactCard = false,
    this.expandedFullscreen = false,
    this.showTranslation = false,
    this.onSecondaryTap,
  });

  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel>
    with TickerProviderStateMixin {
  static const Curve _glideCurve = Cubic(0.18, 0.94, 0.26, 1.0);

  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _viewportKey = GlobalKey();
  late final AnimationController _dotsCtrl;
  late final Ticker _smoothTicker;

  List<GlobalKey> _lineKeys = [];

  LyricsResult? _lyrics;
  LyricsResult? _estimatedLyrics;
  int _estimatedDurationSec = 0;
  List<String>? _translatedLines;
  bool _loading = true;
  int _lastActiveIdx = -1;
  int _hoveredIdx = -1;
  bool _userScrolling = false;
  Timer? _resumeAutoScrollTimer;
  String? _loadedTrackId;

  // Smooth frame-interpolated playback clock for 120fps karaoke word sweep
  int _anchorPosMs = 0;
  int _anchorWallMs = 0;
  int _smoothPosMs = 0;

  @override
  void initState() {
    super.initState();
    _dotsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _anchorPosMs = widget.player.position.inMilliseconds;
    _anchorWallMs = DateTime.now().millisecondsSinceEpoch;
    _smoothPosMs = _anchorPosMs;

    _smoothTicker = createTicker(_onTick);
    widget.player.addListener(_onPlayerTickAnchor);
    AppSettingsService.instance.addListener(_onSettingsChanged);
    _updateTickerState();

    _loadForTrack(widget.track);
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    _updateTickerState();
    setState(() {});
  }

  void _onPlayerTickAnchor() {
    if (!mounted) return;
    final posMs = widget.player.position.inMilliseconds;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!widget.player.isPlaying || (posMs - _smoothPosMs).abs() > 750) {
      _smoothPosMs = posMs;
    }
    _anchorPosMs = posMs;
    _anchorWallMs = nowMs;
    _updateTickerState();
  }

  void _updateTickerState() {
    final needTicker = widget.player.isPlaying &&
        AppSettingsService.instance.lyricsSyncMode == LyricsSyncMode.byWords &&
        (_lyrics?.isSynced ?? false);
    if (needTicker) {
      if (!_smoothTicker.isActive) _smoothTicker.start();
    } else {
      if (_smoothTicker.isActive) _smoothTicker.stop();
    }
  }

  void _onTick(Duration _) {
    if (!mounted) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final elapsed = ((nowMs - _anchorWallMs) * widget.player.playbackSpeed)
        .round()
        .clamp(0, 600);
    final nextPos = _anchorPosMs + elapsed;
    if ((nextPos - _smoothPosMs).abs() >= 8) {
      setState(() {
        _smoothPosMs = nextPos;
      });
    }
  }

  @override
  void didUpdateWidget(covariant LyricsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _loadForTrack(widget.track);
    } else if (widget.showTranslation && !oldWidget.showTranslation) {
      _ensureTranslation();
    }
  }

  @override
  void dispose() {
    AppSettingsService.instance.removeListener(_onSettingsChanged);
    widget.player.removeListener(_onPlayerTickAnchor);
    _smoothTicker.dispose();
    _resumeAutoScrollTimer?.cancel();
    _dotsCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadForTrack(TrackItem track, {bool force = false}) async {
    _loadedTrackId = track.id;
    _lastActiveIdx = -1;
    _userScrolling = false;
    _estimatedLyrics = null;
    _estimatedDurationSec = 0;
    _resumeAutoScrollTimer?.cancel();
    _translatedLines = LyricsService.instance.peekTranslation(track.id);

    if (!force && LyricsService.instance.hasCached(track.id)) {
      final cached = LyricsService.instance.peekCached(track.id);
      setState(() {
        _lyrics = cached;
        _lineKeys = List.generate(
          cached?.syncedLines.length ?? 0,
          (_) => GlobalKey(),
        );
        _loading = false;
      });
      _updateTickerState();
      if (widget.showTranslation) unawaited(_ensureTranslation());
      return;
    }

    setState(() {
      _loading = true;
      _lyrics = null;
      _lineKeys = [];
    });

    final res = await LyricsService.instance.fetchLyrics(track, force: force);
    if (!mounted || _loadedTrackId != track.id) return;

    setState(() {
      _lyrics = res;
      _lineKeys = List.generate(
        res?.syncedLines.length ?? 0,
        (_) => GlobalKey(),
      );
      _loading = false;
    });
    _updateTickerState();
    if (widget.showTranslation) unawaited(_ensureTranslation());
  }

  Future<void> _ensureTranslation() async {
    final lyrics = _lyrics;
    if (lyrics == null || !lyrics.hasAnyLyrics) return;
    final trackId = widget.track.id;
    final cached = LyricsService.instance.peekTranslation(trackId);
    if (cached != null) {
      if (mounted && _translatedLines != cached) {
        setState(() => _translatedLines = cached);
      }
      return;
    }
    final sourceLines = lyrics.isSynced
        ? lyrics.syncedLines.map((e) => e.text).toList()
        : lyrics.plainLines;
    final res = await LyricsService.instance.translateLines(trackId, sourceLines);
    if (!mounted || _loadedTrackId != trackId) return;
    if (res != null) {
      setState(() => _translatedLines = res);
    }
  }

  /// Returns [raw] when real LRC timestamps exist, or builds/caches proportional
  /// estimated synced lines for plain-only lyrics so songs still scroll & highlight.
  LyricsResult _resolveEffectiveLyrics(LyricsResult raw, Duration trackDur) {
    if (raw.isSynced) return raw;
    if (raw.plainLines.isEmpty || trackDur.inSeconds < 10) return raw;
    if (_estimatedLyrics != null &&
        (_estimatedDurationSec - trackDur.inSeconds).abs() < 2) {
      return _estimatedLyrics!;
    }
    final estLines = LyricsResult.buildEstimatedLines(raw.plainLines, trackDur);
    if (estLines.isEmpty) return raw;
    _estimatedDurationSec = trackDur.inSeconds;
    _estimatedLyrics = LyricsResult(
      syncedLines: estLines,
      plainLines: raw.plainLines,
      instrumental: raw.instrumental,
      source: raw.source,
      isEstimatedSync: true,
    );
    if (_lineKeys.length != estLines.length) {
      _lineKeys = List.generate(estLines.length, (_) => GlobalKey());
    }
    return _estimatedLyrics!;
  }

  /// Glides the active line cleanly to ~34% from the top of the viewport.
  void _scrollToLine(int idx, {bool immediate = false}) {
    if (!_scrollCtrl.hasClients) return;
    if (idx < 0 || idx >= _lineKeys.length) return;

    final itemCtx = _lineKeys[idx].currentContext;
    final viewportCtx = _viewportKey.currentContext;
    if (itemCtx == null || viewportCtx == null) return;

    final itemBox = itemCtx.findRenderObject() as RenderBox?;
    final viewportBox = viewportCtx.findRenderObject() as RenderBox?;
    if (itemBox == null || viewportBox == null) return;

    final itemTopInViewport =
        itemBox.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
    final desiredFraction = widget.expandedFullscreen
        ? 0.28
        : (widget.compactCard ? 0.34 : 0.34);
    final desiredTop = viewportBox.size.height * desiredFraction;
    final delta = itemTopInViewport - desiredTop;

    final targetOffset = (_scrollCtrl.offset + delta).clamp(
      _scrollCtrl.position.minScrollExtent,
      _scrollCtrl.position.maxScrollExtent,
    );

    if ((targetOffset - _scrollCtrl.offset).abs() < 1.5) return;

    if (immediate) {
      _scrollCtrl.jumpTo(targetOffset);
    } else {
      _scrollCtrl.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 720),
        curve: _glideCurve,
      );
    }
  }

  void _onUserScroll() {
    if (!_userScrolling) {
      setState(() => _userScrolling = true);
    }
    _resumeAutoScrollTimer?.cancel();
    _resumeAutoScrollTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _userScrolling = false);
      if (_lastActiveIdx >= 0) {
        _scrollToLine(_lastActiveIdx);
      }
    });
  }

  void _seekToDuration(Duration target) {
    final totalMs = widget.player.duration.inMilliseconds > 0
        ? widget.player.duration.inMilliseconds
        : (widget.track.durationSec * 1000);
    if (totalMs <= 0) return;
    final offsetMs = (AppSettingsService.instance.lyricsOffsetSec * 1000).round();
    final adjustedMs = (target.inMilliseconds - offsetMs).clamp(0, totalMs);
    final frac = (adjustedMs / totalMs).clamp(0.0, 1.0);
    widget.player.seekToFraction(frac);
    setState(() => _userScrolling = false);
    _resumeAutoScrollTimer?.cancel();
  }

  TextStyle _baseTextStyle({
    required double fontSize,
    required LyricsFontStyle fontStyle,
    required LyricsTextStyle textStyle,
    required bool isActive,
  }) {
    final bool boldMobileMode = widget.compactCard || widget.expandedFullscreen;
    String? fontFamily;
    FontWeight weight = boldMobileMode ? FontWeight.w800 : FontWeight.w700;
    double letterSpacing = boldMobileMode ? -0.45 : -0.2;
    double height = boldMobileMode ? 1.18 : 1.32;

    switch (fontStyle) {
      case LyricsFontStyle.standard:
        weight = boldMobileMode
            ? (isActive ? FontWeight.w800 : FontWeight.w700)
            : (isActive ? FontWeight.w700 : FontWeight.w600);
        break;
      case LyricsFontStyle.light:
        weight = isActive ? FontWeight.w500 : FontWeight.w300;
        letterSpacing = 0.05;
        height = 1.36;
        break;
      case LyricsFontStyle.serif:
        fontFamily = 'Georgia';
        weight = isActive ? FontWeight.w700 : FontWeight.w500;
        letterSpacing = 0.0;
        height = 1.34;
        break;
      case LyricsFontStyle.mono:
        fontFamily = 'Consolas';
        weight = isActive ? FontWeight.w700 : FontWeight.w500;
        letterSpacing = -0.4;
        height = 1.35;
        break;
    }

    if (textStyle == LyricsTextStyle.cinema) {
      letterSpacing += 0.35;
    }

    return TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      shadows: (isActive && textStyle == LyricsTextStyle.cinema)
          ? [
              Shadow(
                color: Colors.white.withValues(alpha: 0.32),
                blurRadius: 14,
              ),
            ]
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      );
    }

    final lyrics = _lyrics;
    if (lyrics == null || (!lyrics.hasAnyLyrics && !lyrics.instrumental)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              S.t('Текст песни не найден', 'Lyrics not found'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0x99FFFFFF),
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xCCFFFFFF),
              ),
              onPressed: () => _loadForTrack(widget.track, force: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(S.t('Повторить', 'Retry')),
            ),
          ],
        ),
      );
    }

    if (lyrics.instrumental && !lyrics.hasAnyLyrics) {
      return Center(
        child: _buildPulsingDots(active: true, size: 8, spacing: 10),
      );
    }

    final cfg = AppSettingsService.instance;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTap: widget.onSecondaryTap,
      child: LayoutBuilder(
        builder: (context, viewportConstraints) {
          final vh = viewportConstraints.maxHeight.isFinite
              ? viewportConstraints.maxHeight
              : 600.0;
          final topPad = widget.compactCard
              ? (vh * 0.32).clamp(44.0, 180.0)
              : widget.expandedFullscreen
                  ? (vh * 0.26).clamp(72.0, 240.0)
                  : (vh * 0.34).clamp(72.0, 320.0);
          final bottomPad = widget.compactCard
              ? (vh * 0.46).clamp(80.0, 260.0)
              : (vh * 0.56).clamp(120.0, 480.0);

          return ListenableBuilder(
            listenable: widget.player,
            builder: (context, _) {
              final trackDur = widget.player.duration.inMilliseconds > 0
                  ? widget.player.duration
                  : Duration(seconds: widget.track.durationSec);
              final effectiveLyrics = _resolveEffectiveLyrics(lyrics, trackDur);
              final rawSyncMode = cfg.lyricsSyncMode;
              // For estimated (plain-text) sync, use smooth line-by-line highlight
              // rather than word-by-word karaoke sweep.
              final syncMode = (effectiveLyrics.isEstimatedSync &&
                      rawSyncMode == LyricsSyncMode.byWords)
                  ? LyricsSyncMode.byLines
                  : rawSyncMode;
              final isSynced =
                  effectiveLyrics.isSynced && syncMode != LyricsSyncMode.off;
              final offsetDur = Duration(
                milliseconds: (cfg.lyricsOffsetSec * 1000).round(),
              );
              final effectivePos = syncMode == LyricsSyncMode.byWords &&
                      widget.player.isPlaying
                  ? Duration(milliseconds: _smoothPosMs)
                  : widget.player.position;

              final activeIdx = isSynced
                  ? effectiveLyrics.activeIndexFor(effectivePos, offset: offsetDur)
                  : -1;

              if (isSynced && activeIdx != _lastActiveIdx) {
                final isFirst = _lastActiveIdx == -1;
                _lastActiveIdx = activeIdx;
                if (!_userScrolling && activeIdx >= 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_userScrolling) {
                      _scrollToLine(activeIdx, immediate: isFirst);
                    }
                  });
                }
              }

              final fontSize = widget.expandedFullscreen
                  ? 27.0
                  : widget.compactCard
                      ? 23.0
                      : (widget.isDesktop ? 21.5 : 19.5);
              final horizPad = widget.compactCard
                  ? 22.0
                  : widget.expandedFullscreen
                      ? 14.0
                      : (widget.isDesktop ? 16.0 : 8.0);

              return NotificationListener<UserScrollNotification>(
                onNotification: (n) {
                  if (isSynced) _onUserScroll();
                  return false;
                },
                child: ShaderMask(
                  key: _viewportKey,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.14, 0.82, 1.0],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      horizPad,
                      topPad,
                      horizPad,
                      bottomPad,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: SizedBox(
                          width: double.infinity,
                          child: Column(
                            crossAxisAlignment: cfg.lyricsCentered
                                ? CrossAxisAlignment.center
                                : CrossAxisAlignment.start,
                        children: [
                          if (effectiveLyrics.isEstimatedSync && isSynced)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: GestureDetector(
                                onTap: widget.onSecondaryTap,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 13,
                                        color: Colors.white
                                            .withValues(alpha: 0.72),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        S.t(
                                          'Автосинхронизация (без таймингов в базе)',
                                          'Auto-sync (no LRC timestamps)',
                                        ),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white
                                              .withValues(alpha: 0.72),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (effectiveLyrics.isSynced)
                            for (int i = 0;
                                i < effectiveLyrics.syncedLines.length;
                                i++)
                              _buildSyncedRow(
                                index: i,
                                line: effectiveLyrics.syncedLines[i],
                                lineEnd:
                                    effectiveLyrics.lineEndTime(i, trackDur),
                                effectivePos: effectivePos + offsetDur,
                                activeIdx: activeIdx,
                                syncMode: syncMode,
                                fontSize: fontSize,
                                cfg: cfg,
                                translated: (widget.showTranslation &&
                                        _translatedLines != null &&
                                        i < _translatedLines!.length &&
                                        _translatedLines![i].isNotEmpty)
                                    ? _translatedLines![i]
                                    : null,
                              )
                          else
                            for (int i = 0; i < lyrics.plainLines.length; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Column(
                                  crossAxisAlignment: cfg.lyricsCentered
                                      ? CrossAxisAlignment.center
                                      : CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lyrics.plainLines[i],
                                      textAlign: cfg.lyricsCentered
                                          ? TextAlign.center
                                          : TextAlign.left,
                                      style: _baseTextStyle(
                                        fontSize: fontSize,
                                        fontStyle: cfg.lyricsFontStyle,
                                        textStyle: cfg.lyricsTextStyle,
                                        isActive: true,
                                      ).copyWith(color: const Color(0xCCFFFFFF)),
                                    ),
                                    if (widget.showTranslation &&
                                        _translatedLines != null &&
                                        i < _translatedLines!.length &&
                                        _translatedLines![i].isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          _translatedLines![i],
                                          textAlign: cfg.lyricsCentered
                                              ? TextAlign.center
                                              : TextAlign.left,
                                          style: TextStyle(
                                            fontSize: (fontSize - 5.5).clamp(12.0, 18.0),
                                            fontWeight: FontWeight.w500,
                                            color: Colors.white.withValues(alpha: 0.56),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPulsingDots({
    required bool active,
    double size = 6.5,
    double spacing = 9,
  }) {
    if (!active) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          3,
          (_) => Container(
            margin: EdgeInsets.only(right: spacing),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.22),
            ),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _dotsCtrl,
      builder: (context, _) {
        final t = _dotsCtrl.value * 2 * math.pi;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (dotIdx) {
            final wave = (math.sin(t - dotIdx * 0.85) + 1) * 0.5;
            final alpha = 0.34 + wave * 0.62;
            final scale = 0.88 + wave * 0.26;
            return Transform.scale(
              scale: scale,
              child: Container(
                margin: EdgeInsets.only(right: spacing),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: alpha),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _buildSyncedRow({
    required int index,
    required LyricLine line,
    required Duration lineEnd,
    required Duration effectivePos,
    required int activeIdx,
    required LyricsSyncMode syncMode,
    required double fontSize,
    required AppSettingsService cfg,
    String? translated,
  }) {
    final isSyncOff = syncMode == LyricsSyncMode.off;
    final isActive = !isSyncOff && index == activeIdx;
    final dist = activeIdx < 0 ? index + 1 : (index - activeIdx).abs();
    final isHovered = _hoveredIdx == index;
    final textStyleMode = cfg.lyricsTextStyle;

    double targetOpacity;
    double targetBlur = 0.0;
    double targetScale = 1.0;
    double targetShiftX = 0.0;

    if (isSyncOff) {
      targetOpacity = isHovered ? 1.0 : 0.84;
    } else if (isActive) {
      targetOpacity = 1.0;
      targetBlur = 0.0;
      targetScale = switch (textStyleMode) {
        LyricsTextStyle.scale => 1.08,
        LyricsTextStyle.cinema => 1.03,
        _ => 1.0,
      };
      targetShiftX = textStyleMode == LyricsTextStyle.shift ? 18.0 : 0.0;
    } else if (isHovered) {
      targetOpacity = 0.82;
      targetBlur = 0.0;
      targetScale = textStyleMode == LyricsTextStyle.scale ? 0.96 : 1.0;
    } else if (!cfg.lyricsDimInactive) {
      targetOpacity = dist <= 2 ? 0.72 : 0.56;
      targetBlur = 0.0;
      targetScale = textStyleMode == LyricsTextStyle.scale ? 0.96 : 1.0;
    } else {
      // Inactive styling per selected LyricsTextStyle
      final bool cinema = textStyleMode == LyricsTextStyle.cinema;
      if (dist == 1) {
        targetOpacity = cinema ? 0.28 : 0.42;
      } else if (dist == 2) {
        targetOpacity = cinema ? 0.18 : 0.32;
      } else if (dist == 3) {
        targetOpacity = cinema ? 0.12 : 0.24;
      } else {
        targetOpacity = cinema ? 0.09 : 0.17;
      }

      if (textStyleMode == LyricsTextStyle.scale) {
        targetScale = dist == 1 ? 0.95 : 0.92;
      }

      if (textStyleMode == LyricsTextStyle.blur && !_userScrolling) {
        if (dist == 1) {
          targetBlur = 1.6;
        } else if (dist == 2) {
          targetBlur = 3.0;
        } else if (dist == 3) {
          targetBlur = 4.4;
        } else if (dist == 4) {
          targetBlur = 5.4;
        } else if (dist <= 18) {
          targetBlur = 6.0;
        } else {
          // Avoid excessive off-screen saveLayers far outside the viewport
          targetBlur = 0.0;
        }
      }
    }

    if (line.isInstrumental) {
      return Container(
        key: _lineKeys[index],
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: _buildPulsingDots(active: isActive),
      );
    }

    final animDuration = Duration(milliseconds: isActive ? 460 : 540);
    final baseStyle = _baseTextStyle(
      fontSize: fontSize,
      fontStyle: cfg.lyricsFontStyle,
      textStyle: textStyleMode,
      isActive: isActive,
    );

    final bool useWordSync = isActive && syncMode == LyricsSyncMode.byWords;

    // Progress within the active line [0..1]
    double lineProgress = 0.0;
    if (useWordSync) {
      final startMs = line.time.inMilliseconds;
      final endMs = lineEnd.inMilliseconds;
      final span = (endMs - startMs).clamp(300, 12000);
      // Slight 180ms look-ahead matches activeIndexFor
      lineProgress =
          ((effectivePos.inMilliseconds + 180 - startMs) / span).clamp(0.0, 1.0);
    }

    Widget buildTextContent(double opVal) {
      final align = cfg.lyricsCentered ? TextAlign.center : TextAlign.left;
      Widget mainLine;
      if (useWordSync) {
        mainLine = _WordSyncedLine(
          text: line.text,
          progress: lineProgress,
          animationStyle: cfg.lyricsAnimationStyle,
          style: baseStyle,
          textAlign: align,
        );
      } else {
        mainLine = Text(
          line.text,
          textAlign: align,
          style: baseStyle.copyWith(
            color: Colors.white.withValues(alpha: opVal),
          ),
        );
      }

      if (translated == null) return mainLine;

      return Column(
        crossAxisAlignment: cfg.lyricsCentered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          mainLine,
          const SizedBox(height: 4),
          Text(
            translated,
            textAlign: align,
            style: TextStyle(
              fontFamily: baseStyle.fontFamily,
              fontSize: (fontSize - 5.5).clamp(12.0, 18.0),
              fontWeight: FontWeight.w500,
              height: 1.28,
              color: Colors.white.withValues(
                alpha: (isActive ? 0.68 : opVal * 0.72).clamp(0.08, 0.75),
              ),
            ),
          ),
        ],
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredIdx = index),
      onExit: (_) {
        if (_hoveredIdx == index) setState(() => _hoveredIdx = -1);
      },
      child: GestureDetector(
        key: _lineKeys[index],
        onTap: () => _seekToDuration(line.time),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: widget.expandedFullscreen
                ? 17
                : (widget.compactCard ? 12 : 13),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: targetShiftX),
            duration: animDuration,
            curve: _glideCurve,
            builder: (context, shiftVal, child) => Transform.translate(
              offset: Offset(shiftVal, 0),
              child: child,
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: targetBlur),
              duration: animDuration,
              curve: _glideCurve,
              builder: (context, blurVal, child) {
                if (blurVal <= 0.05) return child!;
                return ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: blurVal,
                    sigmaY: blurVal,
                  ),
                  child: child,
                );
              },
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: targetScale),
                duration: animDuration,
                curve: _glideCurve,
                builder: (context, scaleVal, child) => Transform.scale(
                  scale: scaleVal,
                  alignment: cfg.lyricsCentered
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: child,
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: targetOpacity),
                  duration: animDuration,
                  curve: _glideCurve,
                  builder: (context, opVal, _) => buildTextContent(opVal),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders an active lyric line with smooth word-by-word karaoke sweep or word fade.
class _WordSyncedLine extends StatelessWidget {
  final String text;
  final double progress; // 0.0 .. 1.0 across the line
  final LyricsAnimationStyle animationStyle;
  final TextStyle style;
  final TextAlign textAlign;

  const _WordSyncedLine({
    required this.text,
    required this.progress,
    required this.animationStyle,
    required this.style,
    required this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final matches = RegExp(r'\S+\s*').allMatches(text).toList();
    if (matches.isEmpty) {
      return Text(text, style: style.copyWith(color: Colors.white));
    }

    // Weight each word's duration by character length + small pause weight.
    final weights = <double>[];
    double totalWeight = 0;
    for (final m in matches) {
      final token = m.group(0)!;
      final trimmed = token.trim();
      final punctBonus = RegExp(r'[,;.!?—–]$').hasMatch(trimmed) ? 1.8 : 0.0;
      final w = trimmed.length.toDouble() + 1.4 + punctBonus;
      weights.add(w);
      totalWeight += w;
    }

    final words = <Widget>[];
    double acc = 0.0;

    for (int i = 0; i < matches.length; i++) {
      final token = matches[i].group(0)!;
      final wStart = acc / totalWeight;
      acc += weights[i];
      final wEnd = acc / totalWeight;
      final wSpan = (wEnd - wStart).clamp(0.01, 1.0);
      final wp = ((progress - wStart) / wSpan).clamp(0.0, 1.0);

      final curved = Curves.easeOutCubic.transform(wp);
      final alpha = 0.36 + curved * 0.64;

      switch (animationStyle) {
        case LyricsAnimationStyle.normal:
          if (wp <= 0.001) {
            words.add(
              Text(
                token,
                style: style.copyWith(
                  color: Colors.white.withValues(alpha: 0.36),
                ),
              ),
            );
          } else if (wp >= 0.999) {
            words.add(
              Text(
                token,
                style: style.copyWith(color: Colors.white),
              ),
            );
          } else {
            final s0 = (wp - 0.10).clamp(0.0, 1.0);
            final s1 = (wp + 0.10).clamp(0.0, 1.0);
            words.add(
              ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.white,
                    Colors.white.withValues(alpha: 0.36),
                  ],
                  stops: [s0, s1],
                ).createShader(bounds),
                blendMode: BlendMode.srcIn,
                child: Text(
                  token,
                  style: style.copyWith(color: Colors.white),
                ),
              ),
            );
          }
          break;

        case LyricsAnimationStyle.fade:
          words.add(
            Text(
              token,
              style: style.copyWith(
                color: Colors.white.withValues(alpha: alpha),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.floatUp:
          final dy = (1.0 - curved) * 6.5;
          words.add(
            Transform.translate(
              offset: Offset(0, dy),
              child: Text(
                token,
                style: style.copyWith(
                  color: Colors.white.withValues(alpha: alpha),
                ),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.drift:
          final inv = 1.0 - curved;
          final matrix = Matrix4.identity()
            ..translateByDouble(inv * 5.0, 0.0, 0.0, 1.0)
            ..multiply(Matrix4.skewX(-0.18 * inv));
          words.add(
            Transform(
              alignment: Alignment.bottomLeft,
              transform: matrix,
              child: Text(
                token,
                style: style.copyWith(
                  color: Colors.white.withValues(alpha: alpha),
                ),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.depth:
          final scale = 0.88 + curved * 0.12;
          words.add(
            Transform.scale(
              scale: scale,
              alignment: Alignment.center,
              child: Text(
                token,
                style: style.copyWith(
                  color: Colors.white.withValues(alpha: 0.34 + curved * 0.66),
                ),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.blur:
          final sigma = (1.0 - curved) * 2.6;
          Widget w = Text(
            token,
            style: style.copyWith(
              color: Colors.white.withValues(alpha: alpha),
            ),
          );
          if (sigma > 0.08) {
            w = ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: w,
            );
          }
          words.add(w);
          break;

        case LyricsAnimationStyle.flip3d:
          final angle = (1.0 - curved) * 0.72;
          final m = Matrix4.identity()
            ..setEntry(3, 2, 0.0025)
            ..rotateX(angle);
          words.add(
            Transform(
              alignment: Alignment.center,
              transform: m,
              child: Text(
                token,
                style: style.copyWith(
                  color: Colors.white.withValues(alpha: alpha),
                ),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.bounce:
          final bump = math.sin(math.pi * wp);
          final scale = 1.0 + bump * 0.12;
          final dy = -bump * 4.0;
          words.add(
            Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: Text(
                  token,
                  style: style.copyWith(
                    color: Colors.white.withValues(alpha: alpha),
                  ),
                ),
              ),
            ),
          );
          break;

        case LyricsAnimationStyle.wave:
          final crest = math.sin(math.pi * wp);
          final dy = -crest * 5.0;
          final scale = 1.0 + crest * 0.05;
          words.add(
            Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.center,
                child: Text(
                  token,
                  style: style.copyWith(
                    color: Colors.white.withValues(alpha: alpha),
                  ),
                ),
              ),
            ),
          );
          break;
      }
    }

    return Wrap(
      alignment: textAlign == TextAlign.center
          ? WrapAlignment.center
          : WrapAlignment.start,
      children: words,
    );
  }
}

/// Floating adaptive-tint Lyrics Settings Popover whose surface, border,
/// accents, and controls dynamically harmonize with the player's background tint.
class LyricsSettingsPopover extends StatefulWidget {
  final CoverPalette palette;
  final bool translationEnabled;
  final bool translating;
  final VoidCallback onToggleTranslation;
  final double? width;

  const LyricsSettingsPopover({
    super.key,
    this.palette = CoverPalette.fallback,
    required this.translationEnabled,
    required this.translating,
    required this.onToggleTranslation,
    this.width = 264,
  });

  @override
  State<LyricsSettingsPopover> createState() => _LyricsSettingsPopoverState();
}

class _LyricsSettingsPopoverState extends State<LyricsSettingsPopover> {
  String _syncLabel(LyricsSyncMode m) => switch (m) {
        LyricsSyncMode.byWords => S.t('По словам', 'By words'),
        LyricsSyncMode.byLines => S.t('По строкам', 'By lines'),
        LyricsSyncMode.off => S.t('Выкл', 'Off'),
      };

  String _styleLabel(LyricsTextStyle s) => switch (s) {
        LyricsTextStyle.normal => S.t('Обычный', 'Normal'),
        LyricsTextStyle.scale => S.t('Масштаб', 'Scale'),
        LyricsTextStyle.shift => S.t('Сдвиг', 'Shift'),
        LyricsTextStyle.blur => S.t('Размытие', 'Blur'),
        LyricsTextStyle.cinema => S.t('Кино', 'Cinema'),
      };

  String _animLabel(LyricsAnimationStyle a) => switch (a) {
        LyricsAnimationStyle.normal => S.t('Обычная', 'Normal'),
        LyricsAnimationStyle.fade => S.t('Фейд', 'Fade'),
        LyricsAnimationStyle.floatUp => S.t('Всплытие', 'Float up'),
        LyricsAnimationStyle.drift => S.t('Дрифт', 'Drift'),
        LyricsAnimationStyle.depth => S.t('Глубина', 'Depth'),
        LyricsAnimationStyle.blur => S.t('Размытие', 'Blur'),
        LyricsAnimationStyle.flip3d => S.t('3D Переворот', '3D Flip'),
        LyricsAnimationStyle.bounce => S.t('Отскок', 'Bounce'),
        LyricsAnimationStyle.wave => S.t('Волна', 'Wave'),
      };

  String _formatOffset(double sec) {
    if (sec.abs() < 0.05) return '0.0s';
    final sign = sec > 0 ? '+' : '';
    return '$sign${sec.toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context) {
    final cfg = AppSettingsService.instance;

    // Matte semi-transparent neutral glass palette (lets blurred backdrop show through)
    final panelBg = const Color(0xFF1D1C1F).withValues(alpha: 0.72);
    final cardSurface = Colors.white.withValues(alpha: 0.06);
    final activeSurface = Colors.white.withValues(alpha: 0.16);
    final subtleBorder = Colors.white.withValues(alpha: 0.10);
    final innerDivider = Colors.white.withValues(alpha: 0.08);

    return ListenableBuilder(
      listenable: cfg,
      builder: (context, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: widget.width,
              decoration: BoxDecoration(
                color: panelBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: subtleBorder, width: 1.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.36),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Compact matte header
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            Icons.tune_rounded,
                            size: 13.5,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          S.t('Настройки текста', 'Lyrics style'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),

                    // Row 1: Segmented pill bar for 4 font presets
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: cardSurface,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.07),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _FontPresetBtn(
                              label: 'A',
                              active: cfg.lyricsFontStyle ==
                                  LyricsFontStyle.standard,
                              activeColor: activeSurface,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                              tooltip: S.t('Стандартный', 'Standard'),
                              onTap: () => cfg.update(
                                () => cfg.lyricsFontStyle =
                                    LyricsFontStyle.standard,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _FontPresetBtn(
                              label: 'A',
                              active:
                                  cfg.lyricsFontStyle == LyricsFontStyle.light,
                              activeColor: activeSurface,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w300,
                              ),
                              tooltip: S.t('Тонкий', 'Light'),
                              onTap: () => cfg.update(
                                () => cfg.lyricsFontStyle =
                                    LyricsFontStyle.light,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _FontPresetBtn(
                              label: 'A',
                              active:
                                  cfg.lyricsFontStyle == LyricsFontStyle.serif,
                              activeColor: activeSurface,
                              style: const TextStyle(
                                fontFamily: 'Georgia',
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                              tooltip: S.t('Антиква', 'Serif'),
                              onTap: () => cfg.update(
                                () => cfg.lyricsFontStyle =
                                    LyricsFontStyle.serif,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _FontPresetBtn(
                              label: 'A',
                              active:
                                  cfg.lyricsFontStyle == LyricsFontStyle.mono,
                              activeColor: activeSurface,
                              style: const TextStyle(
                                fontFamily: 'Consolas',
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                              tooltip: S.t('Моноширинный', 'Mono'),
                              onTap: () => cfg.update(
                                () =>
                                    cfg.lyricsFontStyle = LyricsFontStyle.mono,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),

                    // Row 2: 2 mutually exclusive visibility / layout toggles
                    Row(
                      children: [
                        Expanded(
                          child: _IconToggleBtn(
                            icon: cfg.lyricsDimInactive
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            label: S.t('Фокус', 'Focus'),
                            active: cfg.lyricsDimInactive,
                            activeColor: activeSurface,
                            surface: cardSurface,
                            tooltip: S.t(
                              'Затемнять неактивные',
                              'Dim inactive lines',
                            ),
                            onTap: () => cfg.update(() {
                              cfg.lyricsDimInactive = !cfg.lyricsDimInactive;
                            }),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _IconToggleBtn(
                            icon: cfg.lyricsCentered
                                ? Icons.format_align_center_rounded
                                : Icons.format_align_left_rounded,
                            label: S.t('По центру', 'Center'),
                            active: cfg.lyricsCentered,
                            activeColor: activeSurface,
                            surface: cardSurface,
                            tooltip: S.t('По центру', 'Center align'),
                            onTap: () => cfg.update(() {
                              cfg.lyricsCentered = !cfg.lyricsCentered;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Grouped settings card
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                      decoration: BoxDecoration(
                        color: cardSurface,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.07),
                          width: 0.8,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _CycleOptionRow(
                            label: S.t('Синхронизация', 'Sync'),
                            value: _syncLabel(cfg.lyricsSyncMode),
                            onTap: () {
                              final values = LyricsSyncMode.values;
                              final next = values[
                                  (cfg.lyricsSyncMode.index + 1) %
                                      values.length];
                              cfg.update(() => cfg.lyricsSyncMode = next);
                            },
                          ),
                          Divider(height: 1, color: innerDivider),
                          _CycleOptionRow(
                            label: S.t('Стиль текста', 'Text style'),
                            value: _styleLabel(cfg.lyricsTextStyle),
                            onTap: () {
                              final values = LyricsTextStyle.values;
                              final next = values[
                                  (cfg.lyricsTextStyle.index + 1) %
                                      values.length];
                              cfg.update(() => cfg.lyricsTextStyle = next);
                            },
                          ),
                          Divider(height: 1, color: innerDivider),
                          _CycleOptionRow(
                            label: S.t('Анимация', 'Animation'),
                            value: _animLabel(cfg.lyricsAnimationStyle),
                            onTap: () {
                              final values = LyricsAnimationStyle.values;
                              final next = values[
                                  (cfg.lyricsAnimationStyle.index + 1) %
                                      values.length];
                              cfg.update(
                                  () => cfg.lyricsAnimationStyle = next);
                            },
                          ),
                          Divider(height: 1, color: innerDivider),
                          const SizedBox(height: 7),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                S.t('Смещение', 'Offset'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                              ),
                              Tooltip(
                                message: S.t('Сбросить (0)', 'Reset (0)'),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => cfg.update(
                                        () => cfg.lyricsOffsetSec = 0.0),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cfg.lyricsOffsetSec.abs() >= 0.05
                                            ? Colors.white
                                                .withValues(alpha: 0.16)
                                            : Colors.white
                                                .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        _formatOffset(cfg.lyricsOffsetSec),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                          fontFeatures: [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2.6,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5.5,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 11,
                              ),
                              activeTrackColor:
                                  Colors.white.withValues(alpha: 0.90),
                              inactiveTrackColor:
                                  Colors.white.withValues(alpha: 0.18),
                              thumbColor: Colors.white,
                              overlayColor:
                                  Colors.white.withValues(alpha: 0.16),
                            ),
                            child: SizedBox(
                              height: 26,
                              child: Slider(
                                value: cfg.lyricsOffsetSec.clamp(-5.0, 5.0),
                                min: -5.0,
                                max: 5.0,
                                divisions: 100,
                                onChanged: (v) {
                                  final rounded = (v * 10).round() / 10.0;
                                  cfg.update(
                                      () => cfg.lyricsOffsetSec = rounded);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Translate action pill
                    _PopoverActionBtn(
                      icon: Icons.translate_rounded,
                      label: S.t('Перевести', 'Translate'),
                      active: widget.translationEnabled,
                      loading: widget.translating,
                      activeColor: Colors.white.withValues(alpha: 0.22),
                      surface: Colors.white.withValues(alpha: 0.10),
                      onTap: widget.onToggleTranslation,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FontPresetBtn extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final TextStyle style;
  final String tooltip;
  final VoidCallback onTap;

  const _FontPresetBtn({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.style,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? activeColor : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              style: style.copyWith(
                color: active
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.52),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconToggleBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final Color surface;
  final String tooltip;
  final VoidCallback onTap;

  const _IconToggleBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.surface,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? activeColor : surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: active
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.07),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.56),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w600,
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.64),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CycleOptionRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _CycleOptionRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 0.7,
                  ),
                ),
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PopoverActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool loading;
  final Color activeColor;
  final Color surface;
  final VoidCallback onTap;

  const _PopoverActionBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.loading,
    required this.activeColor,
    required this.surface,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 36,
          decoration: BoxDecoration(
            color: active ? activeColor : surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? Colors.white.withValues(alpha: 0.24)
                  : Colors.white.withValues(alpha: 0.09),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.7,
                    color: Colors.white,
                  ),
                )
              else
                Icon(
                  icon,
                  size: 15,
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.88),
                ),
              const SizedBox(width: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
