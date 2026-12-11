import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class _ProxyTarget {
  final Uri url;
  final int totalBytes;
  final String contentType;

  _ProxyTarget({
    required this.url,
    required this.totalBytes,
    required this.contentType,
  });
}

/// Local HTTP server that translates ExoPlayer's open/ranged requests into
/// 256 KB chunked Range requests so YouTube googlevideo.com URLs never return
/// 403 or get throttled, and playback starts on the very first chunk (~400ms).
class LocalStreamProxy {
  static const int _chunkSize = 256 * 1024;
  static const int _maxTargets = 50;
  static const int _rateLimitMaxRequests = 120;
  static const Duration _rateLimitWindow = Duration(seconds: 10);

  HttpServer? _server;
  final LinkedHashMap<String, _ProxyTarget> _targets = LinkedHashMap();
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

  Future<String> register({
    required String key,
    required String url,
    required int totalBytes,
    required String contentType,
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
    );
    return 'http://127.0.0.1:${_server!.port}/stream/$_sessionToken/$safeKey';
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

      // 4. Route & per-session token validation: /stream/<token>/<key>
      final segments = request.uri.pathSegments;
      if (segments.length != 3 || segments[0] != 'stream') {
        resp.statusCode = HttpStatus.notFound;
        await resp.close();
        return;
      }

      if (segments[1] != _sessionToken) {
        resp.statusCode = HttpStatus.forbidden;
        await resp.close();
        return;
      }

      final requestKey = segments[2];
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

      if (request.method == 'HEAD') {
        await resp.close();
        return;
      }

      int offset = start;
      bool firstChunk = true;
      while (offset <= end && !_disposed && _activeKey == requestKey) {
        final size = firstChunk ? 128 * 1024 : _chunkSize;
        firstChunk = false;
        final chunkEnd = min(offset + size - 1, end);

        bool chunkWritten = false;
        for (int attempt = 0; attempt < 3 && !chunkWritten; attempt++) {
          if (_disposed || _activeKey != requestKey) break;
          try {
            final req = http.Request('GET', target.url);
            req.headers['Range'] = 'bytes=$offset-$chunkEnd';

            final upstream =
                await _client.send(req).timeout(const Duration(seconds: 15));
            if (upstream.statusCode != 200 && upstream.statusCode != 206) {
              break;
            }

            await for (final bytes in upstream.stream) {
              if (_disposed || _activeKey != requestKey) break;
              resp.add(bytes);
            }
            if (_disposed || _activeKey != requestKey) break;
            await resp.flush();
            chunkWritten = true;
          } catch (e) {
            debugPrint('LocalStreamProxy chunk retry ($attempt): $e');
            if (attempt == 2) rethrow;
          }
        }
        if (!chunkWritten) break;
        offset = chunkEnd + 1;
      }
    } catch (e) {
      debugPrint('LocalStreamProxy stream closed/error: $e');
    } finally {
      try {
        await resp.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _activeKey = null;
    _client.close();
    await _server?.close(force: true);
    _server = null;
  }
}
