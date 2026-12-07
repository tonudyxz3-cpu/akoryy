import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';
import 'audio_handler.dart';
import 'library_service.dart';
import 'local_stream_proxy.dart';
import 'music_service.dart';

class PlayerController extends ChangeNotifier {
  final AudioPlayer _audioPlayer = AudioPlayer();
  final LocalStreamProxy _proxy = LocalStreamProxy();
  final AkoryyMusicService _musicService;
  final LibraryService _libraryService;
  final AkoryyAudioHandler? _audioHandler;

  final List<TrackItem> _queue = [];
  List<int> _playOrder = [];
  int _currentIndex = 0;

  bool _isPlaying = false;
  bool _isLoadingAudio = false;
  bool _isShuffle = false;
  int _repeatMode = 0; // 0: off, 1: all, 2: one

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  Timer? _sleepTimer;
  int _sleepSliderMinutes = 15;
  int _remainingSleepSeconds = 0;

  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadingTrackId;

  String? _lastError;
  int _playbackRequestId = 0;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  PlayerController({
    required AkoryyMusicService musicService,
    required LibraryService libraryService,
    AkoryyAudioHandler? audioHandler,
  })  : _musicService = musicService,
        _libraryService = libraryService,
        _audioHandler = audioHandler {
    _initListeners();
  }

  AkoryyMusicService get musicService => _musicService;
  List<TrackItem> get queue => List.unmodifiable(_queue);
  TrackItem? get currentTrack =>
      _queue.isNotEmpty && _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;

  TrackItem? get nextTrack {
    if (_queue.isEmpty || _playOrder.isEmpty) return null;
    if (_repeatMode == 2) return currentTrack;
    final pos = _playOrder.indexOf(_currentIndex);
    final nextIdx = (pos == -1 || pos + 1 >= _playOrder.length)
        ? _playOrder.first
        : _playOrder[pos + 1];
    return _queue[nextIdx];
  }

  bool get isPlaying => _isPlaying;
  bool get isLoadingAudio => _isLoadingAudio;
  bool get isShuffle => _isShuffle;
  int get repeatMode => _repeatMode;
  Duration get position => _position;
  Duration get duration => _duration;

  double get progress {
    if (_duration.inMilliseconds <= 0) return 0.0;
    return (_position.inMilliseconds / _duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  bool get isSleepTimerActive => _remainingSleepSeconds > 0;
  int get sleepSliderMinutes => _sleepSliderMinutes;
  int get remainingSleepSeconds => _remainingSleepSeconds;

  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String? get downloadingTrackId => _downloadingTrackId;
  String? get lastError => _lastError;

  void clearError() {
    _lastError = null;
  }

  static const MethodChannel _wakelockChannel =
      MethodChannel('com.example.akoryy/wakelock');

  void _setWakeLocks(bool active) {
    _wakelockChannel
        .invokeMethod<void>(active ? 'acquire' : 'release')
        .catchError((_) {});
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  void _syncNotificationState([PlayerState? state]) {
    final handler = _audioHandler;
    if (handler == null) return;
    final st = state ?? _audioPlayer.playerState;
    handler.updateState(
      playing: st.playing,
      processingState: _mapProcessingState(st.processingState),
      position: _position,
      bufferedPosition: _audioPlayer.bufferedPosition,
    );
  }

  void _initListeners() {
    final handler = _audioHandler;
    if (handler != null) {
      handler.onPlay = () async => await _audioPlayer.play();
      handler.onPause = () async => await _audioPlayer.pause();
      handler.onSkipToNext = playNext;
      handler.onSkipToPrevious = playPrevious;
      handler.onSeek = (pos) async => await _audioPlayer.seek(pos);
      handler.onStop = () async => await _audioPlayer.stop();
    }

    AudioSession.instance.then((session) async {
      await session.configure(const AudioSessionConfiguration.music());
    }).catchError((_) {});

    _posSub = _audioPlayer.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    _durSub = _audioPlayer.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        final track = currentTrack;
        if (track != null) {
          _audioHandler?.updateNowPlaying(track, actualDuration: dur);
        }
        notifyListeners();
      }
    });

    _stateSub = _audioPlayer.playerStateStream.listen((state) {
      _isPlaying = state.playing;
      _setWakeLocks(state.playing);
      _syncNotificationState(state);
      notifyListeners();

      if (state.processingState == ProcessingState.completed) {
        if (_repeatMode == 2) {
          _audioPlayer.seek(Duration.zero);
          _audioPlayer.play();
        } else if (_repeatMode == 1 ||
            _playOrder.indexOf(_currentIndex) + 1 < _playOrder.length) {
          playNext();
        } else {
          _isPlaying = false;
          _setWakeLocks(false);
          _position = Duration.zero;
          notifyListeners();
        }
      }
    });
  }

