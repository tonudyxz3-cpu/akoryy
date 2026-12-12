import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env.dart';
import '../models/track.dart';

class BlacklistedArtist {
  final String key;
  final String name;

  const BlacklistedArtist({required this.key, required this.name});

  Map<String, dynamic> toJson() => {'key': key, 'name': name};

  factory BlacklistedArtist.fromJson(Map<String, dynamic> j) =>
      BlacklistedArtist(
        key: (j['key'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
      );
}

class BlacklistedTrack {
  final String id;
  final String signature;
  final String title;
  final String artist;
  final String? artworkUrl;

  const BlacklistedTrack({
    required this.id,
    required this.signature,
    required this.title,
    required this.artist,
    this.artworkUrl,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'signature': signature,
        'title': title,
        'artist': artist,
        'artworkUrl': artworkUrl,
      };

  factory BlacklistedTrack.fromJson(Map<String, dynamic> j) =>
      BlacklistedTrack(
        id: (j['id'] as String?) ?? '',
        signature: (j['signature'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        artist: (j['artist'] as String?) ?? '',
        artworkUrl: j['artworkUrl'] as String?,
      );
}

class LibraryService extends ChangeNotifier {
  static const String likedPlaylistId = 'liked';
  static const String _legacyOwnerUid = 'd3b20000-57de-40a6-8e0e-e02781cab83a';

  final List<Playlist> _playlists = [
    Playlist(id: likedPlaylistId, name: 'Понравившиеся', isSystem: true),
  ];
  final List<TrackItem> _recentTracks = [];
  final List<TrackItem> _downloadedTracks = [];
  final List<ArtistProfile> _likedArtists = [];
  final List<String> _searchHistory = [];
  final Map<String, String> _offlinePaths = {};
  final Set<String> _dislikedTrackIds = {};
  final Set<String> _dislikedTrackSignatures = {};
  final Set<String> _dislikedArtists = {};
  final List<BlacklistedArtist> _blacklistedArtists = [];
  final List<BlacklistedTrack> _blacklistedTracks = [];

  bool _initialized = false;
  String? _currentUserId;
  Directory? _docsDir;
  Directory? _offlineDir;
  File? _libraryFile;
  Timer? _cloudSyncTimer;
  bool _isSyncingCloud = false;

  bool get isSyncingCloud => _isSyncingCloud;

  SupabaseClient? get _supabase {
    if (!Env.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  List<Playlist> get playlists => List.unmodifiable(_playlists);
  int get userPlaylistCount => _playlists.where((p) => !p.isSystem).length;
  List<TrackItem> get recentTracks => List.unmodifiable(_recentTracks);
  List<ArtistProfile> get likedArtists => List.unmodifiable(_likedArtists);
  List<String> get searchHistory => List.unmodifiable(_searchHistory);
  Set<String> get dislikedArtists => Set.unmodifiable(_dislikedArtists);
  Set<String> get dislikedTrackSignatures =>
      Set.unmodifiable(_dislikedTrackSignatures);
  List<BlacklistedArtist> get blacklistedArtists =>
      List.unmodifiable(_blacklistedArtists);
  List<BlacklistedTrack> get blacklistedTracks =>
      List.unmodifiable(_blacklistedTracks);
  int get blacklistCount =>
      _blacklistedArtists.length + _blacklistedTracks.length;

  static String _normToken(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'[^a-zа-яё0-9]+'), '')
      .trim();

  static String trackSignature(TrackItem t) =>
      '${_normToken(t.artist)}::${_normToken(t.title)}';

  static List<String> _splitArtists(String raw) {
    return raw
        .split(RegExp(
          r'\s*(?:,|&|\bfeat\.?\b|\bft\.?\b|\bwith\b|\bw/\b|\bx\b|×)\s*',
          caseSensitive: false,
        ))
        .map(_normToken)
        .where((s) => s.length >= 2)
        .toList();
  }

  bool isTrackDisliked(TrackItem track) {
    if (_dislikedTrackIds.contains(track.id)) return true;
    final sig = trackSignature(track);
    return sig.length > 3 && _dislikedTrackSignatures.contains(sig);
  }

  bool isArtistDisliked(String artistName) {
    if (_dislikedArtists.isEmpty) return false;
    final normFull = _normToken(artistName);
    if (normFull.isNotEmpty && _dislikedArtists.contains(normFull)) return true;
    for (final part in _splitArtists(artistName)) {
      if (_dislikedArtists.contains(part)) return true;
    }
    return false;
  }

  bool isHidden(TrackItem track) =>
      isTrackDisliked(track) || isArtistDisliked(track.artist);

  Future<void> dislikeTrack(TrackItem track) async {
    _dislikedTrackIds.add(track.id);
    final sig = trackSignature(track);
    if (sig.length > 3) _dislikedTrackSignatures.add(sig);
    if (!_blacklistedTracks.any((b) => b.signature == sig || b.id == track.id)) {
      _blacklistedTracks.insert(
        0,
        BlacklistedTrack(
          id: track.id,
          signature: sig,
          title: track.title,
          artist: track.artist,
          artworkUrl: track.artworkUrl,
        ),
      );
    }
    for (final pl in _playlists) {
      pl.tracks.removeWhere((t) => t.id == track.id || trackSignature(t) == sig);
    }
    _recentTracks.removeWhere((t) => t.id == track.id || trackSignature(t) == sig);
    track.isLiked = false;
    notifyListeners();
    await _save();
  }

  Future<void> dislikeArtist(String artistName) async {
    final normFull = _normToken(artistName);
    if (normFull.length >= 2) _dislikedArtists.add(normFull);
    final parts = _splitArtists(artistName);
    for (final part in parts) {
      _dislikedArtists.add(part);
    }
    final key = normFull.isNotEmpty ? normFull : (parts.isNotEmpty ? parts.first : '');
    if (key.isNotEmpty && !_blacklistedArtists.any((a) => a.key == key)) {
      _blacklistedArtists.insert(
        0,
        BlacklistedArtist(key: key, name: artistName.trim()),
      );
    }
    _likedArtists.removeWhere((a) => isArtistDisliked(a.name));
    _recentTracks.removeWhere((t) => isArtistDisliked(t.artist));
    for (final pl in _playlists) {
      pl.tracks.removeWhere((t) => isArtistDisliked(t.artist));
    }
    notifyListeners();
    await _save();
  }

  Future<void> undislikeArtist(String artistNameOrKey) async {
    final normFull = _normToken(artistNameOrKey);
    _dislikedArtists.remove(normFull);
    for (final part in _splitArtists(artistNameOrKey)) {
      _dislikedArtists.remove(part);
    }
    _blacklistedArtists.removeWhere(
      (a) => a.key == normFull || _normToken(a.name) == normFull,
    );
    notifyListeners();
    await _save();
  }

  Future<void> undislikeTrack(BlacklistedTrack item) async {
    _dislikedTrackIds.remove(item.id);
    _dislikedTrackSignatures.remove(item.signature);
    _blacklistedTracks.removeWhere(
      (b) => b.signature == item.signature || b.id == item.id,
    );
    notifyListeners();
    await _save();
  }

  Future<void> clearAllDislikes() async {
    _dislikedTrackIds.clear();
    _dislikedTrackSignatures.clear();
    _dislikedArtists.clear();
    _blacklistedArtists.clear();
    _blacklistedTracks.clear();
    notifyListeners();
    await _save();
  }

  Playlist get likedPlaylist => _playlists.firstWhere(
        (p) => p.id == likedPlaylistId,
        orElse: () => _playlists.first,
      );

  List<TrackItem> get offlineTracks {
    final seen = <String>{};
    final result = <TrackItem>[];
    for (final t in [..._downloadedTracks, ...likedPlaylist.tracks, ..._recentTracks]) {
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

  String? _lookupOfflinePath(String trackId) {
    final direct = _offlinePaths[trackId];
    if (direct != null) {
      if (File(direct).existsSync()) return direct;
      _offlinePaths.remove(trackId);
    }
    final safe = _sanitizeTrackIdForFile(trackId);
    if (safe != null) {
      final bySafe = _offlinePaths[safe];
      if (bySafe != null) {
        if (File(bySafe).existsSync()) return bySafe;
        _offlinePaths.remove(safe);
      }
    }
    return null;
  }

  bool isDownloaded(String trackId) => _lookupOfflinePath(trackId) != null;

  Future<void> init({String? userId}) async {
    if (_initialized) return;
    _initialized = true;
    try {
      _docsDir = await getApplicationDocumentsDirectory();
      _offlineDir = Directory('${_docsDir!.path}/akoryy_offline');
      if (!await _offlineDir!.exists()) {
        await _offlineDir!.create(recursive: true);
      }
      await for (final entity in _offlineDir!.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          final dot = name.lastIndexOf('.');
          if (dot > 0) {
            final ext = name.substring(dot + 1).toLowerCase();
            if (ext == 'm4a' ||
                ext == 'mp3' ||
                ext == 'aac' ||
                ext == 'ogg' ||
                ext == 'webm') {
              final id = name.substring(0, dot);
              _offlinePaths[id] = entity.path;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Library init error: $e');
    }
    await switchUser(userId, force: true);
  }

  /// Switches the active user scope so every account has its own isolated
  /// playlists, likes, recent tracks, search history, and blacklist.
  Future<void> switchUser(String? userId, {bool force = false}) async {
    if (!force && _currentUserId == userId && _libraryFile != null) return;
    _currentUserId = userId;
    _playlists
      ..clear()
      ..add(Playlist(id: likedPlaylistId, name: 'Понравившиеся', isSystem: true));
    _recentTracks.clear();
    _downloadedTracks.clear();
    _likedArtists.clear();
    _searchHistory.clear();
    _dislikedTrackIds.clear();
    _dislikedTrackSignatures.clear();
    _dislikedArtists.clear();
    _blacklistedArtists.clear();
    _blacklistedTracks.clear();

    try {
      _docsDir ??= await getApplicationDocumentsDirectory();
      final scope = (userId != null && userId.isNotEmpty) ? userId : 'guest';
      _libraryFile = File('${_docsDir!.path}/akoryy_library_$scope.json');

      // One-time migration of legacy device library to the original owner account
      if (!await _libraryFile!.exists() && userId == _legacyOwnerUid) {
        final legacy = File('${_docsDir!.path}/akoryy_library.json');
        if (await legacy.exists()) {
          await legacy.copy(_libraryFile!.path);
        }
      }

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
        _recentTracks.addAll(loadedRecent);

        final loadedDownloaded = ((data['downloadedTracks'] as List?) ?? [])
            .map((e) => TrackItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        for (final t in loadedDownloaded) {
          _syncTrackFlags(t);
          if (t.isDownloaded) {
            _downloadedTracks.add(t);
          }
        }

        final loadedArtists = ((data['likedArtists'] as List?) ?? [])
            .map((e) =>
                ArtistProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        _likedArtists.addAll(loadedArtists);

        final loadedHistory = ((data['searchHistory'] as List?) ?? [])
            .map((e) => e.toString())
            .toList();
        _searchHistory.addAll(loadedHistory);

        _dislikedTrackIds.addAll(((data['dislikedTrackIds'] as List?) ?? [])
            .map((e) => e.toString()));
        _dislikedTrackSignatures.addAll(
            ((data['dislikedTrackSignatures'] as List?) ?? [])
                .map((e) => e.toString()));
        _dislikedArtists.addAll(((data['dislikedArtists'] as List?) ?? [])
            .map((e) => e.toString()));

        _blacklistedArtists.addAll(
          ((data['blacklistedArtists'] as List?) ?? []).map(
            (e) => BlacklistedArtist.fromJson(Map<String, dynamic>.from(e as Map)),
          ),
        );
        _blacklistedTracks.addAll(
          ((data['blacklistedTracks'] as List?) ?? []).map(
            (e) => BlacklistedTrack.fromJson(Map<String, dynamic>.from(e as Map)),
          ),
        );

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
      debugPrint('Library switchUser error: $e');
    }
    notifyListeners();
    if (userId != null && userId.isNotEmpty) {
      unawaited(_pullAndMergeFromCloud(userId));
    }
  }

  /// Manually triggers a cloud sync for the currently signed-in account.
  Future<void> syncNow() async {
    final uid = _currentUserId;
    if (uid == null || uid.isEmpty) return;
    await _pullAndMergeFromCloud(uid);
  }

  Map<String, dynamic> _buildPayload({required bool forCloud}) {
    Map<String, dynamic> trackJson(TrackItem t) {
      final m = t.toJson();
      if (forCloud) {
        m['isDownloaded'] = false;
        m['localPath'] = null;
      }
      return m;
    }

    return {
      'playlists': _playlists
          .map((p) => {
                'id': p.id,
                'name': p.name,
                'isSystem': p.isSystem,
                'tracks': p.tracks.map(trackJson).toList(),
              })
          .toList(),
      'recent': _recentTracks.take(100).map(trackJson).toList(),
      if (!forCloud)
        'downloadedTracks': _downloadedTracks.map(trackJson).toList(),
      'likedArtists': _likedArtists.map((a) => a.toJson()).toList(),
      'searchHistory': _searchHistory,
      'dislikedTrackIds': _dislikedTrackIds.toList(),
      'dislikedTrackSignatures': _dislikedTrackSignatures.toList(),
      'dislikedArtists': _dislikedArtists.toList(),
      'blacklistedArtists':
          _blacklistedArtists.map((a) => a.toJson()).toList(),
      'blacklistedTracks': _blacklistedTracks.map((t) => t.toJson()).toList(),
    };
  }

  bool get _hasAnyLibraryData =>
      likedPlaylist.tracks.isNotEmpty ||
      _playlists.any((p) => !p.isSystem) ||
      _recentTracks.isNotEmpty ||
      _likedArtists.isNotEmpty ||
      _blacklistedArtists.isNotEmpty ||
      _blacklistedTracks.isNotEmpty;

  Future<void> _pullAndMergeFromCloud(String userId) async {
    final client = _supabase;
    if (client == null) return;
    if (client.auth.currentUser?.id != userId) return;

    _isSyncingCloud = true;
    notifyListeners();
    try {
      final row = await client
          .from('user_libraries')
          .select('data, updated_at')
          .eq('user_id', userId)
          .maybeSingle();

      if (_currentUserId != userId) return;

      bool shouldPushAfterMerge = false;

      if (row != null && row['data'] is Map) {
        final cloudData = Map<String, dynamic>.from(row['data'] as Map);
        if (cloudData.isNotEmpty) {
          final mergedChanged = _mergeCloudData(cloudData);
          if (mergedChanged) {
            await _saveLocalOnly();
          }
          // If local had extra tracks/playlists not in cloud, push merged state back
          final cloudPlCount = (cloudData['playlists'] as List?)?.length ?? 0;
          final cloudLikedCount = ((cloudData['playlists'] as List?)
                      ?.whereType<Map>()
                      .where((p) => p['id'] == likedPlaylistId)
                      .firstOrNull?['tracks'] as List?)
                  ?.length ??
              0;
          if (_playlists.length > cloudPlCount ||
              likedPlaylist.tracks.length > cloudLikedCount) {
            shouldPushAfterMerge = true;
          }
        } else if (_hasAnyLibraryData) {
          shouldPushAfterMerge = true;
        }
      } else if (_hasAnyLibraryData) {
        // First time syncing this account to cloud: upload local library
        shouldPushAfterMerge = true;
      }

      if (shouldPushAfterMerge && _currentUserId == userId) {
        await _pushToCloud(userId);
      }
    } catch (e) {
      debugPrint('Library cloud pull error: $e');
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  bool _mergeCloudData(Map<String, dynamic> data) {
    bool changed = false;

    // 1. Merge playlists & liked tracks
    final cloudPlaylists = ((data['playlists'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Playlist.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    for (final cPl in cloudPlaylists) {
      final existingIdx = _playlists.indexWhere((p) => p.id == cPl.id);
      if (existingIdx == -1) {
        for (final t in cPl.tracks) {
          _syncTrackFlags(t);
        }
        _playlists.add(cPl);
        changed = true;
      } else {
        final localPl = _playlists[existingIdx];
        final existingIds = localPl.tracks.map((t) => t.id).toSet();
        for (final t in cPl.tracks) {
          if (existingIds.add(t.id)) {
            _syncTrackFlags(t);
            localPl.tracks.add(t);
            changed = true;
          }
        }
      }
    }

    // 2. Merge recent tracks
    final cloudRecent = ((data['recent'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => TrackItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final recentIds = _recentTracks.map((t) => t.id).toSet();
    for (final t in cloudRecent) {
      if (recentIds.add(t.id)) {
        _syncTrackFlags(t);
        _recentTracks.add(t);
        changed = true;
      }
    }
    if (_recentTracks.length > 100) {
      _recentTracks.removeRange(100, _recentTracks.length);
    }

    // 3. Merge liked artists
    final cloudArtists = ((data['likedArtists'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => ArtistProfile.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final artistIds = _likedArtists.map((a) => a.id).toSet();
    for (final a in cloudArtists) {
      if (artistIds.add(a.id)) {
        _likedArtists.add(a);
        changed = true;
      }
    }

    // 4. Merge search history
    for (final q in ((data['searchHistory'] as List?) ?? const [])) {
      final s = q.toString();
      if (s.isNotEmpty && !_searchHistory.contains(s)) {
        _searchHistory.add(s);
        changed = true;
      }
    }
    if (_searchHistory.length > 15) {
      _searchHistory.removeRange(15, _searchHistory.length);
    }

    // 5. Merge blacklist
    for (final id in ((data['dislikedTrackIds'] as List?) ?? const [])) {
      if (_dislikedTrackIds.add(id.toString())) changed = true;
    }
    for (final sig in ((data['dislikedTrackSignatures'] as List?) ?? const [])) {
      if (_dislikedTrackSignatures.add(sig.toString())) changed = true;
    }
    for (final a in ((data['dislikedArtists'] as List?) ?? const [])) {
      if (_dislikedArtists.add(a.toString())) changed = true;
    }
    for (final raw in ((data['blacklistedArtists'] as List?) ?? const [])) {
      if (raw is Map) {
        final item = BlacklistedArtist.fromJson(Map<String, dynamic>.from(raw));
        if (!_blacklistedArtists.any((b) => b.key == item.key)) {
          _blacklistedArtists.add(item);
          changed = true;
        }
      }
    }
    for (final raw in ((data['blacklistedTracks'] as List?) ?? const [])) {
      if (raw is Map) {
        final item = BlacklistedTrack.fromJson(Map<String, dynamic>.from(raw));
        if (!_blacklistedTracks.any((b) => b.id == item.id)) {
          _blacklistedTracks.add(item);
          changed = true;
        }
      }
    }

    // Refresh liked/offline flags across all tracks
    for (final p in _playlists) {
      for (final t in p.tracks) {
        _syncTrackFlags(t);
      }
    }
    for (final t in _recentTracks) {
      _syncTrackFlags(t);
    }
    return changed;
  }

  void _scheduleCloudPush() {
    final uid = _currentUserId;
    if (uid == null || uid.isEmpty) return;
    _cloudSyncTimer?.cancel();
    _cloudSyncTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_pushToCloud(uid));
    });
  }

  Future<void> _pushToCloud(String userId) async {
    final client = _supabase;
    if (client == null) return;
    if (client.auth.currentUser?.id != userId) return;
    try {
      await client.from('user_libraries').upsert({
        'user_id': userId,
        'data': _buildPayload(forCloud: true),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Library cloud push error: $e');
    }
  }

  void _syncTrackFlags(TrackItem track) {
    track.isLiked = likedPlaylist.tracks.any((t) => t.id == track.id);
    final local = _lookupOfflinePath(track.id);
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
    var clean = query.trim();
    if (clean.isEmpty) return;
    if (clean.length > 200) clean = clean.substring(0, 200);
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

  static String _sanitizePlaylistName(String name, String fallback) {
    final clean = name.trim();
    if (clean.isEmpty) return fallback;
    return clean.length > 100 ? clean.substring(0, 100) : clean;
  }

  static String? _sanitizeTrackIdForFile(String trackId) {
    final safe = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (safe.isEmpty || safe == '.' || safe == '..') return null;
    return safe.length > 128 ? safe.substring(0, 128) : safe;
  }

  bool _isInsideOfflineDir(File file) {
    if (_offlineDir == null) return false;
    final dirPath = _offlineDir!.absolute.uri.normalizePath().path;
    final filePath = file.absolute.uri.normalizePath().path;
    return filePath.startsWith(dirPath);
  }

  Future<Playlist> createPlaylist(String name) async {
    final playlist = Playlist(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: _sanitizePlaylistName(name, 'Новый плейлист'),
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
      _playlists[idx].name = _sanitizePlaylistName(clean, _playlists[idx].name);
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

  Future<File?> getOfflineTargetFile(
    String trackId, {
    String extension = 'm4a',
  }) async {
    if (_offlineDir == null) await init();
    if (_offlineDir == null) return null;
    final safeId = _sanitizeTrackIdForFile(trackId);
    if (safeId == null) return null;
    final cleanExt = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final ext = cleanExt.isEmpty ? 'm4a' : cleanExt;
    final target = File('${_offlineDir!.path}/$safeId.$ext');
    if (!_isInsideOfflineDir(target)) return null;
    return target;
  }

  Future<void> markDownloaded(TrackItem track, String path) async {
    _offlinePaths[track.id] = path;
    final safeId = _sanitizeTrackIdForFile(track.id);
    if (safeId != null) {
      _offlinePaths[safeId] = path;
    }
    track.isDownloaded = true;
    track.localPath = path;
    _downloadedTracks.removeWhere((t) => t.id == track.id);
    _downloadedTracks.insert(0, track);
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
    await _saveLocalOnly();
  }

  Future<void> removeOfflineTrack(TrackItem track) async {
    final safeId = _sanitizeTrackIdForFile(track.id);
    final path = _offlinePaths.remove(track.id) ??
        (safeId != null ? _offlinePaths.remove(safeId) : null) ??
        track.localPath;
    if (safeId != null) {
      _offlinePaths.remove(safeId);
    }
    if (path != null) {
      final f = File(path);
      if (_isInsideOfflineDir(f) && await f.exists()) {
        await f.delete();
      }
    }
    _downloadedTracks.removeWhere((t) => t.id == track.id);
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
    await _saveLocalOnly();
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
    final trimmed = raw.trim();
    // Защита от переполнения памяти при импорте слишком больших JSON
    if (trimmed.isEmpty || trimmed.length > 512 * 1024) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic> &&
          decoded.containsKey('akoryy_playlist')) {
        final rawName = (decoded['name'] as String?) ?? 'Импорт akoryy';
        final name = _sanitizePlaylistName(rawName, 'Импорт akoryy');
        final rawTracks = (decoded['tracks'] as List?) ?? [];
        final tracks = rawTracks
            .take(500)
            .whereType<Map>()
            .map((e) {
              final item = TrackItem.fromJson(Map<String, dynamic>.from(e));
              // Никогда не доверяем локальным путям из внешнего JSON
              item.isDownloaded = false;
              item.localPath = null;
              return item;
            })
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

  Future<void> _saveLocalOnly() async {
    if (_libraryFile == null) return;
    try {
      final payload = jsonEncode(_buildPayload(forCloud: false));
      await _libraryFile!.writeAsString(payload);
    } catch (e) {
      debugPrint('Library save error: $e');
    }
  }

  Future<void> _save() async {
    await _saveLocalOnly();
    _scheduleCloudPush();
  }

  @override
  void dispose() {
    _cloudSyncTimer?.cancel();
    super.dispose();
  }
}
