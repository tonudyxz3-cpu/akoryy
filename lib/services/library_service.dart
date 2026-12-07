import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/track.dart';

class LibraryService extends ChangeNotifier {
  static const String likedPlaylistId = 'liked';

  final List<Playlist> _playlists = [
    Playlist(id: likedPlaylistId, name: 'Понравившиеся', isSystem: true),
  ];
  final List<TrackItem> _recentTracks = [];
  final List<ArtistProfile> _likedArtists = [];
  final List<String> _searchHistory = [];
  final Map<String, String> _offlinePaths = {};

  bool _initialized = false;
  Directory? _offlineDir;
  File? _libraryFile;

  List<Playlist> get playlists => List.unmodifiable(_playlists);
  List<TrackItem> get recentTracks => List.unmodifiable(_recentTracks);
  List<ArtistProfile> get likedArtists => List.unmodifiable(_likedArtists);
  List<String> get searchHistory => List.unmodifiable(_searchHistory);

  Playlist get likedPlaylist => _playlists.firstWhere(
        (p) => p.id == likedPlaylistId,
        orElse: () => _playlists.first,
      );

  List<TrackItem> get offlineTracks {
    final seen = <String>{};
    final result = <TrackItem>[];
    for (final t in [...likedPlaylist.tracks, ..._recentTracks]) {
      if (t.isDownloaded && seen.add(t.id)) {
        result.add(t);
      }
    }
    for (final p in _playlists) {
      for (final t in p.tracks) {
        if (t.isDownloaded && seen.add(t.id)) {
          result.add(t);
        }
      }
    }
    return result;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final dir = await getApplicationDocumentsDirectory();
      _offlineDir = Directory('${dir.path}/akoryy_offline');
      if (!await _offlineDir!.exists()) {
        await _offlineDir!.create(recursive: true);
      }

      await for (final entity in _offlineDir!.list()) {
        if (entity is File && entity.path.endsWith('.m4a')) {
          final name = entity.uri.pathSegments.last;
          final id = name.substring(0, name.length - 4);
          _offlinePaths[id] = entity.path;
        }
      }

      _libraryFile = File('${dir.path}/akoryy_library.json');
      if (await _libraryFile!.exists()) {
        final raw = await _libraryFile!.readAsString();
        final data = jsonDecode(raw) as Map<String, dynamic>;

        final loadedPlaylists = ((data['playlists'] as List?) ?? [])
            .map((e) => Playlist.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

        if (loadedPlaylists.isNotEmpty) {
          _playlists
            ..clear()
            ..addAll(loadedPlaylists);
        }
        if (!_playlists.any((p) => p.id == likedPlaylistId)) {
          _playlists.insert(
            0,
            Playlist(id: likedPlaylistId, name: 'Понравившиеся', isSystem: true),
          );
        }

        final loadedRecent = ((data['recent'] as List?) ?? [])
            .map((e) => TrackItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        _recentTracks
          ..clear()
          ..addAll(loadedRecent);

        final loadedArtists = ((data['likedArtists'] as List?) ?? [])
            .map((e) =>
                ArtistProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        _likedArtists
          ..clear()
          ..addAll(loadedArtists);

        final loadedHistory = ((data['searchHistory'] as List?) ?? [])
            .map((e) => e.toString())
            .toList();
        _searchHistory
          ..clear()
          ..addAll(loadedHistory);

        for (final p in _playlists) {
          for (final t in p.tracks) {
            _syncTrackFlags(t);
          }
        }
        for (final t in _recentTracks) {
          _syncTrackFlags(t);
        }
      }
    } catch (e) {
      debugPrint('Library init error: $e');
    }
    notifyListeners();
  }

  void _syncTrackFlags(TrackItem track) {
    track.isLiked = likedPlaylist.tracks.any((t) => t.id == track.id);
    final local = _offlinePaths[track.id];
    if (local != null) {
      track.isDownloaded = true;
      track.localPath = local;
    } else {
      track.isDownloaded = false;
      track.localPath = null;
    }
  }

  void hydrateTrack(TrackItem track) {
    _syncTrackFlags(track);
  }

  bool isLiked(String trackId) =>
      likedPlaylist.tracks.any((t) => t.id == trackId);

  bool isArtistLiked(String artistId) =>
      _likedArtists.any((a) => a.id == artistId);

  Future<void> toggleArtistLike(ArtistProfile artist) async {
    final idx = _likedArtists.indexWhere((a) => a.id == artist.id);
    if (idx != -1) {
      _likedArtists.removeAt(idx);
    } else {
      _likedArtists.insert(0, artist);
    }
    notifyListeners();
    await _save();
  }

  Future<void> addSearchQuery(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _searchHistory.remove(clean);
    _searchHistory.insert(0, clean);
    if (_searchHistory.length > 15) {
      _searchHistory.removeRange(15, _searchHistory.length);
    }
    notifyListeners();
    await _save();
  }

  Future<void> removeSearchQuery(String query) async {
    _searchHistory.remove(query);
    notifyListeners();
    await _save();
  }

  Future<void> toggleLike(TrackItem track) async {
    final liked = likedPlaylist.tracks;
    final idx = liked.indexWhere((t) => t.id == track.id);
    if (idx != -1) {
      liked.removeAt(idx);
      track.isLiked = false;
    } else {
      track.isLiked = true;
      liked.insert(0, track);
    }
    for (final t in _recentTracks) {
      if (t.id == track.id) t.isLiked = track.isLiked;
    }
    for (final p in _playlists) {
      for (final t in p.tracks) {
        if (t.id == track.id) t.isLiked = track.isLiked;
      }
    }
    notifyListeners();
    await _save();
  }

  Future<void> addToRecent(TrackItem track) async {
    _syncTrackFlags(track);
    _recentTracks.removeWhere((t) => t.id == track.id);
    _recentTracks.insert(0, track);
    if (_recentTracks.length > 20) {
      _recentTracks.removeRange(20, _recentTracks.length);
    }
    notifyListeners();
    await _save();
  }

  Future<Playlist> createPlaylist(String name) async {
    final clean = name.trim();
    final playlist = Playlist(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: clean.isEmpty ? 'Новый плейлист' : clean,
    );
    _playlists.add(playlist);
    notifyListeners();
    await _save();
    return playlist;
  }

  Future<void> deletePlaylist(String playlistId) async {
    if (playlistId == likedPlaylistId) return;
    _playlists.removeWhere((p) => p.id == playlistId);
    notifyListeners();
    await _save();
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    if (playlistId == likedPlaylistId) return;
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx != -1) {
      _playlists[idx].name = clean;
      notifyListeners();
      await _save();
    }
  }

  Future<bool> addTrackToPlaylist(String playlistId, TrackItem track) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return false;
    final pl = _playlists[idx];
    if (pl.tracks.any((t) => t.id == track.id)) return false;
    _syncTrackFlags(track);
    pl.tracks.insert(0, track);
    if (playlistId == likedPlaylistId) {
      track.isLiked = true;
    }
    notifyListeners();
    await _save();
    return true;
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    _playlists[idx].tracks.removeWhere((t) => t.id == trackId);
    if (playlistId == likedPlaylistId) {
      for (final t in _recentTracks) {
        if (t.id == trackId) t.isLiked = false;
      }
      for (final p in _playlists) {
        for (final t in p.tracks) {
          if (t.id == trackId) t.isLiked = false;
        }
      }
    }
    notifyListeners();
    await _save();
  }