  void _rebuildPlayOrder() {
    if (_queue.isEmpty) {
      _playOrder = [];
      return;
    }
    if (_isShuffle) {
      final others = List.generate(_queue.length, (i) => i)
        ..remove(_currentIndex);
      others.shuffle(Random());
      _playOrder = [_currentIndex, ...others];
    } else {
      _playOrder = List.generate(_queue.length, (i) => i);
    }
  }

  Future<void> playTrack(TrackItem track, {List<TrackItem>? fromList}) async {
    _libraryService.hydrateTrack(track);

    if (fromList != null && fromList.isNotEmpty) {
      _queue
        ..clear()
        ..addAll(fromList);
      for (final t in _queue) {
        _libraryService.hydrateTrack(t);
      }
      _currentIndex = _queue.indexWhere((t) => t.id == track.id);
      if (_currentIndex == -1) {
        _queue.insert(0, track);
        _currentIndex = 0;
      }
    } else {
      final existingIdx = _queue.indexWhere((t) => t.id == track.id);
      if (existingIdx != -1) {
        _currentIndex = existingIdx;
      } else {
        _queue.insert(0, track);
        _currentIndex = 0;
      }
    }

    _rebuildPlayOrder();
    await _startPlaybackForCurrent();
  }

  Future<void> _startPlaybackForCurrent() async {
    final track = currentTrack;
    if (track == null) return;

    final requestId = ++_playbackRequestId;
    _isLoadingAudio = true;
    _position = Duration.zero;
    _duration = Duration(seconds: track.durationSec);
    _lastError = null;
    _audioHandler?.updateNowPlaying(track);
    notifyListeners();

    try {
      if (track.isDownloaded &&
          track.localPath != null &&
          await File(track.localPath!).exists()) {
        await _audioPlayer.stop();
        if (requestId != _playbackRequestId) return;
        await _audioPlayer.setFilePath(track.localPath!);
        if (requestId != _playbackRequestId) return;
        unawaited(_libraryService.addToRecent(track));
        unawaited(_audioPlayer.play());
        return;
      }

      // Stop previous playback and resolve new stream URLs in parallel
      final results = await Future.wait([
        _audioPlayer.stop(),
        _musicService.resolveStreams(track),
      ]);
      if (requestId != _playbackRequestId) return;
      final streams = results[1] as List<ResolvedStream>;

      bool started = await _tryStartStreams(streams, requestId, track);

      // Fast cross-source fallback: if one source fails, try the top match from the other.
      if (!started && requestId == _playbackRequestId) {
        final cleanTitle = track.title
            .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
            .trim();
        final query = '${track.artist} $cleanTitle';
        final altList = track.isSoundCloud
            ? await _musicService.searchYouTubeMusic(query)
            : await _musicService.searchSoundCloud(query);
        if (requestId != _playbackRequestId) return;

        for (final alt in altList.take(1)) {
          final altStreams = await _musicService.resolveStreams(alt);
          if (requestId != _playbackRequestId) return;
          started = await _tryStartStreams(altStreams, requestId, track);
          if (started) break;
        }
      }

      if (!started && requestId == _playbackRequestId) {
        throw Exception(
          streams.isEmpty
              ? 'поток не найден'
              : (_lastStreamError ?? 'ошибка буферизации'),
        );
      }

      unawaited(_libraryService.addToRecent(track));
    } catch (e) {
      debugPrint('Playback error (${track.title}): $e');
      if (requestId == _playbackRequestId) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        _lastError = 'Не удалось воспроизвести «${track.title}»: $msg';
      }
    } finally {
      if (requestId == _playbackRequestId) {
        _isLoadingAudio = false;
        notifyListeners();
      }
    }
  }

  String? _lastStreamError;

  Future<bool> _tryStartStreams(
      List<ResolvedStream> streams, int requestId, TrackItem track) async {
    _lastStreamError = null;
    for (final stream in streams) {
      if (requestId != _playbackRequestId) return false;
      try {
        String playUrl = stream.url;
        if (!stream.isHls &&
            stream.totalBytes != null &&
            stream.totalBytes! > 0) {
          playUrl = await _proxy.register(
            key: '${track.id}_$requestId',
            url: stream.url,
            totalBytes: stream.totalBytes!,
            contentType: stream.mimeType ?? 'audio/mp4',
          );
        }

        if (stream.headers.isEmpty) {
          await _audioPlayer
              .setUrl(playUrl)
              .timeout(const Duration(seconds: 8));
        } else {
          await _audioPlayer
              .setAudioSource(
                AudioSource.uri(Uri.parse(playUrl), headers: stream.headers),
              )
              .timeout(const Duration(seconds: 8));
        }
        if (requestId != _playbackRequestId) return false;
        unawaited(_audioPlayer.play());
        return true;
      } catch (e) {
        _lastStreamError = e.toString();
        debugPrint('Stream play attempt failed: $e');
      }
    }
    return false;
  }

  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    if (_audioPlayer.playing) {
      await _audioPlayer.pause();
    } else if (_audioPlayer.processingState == ProcessingState.idle ||
        _audioPlayer.processingState == ProcessingState.completed) {
      await _startPlaybackForCurrent();
    } else {
      await _audioPlayer.play();
    }
  }

  Future<void> playNext() async {
    if (_queue.isEmpty) return;
    final pos = _playOrder.indexOf(_currentIndex);
    if (pos == -1 || pos + 1 >= _playOrder.length) {
      _currentIndex = _playOrder.first;
    } else {
      _currentIndex = _playOrder[pos + 1];
    }
    await _startPlaybackForCurrent();
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty) return;
    if (_position.inSeconds > 3) {
      await _audioPlayer.seek(Duration.zero);
      return;
    }
    final pos = _playOrder.indexOf(_currentIndex);
    if (pos <= 0) {
      _currentIndex = _playOrder.last;
    } else {
      _currentIndex = _playOrder[pos - 1];
    }
    await _startPlaybackForCurrent();
  }

  Future<void> seekToFraction(double fraction) async {
    final total = _duration.inMilliseconds;
    if (total <= 0) return;
    final target = Duration(milliseconds: (total * fraction.clamp(0.0, 1.0)).round());
    await _audioPlayer.seek(target);
  }

  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    _rebuildPlayOrder();
    notifyListeners();
  }

  void cycleRepeat() {
    _repeatMode = (_repeatMode + 1) % 3;
    notifyListeners();
  }

  void setSleepSliderMinutes(int minutes) {
    _sleepSliderMinutes = minutes.clamp(5, 90);
    notifyListeners();
  }

  void startSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    _remainingSleepSeconds = minutes * 60;
    notifyListeners();

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSleepSeconds <= 1) {
        timer.cancel();
        _remainingSleepSeconds = 0;
        _audioPlayer.pause();
        notifyListeners();
      } else {
        _remainingSleepSeconds--;
        notifyListeners();
      }
    });
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _remainingSleepSeconds = 0;
    notifyListeners();
  }

  String formatRemainingSleep() {
    final m = (_remainingSleepSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSleepSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<bool> downloadTrack(TrackItem track) async {
    if (_isDownloading || track.isDownloaded) return false;
    final targetFile = await _libraryService.getOfflineTargetFile(track.id);
    if (targetFile == null) return false;

    _isDownloading = true;
    _downloadingTrackId = track.id;
    _downloadProgress = 0.0;
    notifyListeners();

    try {
      final streams = await _musicService.resolveStreams(track);
      final downloadable = streams.where((s) => !s.isHls).toList();
      if (downloadable.isEmpty) {
        return false;
      }

      final ok = await _musicService.downloadToFile(
        downloadable.first,
        targetFile,
        (p) {
          _downloadProgress = p;
          notifyListeners();
        },
      );

      if (ok) {
        await _libraryService.markDownloaded(track, targetFile.path);
        return true;
      }
      return false;
    } finally {
      _isDownloading = false;
      _downloadingTrackId = null;
      _downloadProgress = 0.0;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _setWakeLocks(false);
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _audioPlayer.dispose();
    _proxy.dispose();
    super.dispose();
  }
}
