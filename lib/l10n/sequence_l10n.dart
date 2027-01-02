import 'package:flutter/widgets.dart';

import '../engine/capture/camera_sequence_store.dart';

class SequenceText {
  String stage(int index) => switch (index) {
    0 => pick('同步原片', 'Syncing originals', '原本を同期中'),
    1 => pick('解码原片', 'Decoding originals', '原本を読み込み中'),
    2 => pick('对齐并合成预览', 'Aligning and merging preview', '位置合わせとプレビュー合成中'),
    3 => pick('渲染成片', 'Rendering output', 'レンダリング中'),
    _ => pick('保存到相册', 'Saving to gallery', 'アルバムに保存中'),
  };

  String stageFailed(int index) => pick(
    '${stage(index)}失败，请重试。',
    '${stage(index)} failed. Try again.',
    '${stage(index)}に失敗しました。再試行してください。',
  );

  String get draftVideo => pick(
    '360p 预览 · 导出时按所选分辨率生成',
    '360p preview · Export uses the selected resolution',
    '360p プレビュー · 選択した解像度で書き出します',
  );

  String stackFrames(int used, int skipped) => pick(
    '已合成 $used 张 · 跳过 $skipped 张',
    '$used frames merged · $skipped skipped',
    '$used 枚を合成 · $skipped 枚を除外',
  );

  String estimatedSize(int width, int height) => pick(
    '预计原尺寸输出 $width × $height',
    'Estimated full-size output $width × $height',
    '原寸出力の目安 $width × $height',
  );

  String get superPixelsFrameCount => pick(
    '超分辨率至少需要 7 张通过对齐的照片。',
    'Super-resolution needs at least 7 aligned photos.',
    '超解像には位置合わせ済みの写真が7枚以上必要です。',
  );

  String get superPixelsSize => pick(
    '当前原片尺寸不足以输出超过 1 亿像素。',
    'The source dimensions are too small for an output over 100 MP.',
    '原本の寸法が1億画素超の出力に足りません。',
  );

  String get pixels => pick('像素堆栈', 'Pixel stack', 'ピクセルスタック');
  String get starTrails => pick('星轨模式', 'Star trails', '星の軌跡');
  String get starHint => pick(
    '选择 2–512 张同尺寸照片。',
    'Select 2–512 photos of the same size.',
    '同じ寸法の写真を2〜512枚選択してください。',
  );
  String get pixelHint => pick(
    '选择 2–64 张同尺寸照片。',
    'Select 2–64 photos of the same size.',
    '同じ寸法の写真を2〜64枚選択してください。',
  );
  String get play => pick('播放', 'Play', '再生');
  String get pause => pick('暂停', 'Pause', '一時停止');
  String get compose => pick('序列合成', 'Compose sequence', 'シーケンスを合成');
  SequenceText.of(BuildContext context)
    : _language = Localizations.localeOf(context).languageCode;
  final String _language;
  String pick(String zh, String en, String ja) => switch (_language) {
    'zh' => zh,
    'ja' => ja,
    _ => en,
  };
  String get createGroup => pick('创建照片组', 'Group photos', '写真をグループ化');
  String createMessage(int count) => pick(
    '将选中的 $count 张照片合为一组？',
    'Group the $count selected photos?',
    '選択した $count 枚の写真をグループ化しますか？',
  );
  String get expand => pick('展开照片组', 'Expand photo group', '写真グループを展開');
  String get collapse => pick('折叠照片组', 'Collapse photo group', '写真グループを折りたたむ');
  String get selectSameCard => pick(
    '请选择同一张相机卡上的两张或更多照片',
    'Select at least two photos from the same card',
    '同じカードから写真を2枚以上選択してください',
  );
  String get cancel => pick('取消', 'Cancel', 'キャンセル');
  String get failed => pick(
    '操作失败，请重试',
    'The operation failed. Try again.',
    '操作に失敗しました。再試行してください。',
  );
  String get video => pick('视频合成', 'Make video', '動画を作成');
  String get focus => pick('对焦堆栈', 'Focus stack', '深度合成');
  String get exposure => pick('曝光融合', 'Exposure blend', '露出合成');
  String get stars => pick('星空堆栈', 'Star stack', '星空スタック');
  String get split => pick('拆散照片组', 'Ungroup photos', 'グループを解除');
  String get cover => pick('设为封面', 'Set cover', 'カバーに設定');
  String get remove => pick('移出本组', 'Remove from group', 'グループから除外');
  String get preview => pick('生成预览', 'Generate preview', 'プレビューを生成');
  String get export => pick('导出', 'Export', '書き出す');

  String get videoUnsupported => pick(
    '设备不支持此分辨率与帧率组合',
    'This resolution and frame rate are unavailable',
    'この解像度とフレームレートの組み合わせは使用できません',
  );
  String get alignmentFailed => pick(
    '可对齐的照片不足，请选择构图一致的原片',
    'Too few frames aligned. Choose photos with matching framing.',
    '位置合わせできる写真が不足しています',
  );
  String get saved => pick('已导出到相册', 'Saved to the gallery', 'アルバムに書き出しました');
  String get hold => pick('每张停留', 'Hold per photo', '1枚の表示時間');
  String get crop => pick('裁切填满', 'Crop to fill', '画面いっぱいに切り抜く');
  String get raw => pick('优先使用 RAW', 'Prefer RAW originals', 'RAW 原本を優先');
  String get stackHint => pick(
    '选择 2–16 张同尺寸照片。',
    'Select 2–16 photos with matching dimensions.',
    '同じ寸法の写真を2〜16枚選択してください。',
  );
  String get exportFull =>
      pick('导出原尺寸堆栈', 'Export full-resolution stack', '原寸で書き出す');
  String get exportPreview =>
      pick('导出预览尺寸', 'Export at preview size', 'プレビューサイズで書き出す');
  String get superPixels => pick(
    '重建并导出 1 亿像素以上',
    'Reconstruct and export over 100 MP',
    '1億画素超で再構成して書き出す',
  );
  String get superPixelsFailed => pick(
    '无法完成超分辨率重建。请使用同一静止场景、且具有不同亚像素偏移的原片，或使用原尺寸导出。',
    'High-resolution reconstruction could not finish. Use source photos of a stationary scene with varied subpixel shifts, or export at original size.',
    '超解像の再構成に失敗しました。微小なずれの異なる静止シーンの原画を使うか、元のサイズで書き出してください。',
  );
  String get fullFailed => pick(
    '原尺寸导出失败，可尝试导出预览尺寸。',
    'Full-resolution export failed. Preview-size export is available.',
    '原寸での書き出しに失敗しました。プレビューサイズで書き出せます。',
  );

  String title(CameraSequenceKind kind) => switch (kind) {
    CameraSequenceKind.interval => pick('间隔拍摄', 'Interval capture', 'インターバル撮影'),
    CameraSequenceKind.focus => focus,
    CameraSequenceKind.exposure => exposure,
    CameraSequenceKind.burst => pick('连拍', 'Burst', '連写'),
    CameraSequenceKind.pixelShift => pick('像素偏移', 'Pixel shift', 'ピクセルシフト'),
    CameraSequenceKind.manual ||
    CameraSequenceKind.excluded => pick('照片组', 'Photo group', '写真グループ'),
    CameraSequenceKind.cadence => pick(
      '相似序列',
      'Matching sequence',
      '類似写真の連続撮影',
    ),
  };
}