  Future<File?> getOfflineTargetFile(String trackId) async {
    if (_offlineDir == null) await init();
    if (_offlineDir == null) return null;
    return File('${_offlineDir!.path}/$trackId.m4a');
  }

  Future<void> markDownloaded(TrackItem track, String path) async {
    _offlinePaths[track.id] = path;
    track.isDownloaded = true;
    track.localPath = path;
    for (final p in _playlists) {
      for (final t in p.tracks) {
        if (t.id == track.id) {
          t.isDownloaded = true;
          t.localPath = path;
        }
      }
    }
    for (final t in _recentTracks) {
      if (t.id == track.id) {
        t.isDownloaded = true;
        t.localPath = path;
      }
    }
    notifyListeners();
    await _save();
  }

  Future<void> removeOfflineTrack(TrackItem track) async {
    final path = _offlinePaths.remove(track.id) ?? track.localPath;
    if (path != null) {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    }
    track.isDownloaded = false;
    track.localPath = null;
    for (final p in _playlists) {
      for (final t in p.tracks) {
        if (t.id == track.id) {
          t.isDownloaded = false;
          t.localPath = null;
        }
      }
    }
    for (final t in _recentTracks) {
      if (t.id == track.id) {
        t.isDownloaded = false;
        t.localPath = null;
      }
    }
    notifyListeners();
    await _save();
  }

  Future<Playlist> importPlaylist({
    required String name,
    required List<TrackItem> tracks,
  }) async {
    final clean = name.trim();
    for (final t in tracks) {
      _syncTrackFlags(t);
    }
    final playlist = Playlist(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: clean.isEmpty ? 'Импортированный плейлист' : clean,
      tracks: List.of(tracks),
    );
    _playlists.add(playlist);
    notifyListeners();
    await _save();
    return playlist;
  }

  String exportPlaylistAsText(String title, List<TrackItem> tracks) {
    return tracks.map((t) => '${t.artist} - ${t.title}').join('\n');
  }

  String exportPlaylistAsJson(String title, List<TrackItem> tracks) {
    return jsonEncode({
      'akoryy_playlist': 1,
      'name': title,
      'tracks': tracks.map((t) => t.toJson()).toList(),
    });
  }

  Playlist? tryParseAkoryyPlaylistJson(String raw) {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is Map<String, dynamic> &&
          decoded.containsKey('akoryy_playlist')) {
        final name = (decoded['name'] as String?) ?? 'Импорт akoryy';
        final tracks = ((decoded['tracks'] as List?) ?? [])
            .map((e) => TrackItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        return Playlist(
          id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          tracks: tracks,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> _save() async {
    if (_libraryFile == null) return;
    try {
      final payload = jsonEncode({
        'playlists': _playlists.map((p) => p.toJson()).toList(),
        'recent': _recentTracks.map((t) => t.toJson()).toList(),
        'likedArtists': _likedArtists.map((a) => a.toJson()).toList(),
        'searchHistory': _searchHistory,
      });
      await _libraryFile!.writeAsString(payload);
    } catch (e) {
      debugPrint('Library save error: $e');
    }
  }
}
