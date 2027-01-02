# Zync

<p align="center">
  <img src="assets/icons/zync_logo.svg" width="112" height="112" alt="Zync ロゴ" />
</p>

<p align="center">
  <strong>Nikon Z シリーズ向けの無線／USB 連携・AI 撮影／補正・オンデバイス AI レタッチ＆消去・物理フィルム・ウォーターマークスタジオ。</strong>
</p>

<p align="center">
  <a href="README.md">English</a> |
  <a href="README.zh-CN.md">简体中文</a> |
  <a href="README.ja.md">日本語</a>
</p>

Zync は Nikon Z シリーズ（Z 30 / Z 50II / Z fc / Z f / Z 6 / Z 8 など）の撮影から仕上げまでを一つの流れにまとめた、Flutter ＋ Kotlin/C++ 製のオープンソースフォトスタジオです。Wi-Fi PTP/IP（カメラ AP / LAN STA モード両対応）または USB OTG PTP でカメラと直接通信し、ライブビュー遠隔撮影、AI 構図コーチ、レジューム対応転送、カメラ内 `.NP3` ピクチャーコントロール 208 種＆クラウド 11 シーンサンプル、16-bit RAW・SpektraFilm 分光フィルム処理、オンデバイス AI レタッチ＆消去スタジオ（人物 15 項目ウェーブレット/468 点美肌、PatchMatch/LaMa マジック消去、ゆがみ補正、MODNet/BiRefNet FP16 切り抜き）、AI スマート補正、自由配置ウォーターマーク、JPG/NEF 混在コラージュまでを完結。メーカーアカウントや専用 SDK は一切不要です。

Zync 4.0.0 では、スマートフォンとタブレットの画面をガラス質感の暗室デザインに更新し、ビューアと編集画面を改善しました。効果を保存できる設定も追加しました。

Zync 4.0.1 では、端末レイアウトの設定、スマートフォンでの写真閲覧時の縦向き固定、撮影時転送スイッチの配色統一を追加しました。Bluetooth の GPS 同期を改善し、写真詳細に EXIF の座標を表示します。カメラ内アルバムは差分更新に対応しました。

- プロジェクト: <https://github.com/sa1to-asuka/Zync>
- バージョン: `4.2.0+37`
- ライセンス: MIT
- 主な対象プラットフォーム: Android（スマートフォン／タブレット 2 ペイン対応）
- 対応言語: English / 简体中文 / 日本語

## 機能概要

| 分野 | Zync でできること |
| --- | --- |
| カメラ接続 | Wi-Fi PTP/IP（AP＋STA）、USB OTG PTP、BLE GPS `0x2007` 位置情報注入 |
| AI 構図コーチ 2.0 | BYOK ビジョン／推論モデルが雑然とした画面から最適なトリミング範囲と縦横比を発見し、光線・構図・タイミングの助言、ワンタップ AF、露出/`.NP3` 同期を実行 |
| 撮影台（ライブビュー） | ライブビュー、リモートシャッター、露出スライダー、タップ／マニュアルフォーカス、インターバル撮影、ブラケット撮影、カメラ内 HDR、録画制御、ピーキング、ゼブラ、ヒストグラム |
| ギャラリー＆転送 | 日付グループとシンプルな 1:1 フォトウォール、保存可能なレイアウト／フィルター設定、写真 EXIF・Nikon MP4/MOV 動画の撮影日時自動判別、領域デコード高精細閲覧、NEF/NRW 埋め込み JPEG の分割プレビュー、512 KB レジューム転送と `0x9431` 4 GiB 超動画、実バイト追跡の転送キュー 2.0、豊富なダウンロード形式選択、撮影同時転送、フォアグラウンド維持、JPG/PNG/NEF 混在コラージュ |
| 設定センター | 「アルバムと閲覧」「ワイヤレスと転送」を独立表示し、固定既定値と前回選択を分離、グループ単位リセット、即時反映、3.4.1 からの安全な移行に対応 |
| オンデバイス AI レタッチ | 人物美肌 15 項目（ML Kit 468 点顔メッシュ＋C++17 3 帯域ウェーブレット美肌＋5 プリセット）、マジック消去（マルチスケール PatchMatch テクスチャ合成＋LaMa 512 AI 消去、ブラシ／投げ縄、`1.0×–5.0×` ピンチ拡大、2.5× 拡大鏡ルーペ）、ゆがみ補正、MODNet/BiRefNet FP16 背景ボケ・切り抜き（ModelScope 優先＋6 スレッド分割高速オンデマンド取得） |
| AI スマート補正 2.0 | 縮小プレビューと Zync 内蔵フィルター・SpektraFilm・プリセット一覧を AI に送り、最適な 3 案と微調整パラメーターを提案。長押し比較や自然言語微調整に対応 |
| ウォーターマーク | 6 タブ統合ワークベンチ（フレーム／プリセット／フィルム／レタッチ／ノイズ除去／ジオメトリ）、16 種類のテンプレート、詳細パラメータ編集、自由配置アートテキスト・SVG ロゴ、クラウド商用可中国語フォント、SpektraFilm 20 種物理フィルム |
| ピクチャーコントロール | 8 カテゴリ **208 種**の内蔵レシピ（`1dlut-z30-filters` 121 種収録）、「お気に入り」優先表示、**GitHub クラウド 11 シーン高精細サンプル**（APK 容量ゼロ、SHA-256 二層キャッシュ検証、Isolate 非同期ゼロ遅延描画）、PTP/IP 経由の C1–C9 読み書き（Flexible Color 0310 変換対応）と 257 点トーンカーブ確認 |
| 動画エディター | マルチクリップタイムライン、`.cube` 3D LUT、キーフレーム、ウェーブフォーム／ベクトルスコープ／ヒストグラム、1080p/4K 書き出し |
| 導入＆セキュリティ | 4 ステップオンボーディング、非侵入型オンデマンド API キー設定ガイド、Android Keystore（AES-256-GCM）暗号化保存、AP 接続時のモバイル回線バイパス、SHA-256 更新検証 |

