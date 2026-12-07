import 'package:flutter/material.dart';
import '../models/track.dart';
import '../theme/akoryy_theme.dart';

class TrackArtwork extends StatelessWidget {
  final TrackItem track;
  final double size;
  final double borderRadius;

  const TrackArtwork({
    super.key,
    required this.track,
    this.size = 48,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AkoryyColors.elevated,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: size * 0.44,
        color: track.accentColor.withValues(alpha: 0.7),
      ),
    );

    final url = track.artworkUrl;
    if (url == null || url.isEmpty) {
      return fallback;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback;
        },
      ),
    );
  }
}
