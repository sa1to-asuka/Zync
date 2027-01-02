import 'package:flutter/widgets.dart';

import 'l10n.dart';

extension BackgroundTransferL10n on BuildContext {
  BackgroundTransferStrings get backgroundTransfer =>
      BackgroundTransferStrings(l10n.localeName);
}

class BackgroundTransferStrings {
  const BackgroundTransferStrings(this.language);

  final String language;
  String _pick(String zh, String en, String ja) => switch (language) {
    'zh' => zh,
    'ja' => ja,
    _ => en,
  };

  String get androidPermissions =>
      _pick('Android 后台权限', 'Android background access', 'Android のバックグラウンド設定');
  String get automaticUpdates =>
      _pick('后台静默更新', 'Background update downloads', 'バックグラウンド更新');
  String get automaticUpdatesDescription => _pick(
    '自动下载并保留进度，完成后由你确认安装。',
    'Download automatically and keep progress. Install when you are ready.',
    '更新を自動でダウンロードし、進捗を保持します。インストールは手動です。',
  );
  String get openAppSettings => _pick(
    '请在系统设置的应用列表中打开 Zync。',
    'Open Zync from the app list in Android Settings.',
    'Android の設定のアプリ一覧から Zync を開いてください。',
  );
  String get interrupted => _pick(
    '下载中断，进度已保留。请重试。',
    'Download interrupted. Progress was kept. Try again.',
    'ダウンロードが中断されました。進捗は保持されています。',
  );
  String get pause => _pick('暂停', 'Pause', '一時停止');
  String get download => _pick('下载更新', 'Download update', '更新をダウンロード');

  (String, String) permission(String setting) => switch (setting) {
    'battery' => (
      _pick('电池优化', 'Battery optimization', 'バッテリーの最適化'),
      _pick(
        '在系统列表中找到 Zync，允许后台运行。',
        'Find Zync in the system list and allow background activity.',
        'システムの一覧で Zync のバックグラウンド実行を許可します。',
      ),
    ),
    'data' => (
      _pick('后台数据', 'Background data', 'バックグラウンドデータ'),
      _pick(
        '在系统设置中允许 Zync 使用后台网络。',
        'Allow Zync to use the network in the background.',
        'システム設定で Zync のバックグラウンド通信を許可します。',
      ),
    ),
    'notifications' => (
      _pick('传输通知', 'Transfer notifications', '転送の通知'),
      _pick(
        '在系统通知栏查看后台传输进度。',
        'Show background transfer progress in system notifications.',
        'システム通知にバックグラウンド転送の進捗を表示します。',
      ),
    ),
    'install' => (
      _pick('安装更新权限', 'Update installation permission', '更新のインストール権限'),
      _pick(
        '在 Android 设置中允许从 Zync 安装更新。',
        'Allow Android to install updates from Zync.',
        'Android の設定で Zync からの更新インストールを許可します。',
      ),
    ),
    _ => (
      _pick('Zync 系统应用设置', 'Zync system app settings', 'Zync のシステム設定'),
      _pick(
        '查看系统和厂商提供的应用权限。',
        'Find Android and manufacturer-specific app permissions.',
        '端末メーカーや Android が提供するアプリ権限を確認します。',
      ),
    ),
  };
}