## AI エンジン（BYOK）

Zync は **OpenAI 互換** と **Anthropic 互換** の双方に対応し、ご自身の API キーでクラウド **AI 構図コーチ** と **AI スマート補正** を利用できます（オンデバイスのオフライン ONNX Runtime / Google ML Kit レタッチ・消去モデルとは完全に独立して動作します）：

- **クイックプリセット**: DeepSeek 公式、Alibaba Bailian (Qwen-VL)、Zhipu (GLM-4V)、SiliconFlow、Volcengine Ark、Google Gemini、OpenAI 公式、Anthropic Claude、OpenRouter、ローカル Ollama。
- **カメラ AP 接続時のモバイル回線バイパス**: カメラの Wi-Fi AP に接続中も Android `CellularHttpBridge` で AI リクエストのみ 4G/5G 経由で送信し、カメラ接続を維持します。
- **テキスト専用モデル橋渡し＆JSON 自動修復**: テキスト専用モデル（`deepseek-chat` / `deepseek-reasoner` 等）が画像入力を拒否した場合、ローカルで 3×3 空間輝度・色・Sobel エッジ計測値へ自動変換して推論を続行し、途切れた JSON や `<think>` ブロックも安全に復旧します。

## 接続モード

### Wi-Fi PTP/IP

**カメラ AP モード**（カメラが作成するアクセスポイントへの直接接続）と **LAN STA モード**（`_ptp._tcp` Bonjour 検出と無線ペアリング手順による同一 LAN 内接続）の双方に対応します。Command と Event に分かれた TCP チャネルを使用し、ポート、ハートビート間隔、`0x000D` キープアライブ確認を設定して転送中のカメラ休止を防ぎます。

### USB PTP

USB OTG ケーブルでカメラを接続し、カメラ側を PTP モードに設定します。Zync は Android USB Host API を使用して標準の Still Image セッションを開き、カメラの閲覧、イベント受信、ファイル転送を行います。USB 転送は Wi-Fi と共通の転送キューと書き出し履歴を使用します。

### Bluetooth LSS

Bluetooth Low Energy の LSS 経路は実験的機能で、既定では非表示です。通常の Wi-Fi または USB 転送には必要ありません。

## 主な機能

### 撮影台（ライブビュー）

- Wi-Fi PTP/IP または USB PTP でカメラのライブビューを取得し、スマートフォンからシャッターを切れます。
- 露出モード、絞り、シャッター速度、ISO、露出補正を読み書きします。書き込み後は必ず読み戻して比較するため、カメラが黙って無視した変更を「成功」として表示しません。
- 画面をタップしてフォーカスポイントを移動するか、フォーカスボタンで中央に合わせます。
- 撮影の成否はカメラのオブジェクト一覧に新しいハンドルが現れたかで判定し、シャッターの応答コードでは判定しません。タイムアウトは「完了していない可能性」として提示し、自動再試行は行いません。
- 撮影した写真は既存の「撮影と同時に転送」スイッチで自動的に転送キューへ入れられます。
- 絞り・シャッター速度・ISO・露出補正はスライダーで調整します。ドラッグ中は値のプレビューのみで、指を離したときに一度だけカメラへ書き込みます。
- 現在の露出モードで変更できる項目だけが操作可能です。A モードではシャッター速度と ISO がグレー表示になり、理由も表示します。
- フォーカスピーキング、ゼブラ、輝度ヒストグラム、構図グリッド、ガイド線は端末側でプレビューから計算され、書き出した写真には影響しません。
- マニュアルフォーカスの矢印を押し続けるとピントを移動でき、AF ボタンで実際のオートフォーカスを実行します。
- インターバル撮影：間隔・枚数・開始までの待ち時間を決めて自動撮影します。撮影後の自動転送もそのまま使えます。
- カメラ内 HDR：本体が2枚撮って1枚の JPEG に合成します（`0xD130`–`0xD133`）。元画像をカードに残すこともできます。
- ブラケット／フォーカススタッキングの後、アプリ内で1枚に合成できます。元画像は常にカメラのカードに残り、合成画像は共有向け解像度で指定フォルダーに保存されます。
- 静止画／動画モードの切り替えとアプリからの録画開始・停止。REC タイマーとステレオ音声レベルを表示し、本体の赤い録画ボタンで操作した場合もライブビューヘッダの録画フラグで同期します。
- 露出ブラケット：EV／シャッター／ISO の3軸から選び、枚数とステップを指定。正常終了・途中停止・書き込み拒否のいずれでも元の値に戻します。
- フォーカスブラケット：一定ステップでフォーカスを送りながら連写し、完了後に起点へ戻すこともできます。
- スマートフォンではホームのグリッドから全画面で開くツール、タブレットではサイドパネル付きの 2 ペイン作業画面になります。ライブビューとリモート撮影は Nikon Z 30 で検証済みです。他の機種では動作が異なる場合があり、画面にもその旨を表示します。

### カメラギャラリー

