// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get denoiseLoading => '加载中…';

  @override
  String get denoiseProcessing => '正在降噪';

  @override
  String get denoiseCooling => '设备温度较高，暂停降噪，降温后自动继续';

  @override
  String get denoiseThermalLimited => '正在降噪 · 已降低负载以控制温度';

  @override
  String get denoiseFailed => '处理未完成，请重试';

  @override
  String get appTitle => 'Zync - 尼康 Z 系列传输与暗房工坊';

  @override
  String get navConnect => '连接';

  @override
  String get navGallery => '相机相册';

  @override
  String get navWatermark => '水印工坊';

  @override
  String get navSettings => '设置';

  @override
  String get exitConfirmHint => '再按一次返回退出 Zync';

  @override
  String get workspaceCollapseTools => '收起工具面板';

  @override
  String get workspaceExpandTools => '展开工具面板';

  @override
  String get galleryInspectorPrompt => '选择照片以预览';

  @override
  String get sidebarCollapse => '收起侧栏';

  @override
  String get sidebarExpand => '展开侧栏';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConfirm => '确定';

  @override
  String get commonSave => '保存';

  @override
  String get commonDone => '完成';

  @override
  String get commonReset => '重置';

  @override
  String get commonDelete => '删除';

  @override
  String get commonApply => '应用';

  @override
  String get commonRetry => '重试';

  @override
  String get commonRemove => '移除';

  @override
  String get commonClear => '清空';

  @override
  String get commonMore => '更多';

  @override
  String get commonClose => '关闭';

  @override
  String get commonExit => '退出';

  @override
  String get commonYes => '是';

  @override
  String get commonNo => '否';

  @override
  String get commonGotIt => '知道了';

  @override
  String get commonExport => '导出';

  @override
  String get commonImport => '导入';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonUndo => '撤销';

  @override
  String get commonRedo => '重做';

  @override
  String get commonOriginal => '原图';

  @override
  String get commonCompare => '对比';

  @override
  String get commonCustom => '自定义';

  @override
  String get commonDefault => '默认';

  @override
  String get commonNone => '无';

  @override
  String get commonAll => '全部';

  @override
  String get commonView => '查看';

  @override
  String get commonRefresh => '刷新';

  @override
  String get commonUnknownError => '未知错误';

  @override
  String get commonUnknownSize => '大小未知';

  @override
  String get commonSupported => '支持';

  @override
  String get commonUnsupported => '不支持';

  @override
  String get commonOn => '开';

  @override
  String get commonOff => '关';

  @override
  String get commonDisabled => '已关闭';

  @override
  String get commonSuccess => '成功';

  @override
  String get commonFailed => '失败';

  @override
  String get commonWarning => '异常';

  @override
  String get langSystem => '跟随系统';

  @override
  String get langSystemDesc => '自动跟随设备语言（不支持时回退英文）';

  @override
  String get langEn => 'English';

  @override
  String get langEnSub => '英文界面';

  @override
  String get langZh => '简体中文';

  @override
  String get langZhSub => '简体中文界面';

  @override
  String get langJa => '日本語';

  @override
  String get langJaSub => '日文界面';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get themeSystemSub => '随手机系统自动切换';

  @override
  String get themeLightSub => '柔和浅灰暗房纸面与低饱和青绿点缀';

  @override
  String get themeDarkSub => '中性石墨灰专业暗房界面，适合专注审片与调色';

  @override
  String get onboardingSkip => '跳过';

  @override
  String get onboardingBack => '上一步';

  @override
  String get onboardingNext => '下一步';

  @override
  String get onboardingStart => '开始使用';

  @override
  String onboardingStepOf(int current, int total) {
    return '第 $current / $total 步';
  }

  @override
  String get onboardingLangTitle => '选择应用语言';

  @override
  String get onboardingLangSubtitle => '点击即可实时切换界面语言，后续可随时在「设置」中修改。';

  @override
  String get onboardingThemeTitle => '选择暗房外观';

  @override
  String get onboardingThemeSubtitle => '采用中性石墨灰底与低饱和品牌青绿，避免界面色偏干扰照片审片。';

  @override
  String get onboardingThemePreviewTitle => '实时外观预览';

  @override
  String get onboardingThemePreviewSub =>
      'NIKON Z 8 · NIKKOR Z 50mm f/1.2 S · 1/500s f/1.8 ISO 100';

  @override
  String get onboardingConnTitle => '直连尼康相机工作流';

  @override
  String get onboardingConnSubtitle =>
      '无需云端账号与专有 SDK，直连浏览 RAW 与 JPEG，一站式完成传输、调色与水印导出。';

  @override
  String get onboardingConnWifiTitle => 'Wi-Fi PTP/IP 无线直连';

  @override
  String get onboardingConnWifiDesc => '加入相机发出的 Wi-Fi 热点，即可无线浏览相册、分块高速下载与边拍边传。';

  @override
  String get onboardingConnUsbTitle => 'USB OTG 有线高速连接';

  @override
  String get onboardingConnUsbDesc =>
      '使用 Type-C OTG 数据线（相机设为 MTP/PTP），稳定高速传输大体量 NEF RAW 与视频。';

  @override
  String get onboardingConnStudioTitle => '16-Bit RAW 调色、视频与水印工坊';

  @override
  String get onboardingConnStudioDesc =>
      '内置 LibRaw 16-bit 解码、视频 3D LUT 调色与 10 款 EXIF 画廊级水印边框。';

  @override
  String get connectDetecting => '<检测中...>';

  @override
  String get connectModeWifi => '相机热点';

  @override
  String get connectModeUsb => 'USB 有线';

  @override
  String get connectModeBle => '蓝牙实验';

  @override
  String get connectWifiWarnTitle => '当前 Wi-Fi 可能不是相机热点';

  @override
  String connectWifiWarnBody(String ssid) {
    return '当前网络：$ssid\n仍要尝试按 PTP/IP 连接吗？';
  }

  @override
  String get connectContinueAttempt => '继续尝试';

  @override
  String connectFailedToast(String error) {
    return '连接失败: $error';
  }

  @override
  String connectWifiFailedToast(String error) {
    return '连接失败: $error\n提示：请先在手机系统 Wi-Fi 中加入相机热点';
  }

  @override
  String get connectDisconnectedToast => '已断开与相机的连接并释放网络绑定';

  @override
  String connectUsbScanResult(int total, int ready) {
    return '检测到 $total 个 USB 相机，$ready 个可直接建立 PTP 会话';
  }

  @override
  String connectUsbScanFailed(String error) {
    return 'USB 设备扫描失败: $error';
  }

  @override
  String connectUsbModeSwitchHint(String name, String mode) {
    return '$name 当前为 $mode。请先在相机菜单中把 USB 连接方式切换为 MTP/PTP 后重新刷新。';
  }

  @override
  String get connectUsbUnsupportedDriver => '当前驱动不支持 USB 连接';

  @override
  String get connectUsbPermissionDenied => 'USB 授权被拒绝';

  @override
  String get connectUsbFailedTitle => 'USB 连接失败';

  @override
  String connectUsbFailedToast(String error) {
    return 'USB 连接失败: $error';
  }

  @override
  String get connectUsbTroubleHeader => '排查建议：';

  @override
  String get connectUsbTroubleStep1 => '1. 相机菜单里把 USB 模式设为 MTP/PTP（不是大容量存储）；';

  @override
  String get connectUsbTroubleStep2 =>
      '2. 换一根支持数据传输的 OTG 线，直连手机（不要经过 USB Hub）；';

  @override
  String get connectUsbTroubleStep3 => '3. 拔插一次数据线后重新刷新 USB 设备再连接。';

  @override
  String get connectBleStoppedToast => '已停止蓝牙扫描';

  @override
  String get connectBleStartFailedToast => '启动蓝牙扫描失败，请检查蓝牙开关与定位/近距离设备权限';

  @override
  String get connectBlePairSuccessToast => '蓝牙配对握手发起成功！';

  @override
  String connectBleFailedToast(String error) {
    return '蓝牙连接失败: $error';
  }

  @override
  String get connectMyCamera => '我的相机';

  @override
  String get connectDisconnectShort => '断开';

  @override
  String get connectHeroTitle => 'Zync · 尼康 Z 系列';

  @override
  String get connectHeroSubtitle => '尼康 Z 系列专业无线传输与水印套件';

  @override
  String connectStatusConnectedBanner(String mode, String endpoint) {
    return '已连接  $mode · $endpoint';
  }

  @override
  String get connectCameraBrand => '品牌';

  @override
  String get connectCameraModel => '型号';

  @override
  String get connectBrowsePhotos => '浏览相机照片';

  @override
  String get connectLensSectionTitle => '已连接镜头';

  @override
  String get connectLensIdentified => '已识别';

  @override
  String get connectLensUnread => '未读取';

  @override
  String get connectLensFocalRange => '焦距范围';

  @override
  String get connectLensCurrentFocal => '当前焦距';

  @override
  String get connectLensCurrentAperture => '当前光圈';

  @override
  String get connectDisconnectFull => '断开与相机的连接并释放网络';

  @override
  String get connectCurrentWifiLabel => '当前连接 Wi-Fi';

  @override
  String get connectRedetectWifiTooltip => '重新探测 Wi-Fi';

  @override
  String get connectWifiReadyHint => '已加入相机网络，点击下方按钮即可建立连接';

  @override
  String get connectWifiJoinHint => '请在手机系统 Wi-Fi 中加入相机释放的热点（例如 NIKON_...）';

  @override
  String get connectOpenSystemWifi => '打开手机系统 Wi-Fi 设置';

  @override
  String get connectConnectingButton => '连接中...';

  @override
  String get connectWifiButton => '连接相机 (Wi-Fi 直连)';

  @override
  String get connectBlePhoneOn => '手机蓝牙已开启';

  @override
  String get connectBlePhoneOff => '手机蓝牙已关闭';

  @override
  String get connectStateConnected => '已连接';

  @override
  String get connectStatePairing => '配对中';

  @override
  String get connectStateDisconnected => '未连接';

  @override
  String connectBlePairedDevice(String name) {
    return '当前配对: $name';
  }

  @override
  String get connectBleRemoteTitle => '无线遥控快门 (ML-L7)';

  @override
  String get connectBleHalfPress => '半按对焦';

  @override
  String get connectBleFullPress => '全按拍照';

  @override
  String get connectBleStopScan => '停止扫描';

  @override
  String get connectBleStartScan => '扫描附近蓝牙设备 (BLE)';

  @override
  String connectBleDiscoveredCount(int count) {
    return '已发现的相机设备 ($count)';
  }

  @override
  String connectBleDeviceMeta(String address, int rssi) {
    return 'MAC: $address | 信号: $rssi dBm';
  }

  @override
  String get connectBleSearching => '正在搜索附近的相机与蓝牙设备...';

  @override
  String get connectUsbSectionTitle => 'USB OTG 有线连接';

  @override
  String get connectUsbPrepTitle => '连接准备';

  @override
  String get connectUsbPrepSub => '使用 Type-C OTG 数据线直连相机与手机';

  @override
  String get connectUsbMenuTitle => '相机菜单设置';

  @override
  String get connectUsbMenuSub => '相机菜单 -> USB 模式 -> 设为 MTP/PTP';

  @override
  String get connectUsbHostStatus => 'USB 主机状态';

  @override
  String get connectUsbHostConnected => '有线已连通';

  @override
  String get connectUsbHostWaiting => '等待设备接入';

  @override
  String get connectUsbChecking => '正在检查 USB...';

  @override
  String get connectUsbRefresh => '刷新 USB 设备';

  @override
  String get connectUsbEmptyHint =>
      '未检测到 USB 相机。请确认 OTG 线已连接、相机已开机，并在相机菜单中启用 PTP 连接方式。';

  @override
  String get connectUsbPermissionGrantedSuffix => ' · 已授权';

  @override
  String get connectUsbPermissionNeededSuffix => ' · 需授权';

  @override
  String get statusCameraDisconnected => '相机未连接';

  @override
  String get statusSdCard => 'SD卡';

  @override
  String get statusTapToConnect => '点击连接';

  @override
  String get galleryTabCamera => '相机照片';

  @override
  String galleryTabExportedCount(int count) {
    return '历史导出 ($count)';
  }

  @override
  String get galleryTabExportedPhone => '历史导出 (手机相册)';

  @override
  String get galleryFilterAll => '全部';

  @override
  String get galleryFilterNew => '新照片';

  @override
  String get galleryFilterUnsynced => '未同步';

  @override
  String get galleryFilterSynced => '已同步';

  @override
  String get galleryBadgeNew => '新';

  @override
  String get galleryBadgeViewed => '已看';

  @override
  String get galleryMarkAllViewed => '全部标为已看';

  @override
  String get galleryMarkAllViewedDone => '已全部标为已看';

  @override
  String get galleryAllViewedTip => '没有未查看的新照片';

  @override
  String get galleryViewAllPhotos => '查看全部照片';

  @override
  String get gallerySlotSelectTitle => '选择卡槽';

  @override
  String get gallerySlotAllMerged => '全部存储 (自动合并)';

  @override
  String get gallerySlot1 => '卡槽 1 (Slot 1)';

  @override
  String get gallerySlot2 => '卡槽 2 (Slot 2)';

  @override
  String get galleryCollageButton => '拼图';

  @override
  String get galleryTransferCenterTooltip => '传输中心';

  @override
  String get galleryRefreshCardTooltip => '刷新存储卡';

  @override
  String get galleryRefreshExportedTooltip => '刷新已导出相册';

  @override
  String get galleryShootAndTransferBanner => '边拍边传已开启：快门触发后静默同步原图';

  @override
  String get galleryEnumeratingStorage => '正在枚举相机存储卡文件列表 (0x1007)...';

  @override
  String get galleryEmptyCameraPhotos => '相机中未检测到照片或正在读取...';

  @override
  String galleryEmptyFilterPhotos(String filter) {
    return '当前筛选「$filter」下无照片';
  }

  @override
  String get galleryReadyFooterHint => '已就绪：可在底部导航「设置」中配置通信与缓存参数';

  @override
  String get galleryLocalMissingFallbackToast => '本地照片已删除或无法读取，将尝试从相机加载';

  @override
  String get galleryLoadingHighResTitle => '加载高清照片中';

  @override
  String galleryLoadingHighResBody(String size) {
    return '正在从相机传输原图（$size）以保证预览与水印画质...';
  }

  @override
  String galleryLoadFailedToast(String error) {
    return '加载相机照片失败: $error';
  }

  @override
  String galleryEnqueuedToast(int count) {
    return '已加入传输队列：$count 个文件';
  }

  @override
  String get galleryCollageNeed2To9 => '请先勾选 2–9 张照片再拼图';

  @override
  String get galleryCollageMax9 => '拼图最多支持 9 张照片';

  @override
  String get galleryCollageNeedJpeg => '拼图需要至少 2 张 JPEG 照片，RAW / 视频暂不支持';

  @override
  String get galleryCollageInsufficientCancelled => '可用素材不足 2 张，拼图已取消';

  @override
  String get galleryCollageEnterTitle => '进入拼图';

  @override
  String galleryCollageDownloadPrompt(
    int missing,
    String reusablePart,
    String skippedPart,
  ) {
    return '拼图功能需要先把素材下载到本地：待下载 $missing 张$reusablePart$skippedPart。下载完成后将自动进入拼图界面。';
  }

  @override
  String galleryCollageReusablePart(int count) {
    return '，已有 $count 张本地素材可直接复用';
  }

  @override
  String galleryCollageSkippedPart(int count) {
    return '，已跳过 $count 张 RAW / 视频';
  }

  @override
  String get galleryConfirmDownload => '确认下载';

  @override
  String get galleryExportFormatTitle => '选择导出格式';

  @override
  String galleryExportFormatPrompt(int count) {
    return '选中的 $count 张照片中包含 RAW + JPEG 双格式照片，请选择导出方式：';
  }

  @override
  String get galleryExportBothTitle => '导出全部 (RAW + JPEG)';

  @override
  String get galleryExportBothSub => '保留最高画质 RAW 底片及直出 JPEG 成片';

  @override
  String get galleryExportJpegOnlyTitle => '仅需 JPEG (推荐快速分享)';

  @override
  String get galleryExportJpegOnlySub => '仅传输直出成片，传输速度更快、省手机空间';

  @override
  String galleryExportBatchSuccessToast(int count) {
    return '已成功导出 $count 张照片至手机相册 (/DCIM/Zync)';
  }

  @override
  String get galleryExportingModalTitle => '正在导出照片到手机';

  @override
  String get galleryExportingSocketNotice => '通信通道独占中，已自动阻止其他操作以防止 Socket 冲突。';

  @override
  String galleryExportingSingleSize(String size) {
    return '单文件大小: $size';
  }

  @override
  String galleryExportingBatchProgress(int current, int total) {
    return '批次进度: 第 $current / $total 张';
  }

  @override
  String get galleryExportingSavePath => '保存路径: /DCIM/Zync (相册可见)';

  @override
  String get galleryCancelRemainingTasks => '取消剩余任务';

  @override
  String get galleryDeleteLocalOnlyTitle => '仅删除本地';

  @override
  String get galleryDeleteLocalOnlySub => '只删除手机中已下载的文件，相机会保留';

  @override
  String get galleryDeleteBothTitle => '本地 + 相机一起删除';

  @override
  String get galleryDeleteBothSub => '先删除相机文件，再删除本地副本';

  @override
  String galleryDeleteGroupsTitle(int count) {
    return '删除 $count 组媒体';
  }

  @override
  String get galleryDeleteGroupsPrompt => '请选择删除范围，RAW+JPG 将按整组处理。';

  @override
  String get galleryConfirmDeleteTitle => '确认删除';

  @override
  String galleryConfirmDeleteBothBody(int count) {
    return '将删除 $count 组媒体：相机存储卡 + 本地相册。';
  }

  @override
  String galleryConfirmDeleteLocalBody(int count) {
    return '将删除 $count 组媒体：仅本地相册，相机存储卡保留。';
  }

  @override
  String get galleryIrreversibleHint => '此操作不可恢复。';

  @override
  String get galleryDontAskAgain => '不再提示';

  @override
  String galleryDeletedGroupsToast(int count) {
    return '已处理 $count 组媒体';
  }

  @override
  String galleryDeletedGroupsPartialLocalFailToast(
    int handled,
    int failed,
    int localFailed,
  ) {
    return '已处理 $handled 组，$failed 组失败（其中 $localFailed 组相机已删除、本地删除失败）';
  }

  @override
  String galleryDeletedGroupsFailToast(int handled, int failed) {
    return '已处理 $handled 组，失败 $failed 组；失败项仍保持选中';
  }

  @override
  String gallerySelectionCameraSummary(int count, String size) {
    return '已选择 $count 组媒体 · 大小 $size';
  }

  @override
  String get galleryLongPressSelectHint => '请先长按照片进入多选，再勾选需要同步的照片';

  @override
  String get gallerySyncToPhoneButton => '同步到手机';

  @override
  String gallerySelectionLocalSummary(int count, String size) {
    return '已选择 $count 张 · $size';
  }

  @override
  String galleryDeletedLocalToast(int count) {
    return '已删除 $count 张本地照片';
  }

  @override
  String galleryDeletedLocalPartialToast(int ok, int failed) {
    return '已删除 $ok 张，$failed 张失败；失败项仍保持选中';
  }

  @override
  String get galleryScanningExported => '正在扫描本地已导出照片...';

  @override
  String get galleryEmptyExportedTitle => '本地暂无已导出的照片';

  @override
  String get galleryEmptyExportedSubtitle =>
      '当您连接相机并导出照片，或在水印工坊制作并保存图片后，\n无需连接相机，均可在此随时查看、加水印与分享！';

  @override
  String get galleryRefreshPhoneAlbum => '刷新手机相册目录';

  @override
  String galleryExportedHeaderCount(int count) {
    return '手机 Zync 相册 · 共 $count 张已导出';
  }

  @override
  String get galleryBadgeExported => '已导出';

  @override
  String get galleryBadgePartial => '部分同步';

  @override
  String get galleryBadgeOverwrite => '覆盖';

  @override
  String get galleryBadgeSaveAs => '另存';

  @override
  String get galleryRawDecodeFailedToast => 'RAW 解码失败，请确认文件是 NEF/NRW';

  @override
  String get galleryStreamingVideoToast => '正在流式下载视频到本地编辑缓存…';

  @override
  String get galleryVideoDownloadFailedToast => '视频下载失败，请检查 USB 连接后重试';

  @override
  String get galleryPhotoInfoTitle => '照片详情';

  @override
  String get galleryPreviewLoadingOriginal => '低清预览·原图加载中…';

  @override
  String get galleryLoadingOriginalShort => '原图加载中…';

  @override
  String get galleryCaptureParamsTitle => '拍摄参数';

  @override
  String get galleryExifShutter => '快门';

  @override
  String get galleryExifAperture => '光圈';

  @override
  String get galleryExifFocal => '焦距';

  @override
  String get galleryExifCamera => '相机';

  @override
  String get galleryExifLens => '镜头';

  @override
  String get galleryActionWatermarkGrade => '加水印 / 调色';

  @override
  String get galleryActionProRawGrade => 'RAW 调色';

  @override
  String get galleryNoPhotos => '暂无照片';

  @override
  String get galleryActionGradeShort => '处理';

  @override
  String get galleryDeleteSingleTitle => '删除这张照片？';

  @override
  String galleryDeleteSingleBody(String name) {
    return '将从手机相册删除 $name，相机存储卡不受影响。此操作不可恢复。';
  }

  @override
  String get galleryDeleteFailedToast => '删除失败，请稍后重试';

  @override
  String galleryOpenEditorFailedToast(String error) {
    return '打开编辑器失败: $error';
  }

  @override
  String get galleryRawNoEmbeddedPreviewToast => '这张 RAW 没有可用的内嵌预览，无法进入调色';

  @override
  String galleryLocalUnreadableToast(String error) {
    return '本地照片无法读取: $error';
  }

  @override
  String get transferCenterTitle => '传输中心';

  @override
  String get transferEmptyTitle => '暂无传输任务';

  @override
  String get transferEmptySubtitle => '相机相册里长按多选后「同步到手机」，或开启边拍边传';

  @override
  String transferActiveCount(int count) {
    return '下载中 $count';
  }

  @override
  String transferQueuedCount(int count) {
    return '排队 $count';
  }

  @override
  String transferFailedCount(int count) {
    return '失败 $count';
  }

  @override
  String get transferPausedTag => '已暂停';

  @override
  String get transferResumeAll => '继续全部';

  @override
  String get transferPauseAll => '暂停全部';

  @override
  String get transferRetryFailed => '重试失败';

  @override
  String get transferClearCompleted => '清空已完成';

  @override
  String get transferStatusQueued => '排队中';

  @override
  String transferStatusDownloadingPct(int percent) {
    return '下载中 $percent%';
  }

  @override
  String get transferStatusCompleted => '已完成';

  @override
  String transferStatusFailedReason(String reason) {
    return '失败：$reason';
  }

  @override
  String get transferStatusCancelled => '已取消';

  @override
  String get editorTitle => '图像编辑';

  @override
  String editorSaveFailedToast(String error) {
    return '保存失败: $error';
  }

  @override
  String get editorSaveSheetTitle => '保存编辑结果';

  @override
  String get editorSaveSheetSub => '覆盖会替换原图；另存会生成一份新图片。';

  @override
  String get editorOverwriteTitle => '覆盖原图';

  @override
  String get editorOverwriteSub => '替换原有图片（失败时自动另存）';

  @override
  String get editorSaveAsNewTitle => '另存为新文件';

  @override
  String get editorSaveAsNewSub => '保留原图，生成 _edit 新文件';

  @override
  String get editorOverwriteAndSaveBothFailed => '覆盖失败，且另存也失败';

  @override
  String get editorSaveAsFailed => '另存失败';

  @override
  String get editorOverwriteFallbackToast => '覆盖未成功，原图已保留，编辑结果已另存';

  @override
  String get editorOverwrittenToast => '已覆盖原图';

  @override
  String get editorSavedAsNewToast => '已另存为新文件';

  @override
  String get editorPreparingPreview => '正在准备编辑预览…';

  @override
  String get editorNoPhotoSelected => '未选择照片';

  @override
  String get editorComparingHoldHint => '原图对比中 · 松开恢复';

  @override
  String get editorRotateLeft90 => '左转 90°';

  @override
  String get editorRotateRight90 => '右转 90°';

  @override
  String get editorResetAngle => '角度归零';

  @override
  String get editorFlipHorizontal => '水平翻转';

  @override
  String get editorFlipVertical => '垂直翻转';

  @override
  String get editorResetDistortion => '重置扭曲';

  @override
  String get editorToolRotate => '旋转';

  @override
  String get editorToolFlip => '翻转';

  @override
  String get editorToolPerspective => '透视';

  @override
  String get editorToolDistortion => '扭曲';

  @override
  String get editorToolFreeTransform => '自由变换';

  @override
  String get editorToolDenoise => '降噪';

  @override
  String get editorDenoiseEnableAuto => '点击启用自动降噪';

  @override
  String get editorDenoiseEnabled => '已启用';

  @override
  String get editorDenoiseAuto => '自动';

  @override
  String get editorDenoiseLocalHint => '处理在设备本地完成，保存时使用原图分辨率。';

  @override
  String get editorDenoiseBackendHint =>
      'SCUNet 真实照片降噪，原尺寸分块推理。NEF 完整解码后处理，首次处理可能需要数分钟。完成后可调强度、查看局部对比并导出。';

  @override
  String get denoiseRetry => '重新处理';

  @override
  String get denoiseBefore => '未降噪';

  @override
  String get denoiseAfter => '降噪后';

  @override
  String get denoiseViewOriginal => '查看原图';

  @override
  String get denoiseBackOriginal => '返回原图';

  @override
  String get denoiseSelectRegion => '点击照片选择局部；对比时拖动可同步移动区域';

  @override
  String get editorToolCrop => '裁切';

  @override
  String editorPerspectiveHorizontal(int value) {
    return '水平校正 $value';
  }

  @override
  String editorPerspectiveVertical(int value) {
    return '垂直校正 $value';
  }

  @override
  String get editorTransformScale => '缩放';

  @override
  String get editorTransformPanX => '水平平移';

  @override
  String get editorTransformPanY => '垂直平移';

  @override
  String get editorCropAspectRatio => '裁切比例';

  @override
  String get histogramTitle => '直方图';

  @override
  String get toneBlacks => '黑色色阶';

  @override
  String get toneShadows => '阴影';

  @override
  String get toneExposure => '曝光度';

  @override
  String get toneHighlights => '高光';

  @override
  String get toneWhites => '白色色阶';

  @override
  String get presetTitle => '调色预设';

  @override
  String get presetTabBuiltin => '内置';

  @override
  String get presetTabMine => '我的';

  @override
  String get presetScopeGlobal => '当前编辑：整体调色';

  @override
  String get presetScopeClip => '当前编辑：当前片段调色';

  @override
  String get presetSaveNew => '保存为新预设';

  @override
  String get presetSaveDialogTitle => '保存预设';

  @override
  String get presetSearchHint => '搜索预设';

  @override
  String get presetSavedToast => '预设已保存';

  @override
  String presetImportedToast(int count) {
    return '已导入 $count 个预设';
  }

  @override
  String get presetImportFailedToast => '预设文件读取失败';

  @override
  String get presetExportFailedToast => '导出失败';

  @override
  String get presetExportedToast => '预设已导出到 Zync/exports 目录';

  @override
  String get presetApplyAction => '套用';

  @override
  String get presetEmptyMatch => '没有匹配的预设';

  @override
  String get presetNoAdjustments => '未做调整';

  @override
  String get presetUnnamed => '未命名预设';

  @override
  String get videoPlaybackFailed => '无法播放此视频。文件可能已移除，或设备不支持此格式。';

  @override
  String get videoReadMetaFailed => '无法读取视频元数据';

  @override
  String get videoUnsupportedCodec => '无法读取该视频，请确认编码受系统支持';

  @override
  String get videoGeneratingProxyToast => '正在生成 4 秒调色/LUT 预览代理…';

  @override
  String get videoProxyFailedToast => '调色预览生成失败，请检查编解码能力';

  @override
  String get videoProxyReadyToast => '已生成调色预览，可在预览右上角切换原片/调色';

  @override
  String get videoExportFailedToast => '视频导出失败，请检查机型编解码能力';

  @override
  String get videoExportSaveAlbumFailedToast => '导出完成，但写入相册失败';

  @override
  String get videoExportSuccessToast => '视频已导出到 DCIM/Zync';

  @override
  String get videoGeneratePreviewTooltip => '生成调色预览';

  @override
  String get videoRefreshGeneratePreview => '生成/刷新调色预览';

  @override
  String get videoExportVideoAction => '导出视频';

  @override
  String get videoGeneratingProxyOverlay => '正在生成视频预览代理…';

  @override
  String get videoSkipProxyUseOriginal => '跳过代理，直接使用原片';

  @override
  String get videoBadge4sProxy => '4 秒调色预览代理';

  @override
  String get videoBadgeOriginalPreview => '原片预览 · 导出应用调色/LUT';

  @override
  String get videoBadgePreviewStale => '预览已过期';

  @override
  String get videoToggleGradedPreview => '调色预览';

  @override
  String get videoToggleOriginalPreview => '原片';

  @override
  String get videoExitFullscreen => '退出全屏';

  @override
  String get videoEnterFullscreen => '全屏预览';

  @override
  String get videoTabTrim => '剪辑';

  @override
  String get videoTabGrade => '调色';

  @override
  String get videoTabAudio => '音频';

  @override
  String get videoTabScopes => '示波器';

  @override
  String get videoTimelineClipsHeader => '时间线片段';

  @override
  String get videoAddLocalClipTooltip => '添加本地视频片段';

  @override
  String videoClipIndexLabel(int index) {
    return '片段 $index';
  }

  @override
  String get videoMoveClipEarlier => '前移片段';

  @override
  String get videoMoveClipLater => '后移片段';

  @override
  String get videoTrimRangeLabel => '裁剪范围';

  @override
  String get videoSplitClipAction => '分割';

  @override
  String get videoDeleteClipAction => '删除片段';

  @override
  String videoChapterDefaultTitle(int index) {
    return '章节 $index';
  }

  @override
  String get videoAddChapterButton => '章节标记';

  @override
  String get videoChapterNavHeader => '章节导航';

  @override
  String get videoGlobalGradeTitle => '整体调色';

  @override
  String get videoMoreParamsTitle => '更多参数';

  @override
  String get videoUnsavedTitle => '保存修改？';

  @override
  String get videoUnsavedMessage => '退出后本次剪辑与调色修改将丢失。';

  @override
  String get videoDiscardChanges => '不保存';

  @override
  String get videoGlobalGradeOnSub => '作用于时间线所有片段';

  @override
  String get videoGlobalGradeOffSub => '仅作用于当前片段';

  @override
  String get videoGlobalGradeHint => '整体调色会叠加在当前片段的单独调色之前；关键帧仍按片段记录。';

  @override
  String get videoKeyframeParamLabel => '关键帧参数';

  @override
  String get videoAddKeyframeButton => '打关键帧';

  @override
  String get videoKeyframeListHeader => '关键帧列表';

  @override
  String get videoPresetEntryTitle => '调色预设：保存 / 套用 / 导入导出';

  @override
  String get videoCopiedGlobalGradeToast => '已复制整体调色';

  @override
  String get videoCopiedClipGradeToast => '已复制当前片段调色';

  @override
  String get videoCopyGradeAction => '复制调色';

  @override
  String get videoPasteGradeAction => '粘贴调色';

  @override
  String get videoRefresh4sPreview => '刷新 4 秒调色预览';

  @override
  String get videoGenerate4sPreview => '生成 4 秒调色预览';

  @override
  String videoGlobalGradeStatusChip(String status) {
    return '整体调色：$status';
  }

  @override
  String get videoStatusEnabled => '已启用';

  @override
  String videoKeyframeCountChip(int count) {
    return '关键帧：$count 个';
  }

  @override
  String videoWheelHue(String wheel) {
    return '$wheel 色相';
  }

  @override
  String videoWheelSaturation(String wheel) {
    return '$wheel 饱和度';
  }

  @override
  String videoWheelLuma(String wheel) {
    return '$wheel 亮度';
  }

  @override
  String get videoCurveLinear => '线性';

  @override
  String get videoCurveEaseInOut => '缓入缓出';

  @override
  String get videoLutGlobalTitle => '整体 LUT 还原色彩';

  @override
  String get videoLutClipTitle => '当前片段 LUT 还原色彩';

  @override
  String get videoLutPathHint => '.cube / PNG LUT 文件路径';

  @override
  String get videoPickLutTooltip => '选择 LUT 文件';

  @override
  String get videoApplyLutAction => '应用 LUT';

  @override
  String get videoLutIntensityLabel => 'LUT 强度';

  @override
  String get videoColorUnlabeled => '未标注';

  @override
  String videoSourceColorLabel(String label) {
    return '源色彩：$label';
  }

  @override
  String videoHdrToneMapHint(String label) {
    return '检测到 HDR 源（$label）。导出按 SDR Rec.709 做色调映射；N-Log 需配合 LUT 还原。';
  }

  @override
  String get videoSdrSourceHint => 'SDR 源，直接使用当前调色与 LUT，不会额外做 HDR 映射。';

  @override
  String get videoAudioMute => '静音';

  @override
  String get videoAudioVolume => '音量';

  @override
  String get videoAudioFadeIn => '淡入（秒）';

  @override
  String get videoAudioFadeOut => '淡出（秒）';

  @override
  String get videoExportSettingsHeader => '导出设置';

  @override
  String videoHwHevcStatus(String status) {
    return '硬件 HEVC 解码：$status';
  }

  @override
  String get videoExport4k60Note => '4K/60 为尽力支持；若设备编码器不支持，导出会失败并保留原片。';

  @override
  String get videoNoHevc10BitWarning =>
      '未检测到 HEVC Main10 硬件解码；10-bit N-Log/HLG 可能无法预览，导出前请先试跑 4 秒预览。';

  @override
  String get videoCodecLabel => '编码格式';

  @override
  String get videoCodecH264 => 'H.264（兼容性最好）';

  @override
  String get videoCodecHevc => 'HEVC（体积更小）';

  @override
  String get videoCodecHevcUnsupported => 'HEVC（设备不支持）';

  @override
  String get videoResolutionLabel => '分辨率';

  @override
  String get videoFpsLabel => '帧率';

  @override
  String get videoBitrateLabel => '码率';

  @override
  String get videoBitrate20 => '标准 20 Mbps';

  @override
  String get videoBitrate40 => '高画质 40 Mbps';

  @override
  String get videoBitrate80 => '专业 80 Mbps';

  @override
  String videoExportingProgressHint(int percent) {
    return '正在导出 $percent%，请保持应用前台运行';
  }

  @override
  String get videoCancelExport => '取消导出';

  @override
  String get videoExportToDcimButton => '导出到 DCIM/Zync';

  @override
  String get scopeTitle => '视频示波器';

  @override
  String get scopeCaptureFrameTooltip => '抓取当前帧';

  @override
  String get scopeWaveform => '波形图';

  @override
  String get scopeVectorscope => '矢量示波器';

  @override
  String get scopeAnalyzing => '正在分析当前帧…';

  @override
  String get scopeEmptyHint => '点击右上角刷新抓取当前帧';

  @override
  String get scopeLumaHistogram => '亮度直方图';

  @override
  String get scopePeak => '峰值';

  @override
  String get scopeAverage => '平均';

  @override
  String get scopeBlackLevel => '黑位';

  @override
  String get scopeHighlightClip => '高光削波';

  @override
  String get scopeShadowClip => '暗部削波';

  @override
  String get wmStudioTitle => '水印工坊';

  @override
  String get wmPickFromAlbumTooltip => '从手机相册选图';

  @override
  String get wmStyleSettingsTooltip => '水印设置（样式 / 内容 / 文字 / Logo）';

  @override
  String get wmExportQualityTitle => '导出质量';

  @override
  String wmExportQualityMenuLabel(String label, int quality) {
    return '导出质量：$label（q$quality）';
  }

  @override
  String get exportQualityOriginal => '原图质量';

  @override
  String get exportQualityStandard => '标准';

  @override
  String get exportQualityCompact => '省空间';

  @override
  String get wmSaveHighResTooltip => '保存高清成片至相册';

  @override
  String get wmShowingOriginalBadge => '显示原片中';

  @override
  String get wmHoldToCompareHint => '按住对比原片';

  @override
  String get wmPickPhotoEmptyPrompt => '选择本地照片进行调色加水印';

  @override
  String get wmEditExifTag => '微调参数';

  @override
  String get wmTabWatermark => '添加水印';

  @override
  String get wmTabColorGrade => '调色预设';

  @override
  String get wmTabPhotoEdit => '图像编辑';

  @override
  String get wmPureGradeModeTitle => '当前处于【纯滤镜调色模式】';

  @override
  String get wmPureGradeModeSub => '画面不添加任何边框或水印文字，保持原图全画幅尺寸直出。';

  @override
  String get wmGoToGradeButton => '去调色';

  @override
  String get wmBorderColorShort => '边框颜色';

  @override
  String get wmTextColorShort => '字体颜色';

  @override
  String get wmDetailSettingsShort => '详细设置';

  @override
  String get wmGradeCatTone => '基础色调';

  @override
  String get wmGradeCatWb => '白平衡';

  @override
  String get wmGradeCatPresence => '偏好质感';

  @override
  String get wmGradeCatSplit => '颜色分级';

  @override
  String get wmGradeCatFilm => '胶片预设';

  @override
  String get wmGradeCatEffects => '镜头与效果';

  @override
  String get wmCurrentModeNoWatermark => '当前模式: 纯调色直出 (无水印)';

  @override
  String wmCurrentTemplateLabel(String name) {
    return '当前水印: $name';
  }

  @override
  String get wmEnableWatermarkSwitch => '开启水印';

  @override
  String get wmDisableWatermarkSwitch => '关闭水印 (仅调色)';

  @override
  String wmImportedExifToast(String title) {
    return '已成功导入本地照片，已自动提取拍摄参数（$title）';
  }

  @override
  String get wmDecodeImageFailed => '图片解码失败';

  @override
  String wmParseImageFailed(String error) {
    return '图片解析失败: $error';
  }

  @override
  String get wmSelectPhotoFirstHint => '请先点击右上角相册图标选择照片，或从相机相册导入';

  @override
  String get wmRawFullDecodeFailed => 'RAW 全尺寸解码失败';

  @override
  String get wmSaveAlbumFailed => '保存到系统相册失败';

  @override
  String wmSavedSuccessToast(int width, int height, String sizeMb) {
    return '已保存到系统相册 · $width×$height · ${sizeMb}MB';
  }

  @override
  String get wmViewInAlbumAction => '在相册查看';

  @override
  String wmExportFailedToast(String error) {
    return '导出失败: $error';
  }

  @override
  String get wmExifSheetTitle => '微调拍摄参数';

  @override
  String get wmExifSheetSub => '对无芯片手动镜头或无 EXIF 照片，可在此自由修改显示参数';

  @override
  String get wmExifCameraLabel => '相机机型';

  @override
  String get wmExifCameraHint => '如 Z 30, Z 8, Z fc';

  @override
  String get wmExifLensLabel => '镜头型号';

  @override
  String get wmExifLensHint => '如 NIKKOR Z 40mm f/2';

  @override
  String get wmExifApertureLabel => '光圈值';

  @override
  String get wmExifApertureHint => '如 f/1.8';

  @override
  String get wmExifShutterLabel => '快门速度';

  @override
  String get wmExifShutterHint => '如 1/250s';

  @override
  String get wmExifIsoLabel => '感光度';

  @override
  String get wmExifIsoHint => '如 ISO 100';

  @override
  String get wmExifFocalLabel => '焦距';

  @override
  String get wmExifFocalHint => '如 40mm';

  @override
  String get wmExifDateLabel => '拍摄时间';

  @override
  String get wmExifDateHint => '如 2026.10.06 14:32';

  @override
  String get wmExifApplyButton => '应用参数';

  @override
  String get wmSettingsSheetTitle => '水印设置';

  @override
  String get wmSettingsSheetSub => '颜色、字号、字距、行距与内容开关会自动保存；Logo 图片仅本次会话保留';

  @override
  String get wmLogoSectionTitle => 'Logo 贴图';

  @override
  String get wmLogoReadFailedToast => 'Logo 图片读取失败';

  @override
  String get wmLogoPickButton => '选择 Logo';

  @override
  String get wmLogoChangeButton => '更换 Logo';

  @override
  String get wmLogoSizeLabel => 'Logo 大小';

  @override
  String get wmLogoOpacityLabel => 'Logo 透明度';

  @override
  String get wmSizeSmall => '小';

  @override
  String get wmSizeMedium => '中';

  @override
  String get wmSizeLarge => '大';

  @override
  String get wmOpacityOpaque => '不透明';

  @override
  String get wmOpacitySemi => '半透明';

  @override
  String get wmOpacityLight => '淡';

  @override
  String get wmLogoPositionLabel => 'Logo 位置';

  @override
  String get adjExposure => '曝光';

  @override
  String get adjExposureDesc => '调整画面全局亮度 (-2EV ~ +2EV)';

  @override
  String get adjContrast => '对比度';

  @override
  String get adjContrastDesc => '增强或降低画面明暗反差';

  @override
  String get adjHighlights => '高光';

  @override
  String get adjHighlightsDesc => '压暗过曝高光或提升亮部层次';

  @override
  String get adjShadows => '阴影';

  @override
  String get adjShadowsDesc => '提亮暗部死黑或加深暗影深度';

  @override
  String get adjWhites => '白色色阶';

  @override
  String get adjWhitesDesc => '微调高光纯白剪切阈值';

  @override
  String get adjBlacks => '黑色色阶';

  @override
  String get adjBlacksDesc => '微调暗部纯黑剪切点';

  @override
  String get adjTemperature => '色温';

  @override
  String get adjTemperatureDesc => '向左偏冷蓝 (冷调天空/雪景)，向右偏暖黄 (日落/人像金黄)';

  @override
  String get adjTint => '色调';

  @override
  String get adjTintDesc => '向左校正偏绿，向右偏洋红品红补偿';

  @override
  String get adjClarity => '清晰度';

  @override
  String get adjClarityDesc => '调整中间调微反差，强化景物轮廓肌理';

  @override
  String get adjTexture => '纹理';

  @override
  String get adjTextureDesc => '强化或柔化中高频细节，为人像微磨皮或突出毛发轮廓';

  @override
  String get adjDehaze => '去朦胧';

  @override
  String get adjDehazeDesc => '消除逆光光雾漫反射，显著增加画面通透感';

  @override
  String get adjVibrance => '鲜艳度';

  @override
  String get adjVibranceDesc => '优先提升未饱和低彩度区域，智能保护人像肤色';

  @override
  String get adjSaturation => '饱和度';

  @override
  String get adjSaturationDesc => '全局色彩纯度，降至最低为纯黑白，最高为浓郁艳丽';

  @override
  String get adjSplitToningInfo =>
      '色彩分级 (Split Toning)：分别为画面高光亮部与阴影暗部注入特定色调，打造电影感与日式冷暖色彩分离。';

  @override
  String get adjHighlightHue => '高光色相';

  @override
  String get adjHighlightHueDesc =>
      '高光注入色相 (0°~360°)，暖金色约 35°~45°，青蓝约 195°~210°';

  @override
  String get adjHighlightSat => '高光饱和度';

  @override
  String get adjHighlightSatDesc => '高光色调注入浓度 (0%~100%)';

  @override
  String get adjShadowHue => '阴影色相';

  @override
  String get adjShadowHueDesc =>
      '阴影注入色相 (0°~360°)，冷青蓝约 200°~220°，复古品红约 300°~320°';

  @override
  String get adjShadowSat => '阴影饱和度';

  @override
  String get adjShadowSatDesc => '阴影色调注入浓度 (0%~100%)';

  @override
  String get adjMidtones => '中间调';

  @override
  String get adjSharpening => '锐化';

  @override
  String get adjNoiseReduction => '降噪';

  @override
  String get adjLensDistortion => '镜头畸变';

  @override
  String get adjLensVignette => '镜头暗角';

  @override
  String get adjLensVignetteDesc => '向右加深电影边缘黑暗角，向左添加高调纯白晕影';

  @override
  String get adjChromaticAberration => '色差校正';

  @override
  String get adjFilmGrain => '胶片颗粒';

  @override
  String get adjFilmGrainDesc => '模拟经典银盐胶片细密颗粒噪点，显著增加怀旧与故事感';

  @override
  String get adjToneCurve => '曲线';

  @override
  String get adjColorWheel => '色轮';

  @override
  String wmFilterAllCount(int count) {
    return '全部 ($count)';
  }

  @override
  String wmRecipeSummaryPrefix(String summary) {
    return '机内配方: $summary';
  }

  @override
  String get wmPresetIntensity => '预设浓度';

  @override
  String get wmProRawSectionEntry => '专业参数：LUT / 降噪 / 锐化 / 镜头校正';

  @override
  String wmLoadedFilterSlidersToast(String name) {
    return '已载入【$name】全套参数至调色滑块，可自由深度微调！';
  }

  @override
  String wmLoadFilterToSlidersButton(String name) {
    return '载入【$name】参数至滑块 (支持深度微调)';
  }

  @override
  String get wmProRawSheetTitle => '专业 RAW 参数';

  @override
  String get wmStyleFollowTemplate => '跟随模板';

  @override
  String get wmStylePureWhite => '纯白';

  @override
  String get wmStyleDeepBlack => '深黑';

  @override
  String get wmStyleCream => '米白';

  @override
  String get wmStyleNikonGold => '尼康金';

  @override
  String get wmStyleCyan => '青';

  @override
  String get wmStyleMagenta => '品红';

  @override
  String get wmStyleDarkGrey => '深灰';

  @override
  String get wmStyleCustomColorTitle => '自定义颜色';

  @override
  String get wmStyleColorsSection => '配色';

  @override
  String get wmStyleFrameBgLabel => '边框 / 底色';

  @override
  String get wmStyleTextColorLabel => '字体颜色';

  @override
  String get wmStyleAccentColorLabel => '强调色';

  @override
  String get wmStyleTypographySection => '字号与排版';

  @override
  String get wmStyleTitleScale => '标题字号';

  @override
  String get wmStyleMetaScale => '参数字号';

  @override
  String get wmStyleCustomTextScale => '自定义字号';

  @override
  String get wmStyleLetterSpacing => '字距';

  @override
  String get wmStyleLineSpacing => '行距';

  @override
  String get wmStyleLineThickness => '线条厚度';

  @override
  String get wmStyleMarginScale => '留白比例';

  @override
  String get wmStyleCornerRadius => '卡片圆角';

  @override
  String get wmStyleOpacity => '不透明度';

  @override
  String get wmStyleFontFamily => '字体';

  @override
  String get wmStyleFontDefault => '默认';

  @override
  String get wmStyleFontSerif => '衬线';

  @override
  String get wmStyleFontMono => '等宽';

  @override
  String get wmStyleFontCondensed => '窄体';

  @override
  String get wmStyleFontWeight => '字重';

  @override
  String get wmStyleWeightRegular => '常规';

  @override
  String get wmStyleWeightMedium => '中粗';

  @override
  String get wmStyleWeightBold => '粗体';

  @override
  String get wmStyleWeightBlack => '特粗';

  @override
  String get wmStyleContentSection => '内容';

  @override
  String get wmStyleShowModel => '机型';

  @override
  String get wmStyleShowLens => '镜头';

  @override
  String get wmStyleShowExposure => '拍摄参数';

  @override
  String get wmStyleShowDate => '拍摄日期';

  @override
  String get wmStyleShowDetails => '展示拍摄时间与细节';

  @override
  String get wmStyleCustomTextSection => '自定义文字';

  @override
  String get wmStyleCustomLine1Label => '自定义文字 1';

  @override
  String get wmStyleCustomLine1Hint => '例如 © 2026 你的名字';

  @override
  String get wmStyleCustomLine2Label => '自定义文字 2';

  @override
  String get wmStyleCustomLine2Hint => '例如 Nikon Z 30';

  @override
  String get wmStyleTextAlign => '文字对齐';

  @override
  String get wmStyleAlignLeft => '左对齐';

  @override
  String get wmStyleAlignCenter => '居中';

  @override
  String get wmStyleAlignRight => '右对齐';

  @override
  String get wmCornerTopLeft => '左上';

  @override
  String get wmCornerTopRight => '右上';

  @override
  String get wmCornerBottomLeft => '左下';

  @override
  String get wmCornerBottomRight => '右下';

  @override
  String get collageTitle => '拼图';

  @override
  String get collageInsufficientPhotos => '可用素材不足 2 张，无法拼图';

  @override
  String collageSkippedUnreadableToast(int count) {
    return '已跳过 $count 张无法读取的照片';
  }

  @override
  String get collageSaveSuccessTitle => '拼图已保存到系统相册';

  @override
  String get collageSaveSuccessBody => '已保存至系统相册 (Pictures/Zync)，可在手机自带相册即刻查看。';

  @override
  String get collagePreparingMaterials => '正在准备拼图素材...';

  @override
  String get collageWatermarkDragHint => '已应用水印模板，完整效果见「水印」页；此处直接拖动/捏合调整每张图片。';

  @override
  String get collageTabLayout => '布局';

  @override
  String get collageTabWatermark => '水印';

  @override
  String get collageNoWatermark => '无水印';

  @override
  String get collageMethodLabel => '拼接方式';

  @override
  String get collageAspectLabel => '比例';

  @override
  String get collageBorderLabel => '边框';

  @override
  String get collageOutputResolution => '输出分辨率';

  @override
  String get collageFileSize => '文件大小';

  @override
  String get collageSharedWatermarkSub => '与水印工坊共用同一套颜色、字号和排版设置';

  @override
  String get settingsTitle => '系统设置';

  @override
  String get settingsGroupPreferences => '偏好设置';

  @override
  String get settingsGroupCameraTransfer => '相机与传输';

  @override
  String get settingsGroupSystem => '系统';

  @override
  String get settingsAppearanceTitle => '外观与显示';

  @override
  String get settingsAppearanceSub => '跟随系统、浅色或深色';

  @override
  String get settingsLanguageTitle => '应用语言';

  @override
  String get settingsLanguageSub => 'English · 简体中文 · 日本語';

  @override
  String get settingsCameraTitle => '相机连接';

  @override
  String get settingsCameraSub => 'IP、端口与网卡绑定';

  @override
  String get settingsWirelessTitle => '无线与传输';

  @override
  String get settingsWirelessSub => '保活、断线恢复与边拍边传';

  @override
  String get settingsKeepAliveOnShort => '保活开';

  @override
  String get settingsKeepAliveOffShort => '保活关';

  @override
  String get settingsBatteryTitle => '电池与传输保护';

  @override
  String get settingsBatterySub => '低电量暂停与恢复';

  @override
  String settingsThresholdValue(int threshold) {
    return '$threshold% 阈值';
  }

  @override
  String get settingsLogsTitle => '诊断与日志';

  @override
  String get settingsLogsSub => '协议握手与通信记录';

  @override
  String settingsLogsCountValue(int count) {
    return '$count 条记录';
  }

  @override
  String get settingsAboutTitle => '关于 Zync';

  @override
  String get settingsAboutSub => '版本、更新与开源许可';

  @override
  String get settingsReplayOnboardingTitle => '欢迎引导';

  @override
  String get settingsReplayOnboardingSub => '重新查看语言、外观、设备布局与连接引导';

  @override
  String get settingsAppearanceModeSection => '外观模式';

  @override
  String get deviceLayoutTitle => '设备布局';

  @override
  String get deviceLayoutSystem => '跟随系统';

  @override
  String get deviceLayoutSystemSub => '根据设备屏幕与当前窗口宽度自适应';

  @override
  String get deviceLayoutPhone => '手机模式';

  @override
  String get deviceLayoutPhoneSub => '固定手机布局与竖屏方向';

  @override
  String get deviceLayoutTablet => '平板模式';

  @override
  String get deviceLayoutTabletSub => '固定平板布局与横屏方向';

  @override
  String get deviceLayoutOnboardingSub => '固定使用手机或平板布局，也可以跟随设备自动适配';

  @override
  String get settingsColorPreviewSection => '颜色预览';

  @override
  String get settingsColorPreviewTileTitle => '背景 / 卡片 / 强调色';

  @override
  String get settingsConfigIpTitle => '配置相机 IP 地址';

  @override
  String get settingsConfigIpSub => '尼康 Z 系列相机热点默认网关为 192.168.0.1';

  @override
  String get settingsIpAddressField => 'IP 地址';

  @override
  String get settingsConfigPortTitle => '配置 PTP/IP 端口';

  @override
  String get settingsConfigPortSub => '尼康 PTP/IP 硬件标准通信端口为 15740';

  @override
  String get settingsPortField => '端口号';

  @override
  String get settingsPtpNetworkSection => 'PTP/IP 网络';

  @override
  String get settingsDefaultCameraIp => '默认相机 IP 地址';

  @override
  String get settingsPtpPortTile => 'PTP/IP 通信端口';

  @override
  String get settingsRestoreDefaultIpTile => '尼康 Z 系列默认热点预设';

  @override
  String get settingsRestoredDefaultIpToast => '已恢复尼康 Z 系列默认相机热点地址';

  @override
  String get settingsAndroidNetworkSection => 'Android 网络';

  @override
  String get settingsAutoBindTitle => 'Android 进程网卡强绑定';

  @override
  String get settingsAutoBindSub => '连接相机热点时优先绑定 Wi-Fi 网卡';

  @override
  String get settingsKeepAliveSection => '连接保持';

  @override
  String get settingsKeepAliveToggleTitle => '后台保持相机 Wi-Fi 连接';

  @override
  String get settingsHeartbeatTitle => 'PTP/IP 心跳间隔';

  @override
  String settingsHeartbeatValue(int seconds) {
    return '$seconds 秒 (防止相机自动休眠)';
  }

  @override
  String get settingsShootTransferSection => '边拍边传';

  @override
  String get settingsDownloadRawTitle => '同步 RAW 格式';

  @override
  String get settingsDownloadRawSub => '同时下载 NEF / NRW 文件';

  @override
  String get settingsDeleteConfirmSection => '删除与确认';

  @override
  String get settingsConfirmDeleteTitle => '删除前再次确认';

  @override
  String get settingsConfirmDeleteSub => '关闭后，选定删除范围即执行不可恢复的删除';

  @override
  String get settingsPowerProtectionSection => '低电量传输保护';

  @override
  String get settingsPowerProtectionToggle => '启用低电量传输保护';

  @override
  String get settingsPowerThresholdTile => '电量暂停保护阈值';

  @override
  String get settingsHysteresisTitle => '迟滞恢复机制 (+5%)';

  @override
  String get settingsHysteresisValue => '电量回升至阈值 +5% 自动恢复';

  @override
  String get settingsActiveTransferRuleTitle => '正在传输任务';

  @override
  String get settingsActiveTransferRuleValue => '完成当前文件写入后再暂停 (不截断)';

  @override
  String get settingsLogsSection => '协议通信诊断';

  @override
  String get settingsViewLogsTile => '查看协议握手与通信日志';

  @override
  String get settingsClearLogsTile => '清空通信诊断日志';

  @override
  String get settingsClearedLogsToast => '已清空全部日志';

  @override
  String get settingsLogsViewerTitle => '底层协议通信与握手日志';

  @override
  String get settingsCopyAllLogsTooltip => '复制全部日志';

  @override
  String get settingsCopiedLogsToast => '已复制全部通信日志至剪贴板';

  @override
  String get settingsClearLogsTooltip => '清空日志';

  @override
  String get settingsLogsEmpty => '暂无通信日志';

  @override
  String get settingsVersionSection => '版本与更新';

  @override
  String get settingsAppVersionTile => '应用版本';

  @override
  String get settingsCheckUpdateTile => '检查新版本';

  @override
  String get settingsCheckUpdateValue => '在线检测 (GitHub)';

  @override
  String get settingsTechSection => '技术信息';

  @override
  String get settingsDriverArchTile => '驱动架构';

  @override
  String get settingsUiSystemTile => 'UI 体系';

  @override
  String get settingsUiSystemValue => 'Zync Pro Darkroom 专业暗房设计系统';

  @override
  String get settingsProjectSection => '项目与许可';

  @override
  String get settingsRepoUrlTile => '项目地址';

  @override
  String get settingsOpenSourceCreditsTile => '开源致谢';

  @override
  String get settingsOpenSourceCreditsSub => '核心项目、协议参考与运行时依赖';

  @override
  String settingsCreditsCountValue(int count) {
    return '$count 项';
  }

  @override
  String get settingsLicenseDisclaimerTitle => '许可说明';

  @override
  String get settingsLicenseDisclaimerBody =>
      '各项目的版权与许可证归原作者所有。未声明许可证的项目仅作兼容性参考。';

  @override
  String get settingsCreditsCoreGroup => '核心项目与协议参考';

  @override
  String get settingsCreditsDesignGroup => '界面设计参考';

  @override
  String get settingsCreditsRuntimeGroup => '运行时与基础依赖';

  @override
  String get settingsAppLicenseTile => '应用许可证';

  @override
  String get settingsCannotOpenUrlToast => '无法打开项目地址';

  @override
  String get updateDefaultChangelog => '修复已知问题，优化使用体验。';

  @override
  String get updateCheckingToast => '正在检查新版本...';

  @override
  String get updateCheckFailedTitle => '检查更新失败';

  @override
  String get updateCheckFailedBody =>
      '无法连接到更新服务器，请检查网络连接后重试。\n\n您也可以前往 GitHub 查看最新发布。';

  @override
  String get updateUpToDateTitle => '已是最新版本';

  @override
  String updateUpToDateBody(String version, String source) {
    return '当前版本 v$version 已经是最新版本，无需更新！\n检测源: $source 发布';
  }

  @override
  String get updateCheckErrorTitle => '检查更新出错';

  @override
  String get updateOpenWebsite => '打开官网';

  @override
  String get updatePreparing => '准备中...';

  @override
  String get updateInstallerFailedToast => '调起安装器失败，请检查未知来源安装权限或选择浏览器下载';

  @override
  String get updateBrowserDownload => '浏览器下载';

  @override
  String updateSkippedVersionToast(String version) {
    return '已跳过版本 v$version，后续启动不再提醒';
  }

  @override
  String get updateNewVersionTitle => '发现新版本';

  @override
  String get updateSourceGithub => 'GitHub 发布';

  @override
  String get updateChangelogHeader => '更新内容';

  @override
  String updatePackageSizeLabel(String size) {
    return '安装包大小: $size';
  }

  @override
  String updateDownloadingPct(String percent) {
    return '正在下载: $percent%';
  }

  @override
  String get updateSkipThisVersion => '跳过该版';

  @override
  String get updateLater => '稍后';

  @override
  String get updateInstallNow => '立即安装';

  @override
  String get updateDownloadAndInstall => '下载并安装';

  @override
  String get updateOpenInBrowserTooltip => '在浏览器中打开下载';

  @override
  String get updateSha256MismatchError => '安装包 SHA-256 校验失败，已拒绝安装';

  @override
  String get hubTitle => '工作台';

  @override
  String get hubBentoQuickTransferTitle => '选片快传';

  @override
  String get hubBentoQuickTransferSub => '浏览相机存储卡照片并同步至手机';

  @override
  String get hubBentoWatermarkTitle => '水印暗房';

  @override
  String get hubBentoWatermarkSub => '画框模板与专业胶片调色';

  @override
  String get hubBentoCollageTitle => '拼图工坊';

  @override
  String get hubBentoCollageSub => '多张照片自由版式拼接';

  @override
  String get hubBentoTransfersTitle => '传输中心';

  @override
  String get hubBentoTransfersIdle => '队列空闲';

  @override
  String hubBentoTransfersActive(int count) {
    return '$count 项任务进行中';
  }

  @override
  String get hubRecentPhotosTitle => '最近影像';

  @override
  String get hubRecentPhotosEmpty => '暂无最近照片';

  @override
  String get hubShootAndTransferQuick => '边拍边传';

  @override
  String get hubHelpGuideTooltip => '连接排查与指南';

  @override
  String get hubGuideTitle => '相机连接指南';

  @override
  String get hubGuideWifiTitle => 'Wi-Fi 直连步骤';

  @override
  String get hubGuideWifiBody =>
      '1. 开启相机菜单中的「连接至智能设备」或「Wi-Fi 模式」\n2. 手机 Wi-Fi 列表中连接相机广播的热点（如 NIKON_...）\n3. 回到本 App 点击「立即连接」即可自动建立 PTP/IP 握手';

  @override
  String get hubGuideUsbTitle => 'USB OTG 直连步骤';

  @override
  String get hubGuideUsbBody =>
      '1. 使用 USB-C 数据线或 OTG 转接头连接手机与相机\n2. 将相机电源打开\n3. 手机弹出 USB 权限提示时勾选「始终允许」，点击「立即连接」';

  @override
  String get hubGuideClose => '知道了';

  @override
  String get connectOneTapUsb => '连接 USB 相机';

  @override
  String get connectSelectWifi => '选择相机 Wi-Fi';

  @override
  String get connectQuickConnect => '立即连接';

  @override
  String get connectUsbDetectedHeader => '已检测到 USB 相机设备';

  @override
  String get connectWifiDetectedHeader => '当前 Wi-Fi 网络';

  @override
  String get wmDockTemplate => '画框版式';

  @override
  String get wmDockPresetGrade => '预设调节';

  @override
  String get wmDockSpektrafilm => '胶片模拟';

  @override
  String get wmDockRetouch => '精修消除';

  @override
  String get wmDockGeometry => '裁切几何';

  @override
  String get wmSubPalette => '配色边距';

  @override
  String get wmSubToggles => '开关文案';

  @override
  String get wmSubTypography => '字体字号';

  @override
  String get wmSubLogo => 'Logo 贴图';

  @override
  String get wmHistogramHudTooltip => '直方图 HUD';

  @override
  String get wmDialResetAll => '重置全部';

  @override
  String get wmDialTransferToGrade => '转入精调';

  @override
  String get wmDialSaveAsPreset => '存为预设';

  @override
  String get wmDialCategoryPreset => '★ 预设库';

  @override
  String get wmDialPresetCustomGroup => '我的预设';

  @override
  String get wmDialSavePresetPrompt => '输入预设名称';

  @override
  String wmDialSavePresetSuccess(String name) {
    return '已成功保存预设「$name」';
  }

  @override
  String get wmDialActiveLutButton => '选择 3D LUT 文件';

  @override
  String get wmDialNoLutChosen => '未加载 LUT 文件';

  @override
  String get wmExportMenuTitle => '导出画质';

  @override
  String get galleryTabCameraCard => '相机卡';

  @override
  String get galleryTabExportedPhoneShort => '已导出';

  @override
  String get galleryActionSelectAll => '全选';

  @override
  String get galleryActionDeselect => '取消全选';

  @override
  String get galleryExifDetailSheetTitle => '拍摄参数详情';

  @override
  String get galleryCollageDirectModeTitle => '选择拼图照片 (2-9张)';

  @override
  String get wmViewModeListTooltip => '一行一种列表（带滚动条）';

  @override
  String get wmViewModePagedTooltip => '自适应屏幕高度分页';

  @override
  String get wmTabletTuneAction => '微调';

  @override
  String get wmTabletSectionTemplates => '水印版式';

  @override
  String get wmTabletSectionStyle => '样式微调';

  @override
  String get wmTabletPagePrev => '上一页';

  @override
  String get wmTabletPageNext => '下一页';

  @override
  String wmTabletPageIndicator(Object current, Object total) {
    return '第 $current / $total 页';
  }

  @override
  String get wmTabletPureGradeHint => '当前为纯滤镜调色模式，未启用画框水印';

  @override
  String get wmTabletPureGradeAction => '选择水印版式';

  @override
  String get navColorShort => '色彩优化';

  @override
  String get navStudioShort => '水印工坊';

  @override
  String get navPictureControl => '色彩优化';

  @override
  String get pcStudioTitle => '色彩优化';

  @override
  String get pcImportFilesAction => '导入配方';

  @override
  String get pcBatchWriteAction => '批量写入';

  @override
  String get pcRestoreBuiltinTooltip => '恢复内置配方';

  @override
  String pcTabLocalLibrary(Object count) {
    return '本地配方库 ($count)';
  }

  @override
  String get pcTabCameraSlots => '相机槽位 C1–C9';

  @override
  String get pcStatusDisconnected => '未连接相机 · 可浏览与管理本地 NP3/NCP 配方';

  @override
  String pcStatusVerified(Object model) {
    return '$model · 已验证 C1–C9 直写 (0x90CD)';
  }

  @override
  String pcStatusExperimental(Object model) {
    return '$model · 实验性 C1–C9 直写 (0x90CD)';
  }

  @override
  String pcStatusUnsupported(Object model) {
    return '$model · 当前机身未声明 0x90CD 优化校准写入支持';
  }

  @override
  String get pcApproxPreviewBadge => '近似效果预览';

  @override
  String get pcPickCustomSampleAction => '自选样片';

  @override
  String get pcResetSampleAction => '内置样片';

  @override
  String get pcFilterAll => '全部';

  @override
  String get pcCurveTitle => '阶调曲线 (257点 15-bit LUT)';

  @override
  String get pcCurveLinearHint => '标准线性阶调（无自定义曲线块）';

  @override
  String get pcParamsTitle => '优化校准参数';

  @override
  String get pcParamBase => '基底';

  @override
  String get pcParamSharpening => '锐化';

  @override
  String get pcParamMidSharpening => '中锐化';

  @override
  String get pcParamClarity => '清晰度';

  @override
  String get pcParamContrast => '对比度';

  @override
  String get pcParamBrightness => '亮度';

  @override
  String get pcParamSaturation => '饱和度';

  @override
  String get pcParamHue => '色相';

  @override
  String get pcParamMonoFilter => '滤镜';

  @override
  String get pcParamMonoToning => '调色';

  @override
  String get pcFcSectionTitle => 'Flexible Color (0310) 扩展色阶与色彩混合器';

  @override
  String get pcFcConvertHint =>
      'C1–C9 机内直写仅支持标准 NP3 (0300) 与 NCP (0100)。点击右侧可将该云创配方一键拟合转换为标准 NP3 后写入相机。';

  @override
  String get pcFcConvertButton => '转为标准 NP3';

  @override
  String pcFcConvertedToast(Object name) {
    return '已生成标准适配版「$name」，可直接写入相机 C1–C9';
  }

  @override
  String get pcWriteToCameraButton => '写入相机 C1–C9';

  @override
  String get pcWriteDisabledFcTooltip => 'Flexible Color 配方请先转为标准 NP3';

  @override
  String get pcRenameAction => '重命名';

  @override
  String get pcShareAction => '分享导出';

  @override
  String get pcRenameDialogTitle => '重命名配方';

  @override
  String get pcRenameCameraField => '机内显示名称 (ASCII，最多 19 字符)';

  @override
  String get pcRenameCameraHelper =>
      '写入 .NP3/.NCP 内部 0x200 字段，将在尼康相机 C1–C9 菜单中直接显示';

  @override
  String get pcRenameNoteField => '本地中文备注名称（仅在 Zync 内显示）';

  @override
  String pcRenameSavedToast(Object name) {
    return '已更新配方名称：「$name」';
  }

  @override
  String get pcDeleteConfirmTitle => '删除本地配方';

  @override
  String pcDeleteConfirmBody(Object name) {
    return '确定从本地配方库删除「$name」吗？';
  }

  @override
  String pcImportReportToast(
    Object duplicates,
    Object imported,
    Object invalid,
  ) {
    return '成功导入 $imported 款配方（跳过重复 $duplicates，忽略无效 $invalid）';
  }

  @override
  String get pcRefreshSlotsTooltip => '刷新相机 C1–C9 槽位';

  @override
  String get pcSlotEmptyLabel => '空槽位 · 尚未写入自定义优化校准';

  @override
  String get pcSlotActiveBadge => '当前激活 (0xD200)';

  @override
  String get pcSlotSetActiveButton => '设为当前激活';

  @override
  String pcSlotActivatedToast(Object slot) {
    return '已将相机当前优化校准切换为 $slot';
  }

  @override
  String get pcSlotActivateFailedToast => '切换当前优化校准失败，请确认相机处于 P/S/A/M 拍摄档位';

  @override
  String get pcSlotOverwriteButton => '选择配方写入';

  @override
  String get pcSlotBackupToLocalButton => '读回备份到手机';

  @override
  String pcSlotBackupSuccessToast(Object name, Object slot) {
    return '已将 $slot「$name」读回并保存为本地 .NP3 配方';
  }

  @override
  String get pcWriteDialogTitle => '写入相机槽位 C1–C9';

  @override
  String pcWriteDialogSubtitle(Object name) {
    return '选择要写入「$name」的相机自定义优化校准槽位（会覆盖所选槽位原有配方）：';
  }

  @override
  String get pcWriteSetActiveCheckbox => '写入完成后立即将该槽位设为相机当前激活优化校准 (0xD200)';

  @override
  String get pcWriteConfirmButton => '写入并校验';

  @override
  String pcWriteSuccessToast(Object name, Object slot) {
    return '已写入 $slot（$name），已刷新相机槽位确认';
  }

  @override
  String pcWriteFailedToast(Object error) {
    return '写入失败：$error（请确认相机处于 P/S/A/M 档且未锁屏）';
  }

  @override
  String pcWriteVerifyFailedToast(Object slot) {
    return '未在 $slot 检测到刚写入的配方，请确认相机状态后重试';
  }

  @override
  String get pcBatchDialogTitle => '批量分配写入 C1–C9';

  @override
  String get pcBatchDialogSubtitle =>
      '为 C1–C9 槽位指派要写入的标准 NP3/NCP 配方，未指派的槽位将保持原样：';

  @override
  String get pcBatchSlotKeepUnchanged => '保持不变（不写入）';

  @override
  String pcBatchStartWriteButton(Object count) {
    return '开始批量写入 ($count)';
  }

  @override
  String pcBatchSummaryToast(Object failed, Object success) {
    return '批量写入完成：成功 $success 个，失败 $failed 个';
  }

  @override
  String get pcDisconnectedEmptyTitle => '尚未连接尼康相机';

  @override
  String get pcDisconnectedEmptySub =>
      '请先通过 Wi-Fi 热点或 USB OTG 连接相机（置于 P/S/A/M 档），即可直接读取、写入和激活 C1–C9 自定义优化校准槽位。';

  @override
  String get videoEnterEditor => '进入剪辑';

  @override
  String get videoPlay => '播放';

  @override
  String get videoPause => '暂停';

  @override
  String get videoLoading => '视频加载中…';

  @override
  String get pcCategoryPortrait => '人像写真';

  @override
  String get pcCategoryLandscape => '风光自然';

  @override
  String get pcCategoryStreet => '街拍纪实';

  @override
  String get pcCategoryFilm => '胶片复古';

  @override
  String get pcCategoryCinematic => '电影感';

  @override
  String get pcCategoryAiry => '日系清新';

  @override
  String get pcCategoryNight => '城市夜景';

  @override
  String get pcCategoryMono => '经典黑白';

  @override
  String get pcApproxBadge => '近似还原';

  @override
  String get pcCompareSplitHint => '左右拖动手柄对比';

  @override
  String get pcCompareOriginalLabel => '原图';

  @override
  String get pcCompareEffectLabel => '效果';

  @override
  String get wmPresetMine => '我的预设';

  @override
  String get wmPresetBuiltin => '内置调色';

  @override
  String get wmPresetSaveNew => '保存为新预设';

  @override
  String get wmPresetOverwrite => '覆盖';

  @override
  String get wmPresetRename => '重命名';

  @override
  String get wmPresetRenameTitle => '重命名预设';

  @override
  String get wmPresetDeleteTitle => '删除预设';

  @override
  String wmPresetDeleteConfirm(String name) {
    return '删除「$name」？此操作无法撤销。';
  }

  @override
  String wmPresetRenamedToast(String name) {
    return '已重命名为「$name」';
  }

  @override
  String get wmPresetDeletedToast => '预设已删除';

  @override
  String wmPresetAppliedToast(String name) {
    return '已应用「$name」';
  }

  @override
  String get wmPresetFilmBypassHint => '胶片模拟已启用，参数调节暂不生效';

  @override
  String get wmPresetFilmDisabledToast => '已关闭胶片模拟，参数调节重新生效';

  @override
  String get wmGradeCatDetail => '细节润饰';

  @override
  String get wmGradeDetailRawOnly => '仅 RAW 导出生效';

  @override
  String get spektraRawTip => '建议使用 RAW 格式图片以获得最佳胶片模拟效果';

  @override
  String get spektraStockSection => '底片';

  @override
  String get spektraPaperSection => '冲印介质';

  @override
  String get spektraOptics => '扩散滤镜';

  @override
  String get spektraCameraDiffusion => '镜头扩散';

  @override
  String get spektraPrintDiffusion => '放大机扩散';

  @override
  String get spektraPrintEv => '印相曝光';

  @override
  String get spektraGlare => '相纸反光';

  @override
  String get spektraSharpness => '扫描锐化';

  @override
  String get spektraOff => '关';

  @override
  String get spektraIntensity => '模拟浓度';

  @override
  String get spektraHalation => '红光晕';

  @override
  String get spektraHalationRadius => '光晕半径';

  @override
  String get spektraGrain => '银盐颗粒';

  @override
  String get spektraGrainSize => '颗粒粗细';

  @override
  String get spektraEnlargerWarmth => '放大机暖度';

  @override
  String get spektraEnlargerTint => '放大机色调';

  @override
  String get spektraExposure => '底片曝光';

  @override
  String get spektraDisable => '关闭胶片模拟';

  @override
  String get spektraActiveHint => '长按照片可与原图对比';

  @override
  String get wmPresetCustomActive => '手动调节';

  @override
  String get wmDetailSharpening => '锐化';

  @override
  String get wmDetailNoiseReduction => '降噪';

  @override
  String get spektraDirectScan => '底片直扫';

  @override
  String get spektraCatalogUnavailable => '此版本未包含 Spektrafilm 原生引擎，无法使用胶片模拟。';

  @override
  String get spektraPreviewFailed => '胶片预览渲染失败，已保留原图';

  @override
  String get navCapture => '拍摄台';

  @override
  String get captureTitle => '拍摄台';

  @override
  String get captureNotConnectedTitle => '尚未连接相机';

  @override
  String get captureNotConnectedBody =>
      '通过 Wi-Fi PTP/IP 或 USB-C OTG 连接相机即可开始实时取景。';

  @override
  String get captureGoConnect => '前往连接';

  @override
  String get captureLiveViewUnsupported => '当前相机不支持实时取景。';

  @override
  String get captureUnverifiedBody => '实时取景与遥控拍摄已在尼康 Z 30 上验证，其他机型可能表现不同。';

  @override
  String get captureLiveViewStarting => '正在启动取景…';

  @override
  String get captureLiveViewRunning => '取景中';

  @override
  String get captureLiveViewIdle => '取景已关闭';

  @override
  String get captureLiveViewSuspended => '已暂停';

  @override
  String get captureLiveViewExited => '相机已退出实时取景模式。';

  @override
  String get captureLiveViewLost => '取景意外中断。';

  @override
  String get captureShutter => '快门';

  @override
  String get captureFocus => '对焦';

  @override
  String get captureTapToFocus => '点击取景画面移动对焦点';

  @override
  String get captureExposureMode => '模式';

  @override
  String get captureAperture => '光圈';

  @override
  String get captureShutterSpeed => '快门速度';

  @override
  String get captureIso => 'ISO';

  @override
  String get captureExposureComp => '曝光补偿';

  @override
  String captureFps(String fps) {
    return '$fps fps';
  }

  @override
  String get captureChannelWifi => 'Wi-Fi';

  @override
  String get captureChannelUsb => 'USB';

  @override
  String captureSuccess(String fileName) {
    return '已拍摄 $fileName';
  }

  @override
  String captureQueued(String fileName) {
    return '已将 $fileName 加入传输队列';
  }

  @override
  String get captureUnconfirmedTitle => '拍摄可能尚未完成';

  @override
  String captureUnconfirmedBody(int seconds) {
    return '$seconds 秒内没有出现新文件。重拍前请先确认相机状态。';
  }

  @override
  String get captureRejectedBusy => '相机正忙，请稍后再试。';

  @override
  String get captureRejectedAccess => '相机拒绝了快门指令。';

  @override
  String get captureRejectedUnsupported => '当前相机不支持遥控快门。';

  @override
  String get captureFailed => '拍摄失败';

  @override
  String captureSettingApplied(String value) {
    return '已设置 $value';
  }

  @override
  String get captureSettingRejectedDial => '相机没有接受修改，请把模式拨盘转到 M 再试。';

  @override
  String get captureSettingRejectedBusy => '相机正忙，请重试。';

  @override
  String get captureSettingRejectedNotWritable => '相机不允许修改该设置。';

  @override
  String captureSettingRejectedMismatch(String value) {
    return '相机实际保留了 $value。';
  }

  @override
  String get captureSettingRejectedUnsupported => '相机不支持该设置。';

  @override
  String get captureSettingRejectedUnavailable => '相机没有提供该设置。';

  @override
  String get captureDialNotManualHint => '光圈、快门与 ISO 只有在 M 档才能修改。';

  @override
  String get captureAfFailed => '无法移动对焦点。';

  @override
  String get errDeviceBusy => '相机正忙。';

  @override
  String get errOperationNotSupported => '相机不支持该操作。';

  @override
  String get errAccessDenied => '相机拒绝了请求，请检查模式拨盘是否在 P/A/S/M。';

  @override
  String get errTimeout => '相机响应超时。';

  @override
  String get errDisconnected => '与相机的连接已断开。';

  @override
  String get errGeneric => '相机操作出现错误。';

  @override
  String get errTransferInterrupted => '传输中断（连接断开或已暂停），可稍后重试续传。';

  @override
  String errTransferEmptyChunk(int offset) {
    return '相机在第 $offset 字节处返回空数据块。';
  }

  @override
  String errTransferIncomplete(int actual, int total) {
    return '下载不完整：$actual / $total 字节。';
  }

  @override
  String errSaveToGalleryFailed(String fileName) {
    return '无法将 $fileName 保存到系统相册。';
  }

  @override
  String get settingsExportLogsTitle => '导出日志';

  @override
  String get settingsExportLogsDescription => '导出包含最近日志与设备信息的文本文件。';

  @override
  String get settingsExportLogsSuccess => '日志文件已生成';

  @override
  String get settingsExportLogsFailed => '无法生成日志文件';

  @override
  String get settingsExportLogsEmpty => '暂无可导出的日志';

  @override
  String get errorScreenTitle => '出现了问题';

  @override
  String get errorScreenBody => '界面渲染失败。详细信息已写入日志，可在设置中导出。';

  @override
  String get hubBentoColorImportTitle => '色彩配方';

  @override
  String get hubBentoColorImportSub => '打开色彩优化工作室';

  @override
  String get hubBentoLiveViewTitle => '实时取景';

  @override
  String get hubBentoLiveViewSub => '通过 Wi-Fi 或 USB 在手机上取景拍摄';

  @override
  String get hubBentoLiveViewOffline => '连接相机后可用';

  @override
  String get captureFocusNear => '向近处对焦';

  @override
  String get captureFocusFar => '向远处对焦';

  @override
  String get captureManualFocus => '手动对焦';

  @override
  String get captureAfDone => '已合焦';

  @override
  String get captureAfNotFocus => '未能合焦';

  @override
  String get captureMfStepEnd => '对焦已到行程尽头';

  @override
  String get captureMfStepInsufficient => '对焦步长不足，未能移动';

  @override
  String get captureMfRequiresManualLens => '请先把镜头切到手动对焦';

  @override
  String get captureParamsTitle => '参数';

  @override
  String get captureGridOff => '网格关闭';

  @override
  String get captureGridThirds => '三分网格';

  @override
  String get captureGridNine => '九宫格';

  @override
  String get captureGuideLines => '构图参考线';

  @override
  String get captureOverlayPeaking => '峰值对焦';

  @override
  String get captureOverlayZebra => '斑马纹';

  @override
  String get captureOverlayHistogram => '直方图';

  @override
  String get captureOverlayGrid => '网格';

  @override
  String get captureClose => '关闭';

  @override
  String get captureShowParameters => '参数';

  @override
  String captureModeLockedHint(String mode, String params) {
    return '$mode 档：$params 由相机决定，转到 M 档可手动设置。';
  }

  @override
  String get captureModeLockedShort => '自动';

  @override
  String get captureIntervalTitle => '间隔拍摄';

  @override
  String get captureIntervalStart => '开始';

  @override
  String get captureIntervalStop => '停止';

  @override
  String get captureIntervalPause => '暂停';

  @override
  String get captureIntervalResume => '继续';

  @override
  String captureIntervalSeconds(int seconds) {
    return '间隔 $seconds 秒';
  }

  @override
  String captureIntervalCount(int count) {
    return '$count 张';
  }

  @override
  String captureIntervalDelay(int seconds) {
    return '$seconds 秒后开始';
  }

  @override
  String captureIntervalProgress(int done, int total) {
    return '$done / $total';
  }

  @override
  String captureIntervalProgressUnlimited(int done) {
    return '已拍 $done 张';
  }

  @override
  String captureIntervalNextIn(String time) {
    return '下一张 $time';
  }

  @override
  String captureIntervalDone(int count) {
    return '间隔拍摄完成：$count 张';
  }

  @override
  String get captureIntervalFailed => '相机拒绝拍摄，间隔拍摄已停止';

  @override
  String get captureIntervalTooShort => '间隔短于单张拍摄耗时，实际节奏会顺延';

  @override
  String get captureIntervalKeepLiveView => '拍摄时保持取景';

  @override
  String get captureIntervalUnlimitedShots => '不限张数';

  @override
  String get settingsLiveViewTitle => '实时取景';

  @override
  String get settingsLiveViewSub => '帧率、叠加层与对焦';

  @override
  String get settingsLiveViewCaptureSection => '取景与拍摄';

  @override
  String get settingsLiveViewFpsTitle => '帧率上限';

  @override
  String get settingsLiveViewFpsSub => '画面卡顿时可以调低';

  @override
  String settingsLiveViewFpsValue(int fps) {
    return '$fps fps';
  }

  @override
  String get settingsLiveViewAutoStartTitle => '进入页面自动开始取景';

  @override
  String get settingsLiveViewAutoStartSub => '关闭后需手动点取景开关';

  @override
  String get settingsLiveViewShowFpsTitle => '显示帧率';

  @override
  String get settingsLiveViewKeepAwakeTitle => '取景时保持屏幕常亮';

  @override
  String get settingsLiveViewKeepAwakeSub => '仅在取景期间生效';

  @override
  String get settingsLiveViewOverlaySection => '叠加层';

  @override
  String get settingsLiveViewGridTitle => '构图网格';

  @override
  String get settingsLiveViewPeakingTitle => '峰值对焦';

  @override
  String get settingsLiveViewPeakingSub => '在取景画面上高亮锐利边缘';

  @override
  String get settingsLiveViewPeakingColorTitle => '峰值颜色';

  @override
  String get settingsLiveViewPeakingSensitivityTitle => '峰值灵敏度';

  @override
  String get settingsLiveViewPeakingLow => '低';

  @override
  String get settingsLiveViewPeakingMedium => '中';

  @override
  String get settingsLiveViewPeakingHigh => '高';

  @override
  String get settingsLiveViewZebraTitle => '斑马纹';

  @override
  String get settingsLiveViewZebraSub => '用斜纹标出过曝区域';

  @override
  String get settingsLiveViewZebraThresholdTitle => '斑马纹阈值';

  @override
  String settingsLiveViewZebraThresholdValue(int value) {
    return '高于 $value';
  }

  @override
  String get settingsLiveViewHistogramTitle => '直方图';

  @override
  String get settingsLiveViewHistogramSub => '角落显示亮度直方图';

  @override
  String get settingsLiveViewFocusSection => '对焦';

  @override
  String get settingsLiveViewAfDriveTitle => '按对焦按钮时触发真实对焦';

  @override
  String get settingsLiveViewAfDriveSub => '关闭后只移动对焦点';

  @override
  String get settingsLiveViewMfStepTitle => '手动对焦步长';

  @override
  String settingsLiveViewMfStepValue(int steps) {
    return '$steps 步';
  }

  @override
  String get settingsLiveViewIntervalSection => '间隔拍摄默认值';

  @override
  String get settingsLiveViewIntervalSecondsTitle => '默认间隔';

  @override
  String get settingsLiveViewIntervalCountTitle => '默认张数';

  @override
  String get settingsLiveViewUnavailable => '本机无法运行画面分析';

  @override
  String get settingsShootAndTransferTitle => '边拍边传';

  @override
  String get settingsShootAndTransferSub => '拍摄后自动把照片传到手机';

  @override
  String get settingsRecoverySection => '断线恢复';

  @override
  String get settingsAutoReconnectTitle => '自动重连相机';

  @override
  String get settingsAutoReconnectSub => '掉线或相机休眠唤醒后自动恢复会话，并重新启动实时取景';

  @override
  String get settingsResumeTransferTitle => '断线后自动续传';

  @override
  String get settingsResumeTransferSub => '重连成功后从上次中断的字节继续下载，不必从头开始';

  @override
  String get storageFolderTitle => '保存文件夹';

  @override
  String get storageFolderCurrent => '当前';

  @override
  String get storageFolderRecent => '最近使用';

  @override
  String get storageFolderHint => '文件夹名称（可用 / 分层）';

  @override
  String get storageFolderCreate => '创建并使用';

  @override
  String get storageFolderApply => '使用该文件夹';

  @override
  String storageFolderPath(Object folder) {
    return 'DCIM/$folder';
  }

  @override
  String get collageFineBorderTitle => '精细边框';

  @override
  String get collageInnerGapLabel => '内间距';

  @override
  String get collageOuterMarginLabel => '外边距';

  @override
  String get collageCornerRadiusLabel => '圆角';

  @override
  String get collageBorderColorLabel => '框色';

  @override
  String get collageRotate90 => '旋转';

  @override
  String get collageFlipHorizontal => '镜像';

  @override
  String get collageSwapCell => '换位';

  @override
  String get collageSwapPickTarget => '请点击另一张图片完成互换';

  @override
  String get collageZoomLabel => '缩放';

  @override
  String get collageResetCell => '重置';

  @override
  String get wmSubArtText => '艺术字';

  @override
  String get wmArtAddText => '添加艺术字';

  @override
  String get wmArtEditText => '编辑文字';

  @override
  String get wmArtTextHint => '输入文案或点击下方插入拍摄参数';

  @override
  String get wmArtExifTokens => '点击插入拍摄参数';

  @override
  String get wmArtFontTitle => '艺术字体与云端字体库';

  @override
  String get wmArtVerticalToggle => '竖排';

  @override
  String get wmArtBgStyle => '样式框';

  @override
  String get wmArtBgNone => '无底';

  @override
  String get wmArtBgPill => '磨砂胶囊';

  @override
  String get wmArtBgTag => '实心标签';

  @override
  String get wmArtBgSealYang => '阳文朱印';

  @override
  String get wmArtBgSealYin => '阴文朱印';

  @override
  String get wmArtBgCinema => '电影底条';

  @override
  String get wmArtOpacityLabel => '透明度';

  @override
  String get wmArtStrokeLabel => '描边';

  @override
  String get wmArtShadowLabel => '阴影';

  @override
  String get wmArtSavePreset => '存为我的水印预设';

  @override
  String get wmArtMyPresets => '我的水印预设';

  @override
  String get wmArtPresetSavedToast => '已保存自定义水印预设';

  @override
  String get wmArtPresetNameHint => '输入预设名称';

  @override
  String get wmArtEmptyHint => '点击「添加艺术字」后，可在照片或边框上自由拖动、双指旋转与缩放';

  @override
  String get wmFontStoreTitle => '艺术字体与开源字体商店';

  @override
  String get wmFontTabBuiltin => '内置精选';

  @override
  String get wmFontTabCloud => '云端中文字体 (OFL)';

  @override
  String get wmFontTabLocal => '本地导入';

  @override
  String get wmFontRefreshManifest => '刷新字体列表';

  @override
  String get wmFontDownload => '下载';

  @override
  String get wmFontInstalled => '已安装';

  @override
  String get wmFontImportLocal => '导入本地 .ttf / .otf 字体';

  @override
  String wmFontImportSuccess(Object name) {
    return '已导入并启用字体：$name';
  }

  @override
  String wmFontDownloadFailed(Object error) {
    return '字体下载失败: $error';
  }

  @override
  String get wmFontOpenSourceNotice =>
      '云端字体托管于 GitHub (sa1to-asuka/Zync · SIL OFL-1.1 开源商用协议)';

  @override
  String get settingsAiEngineTitle => 'AI 视觉引擎与密钥';

  @override
  String get settingsAiEngineSub => 'OpenAI / Anthropic 兼容 · 模型与蜂窝旁路';

  @override
  String get settingsAiValueUnconfigured => '未配置';

  @override
  String get aiActiveModelsSection => '当前启用模型';

  @override
  String get aiCoachModelLabel => '取景助手模型';

  @override
  String get aiGradeModelLabel => 'AI 调色模型';

  @override
  String get aiModelUnselected => '未选择（请先添加并导入模型）';

  @override
  String get aiProfilesSection => 'AI 接口档案（OpenAI / Anthropic 兼容）';

  @override
  String get aiAddProfileButton => '添加接口档案';

  @override
  String get aiProtocolLabel => '接口协议';

  @override
  String get aiProtocolOpenAi => 'OpenAI 兼容';

  @override
  String get aiProtocolAnthropic => 'Anthropic 兼容';

  @override
  String get aiQuickFillLabel => '常用服务商快填';

  @override
  String get aiProfileNameLabel => '配置名称';

  @override
  String get aiBaseUrlLabel => '接口 Base URL';

  @override
  String get aiApiKeyLabel => 'API Key（Android Keystore 硬件加密）';

  @override
  String get aiApiKeyLeaveEmptyHint => '留空保持原密钥不变';

  @override
  String get aiFetchModelsButton => '获取可用模型';

  @override
  String get aiFetchingModels => '正在获取模型列表…';

  @override
  String get aiOnlyVisionFilter => '仅显示识图模型 (Vision)';

  @override
  String get aiSearchModelHint => '搜索模型名称';

  @override
  String get aiManualModelHint => '手动添加模型 ID（中转站未开 /models 时使用）';

  @override
  String get aiManualAddButton => '添加';

  @override
  String aiImportSelectedButton(Object count) {
    return '导入已选 ($count)';
  }

  @override
  String get aiVerifyVisionButton => '实测识图';

  @override
  String aiVisionVerifiedOk(Object ms) {
    return '识图可用 · $ms ms';
  }

  @override
  String get aiVisionUnsupported => '不支持识图';

  @override
  String get aiVisionLikelyBadge => '支持识图';

  @override
  String get aiSaveProfileButton => '保存档案';

  @override
  String get aiSetAsCoach => '设为取景模型';

  @override
  String get aiSetAsGrade => '设为调色模型';

  @override
  String get aiCellularBypassTitle => 'AP 热点直连时借用 4G/5G 调用 AI';

  @override
  String get aiCellularBypassSub => '相机无外网热点下自动走蜂窝通道访问大模型，不断联相机';

  @override
  String get aiIncludeTelemetryTitle => '随图附带焦段与曝光参数';

  @override
  String get aiIncludeTelemetrySub => '仅发送光圈/快门/ISO/焦段用于精确判断，绝不发送 GPS 与机身序列号';

  @override
  String get aiSecurityFootnote =>
      '所有 API Key 均通过 Android Keystore AES-256-GCM 硬件密钥加密存放，绝不明文落盘或写入日志。';

  @override
  String get aiCoachButton => 'AI 取景指导';

  @override
  String get aiCoachSheetTitle => 'AI 实时取景指导';

  @override
  String get aiCoachOfflineTag => '本地估算';

  @override
  String get aiCoachAnalyzeNow => '分析当前取景';

  @override
  String get aiCoachAnalyzing => '正在分析画面与曝光…';

  @override
  String get aiCoachNoFrame => '请先开启实时取景并等待首帧画面';

  @override
  String get aiCoachSceneIntentHint => '拍摄意图（如：日落人像、街头剪影，留空自动识别）';

  @override
  String get aiCoachSceneAuto => '自动';

  @override
  String get aiCoachScenePortrait => '人像';

  @override
  String get aiCoachSceneLandscape => '风光';

  @override
  String get aiCoachSceneStreet => '人文';

  @override
  String get aiCoachSceneNight => '夜景';

  @override
  String get aiCoachSceneFood => '静物';

  @override
  String aiCoachCompScore(int score) {
    return '构图 $score 分';
  }

  @override
  String aiCoachExpScore(int score) {
    return '曝光 $score 分';
  }

  @override
  String get aiCoachCompositionSection => '构图建议';

  @override
  String get aiCoachToneSection => '影调与色调诊断';

  @override
  String get aiCoachExposureSyncSection => '建议曝光参数';

  @override
  String get aiCoachApplyExposure => '一键同步到相机';

  @override
  String aiCoachExposureApplied(int count) {
    return '已同步 $count 项参数到相机';
  }

  @override
  String get aiCoachExposureNoneWritable => '当前无匹配的机内可写参数或机内为全自动模式';

  @override
  String get aiCoachNp3Section => '匹配现有机内配方 (.NP3)';

  @override
  String get aiCoachNp3WriteSlot => '写入机内';

  @override
  String get aiCoachNp3SelectSlotTitle => '选择目标自定义优化校准槽位';

  @override
  String aiCoachNp3SlotLabel(int slot) {
    return 'C$slot';
  }

  @override
  String aiCoachNp3WriteSuccess(String name, int slot) {
    return '已将「$name」写入机内 C$slot 并激活';
  }

  @override
  String aiCoachNp3WriteFailed(String err, int slot) {
    return '写入 C$slot 失败：$err';
  }

  @override
  String get aiCoachNp3RequiresNikon => '仅支持已连接的尼康相机写入机内自定义配方';

  @override
  String get aiCoachClearOverlay => '清除叠加';

  @override
  String get aiCoachSetupAiFirst =>
      '当前未配置 AI API Key 或未指定模型，暂无法调用云端 AI。请前往「设置 → AI 视觉引擎与密钥」配置（支持 DeepSeek、Qwen-VL、GLM-4V、OpenAI、Claude 等），或先使用本地直方图估算。';

  @override
  String get aiGradeButton => 'AI 智能调色';

  @override
  String get aiGradeSheetTitle => 'AI 智能识图调色';

  @override
  String get aiGradeGenerating => '正在识图并生成三套风格方案…';

  @override
  String get aiGradeRefining => '正在按你的指令微调…';

  @override
  String get aiGradeStyleHint => '风格要求（如：柔和日系清透、电影青橙、胶片暖调，留空智能判断）';

  @override
  String get aiGradeGenerateBtn => '生成调色方案';

  @override
  String get aiGradeRegenerateBtn => '重新识图';

  @override
  String aiGradeIntensity(int pct) {
    return '方案强度 $pct%';
  }

  @override
  String get aiGradeRefineHint => '对话微调（如：肤色再透亮一点、暗部保留细节）';

  @override
  String get aiGradeRefineSend => '微调';

  @override
  String get aiGradeApplyToCanvas => '应用到画布';

  @override
  String get aiGradeSavePreset => '存为预设';

  @override
  String aiGradeAppliedToast(String name) {
    return '已应用 AI 调色方案「$name」';
  }

  @override
  String aiGradeSavedToast(String name) {
    return '已保存预设「$name」到我的预设';
  }

  @override
  String get aiGradeNoImage => '请先加载一张照片后再使用 AI 调色';

  @override
  String get aiGradeOfflineTag => '本地直方图智能方案';

  @override
  String get aiOpenSettingsBtn => '前往 AI 设置';

  @override
  String get aiRetryBtn => '重试分析';

  @override
  String get aiUseOfflineBaselineBtn => '改用本地直方图估算';

  @override
  String get aiUnconfiguredTitle => '当前未配置 API Key';

  @override
  String get aiRequestFailedTitle => 'AI 服务请求失败';

  @override
  String get aiErrNetworkHint =>
      '网络连接失败或相机热点阻断了外网，请开启设置中的「AP 热点直连时借用 4G/5G」并确认蜂窝数据可用';

  @override
  String get aiErrAuthHint => 'API Key 无效、已过期或账户额度不足，请检查 AI 设置中的密钥与服务商配置';

  @override
  String get aiErrEndpointHint =>
      '接口 Base URL 或模型 ID 不存在 (404)，请确认服务商地址、协议与模型名称是否正确';

  @override
  String get aiErrVisionHint => '当前接口或模型拒绝接收图片数据（不支持多模态识图），请更换支持视觉输入的模型或中转站';

  @override
  String get aiErrRateLimitHint => '请求过于频繁或触发限流，请稍等片刻后重试';

  @override
  String get aiErrParseHint => '模型回复未按规定 JSON 格式输出，可重试一次或更换更稳定的视觉模型';

  @override
  String get aiErrServerHint => 'AI 服务端返回异常，请稍后重试或检查接口状态';

  @override
  String get aiGradeEmptyPromptCardTitle => '输入风格想法，或直接让 AI 识图匹配配方';

  @override
  String get aiGradeEmptyPromptCardSub =>
      '系统会把当前照片、直方图与 Zync 全量大师滤镜 / SpektraFilm 物理胶片 / 专业预设目录发给 AI，精选最匹配的三款方案';

  @override
  String get aiGradeInspirationLabel => '风格灵感快填';

  @override
  String get aiGradeStyleChipShinkai => '新海诚日系晴空';

  @override
  String get aiGradeStyleChipWong => '王家卫港风霓虹';

  @override
  String get aiGradeStyleChipHamada => '滨田英明空气感';

  @override
  String get aiGradeStyleChipKodak => '复古柯达暖阳';

  @override
  String get aiGradeStyleChipTealOrange => '电影青橙暗调';

  @override
  String get aiGradeStyleChipForest => '森系富士胶片';

  @override
  String get aiGradeStyleChipBw => '纪实高反差黑白';

  @override
  String get aiGradeRecipeBadgeFilter => '大师滤镜';

  @override
  String get aiGradeRecipeBadgeSpektra => '物理胶片';

  @override
  String get aiGradeRecipeBadgePreset => '专业预设';

  @override
  String get aiGradeRecipeBadgeCustom => 'AI 微调';

  @override
  String get aiGradeCompareHold => '按住对比原图';

  @override
  String get aiGradeAnalyzingHint => '正在发送照片与配方目录给 AI 思考匹配…';

  @override
  String get aiCoachReadyHintTitle => '框出杂乱场景中的隐藏大片';

  @override
  String get aiCoachReadyHintSub =>
      'AI 将识别最值得拍的主体、推荐横竖屏裁切比例，并给出光线/姿态/抓拍时机等实战技巧';

  @override
  String get aiCoachCropPreviewTitle => 'AI 推荐构图裁切预览';

  @override
  String get aiCoachOrientationPortrait => '竖屏';

  @override
  String get aiCoachOrientationLandscape => '横屏';

  @override
  String get aiCoachOrientationSquare => '方形';

  @override
  String get aiCoachViewOriginalCrop => '查看原图框选';

  @override
  String get aiCoachViewCroppedResult => '查看裁切成片';

  @override
  String get aiCoachShowOnViewfinder => '上屏取景框引导';

  @override
  String get aiCoachFocusCropSubject => '对焦框内主体';

  @override
  String get aiCoachShootingTipsSection => '实战拍摄技巧';

  @override
  String get aiCoachOverlayPillLabel => 'AI 构图';

  @override
  String get wmDetailedParamsPill => '详细参数';

  @override
  String get aiGradeLaunchReadySub => '识图匹配三大配方库 · 生成三套方案';

  @override
  String get aiGradeLaunchSetupSub => '当前未配置 API Key，点击配置或先用本地估算';

  @override
  String get aiApiKeyNotConfiguredShort => '未配置 API Key';

  @override
  String get aiViewTutorialBtn => '配置教程';

  @override
  String get onboardingAiTitle => '配置 AI API Key';

  @override
  String get onboardingAiSubtitle =>
      '接入你自己的视觉大模型密钥（BYOK），解锁 AI 实时取景构图与 AI 智能识图调色；密钥仅用系统硬件加密存储在本地。';

  @override
  String get aiGuideModalTitle => 'AI API Key 配置指南';

  @override
  String get aiGuideModalSubtitle =>
      '尚未检测到已配置的 AI API Key，按下方 4 步即可在 1 分钟内开启 AI 取景构图与 AI 识图调色。';

  @override
  String get aiGuideStep1Title => '1. 获取 API Key';

  @override
  String get aiGuideStep1Desc =>
      '在 DeepSeek（platform.deepseek.com）、阿里云百炼（Qwen-VL）、智谱清言（GLM-4V）、OpenAI 或 Anthropic 控制台创建并复制密钥（通常以 sk- 开头）。';

  @override
  String get aiGuideStep2Title => '2. 添加接口档案并一键填入地址';

  @override
  String get aiGuideStep2Desc =>
      '进入「设置 → AI 视觉引擎与密钥 → 添加接口档案」，点选对应服务商快捷模板，自动填好协议与 Base URL。';

  @override
  String get aiGuideStep3Title => '3. 粘贴密钥并勾选模型';

  @override
  String get aiGuideStep3Desc =>
      '粘贴 API Key，点击「自动拉取模型列表」或手动输入模型名（如 deepseek-chat、qwen-vl-max、gpt-4o），勾选后点击保存。';

  @override
  String get aiGuideStep4Title => '4. 指派取景与调色模型';

  @override
  String get aiGuideStep4Desc =>
      '在页面顶部将已导入的模型分别设为「实时取景指导」和「AI 智能调色」模型，即可在取景页和水印工坊一键体验。';

  @override
  String get aiGuideConfigureNowBtn => '立即配置 API Key';

  @override
  String get aiGuideConfiguredBadge => '已完成 API Key 配置';

  @override
  String get aiGuideLaterBtn => '稍后再说';

  @override
  String get pcFilterFavorites => '我的收藏';

  @override
  String get pcFavoriteAction => '收藏配方';

  @override
  String get pcUnfavoriteAction => '取消收藏';

  @override
  String get pcRemoveAction => '移除配方';

  @override
  String get pcSampleDownloading => '正在从云端获取高清样片…';

  @override
  String get pcSampleOfflineHint => '暂未获取到云端样片，可检查网络后重试或使用手机本地照片对比';

  @override
  String get pcSampleRetryAction => '重试下载';

  @override
  String get pcFavoritesEmptyHint => '暂无收藏配方，点击配方卡片上的星标即可加入收藏';

  @override
  String get retouchSubPortrait => '人像精修';

  @override
  String get retouchSubErase => '魔法消除';

  @override
  String get retouchSubLiquify => '手推液化';

  @override
  String get retouchSubMatte => '抠图虚化';

  @override
  String get retouchModelsManage => '模型管理';

  @override
  String get retouchFaceDetecting => '正在离线检测 468 点人脸网格...';

  @override
  String retouchFaceDetected(int count) {
    return '已识别 $count 张人脸 · 468 点网格就绪';
  }

  @override
  String get retouchFaceNone => '未检测到可可靠定位的人脸 · 本图跳过自动精修';

  @override
  String get retouchFaceUnavailable => '人脸网格仅支持手机端实时运行';

  @override
  String get retouchRedetectFace => '重检人脸';

  @override
  String get retouchSliderSkinSmooth => '自然磨皮';

  @override
  String get retouchSliderShine => '去油光';

  @override
  String get retouchSliderDenoise => '高感降噪';

  @override
  String get retouchSliderFaceSlim => '自然瘦脸';

  @override
  String get retouchSliderEyeEnlarge => '放大双眼';

  @override
  String get retouchSliderDarkCircle => '淡化黑眼圈';

  @override
  String get retouchSliderTeethWhiten => '牙齿亮白';

  @override
  String get retouchEraseEngineFast => '无痕点修（纹理合成）';

  @override
  String get retouchEraseEngineAi => 'AI 深度消除（LaMa）';

  @override
  String get retouchEraseModeBrush => '画笔涂抹';

  @override
  String get retouchEraseModeLasso => '套索圈选';

  @override
  String retouchEraseApplyAi(int count) {
    return '立即 AI 消除 ($count)';
  }

  @override
  String get retouchEraseUndoStroke => '撤回上一笔';

  @override
  String get retouchEraseBrushSize => '画笔大小';

  @override
  String get retouchEraseCanvasHint => '单指涂抹或圈选要消除的区域，双指捏合可放大精准操作';

  @override
  String get retouchZoomReset => '复位缩放';

  @override
  String get retouchPortraitCatSkin => '美肤匀净';

  @override
  String get retouchPortraitCatFeature => '五官精雕';

  @override
  String get retouchPortraitCatSculpt => '骨相美型';

  @override
  String get retouchPresetReset => '原图';

  @override
  String get retouchPresetNatural => '原生质感';

  @override
  String get retouchPresetPorcelain => '清透冷白';

  @override
  String get retouchPresetSculpted => '立体上镜';

  @override
  String get retouchPresetMenClean => '男士清爽';

  @override
  String get retouchSliderSkinWhiten => '冷白提亮';

  @override
  String get retouchSliderSkinRosy => '红润气色';

  @override
  String get retouchSliderNasolabial => '淡化法令纹';

  @override
  String get retouchSliderEyeBrighten => '亮眼眼神光';

  @override
  String get retouchSliderLipEnhance => '自然润唇';

  @override
  String get retouchSliderChinShrink => '精致小脸';

  @override
  String get retouchSliderNoseSlim => '立体瘦鼻';

  @override
  String get retouchModelConnecting => '正在测速匹配高速节点...';

  @override
  String get retouchLiquifyPush => '推拉';

  @override
  String get retouchLiquifyPinch => '收缩';

  @override
  String get retouchLiquifyBloat => '膨胀';

  @override
  String get retouchLiquifyRadius => '笔刷半径';

  @override
  String get retouchLiquifyStrength => '推拉力度';

  @override
  String get retouchLiquifyCanvasHint => '在上方照片上拖动即可微调轮廓';

  @override
  String get retouchMatteRunBtn => '一键智能抠图';

  @override
  String get retouchMatteRunning => '正在抠图提取主体...';

  @override
  String get retouchMatteReady => '主体遮罩已就绪';

  @override
  String get retouchMatteBokeh => '大光圈虚化';

  @override
  String get retouchMatteSubjectExp => '主体亮度';

  @override
  String get retouchMatteBgExp => '背景亮度';

  @override
  String get retouchMatteBgBokeh => '原图虚化';

  @override
  String get retouchMatteBgWhite => '纯白';

  @override
  String get retouchMatteBgGray => '浅灰';

  @override
  String get retouchMatteBgBlue => '证件蓝';

  @override
  String get retouchMatteBgTransparent => '透明';

  @override
  String retouchModelNotDownloaded(String sizeMb, String license) {
    return '尚未下载端侧模型（约 $sizeMb MB · $license）';
  }

  @override
  String get retouchModelDownloadBtn => '按需下载';

  @override
  String retouchModelDownloading(int percent) {
    return '下载中 $percent%';
  }

  @override
  String get retouchModelImportBtn => '导入本地模型';

  @override
  String get retouchModelDeleteBtn => '清理缓存';

  @override
  String get retouchModelDownloadedBadge => '已就绪';

  @override
  String get retouchModelManagerTitle => '端侧 AI 模型管理';

  @override
  String get retouchModelManagerSubtitle =>
      '所有模型均按需下载至本机私有目录，不占用安装包体积；支持国内镜像与本地 .onnx/.ort 导入。';

  @override
  String retouchModelFailedToast(String error) {
    return '模型下载或加载失败: $error';
  }

  @override
  String get retouchProcessingHint => '正在精修渲染...';

  @override
  String get galleryCollageVideosSkippedToast =>
      '已自动跳过视频文件，请至少选择 2 张静态照片（支持 JPG/PNG/NEF）';

  @override
  String get retouchPortraitSummary => '人像精修 · 15 项精雕';

  @override
  String get retouchMatteModnetTitle => 'MODNet 人像';

  @override
  String get retouchMatteModnetSub => '25 MB · 快速发丝';

  @override
  String get retouchMatteBirefTitle => 'BiRefNet 高精';

  @override
  String get retouchMatteBirefSub => '109 MB · 全品类物体';

  @override
  String get galleryDateUnknown => '未知日期';

  @override
  String get galleryStorageCardLabel => '存储卡空间';

  @override
  String get galleryPrefs => '相册与浏览';

  @override
  String get galleryPrefsSub => '布局、缩放与 RAW 预览';

  @override
  String get layoutPrefs => '相册显示';

  @override
  String get cameraLayout => '相机相册布局';

  @override
  String get localLayout => '已导出相册布局';

  @override
  String get dayLarge => '按日 · 大图';

  @override
  String get dayCompact => '按日 · 紧凑';

  @override
  String get monthGrid => '按月';

  @override
  String get yearGrid => '按年';

  @override
  String get rememberLayout => '记住上次相册布局';

  @override
  String get defaultFilter => '默认筛选条件';

  @override
  String get rememberFilter => '记住上次筛选条件';

  @override
  String get viewerPrefs => '大图浏览';

  @override
  String get doubleZoom => '双击放大倍率';

  @override
  String get maxZoom => '最大缩放倍率';

  @override
  String get autoDetail => '高清细节自动加载';

  @override
  String get preloadNeighbors => '相邻照片预加载';

  @override
  String get rawPreviewPrefs => 'RAW 预览';

  @override
  String get fastRaw => 'RAW 极速预览';

  @override
  String get resetGallery => '恢复相册与浏览默认设置';

  @override
  String get resetTransfers => '恢复传输默认设置';

  @override
  String get manualSync => '手动同步';

  @override
  String get syncFormat => '双格式照片下载方式';

  @override
  String get askFormat => '每次下载前询问';

  @override
  String get rememberFormat => '记住上次下载方式';

  @override
  String get skipDownloaded => '自动跳过已下载文件';

  @override
  String get syncJpeg => '仅 JPEG';

  @override
  String get syncRaw => '仅 RAW';

  @override
  String get syncBoth => 'JPEG + RAW（逐组）';

  @override
  String get syncFirst => 'JPEG 优先';

  @override
  String get syncMissing => '补齐缺失格式';

  @override
  String get syncVideos => '包含视频';

  @override
  String get skippedFiles => '已跳过';

  @override
  String get queuePrefs => '传输队列';

  @override
  String get autoRetry => '失败自动重试';

  @override
  String get maxRetries => '最大重试次数';

  @override
  String get notifyDownloads => '下载完成通知';

  @override
  String get originalPixels => '原片 100%';

  @override
  String get queueNext => '优先下载';

  @override
  String get queueWaiting => '等待中';

  @override
  String get queueActive => '传输中';

  @override
  String get queueDone => '已完成';

  @override
  String get queueFailed => '失败';

  @override
  String get queueRemaining => '剩余时间';

  @override
  String get queueSpeed => '速度';

  @override
  String get queueTransferred => '已传输';

  @override
  String downloadPlanStats(int count, String size, int skipped) {
    return '$count 个文件 · $size · 跳过 $skipped 个';
  }

  @override
  String get downloadPlanEmpty => '没有符合当前方式的可下载文件';

  @override
  String get queuePause => '暂停';

  @override
  String get queueResume => '继续';

  @override
  String get lowSpace => '存储空间不足，请释放空间再重试';

  @override
  String get saveIssue => '无法验证已保存的文件，请检查存储权限和可用空间';

  @override
  String get sourceIssue => '请检查相机中的原文件，刷新相册后重试';

  @override
  String get transferFinished => '下载完成，点击查看已导出相册';

  @override
  String get transferCompleteTitle => 'Zync 传输完成';

  @override
  String get settingsAppearanceGlassSection => '材质与动效';

  @override
  String get settingsLiquidGlassTitle => '液态玻璃效果';

  @override
  String get settingsLiquidGlassSub =>
      '为底部导航、悬浮工具栏与浮层启用半透磨砂折射。关闭可提升旧设备帧率并降低功耗。';

  @override
  String get settingsReduceMotionTitle => '减少动态效果';

  @override
  String get settingsReduceMotionSub => '减少转场与装饰动画，同时保留必要的状态反馈。';

  @override
  String get settingsSplashAnimationTitle => '开屏动画';

  @override
  String get settingsSplashEveryLaunch => '每次启动';

  @override
  String get settingsSplashDaily => '每天一次';

  @override
  String get settingsSplashOff => '关闭';

  @override
  String get galleryToggleLandscape => '切换横屏显示';

  @override
  String get galleryShareFailed => '无法分享照片';

  @override
  String get galleryFavoritePhoto => '收藏';

  @override
  String get galleryUnfavoritePhoto => '取消收藏';
}
