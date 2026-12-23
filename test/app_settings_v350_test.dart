import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';

void main() {
  late Directory directory;
  late File preferences;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zync_settings_');
    preferences = File('${directory.path}/zync_settings.json');
    AppSettings.instance.resetForTest();
  });

  tearDown(() async {
    AppSettings.instance.resetForTest();
    try {
      await directory.delete(recursive: true);
    } catch (_) {}
  });

  test('布局与筛选分别保存固定默认值和最近一次操作值', () {
    final settings = AppSettings.instance;
    settings.rememberLayout = false;
    settings.fixedCameraTier = 1;
    settings.setCameraGalleryZoomTier(3);
    expect(settings.cameraTier, 1);
    expect(settings.cameraGalleryZoomTier, 3);

    settings.rememberLayout = true;
    expect(settings.cameraTier, 3);
    expect(settings.fixedCameraTier, 1);

    settings.rememberFilter = false;
    settings.fixedFilter = 'raw';
    settings.setGalleryFilter('jpg');
    expect(settings.activeFilter, 'raw');
    expect(settings.galleryFilter, 'jpg');
    settings.rememberFilter = true;
    expect(settings.activeFilter, 'jpg');
    expect(settings.fixedFilter, 'raw');

    settings.rememberLayout = false;
    settings.fixedLocalTier = 2;
    settings.setExportedGalleryZoomTier(3);
    expect(settings.localTier, 2);
    expect(settings.exportedGalleryZoomTier, 3);
    settings.rememberLayout = true;
    expect(settings.localTier, 3);
    expect(settings.fixedLocalTier, 2);
  });

  test('下载格式关闭记忆后始终使用固定默认值，取消选择不会改写最近值', () {
    final settings = AppSettings.instance;
    settings.fixedFormat = SyncFormat.jpeg;
    settings.lastFormat = SyncFormat.raw;
    settings.rememberFormat = false;
    expect(settings.syncFormat, SyncFormat.jpeg);
    settings.rememberFormat = true;
    expect(settings.syncFormat, SyncFormat.raw);
  });

  test('恢复相册默认值只影响相册分组，保留下载队列偏好', () {
    final settings = AppSettings.instance;
    settings
      ..fixedCameraTier = 3
      ..cameraGalleryZoomTier = 3
      ..maxPhotoScale = 15
      ..confirmDelete = false
      ..fixedFormat = SyncFormat.raw
      ..notifyDownloads = false;

    settings.resetGallery();
    expect(settings.fixedCameraTier, 0);
    expect(settings.maxPhotoScale, 10);
    expect(settings.confirmDelete, isTrue);
    expect(settings.fixedFormat, SyncFormat.raw);
    expect(settings.notifyDownloads, isFalse);
  });

  test('从 3.4.1 迁移时继承布局、筛选、连接和边拍边传偏好', () async {
    await preferences.writeAsString(
      jsonEncode(<String, Object>{
        'galleryFilter': 'raw',
        'cameraGalleryZoomTier': 3,
        'exportedGalleryZoomTier': 2,
        'autoKeepAlive': false,
        'shootAndTransferEnabled': true,
        'downloadRaw': true,
        'confirmDelete': false,
      }),
    );

    await AppSettings.instance.load(source: preferences);
    final settings = AppSettings.instance;
    expect(settings.galleryFilter, 'raw');
    expect(settings.cameraGalleryZoomTier, 3);
    expect(settings.exportedGalleryZoomTier, 2);
    expect(settings.fixedFilter, 'raw');
    expect(settings.fixedCameraTier, 3);
    expect(settings.fixedLocalTier, 2);
    expect(settings.autoKeepAlive, isFalse);
    expect(settings.shootAndTransferEnabled, isTrue);
    expect(settings.downloadRaw, isTrue);
    expect(settings.confirmDelete, isFalse);
    expect(settings.rememberLayout, isTrue);
  });

  test('单个字段类型损坏时使用该字段默认值并继续读取其他字段', () async {
    await preferences.writeAsString(
      jsonEncode(<String, Object>{
        'cameraPort': 'not-a-port',
        'rememberLayout': 'invalid',
        'doubleTapScale': 999,
        'rawLoadMode': 'invalid',
        'lastFormat': 'raw',
        'maxRetries': 'many',
        'confirmDelete': false,
      }),
    );

    await AppSettings.instance.load(source: preferences);
    final settings = AppSettings.instance;
    expect(settings.cameraPort, AppSettings.defaultCameraPort);
    expect(settings.rememberLayout, isTrue);
    expect(settings.doubleTapScale, 2.2);
    expect(settings.rawLoadMode, RawLoadMode.manual);
    expect(settings.lastFormat, SyncFormat.raw);
    expect(settings.maxRetries, 4);
    expect(settings.confirmDelete, isFalse);
  });

  test('主设置损坏时从原子写入备份恢复', () async {
    await preferences.writeAsString('{broken');
    final backup = File('${preferences.path}.bak');
    await backup.writeAsString(
      jsonEncode(<String, Object>{'galleryFilter': 'unsynced'}),
    );

    await AppSettings.instance.load(source: preferences);
    expect(AppSettings.instance.galleryFilter, 'unsynced');
    expect(AppSettings.instance.fixedFilter, 'unsynced');
  });

  test('连续保存后主设置损坏时恢复上一版有效配置', () async {
    final settings = AppSettings.instance;
    await settings.load(source: preferences);
    settings.maxPhotoScale = 15;
    await settings.save();
    settings.maxPhotoScale = 8;
    await settings.save();

    final backup = File('${preferences.path}.bak');
    expect(await backup.exists(), isTrue);

    await preferences.writeAsString('{broken');
    AppSettings.instance.resetForTest();
    await AppSettings.instance.load(source: preferences);
    expect(AppSettings.instance.maxPhotoScale, 15);
  });

  test('保存后只留下完整主文件，不遗留临时 JSON', () async {
    final settings = AppSettings.instance;
    await settings.load(source: preferences);
    settings.maxPhotoScale = 15;
    await settings.save();

    expect(await preferences.exists(), isTrue);
    expect(await File('${preferences.path}.tmp').exists(), isFalse);
    final decoded =
        jsonDecode(await preferences.readAsString()) as Map<String, dynamic>;
    expect(decoded['maxPhotoScale'], 15);
  });

  test('心跳周期只接受公开选项并随传输设置保存与恢复默认', () async {
    final settings = AppSettings.instance;
    settings.setHeartbeatSeconds(30);
    expect(settings.heartbeatSeconds, 30);
    settings.setHeartbeatSeconds(17);
    expect(settings.heartbeatSeconds, AppSettings.defaultHeartbeatSeconds);

    await settings.load(source: preferences);
    settings.setHeartbeatSeconds(60);
    await settings.save();
    final decoded =
        jsonDecode(await preferences.readAsString()) as Map<String, dynamic>;
    expect(decoded['heartbeatSeconds'], 60);

    settings.resetTransfers();
    expect(settings.heartbeatSeconds, AppSettings.defaultHeartbeatSeconds);
  });
}