- **日付グループ降順タイムライン**：カメラカードと書き出し済みの両タブで、撮影日／更新日ごとに新しい順でグループ表示します（当年は `12月17日`、年をまたぐ写真は `2025年12月1日`、日付不明は下部の「日付不明」へ分類）。
- **シンプルな 1:1 フォトウォール**：カード上のファイル名（`DSC_0253.JPG` 等）・ファイルサイズ（`6.4 MB` 等）・重複した「書き出し済み」／「未同期」バッジを廃止し、`RAW`/`JPG+RAW`/`MP4`・同期済みマーク・編集状態バッジのみを控えめに表示します。
- **カード容量プログレスバー**：標準 PTP `GetStorageInfo (0x1005)` で容量と空き領域を取得し、上部に `5.4GB/256GB` のように使用量とプログレスバーを表示します（デュアルスロット合算・削除後自動更新・非対応時は自動非表示）。
- **快適な複数選択と更新**：日付セクションを跨いだ長押しドラッグ選択、選択モード中の日付ヘッダー右側の「当日全選択／解除」、書き出し済みタブの引っ張り更新に対応します。
- NEF・NRW はローカルプレビュー、カメラのサムネイル、または PTP で分割取得した埋め込み JPEG で閲覧できます。RAW 単独ではプレビューを拡大し、JPEG＋RAW では JPEG を等倍表示します。RAW 本体はダウンロードや RAW 現像で利用できます。
- `BitmapRegionDecoder` で表示領域だけをデコードし、従来の 2048 ピクセル制限を解除します。8 種類の EXIF 方向、設定可能なダブルタップ倍率と最大倍率、隣接写真の先読みに対応し、実 100% ピクセル表示と、本画像差し替え時の表示位置維持を実現します。
- シングルタップ、ピンチ、ダブルタップ、横ページ送り、全体表示からの下スワイプ終了を統合制御します。JPEG のみ／RAW のみ／JPEG+RAW／JPEG 優先／不足形式のみを選択でき、件数・推定容量・スキップ件数を事前表示します。
- 接続カメラ対応時はローカル／カメラ側削除が可能で、ビューア右上の「現像」から編集画面へ遷移、JPG / PNG / NEF 混在のコラージュ作成（動画自動スキップ）にも対応します。

### 転送エンジン

- `GetPartialObject` を使用し、512 KB 単位でストリーミング転送します。
- 転送キュー 2.0 はタスク順、続きのバイト位置、一時停止・再試行状態を保存し、アプリ終了や再接続後も正確な位置から再開します。ObjectHandle はストレージ、ファイル名、撮影日時、サイズで再照合し、一意に決まらない場合は推測しません。
- 全体と現在ファイルを実バイトで表示し、速度・残り時間・転送済み容量をリアルタイム更新します。転送中／待機中／失敗／完了に分け、待機順のドラッグ変更、写真の優先指定、項目単位の一時停止・再開・取消・再試行に対応します。
- 4 GiB を超えるファイルは `0x9431 GetPartialObject64` に切り替え、長い動画が 32 ビット境界で切れないようにします。
- Wi-Fi 切断や USB 抜去ではキューの内容とユーザー指定の一時停止を保持し、再接続後に Handle を更新して続行可能なタスクを再開します。一時エラーは回数制限付きのバックオフ再試行、容量不足・権限・元ファイル消失は具体的な対処を表示します。
- ダウンロード前に空き容量を確認し、一時ファイルと最終ファイルの長さを検証します。ストレージ・ファイル名・撮影日時・サイズ・取得元で重複を判定し、ローカル破損時は再取得できます。
- バックグラウンド転送はフォアグラウンドサービスと進捗通知で維持され、画面ロックやアプリ切り替え後も継続できます。
- `ObjectAdded` イベントを監視し、撮影後の自動転送を任意で有効にできます。
- 書き出した写真は `/DCIM/Zync` に保存され、書き出し履歴に記録されます。

### ウォーターマークスタジオ

