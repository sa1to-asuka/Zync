import 'package:flutter/widgets.dart';

import 'l10n.dart';

class PortraitText {
  PortraitText(BuildContext context) : _language = context.l10n.localeName;

  final String _language;
  String _pick(String zh, String en, String ja) => switch (_language) {
    'zh' => zh,
    'ja' => ja,
    _ => en,
  };

  String get intensity => _pick('人像总强度', 'Portrait intensity', '人物補正の強さ');
  String get blemishes => _pick('淡化瑕疵', 'Fade blemishes', '肌のムラを軽減');
  String get everyone => _pick('全部人脸', 'All faces', 'すべての顔');
  String face(int index) => _pick('人脸 $index', 'Face $index', '顔 $index');
  String get missingTarget => _pick(
    '未能重新定位选中人脸，请重新选择。',
    'Could not match the selected face. Select a face again.',
    '選択した顔を確認できません。顔を選び直してください。',
  );
  String get showBefore => _pick('看原片', 'Show before', '元の写真を表示');
  String get showAfter => _pick('看效果', 'Show after', '補正後を表示');
  String get reset => _pick('重置人像', 'Reset portrait', '人物補正をリセット');
  String get skinSelection => _pick('美肤选区', 'Skin mask', '美肌マスク');
  String get done => _pick('完成选区', 'Finish mask', 'マスク編集を完了');
  String get protect => _pick('保护', 'Protect', '保護');
  String get restore => _pick('补选', 'Add skin', '肌を追加');
  String get clearSelection => _pick('清除笔触', 'Clear strokes', 'ブラシ跡をクリア');
  String get brushSize => _pick('画笔大小', 'Brush size', 'ブラシサイズ');
  String get maskHint => _pick(
    '蓝色是美肤选区。可涂抹保护细节，或在可靠的脸部范围内补选。',
    'Blue marks the skin mask. Paint to protect details or add skin within the detected face.',
    '青い部分が美肌補正の対象です。塗って細部を保護したり、顔の範囲内で肌を追加できます。',
  );
  String get maskUnavailable => _pick(
    '当前无法生成选区，请重新识别人脸。',
    'Mask unavailable. Try detecting the face again.',
    'マスクを生成できません。顔を再検出してください。',
  );
  String get maskLimit => _pick(
    '当前照片已达到笔触上限，可撤销或清除笔触。',
    'Stroke limit reached. Undo or clear strokes to continue.',
    'ブラシ跡の上限です。取り消すか、クリアしてください。',
  );
}
