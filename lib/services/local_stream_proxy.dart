import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class _ProxyTarget {
  final Uri url;
  final int totalBytes;
  final String contentType;
  final Map<String, String> headers;

  _ProxyTarget({
    required this.url,
    required this.totalBytes,
    required this.contentType,
    this.headers = const {},
  });
}

class _HlsSegmentRef {
  final Uri url;
  final String contentType;

  const _HlsSegmentRef({
    required this.url,
    required this.contentType,
  });
}

class _HlsTarget {
  final Uri playlistUrl;
  final Map<String, String> headers;
  List<_HlsSegmentRef> segments = const [];
  String? rewrittenPlaylist;
  final LinkedHashMap<int, Uint8List> segmentCache = LinkedHashMap();
  final Map<int, Future<Uint8List?>> inFlightSegments = {};

  _HlsTarget({
    required this.playlistUrl,
    this.headers = const {},
  });
}

class _LocalFileTarget {
  final File file;
  final int totalBytes;
  final String contentType;

  const _LocalFileTarget({
    required this.file,
    required this.totalBytes,
    required this.contentType,
  });
}

/// Local HTTP server that:
/// 1) Translates player requests into chunked Range requests for progressive
///    streams (avoiding googlevideo 403/throttling).
/// 2) Proxies HLS (.m3u8) playlists and segments (e.g. SoundCloud fMP4 HLS).
/// 3) Automatically detects ~16 KB TCP connection stalls (common on CloudFront /
///    CDN routes) and transparently switches that host to parallel 14 KB
///    fresh-connection Range fetching so playback starts and streams smoothly.
class LocalStreamProxy {
  static const int _initialChunkSize = 64 * 1024;
  static const int _chunkSize = 512 * 1024;
  static const int _smallChunkSize = 14 * 1024;
  static const int _smallChunkConcurrency = 4;
  static const int _maxTargets = 50;
  static const int _maxCachedSegmentsPerTrack = 6;
  static const int _rateLimitMaxRequests = 300;
  static const Duration _rateLimitWindow = Duration(seconds: 10);
  static const Duration _upstreamConnectTimeout = Duration(seconds: 10);
  static const Duration _upstreamReadTimeout = Duration(seconds: 12);
  static const Duration _stallDetectTimeout = Duration(seconds: 2);

  /// Hosts observed to stall TCP connections after ~16 KB; shared across
  /// streaming proxy and offline downloads for the current app session.
  static final Set<String> _stallProneHosts = <String>{};

  HttpServer? _server;
  final LinkedHashMap<String, _ProxyTarget> _targets = LinkedHashMap();
  final LinkedHashMap<String, _HlsTarget> _hlsTargets = LinkedHashMap();
  final LinkedHashMap<String, _LocalFileTarget> _fileTargets = LinkedHashMap();
  final http.Client _client = http.Client();
  final String _sessionToken = _generateSessionToken();
  final List<DateTime> _requestTimestamps = [];
  String? _activeKey;
  bool _disposed = false;

  static String _generateSessionToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(24, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _sanitizeKey(String key) {
    final cleaned = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (cleaned.isEmpty) {
      throw ArgumentError('Invalid stream key');
    }
    return cleaned.length > 128 ? cleaned.substring(0, 128) : cleaned;
  }

  bool _checkRateLimit() {
    final now = DateTime.now();
    _requestTimestamps.removeWhere(
      (ts) => now.difference(ts) > _rateLimitWindow,
    );
    if (_requestTimestamps.length >= _rateLimitMaxRequests) {
      return false;
    }
    _requestTimestamps.add(now);
    return true;
  }

  /// Registers a progressive HTTPS audio stream with known [totalBytes].
  Future<String> register({
    required String key,
    required String url,
    required int totalBytes,
    required String contentType,
    Map<String, String> headers = const {},
  }) async {
    final parsed = Uri.tryParse(url);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      throw ArgumentError('Only valid HTTPS stream URLs are allowed');
    }
    if (totalBytes <= 0) {
      throw ArgumentError('totalBytes must be positive');
    }

    final safeKey = _sanitizeKey(key);
    await _ensureStarted();

    if (_targets.length >= _maxTargets && !_targets.containsKey(safeKey)) {
      _targets.remove(_targets.keys.first);
    }
    _activeKey = safeKey;
    _targets[safeKey] = _ProxyTarget(
      url: parsed,
      totalBytes: totalBytes,
      contentType: contentType.isEmpty ? 'audio/mp4' : contentType,
      headers: Map<String, String>.unmodifiable(headers),
    );
    return 'http://127.0.0.1:${_server!.port}/stream/$_sessionToken/$safeKey';
  }