- 誤スワイプを防止した横長 6 タブワークベンチ（**フレーム／プリセット／フィルム／レタッチ／ノイズ除去／ジオメトリ**）を採用し、スライダー調整やモデル選択中の意図しないページ切り替えを防ぎます。
- ぼかし枠、ポラロイド風ペーパー、ダークグラス、雑誌風キャプション、フィルムパーフォレーション、グラデーションキャプション、ミニマルラインなど、16 種類のレイアウトを用意しています。
- 枠の比率、アクセントカラー、カード色、角丸、不透明度、書体、余白を調整でき、自由ドラッグ・拡大縮小・回転に対応したアート文字や SVG ブランドロゴレイヤーを配置できます（内蔵 SIL OFL 欧文 4 書体＋クラウド中国語アートフォント 6 書体）。
- カメラ機種、レンズ、露出情報、GPS、撮影日を個別に表示／非表示でき、EXIF 自動読み込みと書き出し時の EXIF 書き戻しに対応（JPEG 95/92/85 および PNG 出力）。
- 「フィルムプリセット」と「パラメーター調整」を統合した**プリセット調整**パネル：上部プリセットストリップ、折りたたみ式のパラメーターグループ、250ms のスムーズなプリセット遷移、自作プリセットの保存・名前変更・上書き・削除に対応。
- **フィルムシミュレーション**は [spektrafilm](https://github.com/andreavolpato/spektrafilm) の物理エンジンを独立ネイティブ移植：20 種類の実フィルム、8 種類の印画紙、ネガ直接スキャン、実測 H&D 濃度曲線、DIR カプラー、ハレーション、銀塩粒子、引き伸ばし機のフィルターバランスに対応。

### 端末内写真ノイズ除去

Build 27 では 384 ピクセルのタイルと 256 ピクセルの移動幅で重複推論を減らし、入出力バッファを再利用します。CPU は 2 スレッドで待機時のスピンを無効化し、システムの温度状態とバッテリー温度に応じて負荷を抑えます。過熱時は一時停止し、冷却後に自動再開します。重みと元の解像度は変更しません。PC 上のベンチマークでは従来の 4 スレッド構成より画素あたりの処理時間が約 35% 減りました。端末上の速度や温度の実測値ではなく、冷却待ちは総処理時間を延ばします。

**ウォーターマーク → ノイズ除去**（レタッチとジオメトリの間）で有効化し、強度を調整して書き出します。公式 **SCUNet 実写 PSNR** 重み（約1795万パラメータ、約71 MiB ONNX）を同梱し、ONNX Runtime CPU でオフラインのフル解像度推論を行います。タイルを内部グリッドに合わせ、重複領域を加重合成します。プレビュー・強度調整・部分比較は処理済み画像を再利用します。初回処理は数分かかる場合があり、端末実測値は未確認です。NEF/NRW は LibRaw で完全にデコードした後の RGB AI 処理で、Bayer RAW モデルや埋め込み JPEG の処理ではありません。**元画像を見る → 領域をタップ** で正方形の左右比較を開き、どちらかをドラッグすると両側が同じ領域に移動します。中立 RAW 書き出しではデコード結果をキャッシュし、中間 PNG/JPEG 変換を省きます。FFDNet・NAFNet・MIRNetv2・ncnn は研究参考です。

### オンデバイス AI レタッチ＆消去スタジオ

- **人物美肌レタッチ（3 カテゴリ × 15 項目調整 + 5 プリセット）**：Google ML Kit のオフライン 468 点 3D 顔メッシュと C++17 3 帯域ウェーブレット美肌パイプラインにより、毛穴の自然な質感を保ったまま肌トラブルやテカリを抑えます。**美肌均一**（ウェーブレット美肌・肌のムラを軽減・美白トーン・血色感・テカリ軽減・ノイズ低減）、**パーツ補正**（クマ軽減・ほうれい線軽減・瞳輝き・歯のホワイトニング・ナチュラルリップ）、**輪郭小顔**（小顔・アゴ先補正・デカ目・鼻筋すっきり）および 5 種プリセット（`元画像 / ナチュラル肌 / クール透明感 / 立体小顔 / メンズ清潔`）を搭載。 集合写真では全員または一人を選択でき、人物補正の強さをまとめて調整できます。
- **マジック消去（テクスチャ合成＋LaMa AI）**：C++17 マルチスケール Coarse-to-Fine PatchMatch テクスチャ合成（オフライン・モデル不要でモザイク状のぼやけを防止）と ONNX Runtime `LaMa 512` の二系統エンジンを搭載。**ブラシ／投げ縄**切替、AI 複数ストローク一括適用、キャンバス **1.0×–5.0× ピンチ拡大・移動**、指位置を自動回避する **2.5× 拡大鏡ルーペ**に対応。
- **ゆがみ補正**：押し出し・縮小・膨張の 3 種ブラシで、半径・強度を調節しながら細部の輪郭を微調整できます。
- **被写体切り抜き＆背景ボケ（MODNet + BiRefNet FP16）**：`MODNet 人物（24.7 MB）` と汎用高精度 `BiRefNet 高精細 FP16（109.2 MB）` をサポート。被写体抽出後、背景ボケ強度・被写体露出・背景露出の調整や、白背景・グレー・証明写真ブルー・透過へのワンタップ切替が可能です。
- **高速オンデマンドモデル管理**：大容量 AI モデルは APK に同梱せず、アプリ専用領域へオンデマンド保存します。`MODNet` と `BiRefNet FP16` は高速ミラー（ModelScope 等）を優先し、複数ミラー速度競合・**6 スレッド HTTP `Range` 分割並列ダウンロード**・`MB/s` リアルタイム速度表示・ローカル `.onnx/.ort` 読み込み・最大 10 ステップのアンドゥ／リドゥに対応。

### ピクチャーコントロール

- PTP/IP（`0x90CC` / `0x90CD`）経由でカメラ内カスタムピクチャーコントロールを読み書きし、C1–C9 スロットへ書き込んで読み戻し検証します。
- 8 カテゴリ **208 種**の内蔵レシピ（`1dlut-z30-filters` 全 121 種を含む）、「お気に入り」優先表示・削除・ワンタップ復元、ローカル NP3/NCP ライブラリ管理（ファイル／WeChat／QQ 読み込み、名前変更、共有、C1–C9 一括割り当て）に対応します。
- 保存済みスロットをカメラの現在のピクチャーコントロール（`0xD200`）として有効化、カメラ側スロットのバックアップ、Flexible Color（0310）レシピの標準 NP3 変換に対応します。
- **GitHub クラウド 11 シーン高精細サンプル**（APK 容量増加ゼロ、バージョン＋SHA-256 二層キャッシュ整合、バックグラウンド `compute` Isolate 描画＋GPU `ColorMatrix` 即時切替によるゼロ遅延プレビュー）上で、左右ドラッグ比較と 257 点トーンカーブを確認できます。

### 動画エディター

- 複数クリップのタイムラインでトリム、並べ替え、連結、チャプターマーカーに対応します。
- 露出、階調、カラーホイール、キーフレームによるグレーディングと `.cube` LUT。
- ウェーブフォーム、ベクトルスコープ、RGB パレード、ヒストグラムのスコープ表示。
- 1080p / 4K を H.264 または HEVC で書き出し。HDR 入力は SDR にトーンマップします。

### カラー調整と写真編集

- フィルム風のカラーグループとクラシックなルックを適用できます。
- 露出、コントラスト、ハイライト、シャドウ、色温度、色合い、彩度、シャープネス、ビネット、粒子を微調整できます。
- カラー調整とウォーターマークを同じ書き出し処理で組み合わせられます。
- 保存前に編集結果と元画像を比較できます。

### レスポンシブ UI と戻る操作

- ダーク、ライト、システム連動のテーマに対応します。
- スマートフォンの狭い画面では下部ナビゲーション、600 dp 以上では左側ナビゲーションに切り替わります。
- 戻る操作では、まずエディタやダイアログを閉じ、次に選択状態などを解除し、「接続」タブへ戻ります。ホームで 2 回連続して戻るとアプリを終了します。

### 設定センター

- **アルバムと閲覧**では、カメラ／ローカルのレイアウト、固定フィルター、ダブルタップ倍率、最大倍率、高精細プレビュー自動読込、隣接写真先読み、RAW 読み込みタイミング、RAW 高速プレビュー、削除確認を個別に設定できます。
- **ワイヤレスと転送**では、接続維持とハートビート、手動同期形式と確認、記憶切り替え、中断復旧、自動再試行、完了通知、撮影同時転送、RAW 同期を設定できます。
- 各記憶スイッチは固定既定値と最後に確定した選択を分離します。記憶オフでは固定既定値を使用し、設定画面での変更は現在の記憶値も更新します。ダウンロード選択をキャンセルしても前回確定した形式を保持します。
- リセットは現在のグループだけに適用されます。3.4.1 の接続・撮影同時転送・レイアウト・フィルター設定を引き継ぎ、不足または不正な項目には安全な既定値を使用します。

## 使用手順

1. Nikon Z シリーズカメラの Wi-Fi を有効にするか、USB OTG ケーブルで接続します。
2. **接続**を開き、Wi-Fi PTP/IP または USB PTP セッションを確立します。
3. **カメラギャラリー**でファイルを選択し、転送キューに追加します。
4. **ウォーターマークスタジオ**でテンプレート、カラー調整、カスタム署名を適用します。
5. 完成した JPEG をスマートフォンへ書き出します。

## 互換性

- Nikon Z シリーズのミラーレスカメラを対象としています。
- Android 7.0（API 24）以降。
- Wi-Fi モードではカメラ AP ホットスポットおよび同一 LAN 上の STA ネットワーク接続（対応機種）に対応します。
- USB モードでは、スマートフォンの OTG 対応と、カメラ側の標準 PTP Still Image インターフェースおよび Bulk IN/OUT エンドポイントが必要です。
- 動作はカメラ機種、ファームウェア、ケーブル、Android の USB コントローラによって異なる場合があります。実機でのフィードバックを歓迎します。
- iOS とデスクトップ環境は十分に検証されていません。

Zync は独立したサードパーティ製プロジェクトです。Nikon との提携関係はなく、Nikon の専用 SDK も使用していません。「Nikon」「Z SERIES」などの名称は互換性を説明する目的でのみ使用しています。各商標はそれぞれの権利者に帰属します。

## 必要環境

- Dart 3.0 以降を含む Flutter SDK。プロジェクトの宣言上の最低バージョンは Flutter 3.10 です。
- Android compile SDK 36。
- JDK 17。
- ネイティブ LibRaw・SpektraFilm・C++17 レタッチエンジン用の Android NDK `28.2.13676358` および CMake `3.22.1`。

## はじめに

```bash
git clone https://github.com/sa1to-asuka/Zync.git
cd Zync
flutter pub get
flutter run
```

## ビルド

スマートフォンには容量の小さい ABI 分割版（`arm64-v8a` 約 95 MB、`armeabi-v7a` 約 80 MB）を推奨します。汎用 APK は約 224 MB です（大容量 ONNX モデルおよび 11 種のクラウドサンプル画像は APK に同梱せずオンデマンド取得します）。

```bash
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
flutter build apk --release --target-platform android-arm,android-arm64
```

出力先:

```text
build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
build/app/outputs/flutter-apk/app-release.apk
```

### Windows のビルドパス

プロジェクトパスに非 ASCII 文字が含まれる場合、`subst` で ASCII ドライブ文字を割り当ててからビルドしてください。

```powershell
subst S: "D:\path\to\Zync"
Set-Location S:\
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

### リリース署名

`android/key.properties` がない場合、ローカルテスト用に Debug 署名へフォールバックします。APK を配布する前にリリース用 keystore を設定してください。

```bash
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties
```

`android/key.properties` に生成したパスワードとパスを記入します。このファイルと `*.jks` は Git の対象外です。

### インストールできない場合

公開パッケージは `Zync-release-<ver>-arm64-v8a.apk`（64 ビット端末推奨）、`Zync-release-<ver>.apk`（ARM 汎用版）、`Zync-release-<ver>-armeabi-v7a.apk`（旧 32 ビット端末）です。

Android がインストールを拒否する場合:

1. 異なる署名鍵でビルドされた古い Zync が残っている場合は先にアンインストールしてください。
2. 使用するブラウザやファイルマネージャーに「不明なアプリのインストール」を許可してください。
3. 端末の CPU アーキテクチャに合った ABI パッケージを選択してください。

### リリース資産と更新の整合性

Zync は <https://github.com/sa1to-asuka/Zync/releases> を確認します。APK と SHA-256 ファイルを公開してください。

```text
Zync-release-4.0.1.apk
Zync-release-4.0.1-arm64-v8a.apk
Zync-release-4.0.1-armeabi-v7a.apk
Zync-release-4.0.1.apk.sha256
Zync-release-4.0.1-arm64-v8a.apk.sha256
Zync-release-4.0.1-armeabi-v7a.apk.sha256
```

チェックサムファイルは対応する APK 名を使用します:

```text
<sha256>  Zync-release-4.0.1.apk
<sha256>  Zync-release-4.0.1-arm64-v8a.apk
<sha256>  Zync-release-4.0.1-armeabi-v7a.apk
```

アプリ内アップデーターはインストール前にチェックサムを検証し、一致しない場合はインストールを中止します。

### テストと静的解析

```bash
flutter test
dart analyze
```

## プロジェクト構成

```text
zync/
├── assets/
│   ├── fonts/               内蔵欧文アートフォント
│   ├── icons/               アプリアイコン・カメラブランド SVG ロゴ
│   └── recipes/             内蔵 NP3 / 1dlut-z30-filters レシピ集
├── cloud_assets/pc_preview/ GitHub ホストの 11 シーン高精細サンプル画像とマニフェスト
├── android/                 Android ホスト、USB PTP、BLE、ONNX/ML Kit 連携、C++ RAW/レタッチエンジン
├── lib/
│   ├── core/                定数、設定、テーマ、共通ユーティリティ
│   ├── protocol/            PTP/IP、USB PTP、カメラドライバー層
│   ├── engine/              転送、AI、オンデバイス補正、ピクチャーコントロール、ウォーターマーク、動画、更新ロジック
│   └── ui/                  画面、ウィジェット、レスポンシブナビゲーション
├── test/                    単体・ウィジェット・デザイン整合性テスト
├── docs/                      プロトコル資料とリリースノート
└── pubspec.yaml
```

プロトコル層、エンジン層、UI 層は分離されています。カメラ機能はドライバーインターフェースを通じて公開されるため、UI 層へ依存させずに新しい転送方式や機種対応を追加できます。

## プロトコル参考資料

Wi-Fi と USB の転送は、公開されている Picture Transfer Protocol のモデルに従っています。

- ISO 15740 / PIMA 15740: PTP の操作、データセット、応答、USB Bulk-Only コンテナ。
- [gPhoto PTP/IP ドキュメント](http://www.gphoto.org/doc/ptpip.php): PTP/IP のパケット種別、ハンドシェイク、データフェーズの構成。
- [Android USB Host API](https://developer.android.com/guide/topics/connectivity/usb/host): USB デバイス検出、インターフェース、エンドポイント、バルク転送。
- [libgphoto2](https://github.com/gphoto/libgphoto2): PTP/IP と Nikon の操作動作に関する公開資料。

実装上の補足は `docs/protocol-sources.md` にあります。Zync のプロトコル実装には、第三者のソースコードをコピーした部分はありません。

## オープンソース謝辞

以下のプロジェクトのメンテナーとコントリビューターに感謝します。各プロジェクトの著作権とライセンスは、それぞれの作者に帰属します。

### 主要プロジェクトとプロトコル参考資料

| プロジェクト | 用途 | ライセンス |
| --- | --- | --- |
| [ImageToolbox](https://github.com/T8RIN/ImageToolbox) | 画像処理、フィルター、オンデバイス ONNX モデル管理、LaMa 消去および切り抜き設計の参考 | Apache-2.0 |
| [Recipe Lab](https://github.com/voxivoid/recipe-lab-sony-pmca) | カラーレシピとフィルムルックのデータ構造の参考 | GPL-3.0 |
| [Spektrafilm](https://github.com/andreavolpato/spektrafilm) | 独立ネイティブ分光フィルムエンジン：H&D 濃度曲線、DIR カプラー、ハレーション、銀塩粒子、印画紙処理 | コード GPL-3.0 / プロファイル CC BY-SA 4.0 |
| [NICO](https://github.com/haecksenwerk/nico) | USB ライブビュー、フォーカスポイント選択、露出プロパティ読み書きの参考 | MIT |
| [OpenCine](https://github.com/erik-sutton95/OpenCine) | Zシリーズの世代別ケイパビリティ、PTP/IP `0x000D` 生存確認、`0x9431` 分割転送、ライブビューヘッダ解析の参考 | Apache-2.0 |
| [OpenZCine](https://github.com/erik-sutton95/OpenZCine) | 再接続ステートマシン（試行タイムアウト、復旧予算、バックオフ、再接続ストーム抑制）の参考 | Apache-2.0 |
| [digiCamControl](https://github.com/dukus/digiCamControl) | ブラケット撮影の系列生成・パラメータ復元、A-B フォーカススタッキング操作の参考 | MIT |
| [airnef](https://github.com/besi/airnef) | レジューム転送の検証方針の参考。ソースコードは流用していません | GPL-3.0 |
| [Shotdeck](https://github.com/Fluoro-Antimonic-Acid/Shotdeck) | ライブビュー・撮影・オブジェクト確定動作の参考 | GPL-3.0 |
| [LutCameraPro](https://github.com/laodamanbaout/LutCameraPro-) | PTP/IP ライブビューと接続境界の参考 | Apache-2.0 |
| [1dlut-z30-filters](https://github.com/haotiandi1011-lgtm/1dlut-z30-filters) | Z 30 トーンカーブ構造、121 種のコミュニティ/階調レシピおよび C1–C9 書込検証の参考 | MIT |
| [aero-shutter](https://github.com/subhashraveendran/aero-shutter) | Wi-Fi PTP/IP 取り込み動作の参考 | MIT |
| [NikonCameraControl](https://github.com/youdangshi/NikonCameraControl) | Android リモート操作と転送フローの参考 | MIT |
| [SnapBridge-Enhanced](https://github.com/MXWF0/SnapBridge-Enhanced) | Nikon の接続フローと操作の参考 | 現在ライセンスファイルなし |
| [nsg](https://github.com/hurui200320/nsg) | Nikon プロトコルとデバイス機能の参考 | AGPL-3.0 |
| [libgphoto2](https://github.com/gphoto/libgphoto2) | PTP/IP と Nikon 操作コードの参考 | LGPL-2.1 |
| [ptplibrary](https://github.com/laheller/ptplibrary) | PTP/IP と USB PTP の動作参考 | 現在ライセンスファイルなし |
| [ptpip](https://github.com/mmattes/ptpip) | PTP/IP 実装の参考 | Apache-2.0 |
| [libptp](https://github.com/Fimagena/libptp) | PTP/IP と USB PTP 実装の参考 | LGPL-2.1 |
| [NikonCopy](https://github.com/Zephyrion-Yuan/NikonCopy) | Android USB OTG PTP ファイルアクセスの参考 | 現在ライセンスファイルなし |
| [furble](https://github.com/gkoh/furble) | Nikon BLE シャッター動作と `0x2007` 位置情報同期の参考 | MIT |
| [nikongeotag](https://github.com/rjmendez/nikongeotag) | Nikon BLE smart-device プロトコルの参考 | GPL-3.0 |
| [semi-utils](https://github.com/leslievan/semi-utils) | カメラ EXIF ウォーターマークテンプレート設計のリファレンス | Apache-2.0 |
| [Copicseal](https://github.com/copicseal/copicseal) | パラメータ帯・枠なし・レトロ日付スタンプレイアウトのリファレンス | Apache-2.0 |
| [PicSeal](https://github.com/pipiqiang/PicSeal) | カメラ機種自動判定・ブランド風生成・EXIF 保持のリファレンス | MIT |
| [camera-watermark](https://github.com/myWsq/camera-watermark) | ミラーレス/一眼 EXIF ウォーターマークおよび項目カスタマイズ UI の参考 | MIT |
| [zf-capture-one-helper](https://github.com/open-nikonz/zf-capture-one-helper) | Nikon Z `_ptp._tcp` Bonjour フィールドと STA ペアリング手順の参考 | Apache-2.0 |
| [openai-openapi](https://github.com/openai/openai-openapi) | Zync BYOK AI 撮影支援・スマート補正用 OpenAI 互換マルチモーダル視覚 API 仕様の参考 | MIT |
| [anthropic-sdk-python](https://github.com/anthropics/anthropic-sdk-python) | Zync BYOK AI 撮影支援・スマート補正用 Anthropic Messages API プロトコルの参考 | Apache-2.0 |
| [Google Fonts · English Artistic Fonts](https://github.com/google/fonts) | Playfair Display / Cinzel / Caveat / JetBrains Mono 内蔵欧文フォント | SIL OFL-1.1 |
| [LXGW WenKai / Zhuque Fangsong / ZCOOL / Ma Shan Zheng](https://github.com/lxgw/LxgwWenKai) | クラウドオンデマンド中国語アートフォント群 | SIL OFL-1.1 |
| [LaMa (Large Mask Inpainting)](https://github.com/advimman/lama) | 高解像度フーリエ畳み込み画像補完モデル（AI マジック消去用にオンデマンド取得） | Apache-2.0 |
| [MODNet](https://github.com/ZHKKKe/MODNet) | 軽量リアルタイム人物切り抜き＆髪の毛分離モデル（大口径ボケ・背景変更用にオンデマンド取得） | Apache-2.0 |
| [BiRefNet](https://github.com/ZhengPeng7/BiRefNet) | 高精度二分割被写体セグメンテーションモデル（全ジャンル被写体切り抜き用にオンデマンド取得） | MIT |

### ピクチャーコントロールのレシピとプレビュー素材

| プロジェクト | 用途 | ライセンス |
| --- | --- | --- |
| [Z30-Recipes](https://github.com/yekong-nasa/Z30-Recipes) | Nikon Z30 PTP/IP（0x90CC/0x90CD/0xD200）カメラ内ピクチャーコントロールの読み書きと NP3/NCP 解析の参考 | MIT |
| [NikonNP3](https://github.com/Timor88/NikonNP3) | Nikon NP3 クリエイティブカラーレシピ集とカテゴリの参考 | コミュニティ共有 |
| [nikon-flexible-color-picture-control](https://github.com/ssssota/nikon-flexible-color-picture-control) | Nikon Flexible Color NP3（0310）のバイナリオフセットとカラーミキサー構造の参考 | MIT |
| [Nikon Imaging（ニコンイメージング）](https://www.nikon-image.com/) | ピクチャーコントロール近似プレビュー用の公式サンプル写真（Z 30 / Z fc / Z f / Z 8） | Nikon 公式サンプル展示条件 |
| [Pakutaso（ぱくたそ）](https://www.pakutaso.com/) | ピクチャーコントロール近似プレビュー用クラウドサンプル素材（人物・街並み・桜・自然・海・星空・夕日） | Pakutaso 無料素材条件 |
| [影视飓风（YSJF）](https://www.ysjf.com/index) | ピクチャーコントロール近似プレビュー用の風景・自然サンプル素材の謝辞 | 無料サンプル素材条件 |

### ランタイムと基盤依存関係

| プロジェクト | 用途 | ライセンス |
| --- | --- | --- |
| [Flutter](https://github.com/flutter/flutter) | クロスプラットフォーム UI とランタイム | BSD-3-Clause |
| [Dart SDK](https://github.com/dart-lang/sdk) | Dart 言語とランタイム | BSD-3-Clause |
| [LibRaw](https://github.com/LibRaw/LibRaw) | カメラ RAW デコード | LGPL-2.1 / CDDL-1.0 |
| [SCUNet](https://github.com/cszn/SCUNet) | 実写 PSNR 重みとフル解像度タイル推論 | Apache-2.0 |
| [FFDNet](https://github.com/cszn/FFDNet) | 端末内ノイズ除去の高速・柔軟な画像ノイズ除去アルゴリズム参考 | ライセンス未宣言 |
| [NAFNet](https://github.com/megvii-research/NAFNet) | 画像復元・ノイズ除去ネットワーク構造参考 | [MIT / Apache-2.0（BasicSR）](https://github.com/megvii-research/NAFNet/blob/main/LICENSE) |
| [MIRNetv2](https://github.com/swz30/MIRNetv2) | 低照度補正・画像ノイズ除去の研究参考 | [Academic Public License（非商用）](https://github.com/swz30/MIRNetv2/blob/main/LICENSE.md) |
| [ncnn](https://github.com/Tencent/ncnn) | Android Vulkan/CPU ニューラルネット推論バックエンド参考 | BSD-3-Clause |
| [AndroidX Media3](https://github.com/androidx/media) | 動画再生、フレーム抽出、編集 | Apache-2.0 |
| [Kotlin](https://github.com/JetBrains/kotlin) | Android ネイティブ言語とランタイム | Apache-2.0 |
| [flutter_svg](https://github.com/dnfield/flutter_svg) | SVG レンダリング | MIT |
| [image](https://github.com/brendan-duncan/image) | 画像エンコードと処理 | MIT |
| [exif](https://github.com/bigflood/dartexif) | EXIF メタデータの読み書き | MIT |
| [crypto](https://github.com/dart-lang/crypto) | SHA-256 とダイジェスト | BSD-3-Clause |
| [intl](https://github.com/dart-lang/i18n) | 国際化と日付書式 | BSD-3-Clause |
| [path_provider](https://github.com/flutter/packages/tree/main/packages/path_provider) | プラットフォームディレクトリの取得 | BSD-3-Clause |
| [video_player](https://github.com/flutter/packages/tree/main/packages/video_player) | 動画再生 | BSD-3-Clause |
| [archive](https://github.com/brendan-duncan/archive) | NP3/NCP レシピパックおよびフォントアーカイブの ZIP 解凍処理 | MIT |
| [flutter_localizations](https://github.com/flutter/flutter/tree/master/packages/flutter_localizations) | 多言語ローカライズ委譲とリソース読み込み | BSD-3-Clause |
| [animations](https://github.com/flutter/packages/tree/main/packages/animations) | Material トランジション（FadeThrough / SharedAxis） | BSD-3-Clause |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | Android オンデバイスニューラルネット推論ランタイム（XNNPACK） | MIT |
| [Google ML Kit Face Mesh](https://developers.google.com/ml-kit/vision/face-mesh-detection) | オフライン 468 点 3D 顔メッシュ検出（人物美肌・小顔・デカ目補正を駆動） | Apache-2.0 |
| [PixelTart](https://github.com/pengtiantai2/PixelTart-Public/blob/main/docs/ARCHITECTURE.md) | 人物マスクの手動修正と原寸確認の作業手順を参考 | デザイン参考資料 |
| [FabSoften](https://research.samsung.com/research-papers/FabSoften-Face-Beautification-via-Dynamic-Skin-Smoothing-Guided) | 人物レタッチで輪郭と肌の質感を保つための研究参考資料 | 論文参考 |
| [GPUPixel](https://github.com/pixpark/gpupixel) | 人物の美肌・明るさ補正の比較参考 | Apache-2.0 |
| [RapidRetouch](https://github.com/crispin81/RapidRetouch) | 周波数分離と局所的な明るさ補正の設計参考 | AGPL-3.0 |

Zync 4.1.0 ではカメラカードと書き出し済みアルバムの両方で、確認できた撮影シーケンスを折りたたみます。カメラの原本を端末に保存してから、再生プレビュー付きの動画作成、画素スタック、最大 512 枚の星空スタックや星の軌跡の合成を行います。原画の解像度とサブピクセルのサンプリングが十分な場合は、1 億画素を超える PNG を再構成できます。

Zync 4.2.0 では連写グループ化と合成プレビューを改善し、美肌マスクの表示と手動修正を追加しました。バックグラウンド更新とカメラ転送も改善し、Android のアルバム再生、動画編集、合成プレビューにネイティブ動画ビューを採用して黒画面の問題を修正しました。

### 撮影シーケンスの参考プロジェクト

| プロジェクト | 参考内容 | 上流ライセンス |
| --- | --- | --- |
| [ExifTool](https://github.com/exiftool/exiftool) | ニコンと EXIF のメタデータタグの参考資料 | Perl Artistic License / GPL |
| [focus-stack](https://github.com/PetteriAimonen/focus-stack) | 深度合成と位置合わせの参考実装 | MIT |
| [OpenCV](https://github.com/opencv/opencv) | 画像位置合わせの調査資料 | Apache-2.0 |
| [STScI Drizzle](https://github.com/spacetelescope/drizzle) | サブピクセル位置合わせと天体画像の再サンプリングの調査資料 | BSD-3-Clause |
| [Handheld Multi-Frame Super-Resolution](https://github.com/Jamy-L/Handheld-Multi-Frame-Super-Resolution) | 手持ち連写の多フレーム超解像の調査資料 | MIT |

### UI デザイン参考資料

Zync 4.0.0 の UI 設計は、以下の公開ガイドラインを参考にしています。

- [Apple HIG — Materials](https://developer.apple.com/design/human-interface-guidelines/materials) · Liquid Glass とコンテンツ・操作レイヤーの視覚的な分離
- [Apple HIG — Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) · スクロールするコンテンツ上の中央に浮かぶスマートフォンのタブ
- [Apple HIG — Designing for iPhone Duo](https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo) · タブレット右側の縦型ナビゲーションと独立した操作領域
- [Android Developers — Canonical layouts](https://developer.android.com/develop/ui/compose/layouts/adaptive/canonical-layouts) · ギャラリーのリスト詳細と編集画面の補助ペインの適応レイアウト

同じ謝辞データは、アプリ内の **設定 → Zync について → プロジェクトとライセンス → オープンソース謝辞** でも確認できます。ライセンスが宣言されていないプロジェクトは、その事実を明記し、オープンソースライセンス付きとして扱いません。

## コントリビューター

- [sa1to-asuka](https://github.com/sa1to-asuka) — 作者・メンテナー
- Claude（Anthropic）— 実装・テスト・ドキュメントを支援する AI ペアプログラミングアシスタント

## ライセンス

Zync は [MIT License](LICENSE) で公開されています。Issue と Pull Request は <https://github.com/sa1to-asuka/Zync> で受け付けています。
