import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';
import 'antiblur_service.dart';
import 'app_settings_service.dart';
import 'audio_handler.dart';
import 'cover_palette_service.dart';
import 'equalizer_service.dart';
import 'library_service.dart';
import 'local_stream_proxy.dart';
import 'music_service.dart';
import 'quest_service.dart';
import 'room_service.dart';

enum AntiBlurStatus { off, searching, active }

class BatchDownloadResult {
  final int downloaded;
  final int skipped;
  final int failed;
  final bool cancelled;

  const BatchDownloadResult({
    required this.downloaded,
    required this.skipped,
    required this.failed,
    required this.cancelled,
  });
}

class PlayerController extends ChangeNotifier {
  late final AudioPlayer _audioPlayer;
  final LocalStreamProxy _proxy = LocalStreamProxy();
  final AntiBlurService _antiBlurService = AntiBlurService();
  final AkoryyMusicService _musicService;
  final LibraryService _libraryService;
  final AkoryyAudioHandler? _audioHandler;
  final QuestService? _questService;
  final RoomService? _roomService;

  bool _disposed = false;
  Timer? _listenTimer;
  String? _listenSessionId;
  TrackItem? _listenTrack;
  int _listenedSec = 0;
  int _lastReportedSec = 0;
  bool _applyingRemoteRoom = false;

  final List<TrackItem> _queue = [];
  List<int> _playOrder = [];
  int _currentIndex = 0;
  int _lastSkipDirection = 1; // +1 next, -1 previous

  bool _isPlaying = false;
  bool _isLoadingAudio = false;
  bool _isShuffle = false;
  int _repeatMode = 0; // 0: off, 1: all, 2: one
  double _playbackSpeed = 1.0;
  double _volume = 1.0;
  double _volumeBeforeMute = 1.0;
  Timer? _volumeSaveTimer;
  bool _isSavingSettings = false;

  static const List<double> speedPresets = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  Timer? _sleepTimer;
  int _sleepSliderMinutes = 15;
  int _remainingSleepSeconds = 0;

  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadingTrackId;

  bool _isBatchDownloading = false;
  bool _batchCancelRequested = false;
  String? _batchDownloadId;
  int _batchDownloadTotal = 0;
  int _batchDownloadCompleted = 0;
  String? _batchCurrentTrackTitle;

  String? _lastError;
  int _playbackRequestId = 0;
  String? _queueContextTitle;
  bool _isLikedContext = false;

  AntiBlurStatus _antiBlurStatus = AntiBlurStatus.off;
  TrackItem? _antiBlurActiveCandidate;
  List<TrackItem> _antiBlurCandidates = [];
  int _antiBlurCandidateIndex = -1;
  bool _antiBlurLoadedLive = false;
  Timer? _antiBlurConfirmTimer;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<int?>? _sessionSub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;
  bool _wasPlayingBeforeInterruption = false;

  PlayerController({
    required AkoryyMusicService musicService,
    required LibraryService libraryService,
    AkoryyAudioHandler? audioHandler,
    QuestService? questService,
    RoomService? roomService,
  })  : _musicService = musicService,
        _libraryService = libraryService,
        _audioHandler = audioHandler,
        _questService = questService,
        _roomService = roomService {
    // Do NOT attach AndroidEqualizer to AudioPipeline by default:
    // just_audio's native AudioPlayer.setAudioSessionId() instantiates
    // android.media.audiofx.Equalizer(0, audioSessionId) without a try/catch
    // on the Android main thread, causing an instant native crash on many
    // Android 12-16 devices / Bluetooth audio routes when any track starts.
    _audioPlayer = (!kIsWeb && (Platform.isAndroid || Platform.isIOS))
        ? AudioPlayer(
            audioLoadConfiguration: AudioLoadConfiguration(
              androidLoadControl: AndroidLoadControl(
                minBufferDuration: const Duration(seconds: 20),
                maxBufferDuration: const Duration(seconds: 50),
                bufferForPlaybackDuration: const Duration(milliseconds: 1200),
                bufferForPlaybackAfterRebufferDuration:
                    const Duration(milliseconds: 2500),
              ),
              darwinLoadControl: DarwinLoadControl(
                preferredForwardBufferDuration: const Duration(seconds: 25),
              ),
            ),
          )
        : AudioPlayer();
    _syncFromAppSettings(notify: false);
    AppSettingsService.instance.addListener(_onAppSettingsChanged);
    _roomService?.onRemoteRoomState = _applyRemoteRoomState;
    _initListeners();
  }

  void _onAppSettingsChanged() {
    if (_disposed || _isSavingSettings) return;
    _syncFromAppSettings(notify: true);
  }

