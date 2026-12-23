import 'package:flutter_test/flutter_test.dart';
import 'package:zync/core/settings/app_settings.dart';
import 'package:zync/engine/transfer/download_plan.dart';
import 'package:zync/protocol/camera_driver.dart';

CameraFileItem _item(int handle, String name, {int size = 1024}) =>
    CameraFileItem(
      handle: handle,
      storageId: 1,
      format: 0x3801,
      size: size,
      fileName: name,
      captureDate: '20261223T120000',
    );

void main() {
  final jpeg1 = _item(1, 'DSC_0001.JPG', size: 100);
  final raw1 = _item(2, 'DSC_0001.NEF', size: 200);
  final video1 = _item(3, 'DSC_0001.MOV', size: 300);
  final jpeg2 = _item(4, 'DSC_0002.JPG', size: 400);
  final raw2 = _item(5, 'DSC_0002.NEF', size: 500);
  final groups = <DownloadGroupFormats>[
    DownloadGroupFormats(jpeg: jpeg1, raw: raw1, video: video1),
    DownloadGroupFormats(jpeg: jpeg2, raw: raw2),
  ];

  test('JPEG 优先只改变排序，所有 JPEG 都排在 RAW 前面', () {
    final plan = buildDownloadPlan(groups, SyncFormat.jpegFirst);
    expect(plan.items.map((item) => item.handle), <int>[1, 4, 2, 5]);
    expect(plan.totalBytes, 1200);
  });

  test('补齐缺失格式始终跳过完整文件，不受重复下载开关影响', () {
    final downloaded = <int>{jpeg1.handle, raw1.handle, jpeg2.handle};
    final plan = buildDownloadPlan(
      groups,
      SyncFormat.missing,
      includeVideos: true,
      skipDownloaded: false,
      isDownloaded: (item) => downloaded.contains(item.handle),
    );
    expect(plan.items.map((item) => item.handle), <int>[5, 3]);
    expect(plan.skippedCount, 3);
  });

  test('普通双格式下载遵守关闭跳过已下载的选项', () {
    final plan = buildDownloadPlan(
      groups,
      SyncFormat.both,
      skipDownloaded: false,
      isDownloaded: (item) => item.handle == jpeg1.handle,
    );
    expect(plan.items, hasLength(4));
    expect(plan.skippedCount, 0);
  });

  test('视频作为独立选项并追加在所有照片之后', () {
    final plan = buildDownloadPlan(
      groups,
      SyncFormat.both,
      includeVideos: true,
    );
    expect(plan.items.map((item) => item.handle), <int>[1, 2, 4, 5, 3]);
  });

  test('摘要逐格式给出真实文件数、字节数和跳过数', () {
    final summaries = summarizeDownloadPlans(
      groups,
      skipDownloaded: true,
      isDownloaded: (item) => item.handle == jpeg1.handle,
    );
    final jpeg = summaries.singleWhere((s) => s.format == SyncFormat.jpeg);
    final raw = summaries.singleWhere((s) => s.format == SyncFormat.raw);
    expect(jpeg.itemCount, 1);
    expect(jpeg.totalBytes, 400);
    expect(jpeg.skippedCount, 1);
    expect(raw.itemCount, 2);
    expect(raw.totalBytes, 700);
  });
}
