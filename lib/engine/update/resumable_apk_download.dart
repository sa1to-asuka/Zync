import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class ApkDownloadProgress {
  const ApkDownloadProgress(this.received, this.total, this.bytesPerSecond);

  final int received;
  final int total;
  final double bytesPerSecond;
  double get fraction => total > 0 ? (received / total).clamp(0, 1) : 0;
}

class ApkDownloadCancellation {
  bool cancelled = false;
  void Function()? abort;

  void cancel() {
    cancelled = true;
    abort?.call();
  }
}

/// Keeps the unfinished file separate from the verified, installable package.
class ResumableApkDownload {
  ResumableApkDownload(
    Directory directory,
    this.uri, {
    this.assetSize,
    this.expectedHash,
    int? assetId,
  }) : file = File(
         '${directory.path}/${sha256.convert(utf8.encode('$uri|${assetId ?? ''}'))}.apk',
       );

  final Uri uri;
  final int? assetSize;
  final String? expectedHash;
  final File file;
  File get _part => File('${file.path}.part');
  File get _metadata => File('${file.path}.json');

  Future<String?> readyPath() async {
    if (!await file.exists()) return null;
    final meta = await _readMetadata();
    final size = await file.length();
    if (size > 0 &&
        size == meta['length'] &&
        (assetSize == null || size == assetSize) &&
        (expectedHash == null || expectedHash == meta['hash'])) {
      return file.path;
    }
    return null;
  }

  Future<Map<String, dynamic>> _readMetadata() async {
    try {
      return (jsonDecode(await _metadata.readAsString()) as Map).cast();
    } on Exception {
      return {};
    }
  }

  Future<void> _remember({
    required int length,
    String? validator,
    String? hash,
  }) async {
    final temp = File('${_metadata.path}.tmp');
    await temp.writeAsString(
      jsonEncode({'length': length, 'validator': validator, 'hash': hash}),
      flush: true,
    );
    await temp.rename(_metadata.path);
  }

  Future<String?> run(
    ApkDownloadCancellation cancellation,
    void Function(ApkDownloadProgress) progress,
  ) async {
    final ready = await readyPath();
    if (ready != null || cancellation.cancelled) return ready;
    await file.parent.create(recursive: true);
    final metadata = await _readMetadata();
    final previousHash = metadata['hash'] as String?;
    final hash = expectedHash ?? previousHash;
    final validator = metadata['validator'] as String?;
    var offset = await _part.exists() ? await _part.length() : 0;
    if ((hash == null && validator == null) ||
        (expectedHash != null &&
            previousHash != null &&
            expectedHash != previousHash) ||
        (assetSize != null && offset > assetSize!)) {
      offset = 0;
    }
    final knownLength = (metadata['length'] as int?) ?? 0;
    if (offset > 0 && offset == knownLength && hash != null) {
      return _commit(offset, hash, validator, cancellation);
    }
    final client = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 15);
    cancellation.abort = () => client.close(force: true);
    try {
      if (cancellation.cancelled) return null;
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      request.headers.set(HttpHeaders.userAgentHeader, 'Zync-Android');
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
        if (validator != null)
          request.headers.set(HttpHeaders.ifRangeHeader, validator);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (cancellation.cancelled) return null;
      final etag = response.headers.value(HttpHeaders.etagHeader);
      final nextValidator = etag != null && !etag.startsWith('W/')
          ? etag
          : response.headers.value(HttpHeaders.lastModifiedHeader);
      final int total;
      if (response.statusCode == HttpStatus.partialContent && offset > 0) {
        final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(
          response.headers.value(HttpHeaders.contentRangeHeader) ?? '',
        );
        if (range == null || int.parse(range[1]!) != offset) {
          await _part.delete();
          throw const HttpException('Invalid update download range');
        }
        total = int.parse(range[3]!);
        if (total <= offset ||
            int.parse(range[2]!) != total - 1 ||
            (response.contentLength >= 0 &&
                response.contentLength != total - offset) ||
            (validator != null &&
                nextValidator != null &&
                nextValidator != validator)) {
          await _part.delete();
          throw const HttpException('Update package changed during download');
        }
      } else if (response.statusCode == HttpStatus.ok) {
        total = response.contentLength >= 0
            ? response.contentLength
            : (assetSize ?? 0);
        offset = 0;
      } else if (response.statusCode ==
              HttpStatus.requestedRangeNotSatisfiable &&
          offset > 0) {
        final unsatisfied = response.headers.value(
          HttpHeaders.contentRangeHeader,
        );
        if (unsatisfied == 'bytes */$offset' &&
            (hash != null || nextValidator == validator)) {
          return await _commit(offset, hash, validator, cancellation);
        }
        await _part.delete();
        throw const HttpException('Update package needs a fresh download');
      } else {
        throw HttpException(
          'Update download returned HTTP ${response.statusCode}',
        );
      }
      if (assetSize != null && total != assetSize) {
        throw const HttpException('Update package size does not match release');
      }
      final activeValidator = nextValidator ?? (offset > 0 ? validator : null);
      final sink = await _part.open(
        mode: offset > 0 ? FileMode.append : FileMode.write,
      );
      var received = offset;
      final elapsed = Stopwatch()..start();
      var lastReport = 0;
      var lastFlush = offset;
      try {
        await _remember(length: total, validator: activeValidator, hash: hash);
        progress(ApkDownloadProgress(received, total, 0));
        await for (final chunk in response.timeout(
          const Duration(seconds: 20),
        )) {
          if (cancellation.cancelled) return null;
          if (total > 0 && received + chunk.length > total) {
            throw const HttpException('Update response exceeds package size');
          }
          await sink.writeFrom(chunk);
          received += chunk.length;
          if (received - lastFlush >= 4 * 1024 * 1024) {
            await sink.flush();
            lastFlush = received;
          }
          final now = elapsed.elapsedMilliseconds;
          if (now - lastReport >= 350 || received == total) {
            lastReport = now;
            progress(
              ApkDownloadProgress(
                received,
                total,
                now == 0 ? 0 : (received - offset) * 1000 / now,
              ),
            );
          }
        }
      } finally {
        await sink.close();
      }
      if (received <= 0 || (total > 0 && received != total)) {
        throw const HttpException('Update package download is incomplete');
      }
      return await _commit(received, hash, activeValidator, cancellation);
    } catch (_) {
      if (cancellation.cancelled) return null;
      rethrow;
    } finally {
      cancellation.abort = null;
      client.close(force: true);
    }
  }

  Future<String?> _commit(
    int length,
    String? hash,
    String? validator,
    ApkDownloadCancellation cancellation,
  ) async {
    if (assetSize != null && length != assetSize) {
      throw const HttpException('Update package size does not match release');
    }
    if (hash != null) {
      final actual = await sha256.bind(_part.openRead()).first;
      if (actual.toString() != hash) {
        await _part.delete();
        throw const HttpException('Update package SHA-256 mismatch');
      }
    }
    if (cancellation.cancelled) return null;
    await _remember(length: length, validator: validator, hash: hash);
    await _part.rename(file.path);
    return file.path;
  }
}
