import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zync/engine/update/resumable_apk_download.dart';

void main() {
  late Directory directory;
  late HttpServer server;
  late Uri url;
  final bytes = List<int>.generate(128 * 1024, (index) => index % 251);
  final halfway = bytes.length ~/ 2;
  final checksum = sha256.convert(bytes).toString();
  const validator = '"release-asset"';

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zync_update_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    url = Uri.parse('http://127.0.0.1:${server.port}/release.apk');
  });

  tearDown(() async {
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  ResumableApkDownload newDownload({String? hash, int? assetId}) =>
      ResumableApkDownload(
        directory,
        url,
        assetSize: bytes.length,
        expectedHash: hash,
        assetId: assetId,
      );

  Future<void> sendInterrupted(HttpResponse response) async {
    response.headers.set(HttpHeaders.etagHeader, validator);
    response.contentLength = bytes.length;
    final socket = await response.detachSocket(writeHeaders: true);
    socket.add(bytes.sublist(0, halfway));
    await socket.flush();
    await socket.close();
  }

  test(
    'reopening resumes at the saved offset and reuses the completed APK',
    () async {
      final requests = <String?>[];
      final conditions = <String?>[];
      server.listen((request) async {
        requests.add(request.headers.value(HttpHeaders.rangeHeader));
        conditions.add(request.headers.value(HttpHeaders.ifRangeHeader));
        if (requests.length == 1) {
          await sendInterrupted(request.response);
        } else {
          final response = request.response
            ..statusCode = HttpStatus.partialContent
            ..contentLength = halfway;
          response.headers.set(HttpHeaders.etagHeader, validator);
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $halfway-${bytes.length - 1}/${bytes.length}',
          );
          response.add(bytes.sublist(halfway));
          await response.close();
        }
      });

      final original = newDownload(hash: checksum);
      await expectLater(
        original.run(ApkDownloadCancellation(), (_) {}),
        throwsA(isA<HttpException>()),
      );
      expect(await original.readyPath(), isNull);
      expect(await File('${original.file.path}.part').length(), halfway);

      final reopened = newDownload();
      final progress = <ApkDownloadProgress>[];
      final path = await reopened.run(ApkDownloadCancellation(), progress.add);
      expect(progress.first.fraction, 0.5);
      expect(requests, [null, 'bytes=$halfway-']);
      expect(conditions, [null, validator]);
      expect(await File(path!).readAsBytes(), bytes);
      expect(await newDownload().readyPath(), path);
      expect(await newDownload(assetId: 9).readyPath(), isNull);
      expect(await newDownload().run(ApkDownloadCancellation(), (_) {}), path);
      expect(requests, hasLength(2));
    },
  );

  test(
    'a server ignoring Range restarts without appending to the partial',
    () async {
      final requests = <String?>[];
      server.listen((request) async {
        requests.add(request.headers.value(HttpHeaders.rangeHeader));
        if (requests.length == 1) {
          await sendInterrupted(request.response);
        } else {
          request.response
            ..contentLength = bytes.length
            ..add(bytes);
          await request.response.close();
        }
      });

      final download = newDownload(hash: checksum);
      await expectLater(
        download.run(ApkDownloadCancellation(), (_) {}),
        throwsA(isA<HttpException>()),
      );
      final path = await download.run(ApkDownloadCancellation(), (_) {});
      expect(requests, [null, 'bytes=$halfway-']);
      expect(await File(path!).readAsBytes(), bytes);
    },
  );

  test(
    'a package with a mismatched checksum never becomes installable',
    () async {
      server.listen((request) async {
        request.response
          ..contentLength = bytes.length
          ..add(bytes);
        await request.response.close();
      });
      final download = newDownload(hash: '1' * 64);
      await expectLater(
        download.run(ApkDownloadCancellation(), (_) {}),
        throwsA(isA<HttpException>()),
      );
      expect(await download.readyPath(), isNull);
      expect(await File('${download.file.path}.part').exists(), isFalse);
    },
  );
}
