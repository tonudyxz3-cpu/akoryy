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

  List<String> _candidateUrls() {
    final urls = <String>[];
    final primary = track.artworkUrl;
    if (primary != null && primary.isNotEmpty) {
      urls.add(primary);
    }
    if ((track.source == 'YT Music' || track.id.startsWith('yt_')) &&
        track.remoteId.isNotEmpty) {
      final hq = 'https://i.ytimg.com/vi/${track.remoteId}/hqdefault.jpg';
      final mq = 'https://i.ytimg.com/vi/${track.remoteId}/mqdefault.jpg';
      if (!urls.contains(hq)) urls.add(hq);
      if (!urls.contains(mq)) urls.add(mq);
    }
    return urls;
  }

  Widget _buildFallback() {
    return Container(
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
  }

  Widget _buildImageChain(List<String> urls, int index) {
    if (index >= urls.length) return _buildFallback();
    return Image.network(
      urls[index],
      width: size,
      height: size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _buildImageChain(urls, index + 1),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return _buildFallback();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final urls = _candidateUrls();
    if (urls.isEmpty) {
      return _buildFallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: _buildImageChain(urls, 0),
    );
  }
}