  void _syncFromAppSettings({required bool notify}) {
    final savedSpeed = AppSettingsService.instance.playbackSpeed.clamp(0.5, 2.0);
    final savedVolume = AppSettingsService.instance.volume.clamp(0.0, 1.0);
    bool changed = false;
    if ((_playbackSpeed - savedSpeed).abs() > 0.001) {
      _playbackSpeed = savedSpeed;
      unawaited(_audioPlayer.setSpeed(_playbackSpeed).catchError((_) {}));
      changed = true;
    }
    if ((_volume - savedVolume).abs() > 0.001 || !notify) {
      _volume = savedVolume;
      if (_volume > 0.01) {
        _volumeBeforeMute = _volume;
      }
      unawaited(_audioPlayer.setVolume(_volume).catchError((_) {}));
      changed = true;
    }
    if (notify && changed) {
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  AkoryyMusicService get musicService => _musicService;
  List<TrackItem> get queue => List.unmodifiable(_queue);
  TrackItem? get currentTrack =>
      _queue.isNotEmpty && _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;

  int get lastSkipDirection => _lastSkipDirection;

  TrackItem? get nextTrack {
    if (_queue.isEmpty || _playOrder.isEmpty) return null;
    if (_repeatMode == 2) return currentTrack;
    int pos = _playOrder.indexOf(_currentIndex);
    for (int step = 0; step < _playOrder.length; step++) {
      pos = (pos == -1 || pos + 1 >= _playOrder.length) ? 0 : pos + 1;
      final candidateIdx = _playOrder[pos];
      if (!_libraryService.isHidden(_queue[candidateIdx])) {
        return _queue[candidateIdx];
      }
    }
    return null;
  }

  /// Upcoming tracks in actual playback order (respecting shuffle and hidden tracks).
  List<TrackItem> getUpcomingTracks({int limit = 5}) {
    if (_queue.isEmpty || _playOrder.isEmpty || limit <= 0) return const [];
    final result = <TrackItem>[];
    final currentPos = _playOrder.indexOf(_currentIndex);
    final startPos = currentPos == -1 ? 0 : currentPos + 1;
    final total = _playOrder.length;
    for (int step = 0; step < total && result.length < limit; step++) {
      final idx = _playOrder[(startPos + step) % total];
      if (idx == _currentIndex) continue;
      final candidate = _queue[idx];
      if (!_libraryService.isHidden(candidate)) {
        result.add(candidate);
      }
    }
    return result;
  }

  bool get isPlaying => _isPlaying;
  bool get isLoadingAudio => _isLoadingAudio;
  bool get isShuffle => _isShuffle;
  int get repeatMode => _repeatMode;
  double get playbackSpeed => _playbackSpeed;
  double get volume => _volume;
  bool get isMuted => _volume <= 0.001;

  Future<void> _persistVolume(double value) async {
    _isSavingSettings = true;
    try {
      await AppSettingsService.instance.update(() {
        AppSettingsService.instance.volume = value;
      });
    } finally {
      _isSavingSettings = false;
    }
  }

  Future<void> setVolume(double value, {bool persist = true}) async {
    final clamped = (value.clamp(0.0, 1.0) * 100).round() / 100.0;
    _volume = clamped;
    if (clamped > 0.01) {
      _volumeBeforeMute = clamped;
    }
    _safeNotify();
    try {
      await _audioPlayer.setVolume(clamped);
    } catch (e) {
      debugPrint('Set volume error: $e');
    }
    _volumeSaveTimer?.cancel();
    if (persist) {
      unawaited(_persistVolume(clamped));
    } else {
      _volumeSaveTimer = Timer(const Duration(milliseconds: 250), () {
        if (!_disposed) {
          unawaited(_persistVolume(_volume));
        }
      });
    }
  }

  Future<void> toggleMute() async {
    if (isMuted) {
      final target = _volumeBeforeMute > 0.05 ? _volumeBeforeMute : 0.7;
      await setVolume(target);
    } else {
      _volumeBeforeMute = _volume;
      await setVolume(0.0);
    }
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = (speed.clamp(0.5, 2.0) * 100).round() / 100.0;
    _playbackSpeed = clamped;
    _safeNotify();
    try {
      await _audioPlayer.setSpeed(clamped);
    } catch (e) {
      debugPrint('AudioPlayer.setSpeed error: $e');
    }
    _syncNotificationState();
    _isSavingSettings = true;
    unawaited(
      AppSettingsService.instance.update(() {
        AppSettingsService.instance.playbackSpeed = clamped;
      }).whenComplete(() => _isSavingSettings = false),
    );
  }

  Future<void> _applyPlaybackSpeed() async {
    try {
      await _audioPlayer.setVolume(_volume);
    } catch (e) {
      debugPrint('Re-apply volume error: $e');
    }
    if ((_playbackSpeed - 1.0).abs() < 0.001) return;
    try {
      await _audioPlayer.setSpeed(_playbackSpeed);
    } catch (e) {
      debugPrint('Re-apply playback speed error: $e');
    }
  }
  String? get queueContextTitle => _queueContextTitle;
  bool get isLikedContext => _isLikedContext;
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
  bool get isBatchDownloading => _isBatchDownloading;
  String? get batchDownloadId => _batchDownloadId;
  int get batchDownloadTotal => _batchDownloadTotal;
  int get batchDownloadCompleted => _batchDownloadCompleted;
  String? get batchCurrentTrackTitle => _batchCurrentTrackTitle;
  double get batchDownloadFraction {
    if (!_isBatchDownloading || _batchDownloadTotal <= 0) return 0.0;
    return ((_batchDownloadCompleted + _downloadProgress) / _batchDownloadTotal)
        .clamp(0.0, 1.0);
  }
  String? get lastError => _lastError;

  AntiBlurStatus get antiBlurStatus => _antiBlurStatus;
  bool get isAntiBlurActive => _antiBlurStatus == AntiBlurStatus.active;
  bool get isAntiBlurSearching => _antiBlurStatus == AntiBlurStatus.searching;
  TrackItem? get antiBlurTargetTrack => _antiBlurActiveCandidate;
  String? get antiBlurSourceLabel =>
      _antiBlurActiveCandidate?.musicSource.shortLabel;

  String get antiBlurStatusLabel {
    switch (_antiBlurStatus) {
      case AntiBlurStatus.off:
        return 'Выкл';
      case AntiBlurStatus.searching:
        return 'Поиск...';
      case AntiBlurStatus.active:
        final src = antiBlurSourceLabel ?? 'поток';
        return 'Активно • $src';
    }
  }

  void _resetAntiBlurState() {
    _antiBlurConfirmTimer?.cancel();
    _antiBlurConfirmTimer = null;
    _antiBlurStatus = AntiBlurStatus.off;
    _antiBlurActiveCandidate = null;
    _antiBlurCandidates = [];
    _antiBlurCandidateIndex = -1;
    _antiBlurLoadedLive = false;
  }

  void _scheduleAntiBlurConfirm(TrackItem original, TrackItem candidate) {
    _antiBlurConfirmTimer?.cancel();
    _antiBlurConfirmTimer = Timer(const Duration(seconds: 18), () {
      if (_disposed) return;
      if (currentTrack?.id == original.id &&
          _antiBlurStatus == AntiBlurStatus.active &&
          _antiBlurActiveCandidate?.id == candidate.id) {
        unawaited(
          _antiBlurService.confirmMapping(
            original: original,
            candidate: candidate,
          ),
        );
      }
    });
  }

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
    try {
      final st = state ?? _audioPlayer.playerState;
      handler.updateState(
        playing: st.playing,
        processingState: _mapProcessingState(st.processingState),
        position: _position,
        bufferedPosition: _audioPlayer.bufferedPosition,
        speed: _playbackSpeed,
      );
    } catch (e) {
      debugPrint('Sync notification state error: $e');
    }
  }

  Future<void> _safeStopPlayer() async {
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('AudioPlayer.stop error (ignored): $e');
    }
  }

