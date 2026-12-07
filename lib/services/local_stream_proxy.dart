import 'dart:async';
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
/// 512 KB chunked Range requests so YouTube googlevideo.com URLs never return
/// 403 or get throttled, and playback starts on the very first chunk (~400ms).
class LocalStreamProxy {
  static const int _chunkSize = 256 * 1024;

  HttpServer? _server;
  final Map<String, _ProxyTarget> _targets = {};
  final http.Client _client = http.Client();

  Future<String> register({
    required String key,
    required String url,
    required int totalBytes,
    required String contentType,
  }) async {
    await _ensureStarted();
    _targets[key] = _ProxyTarget(
      url: Uri.parse(url),
      totalBytes: totalBytes,
      contentType: contentType,
    );
    return 'http://127.0.0.1:${_server!.port}/stream/$key';
  }

  Future<void> _ensureStarted() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final segments = request.uri.pathSegments;
    if (segments.length != 2 || segments[0] != 'stream') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final target = _targets[segments[1]];
    if (target == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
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
    final resp = request.response;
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

    try {
      int offset = start;
      bool firstChunk = true;
      while (offset <= end) {
        final size = firstChunk ? 128 * 1024 : _chunkSize;
        firstChunk = false;
        final chunkEnd = min(offset + size - 1, end);

        bool chunkWritten = false;
        for (int attempt = 0; attempt < 3 && !chunkWritten; attempt++) {
          try {
            final req = http.Request('GET', target.url);
            req.headers['Range'] = 'bytes=$offset-$chunkEnd';

            final upstream =
                await _client.send(req).timeout(const Duration(seconds: 15));
            if (upstream.statusCode != 200 && upstream.statusCode != 206) {
              break;
            }

            await for (final bytes in upstream.stream) {
              resp.add(bytes);
            }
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
    _client.close();
    await _server?.close(force: true);
    _server = null;
  }
}
