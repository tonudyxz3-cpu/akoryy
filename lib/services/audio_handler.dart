import 'package:audio_service/audio_service.dart';
import '../models/track.dart';

class AkoryyAudioHandler extends BaseAudioHandler with SeekHandler {
  Future<void> Function()? onPlay;
  Future<void> Function()? onPause;
  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;
  Future<void> Function(Duration)? onSeek;
  Future<void> Function()? onStop;

  void updateNowPlaying(TrackItem track, {Duration? actualDuration}) {
    mediaItem.add(
      MediaItem(
        id: track.id,
        title: track.title,
        artist: track.artist,
        duration: actualDuration ??
            (track.durationSec > 0
                ? Duration(seconds: track.durationSec)
                : null),
        artUri: track.artworkUrl != null && track.artworkUrl!.isNotEmpty
            ? Uri.tryParse(track.artworkUrl!)
            : null,
      ),
    );
  }

  void updateState({
    required bool playing,
    required AudioProcessingState processingState,
    required Duration position,
    Duration bufferedPosition = Duration.zero,
  }) {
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
      ),
    );
  }

  @override
  Future<void> play() async => await onPlay?.call();

  @override
  Future<void> pause() async => await onPause?.call();

  @override
  Future<void> skipToNext() async => await onSkipToNext?.call();

  @override
  Future<void> skipToPrevious() async => await onSkipToPrevious?.call();

  @override
  Future<void> seek(Duration position) async => await onSeek?.call(position);

  @override
  Future<void> stop() async {
    await onStop?.call();
    await super.stop();
  }
}
