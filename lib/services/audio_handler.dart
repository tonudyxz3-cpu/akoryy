import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import '../models/track.dart';

class AkoryyAudioHandler extends BaseAudioHandler with SeekHandler {
  Future<void> Function()? onPlay;
  Future<void> Function()? onPause;
  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;
  Future<void> Function(Duration)? onSeek;
  Future<void> Function()? onStop;

  Uri? _resolveHighResSquareArtUri(TrackItem track) {
    final raw = track.artworkUrl?.trim();
    if (raw == null || raw.isEmpty) return null;

    var url = raw;
    if (url.contains('sndcdn.com')) {
      url = url
          .replaceAll('-large', '-t500x500')
          .replaceAll('-t200x200', '-t500x500')
          .replaceAll('-t300x300', '-t500x500')
          .replaceAll('-small', '-t500x500');
    } else if (url.contains('lh3.googleusercontent.com')) {
      url = url.replaceAll(
        RegExp(r'=w\d+-h\d+[^&]*'),
        '=w600-h600-l90-rj',
      );
    } else if (url.contains('avatars.yandex.net')) {
      url = url
          .replaceAll('%%', '600x600')
          .replaceAll('/200x200', '/600x600')
          .replaceAll('/400x400', '/600x600');
    }
    return Uri.tryParse(url);
  }

  void updateNowPlaying(TrackItem track, {Duration? actualDuration}) {
    try {
      mediaItem.add(
        MediaItem(
          id: track.id,
          title: track.title,
          artist: track.artist,
          duration: actualDuration ??
              (track.durationSec > 0
                  ? Duration(seconds: track.durationSec)
                  : null),
          artUri: _resolveHighResSquareArtUri(track),
        ),
      );
    } catch (e) {
      debugPrint('AudioHandler updateNowPlaying error: $e');
    }
  }

  void updateState({
    required bool playing,
    required AudioProcessingState processingState,
    required Duration position,
    Duration bufferedPosition = Duration.zero,
    double speed = 1.0,
  }) {
    try {
      playbackState.add(
        PlaybackState(
          controls: [
            MediaControl.skipToPrevious,
            playing ? MediaControl.pause : MediaControl.play,
            MediaControl.skipToNext,
          ],
          systemActions: const {
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
          androidCompactActionIndices: const [0, 1, 2],
          processingState: processingState,
          playing: playing,
          updatePosition: position,
          bufferedPosition: bufferedPosition,
          speed: speed,
        ),
      );
    } catch (e) {
      debugPrint('AudioHandler updateState error: $e');
    }
  }

  @override
  Future<void> play() async {
    try {
      await onPlay?.call();
    } catch (e) {
      debugPrint('AudioHandler play error: $e');
    }
  }

  @override
  Future<void> pause() async {
    try {
      await onPause?.call();
    } catch (e) {
      debugPrint('AudioHandler pause error: $e');
    }
  }

  @override
  Future<void> skipToNext() async {
    try {
      await onSkipToNext?.call();
    } catch (e) {
      debugPrint('AudioHandler skipToNext error: $e');
    }
  }

  @override
  Future<void> skipToPrevious() async {
    try {
      await onSkipToPrevious?.call();
    } catch (e) {
      debugPrint('AudioHandler skipToPrevious error: $e');
    }
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      await onSeek?.call(position);
    } catch (e) {
      debugPrint('AudioHandler seek error: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await onStop?.call();
    } catch (e) {
      debugPrint('AudioHandler stop error: $e');
    }
    try {
      await super.stop();
    } catch (e) {
      debugPrint('AudioHandler super.stop error: $e');
    }
  }
}
