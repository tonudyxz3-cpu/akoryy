import 'package:flutter/material.dart';

/// Supported music catalog sources ordered strictly by catalog priority:
/// 1. YouTube Music (official releases)
/// 2. SoundCloud (broadest catalog, lower priority so remixes/reuploads don't drown official tracks)
enum MusicSource {
  yandexMusic(
    sourceName: 'Я.Музыка',
    displayName: 'Яндекс Музыка',
    shortLabel: 'Я.Музыка',
    priorityRank: 0,
    priorityWeight: 28.0,
    badgeColor: Color(0xFFFFCC00),
    icon: Icons.music_note_rounded,
  ),
  youtubeMusic(
    sourceName: 'YT Music',
    displayName: 'YouTube Music',
    shortLabel: 'YT Music',
    priorityRank: 1,
    priorityWeight: 24.0,
    badgeColor: Color(0xFFFF4E45),
    icon: Icons.play_circle_filled_rounded,
  ),
  soundcloud(
    sourceName: 'SoundCloud',
    displayName: 'SoundCloud',
    shortLabel: 'SoundCloud',
    priorityRank: 2,
    priorityWeight: 0.0,
    badgeColor: Color(0xFFFF6B2B),
    icon: Icons.cloud_rounded,
  );

  final String sourceName;
  final String displayName;
  final String shortLabel;
  final int priorityRank;
  final double priorityWeight;
  final Color badgeColor;
  final IconData icon;

  const MusicSource({
    required this.sourceName,
    required this.displayName,
    required this.shortLabel,
    required this.priorityRank,
    required this.priorityWeight,
    required this.badgeColor,
    required this.icon,
  });

  static MusicSource fromSourceName(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.contains('яндекс') ||
        lower.contains('я.муз') ||
        lower.contains('yandex') ||
        lower == 'ym') {
      return MusicSource.yandexMusic;
    }
    if (lower.contains('yt') || lower.contains('youtube')) {
      return MusicSource.youtubeMusic;
    }
    return MusicSource.soundcloud;
  }
}

class ResolvedStream {
  final String url;
  final Map<String, String> headers;
  final bool isHls;
  final int? totalBytes;
  final String? mimeType;
  final Stream<List<int>> Function()? byteStreamFactory;

  const ResolvedStream({
    required this.url,
    this.headers = const {},
    this.isHls = false,
    this.totalBytes,
    this.mimeType,
    this.byteStreamFactory,
  });
}

class TrackItem {
  final String id;
  final String remoteId;
  final String title;
  final String artist;
  final String source; // 'SoundCloud' | 'YT Music'
  final String duration;
  final int durationSec;
  final String? artworkUrl;
  final String? streamTranscodingUrl;
  final String? artistId;
  final String? artistAvatarUrl;
  final int playbackCount;
  bool isLiked;
  bool isDownloaded;
  String? localPath;

  TrackItem({
    required this.id,
    String? remoteId,
    required this.title,
    required this.artist,
    required this.source,
    required this.duration,
    required this.durationSec,
    this.artworkUrl,
    this.streamTranscodingUrl,
    this.artistId,
    this.artistAvatarUrl,
    this.playbackCount = 0,
    this.isLiked = false,
    this.isDownloaded = false,
    this.localPath,
  }) : remoteId = remoteId ?? _stripPrefix(id);

  static String _stripPrefix(String id) {
    if (id.startsWith('sc_')) return id.substring(3);
    if (id.startsWith('yt_')) return id.substring(3);
    if (id.startsWith('ym_')) return id.substring(3);
    return id;
  }

  bool get isSoundCloud => source == 'SoundCloud';
  bool get isYandexMusic =>
      source == 'Я.Музыка' || id.startsWith('ym_');

  MusicSource get musicSource => MusicSource.fromSourceName(source);

  Color get accentColor => const Color(0xFFFFFFFF);

  Map<String, dynamic> toJson() => {
        'id': id,
        'remoteId': remoteId,
        'title': title,
        'artist': artist,
        'source': source,
        'duration': duration,
        'durationSec': durationSec,
        'artworkUrl': artworkUrl,
        'streamTranscodingUrl': streamTranscodingUrl,
        'artistId': artistId,
        'artistAvatarUrl': artistAvatarUrl,
        'playbackCount': playbackCount,
        'isLiked': isLiked,
        'isDownloaded': isDownloaded,
        'localPath': localPath,
      };

  factory TrackItem.fromJson(Map<String, dynamic> json) => TrackItem(
        id: json['id'] as String,
        remoteId: json['remoteId'] as String?,
        title: (json['title'] as String?) ?? 'Без названия',
        artist: (json['artist'] as String?) ?? 'Неизвестный артист',
        source: (json['source'] as String?) ?? 'YT Music',
        duration: (json['duration'] as String?) ?? '0:00',
        durationSec: (json['durationSec'] as int?) ?? 0,
        artworkUrl: json['artworkUrl'] as String?,
        streamTranscodingUrl: json['streamTranscodingUrl'] as String?,
        artistId: json['artistId'] as String?,
        artistAvatarUrl: json['artistAvatarUrl'] as String?,
        playbackCount: (json['playbackCount'] as int?) ?? 0,
        isLiked: (json['isLiked'] as bool?) ?? false,
        isDownloaded: (json['isDownloaded'] as bool?) ?? false,
        localPath: json['localPath'] as String?,
      );
}

class Playlist {
  final String id;
  String name;
  final bool isSystem;
  final List<TrackItem> tracks;

  Playlist({
    required this.id,
    required this.name,
    this.isSystem = false,
    List<TrackItem>? tracks,
  }) : tracks = tracks ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isSystem': isSystem,
        'tracks': tracks.map((t) => t.toJson()).toList(),
      };

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id'] as String,
        name: json['name'] as String,
        isSystem: (json['isSystem'] as bool?) ?? false,
        tracks: ((json['tracks'] as List?) ?? [])
            .map((e) => TrackItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class ArtistProfile {
  final String id;
  final String name;
  final String? avatarUrl;
  final int followersCount;
  final int trackCount;

  const ArtistProfile({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.followersCount = 0,
    this.trackCount = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatarUrl': avatarUrl,
        'followersCount': followersCount,
        'trackCount': trackCount,
      };

  factory ArtistProfile.fromJson(Map<String, dynamic> json) => ArtistProfile(
        id: json['id'] as String,
        name: (json['name'] as String?) ?? 'Артист',
        avatarUrl: json['avatarUrl'] as String?,
        followersCount: (json['followersCount'] as int?) ?? 0,
        trackCount: (json['trackCount'] as int?) ?? 0,
      );
}