  /// Registers an HTTPS HLS (.m3u8) stream so playlist & segments are served
  /// locally with automatic stall recovery and next-segment prefetching.
  Future<String> registerHls({
    required String key,
    required String url,
    Map<String, String> headers = const {},
  }) async {
    final parsed = Uri.tryParse(url);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      throw ArgumentError('Only valid HTTPS HLS URLs are allowed');
    }

    final safeKey = _sanitizeKey(key);
    await _ensureStarted();

    if (_hlsTargets.length >= _maxTargets &&
        !_hlsTargets.containsKey(safeKey)) {
      _hlsTargets.remove(_hlsTargets.keys.first);
    }
    _activeKey = safeKey;
    _hlsTargets[safeKey] = _HlsTarget(
      playlistUrl: parsed,
      headers: Map<String, String>.unmodifiable(headers),
    );
    return 'http://127.0.0.1:${_server!.port}/hls/$_sessionToken/$safeKey/playlist.m3u8';
  }

  /// Registers a local audio file on disk and returns a pure-ASCII localhost
  /// HTTP URL with full Range support. Avoids Windows Media Foundation bugs
  /// where `file:///` URIs with percent-encoded non-ASCII paths (e.g. Cyrillic
  /// `Документы`) fail to open in `just_audio_windows`.
  Future<String> registerLocalFile({
    required String key,
    required File file,
  }) async {
    if (!await file.exists()) {
      throw FileSystemException('Local audio file not found', file.path);
    }
    final totalBytes = await file.length();
    if (totalBytes <= 0) {
      throw FileSystemException('Local audio file is empty', file.path);
    }

    final safeKey = _sanitizeKey(key);
    await _ensureStarted();

    final lower = file.path.toLowerCase();
    final String ext;
    final String contentType;
    if (lower.endsWith('.mp3')) {
      ext = 'mp3';
      contentType = 'audio/mpeg';
    } else if (lower.endsWith('.aac')) {
      ext = 'aac';
      contentType = 'audio/aac';
    } else if (lower.endsWith('.ogg') || lower.endsWith('.opus')) {
      ext = 'ogg';
      contentType = 'audio/ogg';
    } else if (lower.endsWith('.webm')) {
      ext = 'webm';
      contentType = 'audio/webm';
    } else if (lower.endsWith('.wav')) {
      ext = 'wav';
      contentType = 'audio/wav';
    } else if (lower.endsWith('.flac')) {
      ext = 'flac';
      contentType = 'audio/flac';
    } else {
      ext = 'm4a';
      contentType = 'audio/mp4';
    }

    if (_fileTargets.length >= _maxTargets &&
        !_fileTargets.containsKey(safeKey)) {
      _fileTargets.remove(_fileTargets.keys.first);
    }
    _activeKey = safeKey;
    _fileTargets[safeKey] = _LocalFileTarget(
      file: file,
      totalBytes: totalBytes,
      contentType: contentType,
    );
    return 'http://127.0.0.1:${_server!.port}/file/$_sessionToken/$safeKey.$ext';
  }

  /// Marks any currently streaming proxy response as stale when switching tracks.
  void cancelActive() {
    _activeKey = null;
  }

  Future<void> _ensureStarted() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(
      _handleRequest,
      onError: (Object e) => debugPrint('LocalStreamProxy server error: $e'),
    );
  }

  /// Fetches a single small byte range on a fresh TCP connection (`Connection: close`)
  /// so per-connection ~16 KB stalls are completely avoided.
  static Future<({int statusCode, Uint8List bytes, int? totalLength})?>
      _fetchFreshRange(
    Uri uri,
    int start,
    int end, {
    Map<String, String> headers = const {},
  }) async {
    for (int attempt = 0; attempt < 3; attempt++) {
      final hc = HttpClient();
      hc.connectionTimeout = const Duration(seconds: 6);
      try {
        final req = await hc.getUrl(uri).timeout(const Duration(seconds: 6));
        headers.forEach((k, v) {
          if (k.toLowerCase() != 'range' && k.toLowerCase() != 'connection') {
            req.headers.set(k, v);
          }
        });
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        req.headers.set(HttpHeaders.connectionHeader, 'close');

        final resp = await req.close().timeout(const Duration(seconds: 6));
        if (resp.statusCode == 403 ||
            resp.statusCode == 404 ||
            resp.statusCode == 410) {
          await resp.drain<void>().catchError((_) {});
          return (
            statusCode: resp.statusCode,
            bytes: Uint8List(0),
            totalLength: null,
          );
        }
        if (resp.statusCode != 200 && resp.statusCode != 206) {
          await resp.drain<void>().catchError((_) {});
          continue;
        }

        int? totalLength;
        final contentRange = resp.headers.value(HttpHeaders.contentRangeHeader);
        if (contentRange != null) {
          final slash = contentRange.lastIndexOf('/');
          if (slash != -1) {
            totalLength = int.tryParse(contentRange.substring(slash + 1));
          }
        }
        if (totalLength == null &&
            resp.statusCode == 200 &&
            resp.contentLength > 0) {
          totalLength = resp.contentLength;
        }

        final builder = BytesBuilder(copy: false);
        await for (final chunk
            in resp.timeout(const Duration(seconds: 5))) {
          builder.add(chunk);
        }
        return (
          statusCode: resp.statusCode,
          bytes: builder.takeBytes(),
          totalLength: totalLength,
        );
      } catch (e) {
        if (attempt == 2) {
          debugPrint('LocalStreamProxy fresh range failed ($start-$end): $e');
        }
      } finally {
        hc.close(force: true);
      }
    }
    return null;
  }

  /// Downloads an entire resource (such as an HLS segment) resiliently:
  /// - If [uri.host] is not known to stall, tries a fast direct GET with a
  ///   3.5s per-chunk stall detector.
  /// - If that stalls mid-stream (or [uri.host] is already marked stall-prone),
  ///   transparently fetches the resource in parallel 14 KB fresh-connection
  ///   Range chunks.
  static Future<Uint8List?> fetchBytesResilient(
    Uri uri, {
    Map<String, String> headers = const {},
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() == true) return null;

    if (!_stallProneHosts.contains(uri.host)) {
      final hc = HttpClient();
      hc.connectionTimeout = _upstreamConnectTimeout;
      try {
        final req = await hc.getUrl(uri).timeout(_upstreamConnectTimeout);
        headers.forEach((k, v) {
          if (k.toLowerCase() != 'range') {
            req.headers.set(k, v);
          }
        });
        final resp = await req.close().timeout(_upstreamConnectTimeout);
        if (resp.statusCode == 200 || resp.statusCode == 206) {
          final builder = BytesBuilder(copy: false);
          await for (final chunk in resp.timeout(_stallDetectTimeout)) {
            if (isCancelled?.call() == true) return null;
            builder.add(chunk);
          }
          return builder.takeBytes();
        }
        await resp.drain<void>().catchError((_) {});
        if (resp.statusCode == 403 ||
            resp.statusCode == 404 ||
            resp.statusCode == 410) {
          return null;
        }
      } on TimeoutException {
        debugPrint(
          'LocalStreamProxy detected stall on ${uri.host}, switching to 14 KB chunked Range mode',
        );
        _stallProneHosts.add(uri.host);
      } catch (e) {
        debugPrint('LocalStreamProxy direct fetch error (${uri.host}): $e');
      } finally {
        hc.close(force: true);
      }
    }

    if (isCancelled?.call() == true) return null;

    // Parallel 14 KB fresh-connection Range fetch
    final first = await _fetchFreshRange(
      uri,
      0,
      _smallChunkSize - 1,
      headers: headers,
    );
    if (first == null ||
        (first.statusCode != 200 && first.statusCode != 206)) {
      return null;
    }
    if (first.statusCode == 200 ||
        first.totalLength == null ||
        first.bytes.length >= first.totalLength!) {
      return first.bytes;
    }

    final total = first.totalLength!;
    final result = Uint8List(total);
    result.setRange(0, first.bytes.length, first.bytes);

    final ranges = <(int, int)>[];
    for (int off = first.bytes.length; off < total; off += _smallChunkSize) {
      final end = min(off + _smallChunkSize - 1, total - 1);
      ranges.add((off, end));
    }

    for (int i = 0; i < ranges.length; i += _smallChunkConcurrency) {
      if (isCancelled?.call() == true) return null;
      final batch = ranges.sublist(
        i,
        min(i + _smallChunkConcurrency, ranges.length),
      );
      final parts = await Future.wait(
        batch.map(
          (r) => _fetchFreshRange(uri, r.$1, r.$2, headers: headers),
        ),
      );
      for (int j = 0; j < batch.length; j++) {
        final part = parts[j];
        final expectedLen = batch[j].$2 - batch[j].$1 + 1;
        if (part == null ||
            (part.statusCode != 200 && part.statusCode != 206) ||
            part.bytes.length < expectedLen) {
          return null;
        }
        result.setRange(
          batch[j].$1,
          batch[j].$1 + expectedLen,
          part.bytes,
        );
      }
    }

    return result;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final resp = request.response;
    try {
      // 1. Strict method check (only GET / HEAD)
      if (request.method != 'GET' && request.method != 'HEAD') {
        resp.statusCode = HttpStatus.methodNotAllowed;
        await resp.close();
        return;
      }

      // 2. Strict CORS: reject any cross-origin browser request
      final origin = request.headers.value('origin');
      if (origin != null && origin.isNotEmpty) {
        resp.statusCode = HttpStatus.forbidden;
        await resp.close();
        return;
      }

      // 3. Basic rate limiting
      if (!_checkRateLimit()) {
        resp.statusCode = HttpStatus.tooManyRequests;
        await resp.close();
        return;
      }

      final segments = request.uri.pathSegments;
      if (segments.length < 3 || segments[1] != _sessionToken) {
        resp.statusCode = HttpStatus.forbidden;
        await resp.close();
        return;
      }

      final route = segments[0];
      if (route == 'stream' && segments.length == 3) {
        await _handleProgressiveRequest(request, segments[2]);
        return;
      }
      if (route == 'file' && segments.length == 3) {
        final raw = segments[2];
        final dot = raw.lastIndexOf('.');
        final key = dot > 0 ? raw.substring(0, dot) : raw;
        await _handleLocalFileRequest(request, key);
        return;
      }
      if (route == 'hls' && segments.length == 4) {
        await _handleHlsPlaylistRequest(request, segments[2]);
        return;
      }
      if (route == 'hls-seg' && segments.length >= 4) {
        final segIdx = int.tryParse(segments[3]);
        if (segIdx == null) {
          resp.statusCode = HttpStatus.notFound;
          await resp.close();
          return;
        }
        await _handleHlsSegmentRequest(request, segments[2], segIdx);
        return;
      }

      resp.statusCode = HttpStatus.notFound;
      await resp.close();
    } catch (e) {
      debugPrint('LocalStreamProxy stream closed/error: $e');
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  static String _inferSegmentExt(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.endsWith('.mp4')) return '.mp4';
    if (path.endsWith('.m4s')) return '.m4s';
    if (path.endsWith('.ts')) return '.ts';
    if (path.endsWith('.mp3')) return '.mp3';
    if (path.endsWith('.aac')) return '.aac';
    if (path.endsWith('.ogg') || path.endsWith('.opus')) return '.ogg';
    return '.m4s';
  }

  static String _inferSegmentContentType(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.endsWith('.mp4') || path.endsWith('.m4s')) return 'audio/mp4';
    if (path.endsWith('.ts')) return 'video/mp2t';
    if (path.endsWith('.mp3')) return 'audio/mpeg';
    if (path.endsWith('.aac')) return 'audio/aac';
    if (path.endsWith('.ogg') || path.endsWith('.opus')) return 'audio/ogg';
    return 'audio/mp4';
  }

  Future<void> _handleHlsPlaylistRequest(
    HttpRequest request,
    String requestKey,
  ) async {
    final resp = request.response;
    try {
      final target = _hlsTargets[requestKey];
      if (target == null) {
        resp.statusCode = HttpStatus.notFound;
        await resp.close();
        return;
      }

      if (target.rewrittenPlaylist == null) {
        Uri playlistUri = target.playlistUrl;
        Uint8List? rawBytes = await fetchBytesResilient(
          playlistUri,
          headers: target.headers,
          isCancelled: () => _disposed || _activeKey != requestKey,
        );
        if (rawBytes == null || rawBytes.isEmpty) {
          resp.statusCode = HttpStatus.badGateway;
          await resp.close();
          return;
        }

        String body = utf8.decode(rawBytes, allowMalformed: true);

        // Follow master playlist to first media variant if needed.
        if (body.contains('#EXT-X-STREAM-INF')) {
          final lines = body.split(RegExp(r'\r?\n'));
          String? variantLine;
          for (int i = 0; i < lines.length; i++) {
            if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
              for (int j = i + 1; j < lines.length; j++) {
                final next = lines[j].trim();
                if (next.isNotEmpty && !next.startsWith('#')) {
                  variantLine = next;
                  break;
                }
              }
              if (variantLine != null) break;
            }
          }
          if (variantLine != null) {
            playlistUri = playlistUri.resolve(variantLine);
            final varBytes = await fetchBytesResilient(
              playlistUri,
              headers: target.headers,
              isCancelled: () => _disposed || _activeKey != requestKey,
            );
            if (varBytes == null || varBytes.isEmpty) {
              resp.statusCode = HttpStatus.badGateway;
              await resp.close();
              return;
            }
            body = utf8.decode(varBytes, allowMalformed: true);
          }
        }

        final port = _server!.port;
        final segList = <_HlsSegmentRef>[];
        final rewrittenLines = <String>[];

        for (final rawLine in body.split(RegExp(r'\r?\n'))) {
          final line = rawLine.trim();
          if (line.startsWith('#EXT-X-MAP:')) {
            final match = RegExp(r'URI="([^"]+)"').firstMatch(line);
            if (match != null) {
              final resolved = playlistUri.resolve(match.group(1)!);
              final idx = segList.length;
              final ext = _inferSegmentExt(resolved);
              segList.add(
                _HlsSegmentRef(
                  url: resolved,
                  contentType: _inferSegmentContentType(resolved),
                ),
              );
              final localUrl =
                  'http://127.0.0.1:$port/hls-seg/$_sessionToken/$requestKey/$idx/init$ext';
              rewrittenLines.add(
                line.replaceFirst(match.group(0)!, 'URI="$localUrl"'),
              );
              continue;
            }
          }
          if (line.isNotEmpty && !line.startsWith('#')) {
            final resolved = playlistUri.resolve(line);
            final idx = segList.length;
            final ext = _inferSegmentExt(resolved);
            segList.add(
              _HlsSegmentRef(
                url: resolved,
                contentType: _inferSegmentContentType(resolved),
              ),
            );
            rewrittenLines.add(
              'http://127.0.0.1:$port/hls-seg/$_sessionToken/$requestKey/$idx/seg$idx$ext',
            );
            continue;
          }
          rewrittenLines.add(rawLine);
        }

        if (segList.isEmpty) {
          resp.statusCode = HttpStatus.badGateway;
          await resp.close();
          return;
        }

        target.segments = segList;
        target.rewrittenPlaylist = rewrittenLines.join('\n');

        // Prefetch init.mp4 + first media segment immediately in background.
        if (segList.isNotEmpty) {
          unawaited(_getOrFetchHlsSegment(target, requestKey, 0));
        }
        if (segList.length > 1) {
          unawaited(_getOrFetchHlsSegment(target, requestKey, 1));
        }
      }

      final payload = utf8.encode(target.rewrittenPlaylist!);
      resp.statusCode = HttpStatus.ok;
      resp.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/vnd.apple.mpegurl',
      );
      resp.headers.contentLength = payload.length;
      if (request.method != 'HEAD') {
        resp.add(payload);
      }
      await resp.close();
    } finally {
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  Future<Uint8List?> _getOrFetchHlsSegment(
    _HlsTarget target,
    String requestKey,
    int segIdx,
  ) {
    final cached = target.segmentCache[segIdx];
    if (cached != null) return Future.value(cached);

    final existing = target.inFlightSegments[segIdx];
    if (existing != null) return existing;

    final segRef = target.segments[segIdx];
    final future = fetchBytesResilient(
      segRef.url,
      headers: target.headers,
      isCancelled: () => _disposed || _activeKey != requestKey,
    ).then((bytes) {
      target.inFlightSegments.remove(segIdx);
      if (bytes != null && bytes.isNotEmpty) {
        if (target.segmentCache.length >= _maxCachedSegmentsPerTrack) {
          target.segmentCache.remove(target.segmentCache.keys.first);
        }
        target.segmentCache[segIdx] = bytes;
      }
      return bytes;
    }).catchError((Object e) {
      target.inFlightSegments.remove(segIdx);
      debugPrint('LocalStreamProxy HLS segment $segIdx error: $e');
      return null;
    });

    target.inFlightSegments[segIdx] = future;
    return future;
  }

  Future<void> _handleHlsSegmentRequest(
    HttpRequest request,
    String requestKey,
    int segIdx,
  ) async {
    final resp = request.response;
    try {
      final target = _hlsTargets[requestKey];
      if (target == null || segIdx < 0 || segIdx >= target.segments.length) {
        resp.statusCode = HttpStatus.notFound;
        await resp.close();
        return;
      }

      final bytes = await _getOrFetchHlsSegment(target, requestKey, segIdx);
      if (bytes == null || bytes.isEmpty) {
        resp.statusCode = HttpStatus.badGateway;
        await resp.close();
        return;
      }

      // Prefetch the next segment in background for gapless playback.
      if (segIdx + 1 < target.segments.length &&
          !_disposed &&
          _activeKey == requestKey) {
        unawaited(_getOrFetchHlsSegment(target, requestKey, segIdx + 1));
      }

      final total = bytes.length;
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      int start = 0;
      int end = total - 1;
      bool isPartial = false;

      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        isPartial = true;
        final parts = rangeHeader.substring(6).split('-');
        start = int.tryParse(parts[0]) ?? 0;
        if (parts.length > 1 && parts[1].isNotEmpty) {
          end = int.tryParse(parts[1]) ?? (total - 1);
        }
        start = start.clamp(0, total - 1);
        end = end.clamp(start, total - 1);
      }

      final sliceLen = end - start + 1;
      resp.statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok;
      resp.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      resp.headers.set(
        HttpHeaders.contentTypeHeader,
        target.segments[segIdx].contentType,
      );
      resp.headers.contentLength = sliceLen;
      if (isPartial) {
        resp.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$total',
        );
      }
      if (request.method != 'HEAD') {
        resp.add(
          (start == 0 && end == total - 1)
              ? bytes
              : bytes.sublist(start, end + 1),
        );
      }
      await resp.close();
    } finally {
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  Future<void> _handleProgressiveRequest(
    HttpRequest request,
    String requestKey,
  ) async {
    final resp = request.response;
    try {
      final target = _targets[requestKey];
      if (target == null || target.totalBytes <= 0) {
        resp.statusCode = HttpStatus.notFound;
        await resp.close();
        return;
      }

      final total = target.totalBytes;
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);

      int start = 0;
      int end = total - 1;
      bool isPartial = false;

      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        isPartial = true;
        final parts = rangeHeader.substring(6).split('-');
        start = int.tryParse(parts[0]) ?? 0;
        if (parts.length > 1 && parts[1].isNotEmpty) {
          end = int.tryParse(parts[1]) ?? (total - 1);
        }
        start = start.clamp(0, total - 1);
        end = end.clamp(start, total - 1);
      }

      final contentLength = end - start + 1;

      if (request.method == 'HEAD') {
        resp.statusCode =
            isPartial ? HttpStatus.partialContent : HttpStatus.ok;
        resp.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        resp.headers.set(HttpHeaders.contentTypeHeader, target.contentType);
        resp.headers.contentLength = contentLength;
        if (isPartial) {
          resp.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/$total',
          );
        }
        await resp.close();
        return;
      }

      bool headersSent = false;
      void ensureHeadersSent() {
        if (headersSent) return;
        headersSent = true;
        resp.statusCode =
            isPartial ? HttpStatus.partialContent : HttpStatus.ok;
        resp.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        resp.headers.set(HttpHeaders.contentTypeHeader, target.contentType);
        resp.headers.contentLength = contentLength;
        if (isPartial) {
          resp.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/$total',
          );
        }
      }

      int offset = start;
      bool firstChunk = true;
      int? lastUpstreamStatus;

      while (offset <= end && !_disposed && _activeKey == requestKey) {
        // If this host is known to stall after ~16 KB, fetch 4x14 KB in parallel
        // over fresh TCP connections.
        if (_stallProneHosts.contains(target.url.host)) {
          final ranges = <(int, int)>[];
          int batchOff = offset;
          for (int k = 0; k < _smallChunkConcurrency && batchOff <= end; k++) {
            final cEnd = min(batchOff + _smallChunkSize - 1, end);
            ranges.add((batchOff, cEnd));
            batchOff = cEnd + 1;
          }
          final parts = await Future.wait(
            ranges.map(
              (r) => _fetchFreshRange(
                target.url,
                r.$1,
                r.$2,
                headers: target.headers,
              ),
            ),
          );
          if (_disposed || _activeKey != requestKey) break;

          bool batchOk = true;
          for (int j = 0; j < ranges.length; j++) {
            final part = parts[j];
            final expected = ranges[j].$2 - ranges[j].$1 + 1;
            if (part == null ||
                (part.statusCode != 200 && part.statusCode != 206) ||
                part.bytes.length < expected) {
              lastUpstreamStatus = part?.statusCode;
              batchOk = false;
              break;
            }
            ensureHeadersSent();
            resp.add(
              part.bytes.length == expected
                  ? part.bytes
                  : part.bytes.sublist(0, expected),
            );
            offset += expected;
          }
          if (!batchOk) {
            if (!headersSent) {
              resp.statusCode = (lastUpstreamStatus != null &&
                      lastUpstreamStatus >= 400 &&
                      lastUpstreamStatus < 600)
                  ? lastUpstreamStatus
                  : HttpStatus.badGateway;
            }
            break;
          }
          await resp.flush();
          continue;
        }

        final size = firstChunk ? _initialChunkSize : _chunkSize;
        firstChunk = false;
        final chunkEnd = min(offset + size - 1, end);

        bool chunkCompleted = false;
        bool receivedFull200 = false;

        for (int attempt = 0; attempt < 3 && !chunkCompleted; attempt++) {
          if (_disposed || _activeKey != requestKey) break;
          if (_stallProneHosts.contains(target.url.host)) break;
          try {
            final req = http.Request('GET', target.url);
            if (target.headers.isNotEmpty) {
              req.headers.addAll(target.headers);
            }
            req.headers['Range'] = 'bytes=$offset-$chunkEnd';

            final upstream =
                await _client.send(req).timeout(_upstreamConnectTimeout);
            lastUpstreamStatus = upstream.statusCode;

            if (upstream.statusCode != 200 && upstream.statusCode != 206) {
              unawaited(upstream.stream.drain<void>().catchError((_) {}));
              if (upstream.statusCode == 403 ||
                  upstream.statusCode == 404 ||
                  upstream.statusCode == 410) {
                break;
              }
              continue;
            }

            ensureHeadersSent();

            if (upstream.statusCode == 200) {
              receivedFull200 = true;
              int fullPos = 0;
              await for (final bytes
                  in upstream.stream.timeout(_upstreamReadTimeout)) {
                if (_disposed || _activeKey != requestKey) break;
                final sliceStart = max(0, offset - fullPos);
                final sliceEnd = min(bytes.length, end - fullPos + 1);
                fullPos += bytes.length;
                if (sliceEnd > sliceStart) {
                  final slice = (sliceStart == 0 && sliceEnd == bytes.length)
                      ? bytes
                      : bytes.sublist(sliceStart, sliceEnd);
                  resp.add(slice);
                  offset += slice.length;
                }
                if (offset > end) break;
              }
              if (_disposed || _activeKey != requestKey) break;
              await resp.flush();
              chunkCompleted = true;
            } else {
              await for (final bytes
                  in upstream.stream.timeout(_stallDetectTimeout)) {
                if (_disposed || _activeKey != requestKey) break;
                final remaining = chunkEnd - offset + 1;
                if (remaining <= 0) break;
                final slice = bytes.length <= remaining
                    ? bytes
                    : bytes.sublist(0, remaining);
                resp.add(slice);
                offset += slice.length;
              }
              if (_disposed || _activeKey != requestKey) break;
              await resp.flush();
              if (offset > chunkEnd) {
                chunkCompleted = true;
              }
            }
          } on TimeoutException {
            debugPrint(
              'LocalStreamProxy progressive stall on ${target.url.host}, switching to 14 KB mode',
            );
            _stallProneHosts.add(target.url.host);
            break;
          } catch (e) {
            debugPrint('LocalStreamProxy chunk retry ($attempt): $e');
            if (attempt == 2) {
              if (!headersSent) {
                resp.statusCode = HttpStatus.badGateway;
              }
              rethrow;
            }
          }
        }

        if (_stallProneHosts.contains(target.url.host)) {
          // Immediately re-enter loop in 14 KB fresh-connection mode from current offset.
          continue;
        }

        if (!chunkCompleted) {
          if (!headersSent) {
            resp.statusCode = (lastUpstreamStatus != null &&
                    lastUpstreamStatus >= 400 &&
                    lastUpstreamStatus < 600)
                ? lastUpstreamStatus
                : HttpStatus.badGateway;
          }
          break;
        }
        if (receivedFull200) break;
      }
    } catch (e) {
      debugPrint('LocalStreamProxy stream closed/error: $e');
    } finally {
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  Future<void> _handleLocalFileRequest(
    HttpRequest request,
    String requestKey,
  ) async {
    final resp = request.response;
    try {
      final target = _fileTargets[requestKey];
      if (target == null || !await target.file.exists()) {
        resp.statusCode = HttpStatus.notFound;
        await resp.close();
        return;
      }

      final total = target.totalBytes;
      int start = 0;
      int end = total - 1;
      bool isRange = false;

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        final spec = rangeHeader.substring(6).split(',').first.trim();
        final parts = spec.split('-');
        if (parts.length == 2) {
          final parsedStart = int.tryParse(parts[0].trim());
          final parsedEnd = int.tryParse(parts[1].trim());
          if (parsedStart != null) {
            start = parsedStart;
            end = parsedEnd ?? (total - 1);
            isRange = true;
          } else if (parsedEnd != null && parsedEnd > 0) {
            start = (total - parsedEnd).clamp(0, total - 1);
            end = total - 1;
            isRange = true;
          }
        }
      }

      if (start < 0 || start >= total || end < start) {
        resp.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        resp.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$total');
        await resp.close();
        return;
      }
      if (end >= total) end = total - 1;

      final contentLength = end - start + 1;
      resp.statusCode = isRange ? HttpStatus.partialContent : HttpStatus.ok;
      resp.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      resp.headers.set(HttpHeaders.contentTypeHeader, target.contentType);
      resp.headers.set(HttpHeaders.contentLengthHeader, contentLength);
      if (isRange) {
        resp.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$total',
        );
      }

      if (request.method == 'HEAD') {
        await resp.close();
        return;
      }

      await resp.addStream(target.file.openRead(start, end + 1));
      await resp.close();
    } catch (e) {
      debugPrint('LocalStreamProxy local file error: $e');
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _activeKey = null;
    _fileTargets.clear();
    _client.close();
    await _server?.close(force: true);
    _server = null;
  }
}