  Future<void> _safePlayPlayer() async {
    try {
      final session = await AudioSession.instance;
      await session.setActive(true);
    } catch (_) {}
    try {
      await _audioPlayer.play();
    } on PlayerInterruptedException {
      // Normal when switching to another track quickly.
    } catch (e) {
      debugPrint('AudioPlayer.play error: $e');
      _isPlaying = false;
      _isLoadingAudio = false;
      _setWakeLocks(false);
      _lastError = _formatPlaybackError(currentTrack?.title, e);
      _safeNotify();
    }
  }

  Future<void> _safePausePlayer() async {
    try {
      await _audioPlayer.pause();
    } catch (e) {
      debugPrint('AudioPlayer.pause error: $e');
    }
  }

  Future<void> _safeSeekPlayer(Duration target) async {
    try {
      await _audioPlayer.seek(target);
    } catch (e) {
      debugPrint('AudioPlayer.seek error: $e');
    }
  }

  String _formatPlaybackError(String? title, Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '');
    String reason;
    if (error is TimeoutException || raw.contains('TimeoutException')) {
      reason = 'истекло время ожидания потока';
    } else if (error is SocketException || raw.contains('SocketException')) {
      reason = 'нет подключения к сети';
    } else if (raw.contains('403') || raw.contains('404')) {
      reason = 'источник временно недоступен';
    } else if (raw.length > 100) {
      reason = 'ошибка воспроизведения потока';
    } else {
      reason = raw;
    }
    if (title != null && title.isNotEmpty) {
      return 'Не удалось воспроизвести «$title»: $reason';
    }
    return 'Ошибка воспроизведения: $reason';
  }

  void _initListeners() {
    final handler = _audioHandler;
    if (handler != null) {
      handler.onPlay = _safePlayPlayer;
      handler.onPause = _safePausePlayer;
      handler.onSkipToNext = playNext;
      handler.onSkipToPrevious = playPrevious;
      handler.onSeek = _safeSeekPlayer;
      handler.onStop = _safeStopPlayer;
    }

    // Bind crash-safe native Android Equalizer to the active audio session.
    unawaited(EqualizerService.instance.load());
    _sessionSub = _audioPlayer.androidAudioSessionIdStream.listen(
      (sessionId) {
        if (_disposed) return;
        unawaited(EqualizerService.instance.bindAudioSession(sessionId));
      },
      onError: (_) {},
    );
    final initialSession = _audioPlayer.androidAudioSessionId;
    if (initialSession != null && initialSession > 0) {
      unawaited(EqualizerService.instance.bindAudioSession(initialSession));
    }

    AudioSession.instance.then((session) async {
      await session.configure(const AudioSessionConfiguration.music());
      if (_disposed) return;
      _interruptionSub = session.interruptionEventStream.listen(
        (event) {
          if (event.begin) {
            _wasPlayingBeforeInterruption = _isPlaying;
            if (event.type == AudioInterruptionType.duck) {
              _audioPlayer.setVolume((_volume * 0.35).clamp(0.0, 1.0)).catchError((_) {});
            } else {
              unawaited(_safePausePlayer());
            }
          } else {
            if (event.type == AudioInterruptionType.duck) {
              _audioPlayer.setVolume(_volume).catchError((_) {});
            } else if (_wasPlayingBeforeInterruption &&
                event.type == AudioInterruptionType.pause) {
              unawaited(_safePlayPlayer());
            }
            _wasPlayingBeforeInterruption = false;
          }
        },
        onError: (Object e) => debugPrint('AudioSession interruption error: $e'),
      );
      _noisySub = session.becomingNoisyEventStream.listen(
        (_) => unawaited(_safePausePlayer()),
        onError: (Object e) => debugPrint('AudioSession noisy error: $e'),
      );
    }).catchError((Object e) {
      debugPrint('AudioSession init error: $e');
    });

    _posSub = _audioPlayer.positionStream.listen(
      (pos) {
        _position = pos;
        _safeNotify();
      },
      onError: (Object e) => debugPrint('positionStream error: $e'),
    );

    _durSub = _audioPlayer.durationStream.listen(
      (dur) {
        // Ignore WinRT TimeSpan::max() sentinel (~256204778:48:05) returned by
        // Windows Media Foundation for fragmented MP4 / unknown-length streams.
        if (dur != null && dur > Duration.zero && dur.inHours < 24) {
          _duration = dur;
          final track = currentTrack;
          if (track != null) {
            _audioHandler?.updateNowPlaying(track, actualDuration: dur);
          }
          _safeNotify();
        }
      },
      onError: (Object e) => debugPrint('durationStream error: $e'),
    );

    _eventSub = _audioPlayer.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace st) {
        debugPrint('ExoPlayer playbackEventStream error: $e');
        _isPlaying = false;
        _isLoadingAudio = false;
        _setWakeLocks(false);
        _lastError = _formatPlaybackError(currentTrack?.title, e);
        _safeNotify();
      },
    );

    _stateSub = _audioPlayer.playerStateStream.listen(
      (state) {
        _isPlaying = state.playing;
        _setWakeLocks(state.playing);
        _syncNotificationState(state);
        if (state.playing) {
          _startListenTicker();
        } else {
          _flushListenSession();
        }
        if (!_applyingRemoteRoom && _roomService?.isHost == true) {
          unawaited(_roomService!.pushHostState(
            track: currentTrack,
            isPlaying: state.playing,
            position: _position,
          ));
        }
        _safeNotify();

        if (state.processingState == ProcessingState.completed) {
          _flushListenSession(force: true);
          if (_repeatMode == 2) {
            unawaited(() async {
              await _safeSeekPlayer(Duration.zero);
              await _safePlayPlayer();
            }());
          } else if (_repeatMode == 1 ||
              _playOrder.indexOf(_currentIndex) + 1 < _playOrder.length) {
            unawaited(playNext());
          } else {
            _isPlaying = false;
            _setWakeLocks(false);
            _position = Duration.zero;
            _safeNotify();
          }
        }
      },
      onError: (Object e) {
        debugPrint('playerStateStream error: $e');
        _isPlaying = false;
        _isLoadingAudio = false;
        _setWakeLocks(false);
        _safeNotify();
      },
    );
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

  void addToQueue(TrackItem track) {
    _libraryService.hydrateTrack(track);
    if (_queue.isEmpty) {
      _queue.add(track);
      _currentIndex = 0;
      _rebuildPlayOrder();
    } else {
      final insertIdx = (_currentIndex + 1).clamp(0, _queue.length);
      _queue.insert(insertIdx, track);
      if (_isShuffle && _playOrder.isNotEmpty) {
        _playOrder = _playOrder
            .map((i) => i >= insertIdx ? i + 1 : i)
            .toList();
        final curPos = _playOrder.indexOf(_currentIndex);
        final orderInsert = curPos == -1 ? 0 : curPos + 1;
        _playOrder.insert(orderInsert, insertIdx);
      } else {
        _rebuildPlayOrder();
      }
    }
    _safeNotify();
  }

  Future<void> playTrack(
    TrackItem track, {
    List<TrackItem>? fromList,
    String? contextTitle,
    bool isLikedContext = false,
  }) async {
    try {
      _libraryService.hydrateTrack(track);
      if (contextTitle != null && contextTitle.trim().isNotEmpty) {
        _queueContextTitle = contextTitle.trim();
        _isLikedContext = isLikedContext;
      } else if (fromList != null) {
        _queueContextTitle = null;
        _isLikedContext = false;
      }

      bool shouldRebuildOrder = true;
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
          if (_playOrder.length == _queue.length &&
              _playOrder.contains(existingIdx)) {
            shouldRebuildOrder = false;
          }
        } else {
          _queue.insert(0, track);
          _currentIndex = 0;
        }
      }

      _lastSkipDirection = 1;
      if (shouldRebuildOrder) {
        _rebuildPlayOrder();
      }
      await _startPlaybackForCurrent();
    } catch (e) {
      debugPrint('playTrack error (${track.title}): $e');
      _isLoadingAudio = false;
      _isPlaying = false;
      _lastError = _formatPlaybackError(track.title, e);
      _safeNotify();
    }
  }

  Future<void> _startPlaybackForCurrent() async {
    final track = currentTrack;
    if (track == null || _disposed) return;

    _resetListenSession(track);
    _resetAntiBlurState();

    final requestId = ++_playbackRequestId;
    _proxy.cancelActive();
    _isLoadingAudio = true;
    _position = Duration.zero;
    _duration = Duration(seconds: track.durationSec);
    _lastError = null;
    _lastStreamError = null;
    _audioHandler?.updateNowPlaying(track);
    unawaited(CoverPaletteService.instance.updateForTrack(track));
    _safeNotify();

    try {
      // Always release the previous audio stream cleanly before loading a new one.
      await _safeStopPlayer();
      if (requestId != _playbackRequestId || _disposed) return;

      if (track.isDownloaded &&
          track.localPath != null &&
          await File(track.localPath!).exists()) {
        try {
          await _loadLocalAudioFile(
            File(track.localPath!),
            'local_${track.id}_$requestId',
          );
          if (requestId != _playbackRequestId || _disposed) return;
          await _applyPlaybackSpeed();
          unawaited(_libraryService.addToRecent(track));
          unawaited(_safePlayPlayer());
          return;
        } on PlayerInterruptedException {
          return;
        } catch (e) {
          debugPrint('Local file playback failed (${track.localPath}), falling back to online: $e');
          await _safeStopPlayer();
          if (requestId != _playbackRequestId || _disposed) return;
        }
      }

      final streams = await _musicService
          .resolveStreams(track)
          .timeout(const Duration(seconds: 18), onTimeout: () => const []);
      if (requestId != _playbackRequestId || _disposed) return;

      bool started = await _tryStartStreams(streams, requestId, track);

      // If initial streams failed (e.g. stale/IP-bound cached URL after
      // switching Wi-Fi <-> LTE, or 403 from first YT client), invalidate
      // cache and retry once with fresh / alternative client streams.
      if (!started &&
          streams.isNotEmpty &&
          requestId == _playbackRequestId &&
          !_disposed) {
        _musicService.invalidateStreamCache(track.id);
        final freshStreams = await _musicService
            .resolveStreams(track, forceRefresh: true)
            .timeout(const Duration(seconds: 15), onTimeout: () => const []);
        if (requestId != _playbackRequestId || _disposed) return;
        if (freshStreams.isNotEmpty) {
          started = await _tryStartStreams(freshStreams, requestId, track);
        }
      }

      // Fast cross-source fallback: if one source fails, try the top match from the other.
      if (!started && requestId == _playbackRequestId && !_disposed) {
        final cleanTitle = track.title
            .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
            .trim();
        final query = '${track.artist} $cleanTitle';
        List<TrackItem> altList = const [];
        try {
          altList = track.isSoundCloud
              ? await _musicService.searchYouTubeMusic(query)
              : await _musicService.searchSoundCloud(query);
        } catch (e) {
          debugPrint('Cross-source fallback search error: $e');
        }
        if (requestId != _playbackRequestId || _disposed) return;

        for (final alt in altList.take(2)) {
          try {
            final altStreams = await _musicService
                .resolveStreams(alt)
                .timeout(const Duration(seconds: 10), onTimeout: () => const []);
            if (requestId != _playbackRequestId || _disposed) return;
            started = await _tryStartStreams(altStreams, requestId, track);
            if (started) break;
          } catch (e) {
            debugPrint('Fallback stream resolve error: $e');
          }
        }
      }

      if (!started && requestId == _playbackRequestId && !_disposed) {
        throw Exception(
          streams.isEmpty
              ? 'поток не найден'
              : (_lastStreamError ?? 'ошибка буферизации'),
        );
      }

      if (requestId == _playbackRequestId && !_disposed) {
        unawaited(_libraryService.addToRecent(track));
        // Pre-warm the next track's stream URL in background for instant skip/next
        final upcoming = nextTrack;
        if (upcoming != null &&
            upcoming.id != track.id &&
            !upcoming.isDownloaded) {
          unawaited(
            _musicService.resolveStreams(upcoming).catchError((_) => const <ResolvedStream>[]),
          );
        }
      }
    } catch (e) {
      debugPrint('Playback error (${track.title}): $e');
      if (requestId == _playbackRequestId && !_disposed) {
        _isPlaying = false;
        _setWakeLocks(false);
        _lastError = _formatPlaybackError(track.title, e);
      }
    } finally {
      if (requestId == _playbackRequestId && !_disposed) {
        _isLoadingAudio = false;
        _safeNotify();
      }
    }
  }

  String? _lastStreamError;

  Future<void> _loadLocalAudioFile(File file, String key) async {
    // On Windows, WinRT MediaSource::CreateFromUri fails on `file:///` URIs
    // containing percent-encoded non-ASCII characters (e.g. Cyrillic `Документы`).
    // Serving the local file over our loopback HTTP proxy uses a pure-ASCII URL
    // with full byte-range support and works reliably for any filesystem path.
    if (!kIsWeb && Platform.isWindows) {
      try {
        final proxyUrl = await _proxy.registerLocalFile(key: key, file: file);
        await _loadAudioUrl(proxyUrl);
        return;
      } on PlayerInterruptedException {
        rethrow;
      } catch (e) {
        debugPrint('Local file proxy failed, trying direct setFilePath: $e');
        await _safeStopPlayer();
      }
      await _audioPlayer.setFilePath(file.path);
      return;
    }

    try {
      await _audioPlayer.setFilePath(file.path);
    } on PlayerInterruptedException {
      rethrow;
    } catch (e) {
      debugPrint('Direct setFilePath failed, trying local file proxy: $e');
      await _safeStopPlayer();
      final proxyUrl = await _proxy.registerLocalFile(key: key, file: file);
      await _loadAudioUrl(proxyUrl);
    }
  }

  Future<void> _loadAudioUrl(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    if (headers.isEmpty) {
      await _audioPlayer.setUrl(url).timeout(const Duration(seconds: 15));
    } else {
      await _audioPlayer
          .setAudioSource(
            AudioSource.uri(Uri.parse(url), headers: headers),
          )
          .timeout(const Duration(seconds: 15));
    }
  }

  Future<bool> _tryStartStreams(
      List<ResolvedStream> streams, int requestId, TrackItem track) async {
    for (int i = 0; i < streams.length; i++) {
      final stream = streams[i];
      if (requestId != _playbackRequestId || _disposed) return false;

      final canProxyProgressive = !kIsWeb &&
          !stream.isHls &&
          stream.totalBytes != null &&
          stream.totalBytes! > 0 &&
          stream.url.startsWith('https://');
      final canProxyHls =
          !kIsWeb && stream.isHls && stream.url.startsWith('https://');

      // Build ordered playback attempts for this stream:
      // 1) Local chunked/HLS proxy (avoids ~16 KB CDN stalls & googlevideo throttling)
      // 2) Direct HTTPS URL fallback if proxy or loopback fails on device
      final attempts = <({String url, Map<String, String> headers, bool proxied})>[];
      if (canProxyHls) {
        try {
          final proxyUrl = await _proxy.registerHls(
            key: '${track.id}_${requestId}_$i',
            url: stream.url,
            headers: stream.headers,
          );
          attempts.add((url: proxyUrl, headers: const {}, proxied: true));
        } catch (e) {
          debugPrint('LocalStreamProxy HLS register fallback to direct URL: $e');
        }
      } else if (canProxyProgressive) {
        try {
          final proxyUrl = await _proxy.register(
            key: '${track.id}_${requestId}_$i',
            url: stream.url,
            totalBytes: stream.totalBytes!,
            contentType: stream.mimeType ?? 'audio/mp4',
            headers: stream.headers,
          );
          attempts.add((url: proxyUrl, headers: const {}, proxied: true));
        } catch (e) {
          debugPrint('LocalStreamProxy register fallback to direct URL: $e');
        }
      }
      attempts.add((url: stream.url, headers: stream.headers, proxied: false));

      for (final attempt in attempts) {
        if (requestId != _playbackRequestId || _disposed) return false;
        try {
          await _loadAudioUrl(attempt.url, headers: attempt.headers);
          if (requestId != _playbackRequestId || _disposed) return false;
          await _applyPlaybackSpeed();
          unawaited(_safePlayPlayer());
          return true;
        } on PlayerInterruptedException {
          return false;
        } catch (e) {
          _lastStreamError = e.toString();
          debugPrint(
            'Stream play attempt failed (${attempt.proxied ? "proxy" : "direct"}): $e',
          );
          if (attempt.proxied) {
            _proxy.cancelActive();
          }
          await _safeStopPlayer();
        }
      }
    }
    return false;
  }

  Future<bool> _switchStreamPreservingPosition(
    TrackItem streamTrack, {
    required Duration resumePosition,
    required bool shouldPlay,
    required int requestId,
  }) async {
    try {
      final streams = await _musicService
          .resolveStreams(streamTrack)
          .timeout(const Duration(seconds: 15), onTimeout: () => const []);
      if (requestId != _playbackRequestId || _disposed) return false;
      if (streams.isEmpty) return false;

      _proxy.cancelActive();
      await _safeStopPlayer();
      if (requestId != _playbackRequestId || _disposed) return false;

      for (int i = 0; i < streams.length; i++) {
        final stream = streams[i];
        if (requestId != _playbackRequestId || _disposed) return false;

        final canProxyProgressive = !kIsWeb &&
            !stream.isHls &&
            stream.totalBytes != null &&
            stream.totalBytes! > 0 &&
            stream.url.startsWith('https://');
        final canProxyHls =
            !kIsWeb && stream.isHls && stream.url.startsWith('https://');

        final attempts = <({String url, Map<String, String> headers, bool proxied})>[];
        if (canProxyHls) {
          try {
            final proxyUrl = await _proxy.registerHls(
              key: 'ab_${streamTrack.id}_${requestId}_$i',
              url: stream.url,
              headers: stream.headers,
            );
            attempts.add((url: proxyUrl, headers: const {}, proxied: true));
          } catch (_) {}
        } else if (canProxyProgressive) {
          try {
            final proxyUrl = await _proxy.register(
              key: 'ab_${streamTrack.id}_${requestId}_$i',
              url: stream.url,
              totalBytes: stream.totalBytes!,
              contentType: stream.mimeType ?? 'audio/mp4',
              headers: stream.headers,
            );
            attempts.add((url: proxyUrl, headers: const {}, proxied: true));
          } catch (_) {}
        }
        attempts.add((url: stream.url, headers: stream.headers, proxied: false));

        for (final attempt in attempts) {
          if (requestId != _playbackRequestId || _disposed) return false;
          try {
            await _loadAudioUrl(attempt.url, headers: attempt.headers);
            if (requestId != _playbackRequestId || _disposed) return false;
            await _applyPlaybackSpeed();
            if (resumePosition.inMilliseconds > 500) {
              await _safeSeekPlayer(resumePosition);
            }
            if (shouldPlay) {
              unawaited(_safePlayPlayer());
            }
            return true;
          } on PlayerInterruptedException {
            return false;
          } catch (e) {
            debugPrint(
              'AntiBlur stream attempt failed (${attempt.proxied ? "proxy" : "direct"}): $e',
            );
            if (attempt.proxied) {
              _proxy.cancelActive();
            }
            await _safeStopPlayer();
          }
        }
      }
      return false;
    } catch (e) {
      debugPrint('AntiBlur switchStream error: $e');
      return false;
    }
  }

  /// Toggles "Анти-блюр" (uncensored stream replacement) for the current track.
  Future<void> toggleAntiBlur() async {
    if (_disposed || currentTrack == null) return;
    if (_antiBlurStatus == AntiBlurStatus.searching) return;
    if (_antiBlurStatus == AntiBlurStatus.active) {
      await disableAntiBlur();
    } else {
      await enableAntiBlur();
    }
  }

  /// Searches (or loads from community `unblurred_tracks` cache) an uncensored
  /// audio stream and swaps it while preserving current playback position.
  Future<void> enableAntiBlur() async {
    final original = currentTrack;
    if (original == null || _disposed) return;

    final requestId = ++_playbackRequestId;
    final resumePos = _position;
    final wasPlaying = _isPlaying || _isLoadingAudio;

    _antiBlurConfirmTimer?.cancel();
    _antiBlurStatus = AntiBlurStatus.searching;
    _safeNotify();

    try {
      // 1. Check community cache (`unblurred_tracks`) first for instant swap
      final cached = await _antiBlurService.lookupCachedCandidates(original);
      if (requestId != _playbackRequestId || _disposed) return;

      List<TrackItem> candidates = List<TrackItem>.from(cached);
      _antiBlurLoadedLive = false;

      // 2. If not cached, perform live filtered search in SoundCloud & YT Music
      if (candidates.isEmpty) {
        candidates = await _antiBlurService.searchLiveCandidates(
          original,
          _musicService,
        );
        _antiBlurLoadedLive = true;
        if (requestId != _playbackRequestId || _disposed) return;
      }

      if (candidates.isEmpty) {
        _antiBlurStatus = AntiBlurStatus.off;
        _lastError =
            'Не удалось найти версию без цензуры для «${original.title}»';
        _safeNotify();
        return;
      }

      _antiBlurCandidates = candidates;
      for (int i = 0; i < candidates.length; i++) {
        final cand = candidates[i];
        final ok = await _switchStreamPreservingPosition(
          cand,
          resumePosition: resumePos,
          shouldPlay: wasPlaying,
          requestId: requestId,
        );
        if (requestId != _playbackRequestId || _disposed) return;
        if (ok) {
          _antiBlurCandidateIndex = i;
          _antiBlurActiveCandidate = cand;
          _antiBlurStatus = AntiBlurStatus.active;
          _scheduleAntiBlurConfirm(original, cand);
          _safeNotify();
          return;
        }
      }

      // If cached candidates failed to stream, try live search once
      if (!_antiBlurLoadedLive) {
        final live = await _antiBlurService.searchLiveCandidates(
          original,
          _musicService,
        );
        _antiBlurLoadedLive = true;
        if (requestId != _playbackRequestId || _disposed) return;
        _antiBlurCandidates = live;
        for (int i = 0; i < live.length; i++) {
          final cand = live[i];
          final ok = await _switchStreamPreservingPosition(
            cand,
            resumePosition: resumePos,
            shouldPlay: wasPlaying,
            requestId: requestId,
          );
          if (requestId != _playbackRequestId || _disposed) return;
          if (ok) {
            _antiBlurCandidateIndex = i;
            _antiBlurActiveCandidate = cand;
            _antiBlurStatus = AntiBlurStatus.active;
            _scheduleAntiBlurConfirm(original, cand);
            _safeNotify();
            return;
          }
        }
      }

      _antiBlurStatus = AntiBlurStatus.off;
      _antiBlurActiveCandidate = null;
      _lastError = 'Не удалось запустить версию без цензуры';
      _safeNotify();
    } catch (e) {
      debugPrint('enableAntiBlur error: $e');
      if (requestId == _playbackRequestId && !_disposed) {
        _antiBlurStatus = AntiBlurStatus.off;
        _antiBlurActiveCandidate = null;
        _lastError = 'Ошибка поиска версии без цензуры';
        _safeNotify();
      }
    }
  }

  /// Switches to the next candidate uncensored version and updates community cache
  /// after 18 seconds of uninterrupted playback.
  Future<void> nextAntiBlurVariant() async {
    final original = currentTrack;
    if (original == null || _disposed) return;
    if (_antiBlurStatus == AntiBlurStatus.searching) return;

    final requestId = ++_playbackRequestId;
    final resumePos = _position;
    final wasPlaying = _isPlaying;

    _antiBlurConfirmTimer?.cancel();
    _antiBlurStatus = AntiBlurStatus.searching;
    _safeNotify();

    try {
      // Load live candidates if we haven't yet so user has fresh alternatives
      if (!_antiBlurLoadedLive) {
        final live = await _antiBlurService.searchLiveCandidates(
          original,
          _musicService,
        );
        _antiBlurLoadedLive = true;
        if (requestId != _playbackRequestId || _disposed) return;

        final existingIds = _antiBlurCandidates.map((t) => t.id).toSet();
        for (final item in live) {
          if (existingIds.add(item.id)) {
            _antiBlurCandidates.add(item);
          }
        }
      }

      if (_antiBlurCandidates.length <= 1) {
        _antiBlurStatus = _antiBlurActiveCandidate != null
            ? AntiBlurStatus.active
            : AntiBlurStatus.off;
        _lastError = 'Других подходящих вариантов без цензуры не найдено';
        _safeNotify();
        return;
      }

      final startIdx = (_antiBlurCandidateIndex + 1) % _antiBlurCandidates.length;
      for (int offset = 0; offset < _antiBlurCandidates.length; offset++) {
        final idx = (startIdx + offset) % _antiBlurCandidates.length;
        if (idx == _antiBlurCandidateIndex) continue;
        final cand = _antiBlurCandidates[idx];
        final ok = await _switchStreamPreservingPosition(
          cand,
          resumePosition: resumePos,
          shouldPlay: wasPlaying,
          requestId: requestId,
        );
        if (requestId != _playbackRequestId || _disposed) return;
        if (ok) {
          _antiBlurCandidateIndex = idx;
          _antiBlurActiveCandidate = cand;
          _antiBlurStatus = AntiBlurStatus.active;
          _scheduleAntiBlurConfirm(original, cand);
          _safeNotify();
          return;
        }
      }

      _antiBlurStatus = _antiBlurActiveCandidate != null
          ? AntiBlurStatus.active
          : AntiBlurStatus.off;
      _lastError = 'Не удалось переключиться на другой вариант';
      _safeNotify();
    } catch (e) {
      debugPrint('nextAntiBlurVariant error: $e');
      if (requestId == _playbackRequestId && !_disposed) {
        _antiBlurStatus = _antiBlurActiveCandidate != null
            ? AntiBlurStatus.active
            : AntiBlurStatus.off;
        _lastError = 'Ошибка переключения варианта Анти-блюр';
        _safeNotify();
      }
    }
  }

  /// Disables Anti-Blur and restores the original track stream at the current position.
  Future<void> disableAntiBlur() async {
    final original = currentTrack;
    if (original == null || _disposed) return;

    final requestId = ++_playbackRequestId;
    final resumePos = _position;
    final wasPlaying = _isPlaying;

    _antiBlurConfirmTimer?.cancel();
    _antiBlurConfirmTimer = null;
    _antiBlurStatus = AntiBlurStatus.off;
    _antiBlurActiveCandidate = null;
    _isLoadingAudio = true;
    _safeNotify();

    try {
      if (original.isDownloaded &&
          original.localPath != null &&
          await File(original.localPath!).exists()) {
        _proxy.cancelActive();
        await _safeStopPlayer();
        if (requestId != _playbackRequestId || _disposed) return;
        await _loadLocalAudioFile(
          File(original.localPath!),
          'local_ab_${original.id}_$requestId',
        );
        await _applyPlaybackSpeed();
        if (resumePos.inMilliseconds > 500) {
          await _safeSeekPlayer(resumePos);
        }
        if (wasPlaying) unawaited(_safePlayPlayer());
      } else {
        final ok = await _switchStreamPreservingPosition(
          original,
          resumePosition: resumePos,
          shouldPlay: wasPlaying,
          requestId: requestId,
        );
        if (!ok && requestId == _playbackRequestId && !_disposed) {
          await _startPlaybackForCurrent();
        }
      }
    } catch (e) {
      debugPrint('disableAntiBlur error: $e');
    } finally {
      if (requestId == _playbackRequestId && !_disposed) {
        _isLoadingAudio = false;
        _safeNotify();
      }
    }
  }

  Future<void> togglePlayPause() async {
    if (currentTrack == null || _disposed) return;
    try {
      if (_audioPlayer.playing) {
        await _safePausePlayer();
      } else if (_audioPlayer.processingState == ProcessingState.idle ||
          _audioPlayer.processingState == ProcessingState.completed) {
        await _startPlaybackForCurrent();
      } else {
        await _safePlayPlayer();
      }
    } catch (e) {
      debugPrint('togglePlayPause error: $e');
      _lastError = _formatPlaybackError(currentTrack?.title, e);
      _safeNotify();
    }
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _playOrder.isEmpty || _disposed) return;
    _lastSkipDirection = 1;
    int pos = _playOrder.indexOf(_currentIndex);
    for (int step = 0; step < _playOrder.length; step++) {
      pos = (pos == -1 || pos + 1 >= _playOrder.length) ? 0 : pos + 1;
      final candidateIdx = _playOrder[pos];
      if (!_libraryService.isHidden(_queue[candidateIdx])) {
        _currentIndex = candidateIdx;
        await _startPlaybackForCurrent();
        return;
      }
    }
    await _safePausePlayer();
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty || _playOrder.isEmpty || _disposed) return;
    if (_position.inSeconds > 3) {
      await _safeSeekPlayer(Duration.zero);
      return;
    }
    _lastSkipDirection = -1;
    int pos = _playOrder.indexOf(_currentIndex);
    for (int step = 0; step < _playOrder.length; step++) {
      pos = pos <= 0 ? _playOrder.length - 1 : pos - 1;
      final candidateIdx = _playOrder[pos];
      if (!_libraryService.isHidden(_queue[candidateIdx])) {
        _currentIndex = candidateIdx;
        await _startPlaybackForCurrent();
        return;
      }
    }
    await _safePausePlayer();
  }

  Future<void> seekToFraction(double fraction) async {
    final total = _duration.inMilliseconds;
    if (total <= 0 || _disposed) return;
    final target =
        Duration(milliseconds: (total * fraction.clamp(0.0, 1.0)).round());
    await _safeSeekPlayer(target);
    if (!_applyingRemoteRoom && _roomService?.isHost == true) {
      unawaited(_roomService!.pushHostState(
        track: currentTrack,
        isPlaying: _isPlaying,
        position: target,
        force: true,
      ));
    }
  }

  void _resetListenSession(TrackItem track) {
    _flushListenSession(force: true);
    _listenTrack = track;
    _listenSessionId = QuestService.generateUuidV4();
    _listenedSec = 0;
    _lastReportedSec = 0;
    final dur = track.durationSec > 0 ? track.durationSec : _duration.inSeconds;
    if (dur > 0) {
      unawaited(_questService?.reportListen(
        sessionId: _listenSessionId!,
        track: track,
        durationSec: dur,
        listenedSec: 0,
      ));
    }
  }

  void _startListenTicker() {
    if (_listenTimer != null) return;
    _listenTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isPlaying || _listenTrack == null) return;
      _listenedSec++;
      if (_listenedSec - _lastReportedSec >= 15) {
        _flushListenSession();
      }
    });
  }

  void _flushListenSession({bool force = false}) {
    final track = _listenTrack;
    final sid = _listenSessionId;
    if (track == null || sid == null) return;
    if (!force && _listenedSec <= _lastReportedSec) return;
    _lastReportedSec = _listenedSec;
    final dur = _duration.inSeconds > 0 ? _duration.inSeconds : track.durationSec;
    if (dur > 0) {
      unawaited(_questService?.reportListen(
        sessionId: sid,
        track: track,
        durationSec: dur,
        listenedSec: _listenedSec,
      ));
    }
  }

  Future<void> _applyRemoteRoomState(ListeningRoom room) async {
    final remoteTrack = room.track;
    if (remoteTrack == null || _disposed) return;
    _applyingRemoteRoom = true;
    try {
      if (currentTrack?.id != remoteTrack.id) {
        await playTrack(remoteTrack);
      }
      final targetPos = room.estimatedPosition();
      if ((_position - targetPos).abs().inSeconds > 3) {
        await _safeSeekPlayer(targetPos);
      }
      if (room.isPlaying && !_audioPlayer.playing) {
        unawaited(_safePlayPlayer());
      } else if (!room.isPlaying && _audioPlayer.playing) {
        await _safePausePlayer();
      }
    } catch (e) {
      debugPrint('Apply remote room state error: $e');
    } finally {
      _applyingRemoteRoom = false;
    }
  }

  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    _rebuildPlayOrder();
    _safeNotify();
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

  void cancelBatchDownload() {
    if (!_isBatchDownloading) return;
    _batchCancelRequested = true;
    _safeNotify();
  }

  Future<bool> _downloadSingleTrackCore(TrackItem track) async {
    Future<bool> tryStreams(List<ResolvedStream> streams) async {
      for (final stream in streams) {
        if (_disposed) return false;
        final ext = _musicService.preferredFileExtension(stream);
        final targetFile = await _libraryService.getOfflineTargetFile(
          track.id,
          extension: ext,
        );
        if (targetFile == null) continue;

        final ok = await _musicService.downloadToFile(
          stream,
          targetFile,
          (p) {
            _downloadProgress = p;
            _safeNotify();
          },
        );

        if (ok) {
          await _libraryService.markDownloaded(track, targetFile.path);
          return true;
        }
      }
      return false;
    }

    try {
      final streams = await _musicService.resolveDownloadableStreams(track);
      if (streams.isNotEmpty && await tryStreams(streams)) {
        return true;
      }

      // Secondary cross-source fallback if all primary streams failed during download.
      if (_disposed) return false;
      final cleanTitle = track.title
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
          .trim();
      final query =
          '${track.artist} ${cleanTitle.isNotEmpty ? cleanTitle : track.title}';
      final altList = track.isSoundCloud
          ? await _musicService.searchYouTubeMusic(query)
          : await _musicService.searchSoundCloud(query);
      for (final alt in altList.take(2)) {
        if (_disposed) return false;
        final altStreams = await _musicService.resolveDownloadableStreams(alt);
        if (altStreams.isNotEmpty && await tryStreams(altStreams)) {
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('Download track error (${track.title}): $e');
      return false;
    }
  }

  Future<bool> downloadTrack(TrackItem track) async {
    _libraryService.hydrateTrack(track);
    if (track.isDownloaded) return true;
    if (_isDownloading || _isBatchDownloading) return false;

    _isDownloading = true;
    _downloadingTrackId = track.id;
    _downloadProgress = 0.0;
    _safeNotify();

    try {
      return await _downloadSingleTrackCore(track);
    } finally {
      _isDownloading = false;
      _downloadingTrackId = null;
      _downloadProgress = 0.0;
      _safeNotify();
    }
  }

  Future<BatchDownloadResult?> downloadTracks(
    List<TrackItem> tracks, {
    String? batchId,
  }) async {
    if (_isBatchDownloading || _isDownloading) return null;

    final pending = <TrackItem>[];
    int skipped = 0;
    for (final t in tracks) {
      _libraryService.hydrateTrack(t);
      if (t.isDownloaded) {
        skipped++;
      } else {
        pending.add(t);
      }
    }

    if (pending.isEmpty) {
      return BatchDownloadResult(
        downloaded: 0,
        skipped: skipped,
        failed: 0,
        cancelled: false,
      );
    }

    _isBatchDownloading = true;
    _batchCancelRequested = false;
    _batchDownloadId = batchId;
    _batchDownloadTotal = pending.length;
    _batchDownloadCompleted = 0;
    _isDownloading = true;
    _safeNotify();

    int downloaded = 0;
    int failed = 0;
    bool cancelled = false;

    try {
      for (final track in pending) {
        if (_batchCancelRequested || _disposed) {
          cancelled = true;
          break;
        }
        _downloadingTrackId = track.id;
        _batchCurrentTrackTitle = track.title;
        _downloadProgress = 0.0;
        _safeNotify();

        final ok = await _downloadSingleTrackCore(track);
        if (ok) {
          downloaded++;
        } else {
          failed++;
        }
        _batchDownloadCompleted++;
        _downloadProgress = 0.0;
        _safeNotify();
      }
    } finally {
      _isBatchDownloading = false;
      _batchCancelRequested = false;
      _batchDownloadId = null;
      _batchDownloadTotal = 0;
      _batchDownloadCompleted = 0;
      _batchCurrentTrackTitle = null;
      _isDownloading = false;
      _downloadingTrackId = null;
      _downloadProgress = 0.0;
      _safeNotify();
    }

    return BatchDownloadResult(
      downloaded: downloaded,
      skipped: skipped,
      failed: failed,
      cancelled: cancelled,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    AppSettingsService.instance.removeListener(_onAppSettingsChanged);
    if (_volumeSaveTimer?.isActive ?? false) {
      _volumeSaveTimer?.cancel();
      unawaited(_persistVolume(_volume));
    }
    _antiBlurConfirmTimer?.cancel();
    _listenTimer?.cancel();
    _flushListenSession(force: true);
    _sleepTimer?.cancel();
    _setWakeLocks(false);
    _interruptionSub?.cancel();
    _noisySub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _eventSub?.cancel();
    _sessionSub?.cancel();
    _audioPlayer.dispose();
    _proxy.dispose();
    super.dispose();
  }
}
