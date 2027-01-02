import 'package:flutter/widgets.dart';

import '../../l10n/l10n.dart';

/// 第三方项目与运行时依赖的致谢信息。
class OpenSourceCredit {
  final String name;
  final String description;
  final String url;
  final String license;

  const OpenSourceCredit({
    required this.name,
    required this.description,
    required this.url,
    required this.license,
  });

  /// 按当前应用语言返回致谢描述。
  String trDescription(BuildContext context) =>
      EngineL10n.tr(description, context.l10n.localeName);

  /// 按当前应用语言返回许可证文案。
  String trLicense(BuildContext context) =>
      EngineL10n.tr(license, context.l10n.localeName);
}

const List<OpenSourceCredit> openSourceProjectCredits = [
  OpenSourceCredit(
    name: 'ExifTool',
    description: '尼康和 EXIF 元数据字段参考',
    url: 'https://github.com/exiftool/exiftool',
    license: 'Perl Artistic License / GPL',
  ),
  OpenSourceCredit(
    name: 'focus-stack',
    description: '对焦堆栈与帧对齐参考',
    url: 'https://github.com/PetteriAimonen/focus-stack',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'OpenCV',
    description: '图像配准算法研究参考',
    url: 'https://github.com/opencv/opencv',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'STScI Drizzle',
    description: '亚像素配准与星空重采样研究参考',
    url: 'https://github.com/spacetelescope/drizzle',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'Handheld Multi-Frame Super-Resolution',
    description: '手持连拍多帧超分辨率研究参考',
    url: 'https://github.com/Jamy-L/Handheld-Multi-Frame-Super-Resolution',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'SCUNet',
    description: '真实照片降噪模型，官方 PSNR 权重与离线原尺寸分块推理',
    url: 'https://github.com/cszn/SCUNet',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'FFDNet',
    description: '快速灵活的图像降噪算法研究与移动端模型设计参考',
    url: 'https://github.com/cszn/FFDNet',
    license: '未声明许可证',
  ),
  OpenSourceCredit(
    name: 'NAFNet',
    description: '图像恢复与降噪网络结构研究参考',
    url: 'https://github.com/megvii-research/NAFNet',
    license: 'MIT / Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'MIRNetv2',
    description: '低光增强与图像降噪网络研究参考',
    url: 'https://github.com/swz30/MIRNetv2',
    license: 'Academic Public License',
  ),
  OpenSourceCredit(
    name: 'ImageToolbox',
    description: '图像处理、滤镜、端侧 ONNX 模型管理、LaMa 消除与抠图架构参考',
    url: 'https://github.com/T8RIN/ImageToolbox',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'SnapBridge-Enhanced',
    description: '尼康设备连接流程与交互参考',
    url: 'https://github.com/MXWF0/SnapBridge-Enhanced',
    license: '未声明许可证',
  ),
  OpenSourceCredit(
    name: 'nsg',
    description: '尼康 BLE 0x2007 经纬度负载编码与设备协议参考',
    url: 'https://github.com/hurui200320/nsg',
    license: 'AGPL-3.0',
  ),
  OpenSourceCredit(
    name: 'NICO',
    description: 'USB 实时取景、AF/MF 驱动、对焦点与峰值对焦参考',
    url: 'https://github.com/haecksenwerk/nico',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'aero-shutter',
    description: 'Wi-Fi PTP/IP 导入行为参考',
    url: 'https://github.com/subhashraveendran/aero-shutter',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'NikonCameraControl',
    description: 'Android 遥控与传输流程参考',
    url: 'https://github.com/youdangshi/NikonCameraControl',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'Shotdeck',
    description: '取景循环与拍摄落盘确认行为参考',
    url: 'https://github.com/Fluoro-Antimonic-Acid/Shotdeck',
    license: 'GPL-3.0',
  ),
  OpenSourceCredit(
    name: 'LutCameraPro',
    description: 'PTP/IP 取景与连接边界参考',
    url: 'https://github.com/laodamanbaout/LutCameraPro-',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: '1dlut-z30-filters',
    description: 'Z 30 影调曲线负载结构、121 套社区/影调配方与 C1–C9 回读校验参考',
    url: 'https://github.com/haotiandi1011-lgtm/1dlut-z30-filters',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'libgphoto2',
    description: 'PTP/IP、尼康操作码与响应码表参考',
    url: 'https://github.com/gphoto/libgphoto2',
    license: 'LGPL-2.1',
  ),
  OpenSourceCredit(
    name: 'OpenCine',
    description: 'Z 系列能力分级、0x000D 探活应答、0x9431 大文件分块与取景帧头遥测参考',
    url: 'https://github.com/erik-sutton95/OpenCine',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'OpenZCine',
    description: '断线重连状态机：单次超时、恢复预算、退避与重连风暴防抖参考',
    url: 'https://github.com/erik-sutton95/OpenZCine',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'zf-capture-one-helper',
    description: '尼康 Z 系列 _ptp._tcp Bonjour 广播字段与 STA 无线配对握手序列参考',
    url: 'https://github.com/open-nikonz/zf-capture-one-helper',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'digiCamControl',
    description: 'Z 30 模式编码、包围曝光序列与原值还原、A-B 点焦点堆叠参考',
    url: 'https://github.com/dukus/digiCamControl',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'airnef',
    description: '断点续传状态校验思路参考，未复用其源代码',
    url: 'https://github.com/besi/airnef',
    license: 'GPL-3.0',
  ),
  OpenSourceCredit(
    name: 'ptplibrary',
    description: 'PTP/IP 与 USB PTP 行为参考',
    url: 'https://github.com/laheller/ptplibrary',
    license: '未声明许可证',
  ),
  OpenSourceCredit(
    name: 'ptpip',
    description: 'PTP/IP 协议实现参考',
    url: 'https://github.com/mmattes/ptpip',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'libptp',
    description: 'PTP/IP 与 USB PTP 实现参考',
    url: 'https://github.com/Fimagena/libptp',
    license: 'LGPL-2.1',
  ),
  OpenSourceCredit(
    name: 'NikonCopy',
    description: 'Android USB OTG PTP 文件访问参考',
    url: 'https://github.com/Zephyrion-Yuan/NikonCopy',
    license: '未声明许可证',
  ),
  OpenSourceCredit(
    name: 'furble',
    description: '尼康 BLE 快门控制与 0x2007 经纬度定位同步参考',
    url: 'https://github.com/gkoh/furble',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'nikongeotag',
    description: '尼康 BLE smart-device 协议参考',
    url: 'https://github.com/rjmendez/nikongeotag',
    license: 'GPL-3.0',
  ),
  OpenSourceCredit(
    name: 'semi-utils',
    description: '相机 EXIF 水印模板（标准框、圆角阴影、极简参数、品牌匹配与地理坐标）设计参考',
    url: 'https://github.com/leslievan/semi-utils',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'Copicseal (可图匠)',
    description: '相机参数边框、经典白边、无框与复古时间戳水印排版参考',
    url: 'https://github.com/copicseal/copicseal',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'PicSeal',
    description: '相机设备自动识别、品牌风格水印生成与 EXIF 保留参考',
    url: 'https://github.com/pipiqiang/PicSeal',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'camera-watermark',
    description: '单反/微单 EXIF 合成相机水印与参数自定义交互参考',
    url: 'https://github.com/myWsq/camera-watermark',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'Recipe Lab',
    description: '色彩配方与胶片模拟数据结构参考',
    url: 'https://github.com/voxivoid/recipe-lab-sony-pmca',
    license: 'GPL-3.0',
  ),
  OpenSourceCredit(
    name: 'Z30-Recipes',
    description: '尼康 Z30 PTP/IP (0x90CC/0x90CD/0xD200) 机内优化校准读写与 NP3/NCP 解析参考',
    url: 'https://github.com/yekong-nasa/Z30-Recipes',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'NikonNP3',
    description: '尼康 NP3 创意色彩灵感库配方合集与分类标签参考',
    url: 'https://github.com/Timor88/NikonNP3',
    license: '社区共享',
  ),
  OpenSourceCredit(
    name: 'nikon-flexible-color-picture-control',
    description: '尼康 Flexible Color NP3 (0310) 二进制偏移与色彩混合器结构解析参考',
    url: 'https://github.com/ssssota/nikon-flexible-color-picture-control',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'Nikon Imaging (ニコンイメージング)',
    description: '色彩优化近似效果预览官方样片素材（Z 30 / Z fc / Z f / Z 8 实拍样片）',
    url: 'https://www.nikon-image.com/',
    license: 'Nikon 官方样片展示许可',
  ),
  OpenSourceCredit(
    name: 'Pakutaso (ぱくたそ)',
    description: '色彩优化近似效果预览云端人像、街景、樱花、自然、大海、星空与夕日样片素材致谢',
    url: 'https://www.pakutaso.com/',
    license: 'Pakutaso 免费素材许可',
  ),
  OpenSourceCredit(
    name: '影视飓风 (YSJF)',
    description: '色彩优化近似效果预览风光与自然样片素材致谢',
    url: 'https://www.ysjf.com/index',
    license: '免费样片素材许可',
  ),
  OpenSourceCredit(
    name: 'Spektrafilm',
    description: '物理光谱胶片引擎：H&D 密度曲线、DIR 抑制剂、红光晕、银盐颗粒与印相纸冲印（独立原生实现）',
    url: 'https://github.com/andreavolpato/spektrafilm',
    license: 'GPL-3.0 / CC BY-SA 4.0',
  ),
  OpenSourceCredit(
    name: 'openai-openapi',
    description: 'Zync AI 实时取景指导与智能识图调色 OpenAI 兼容多模态接口规范参考',
    url: 'https://github.com/openai/openai-openapi',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'anthropic-sdk-python',
    description: 'Zync AI 实时取景指导与智能识图调色 Anthropic Messages 接口协议参考',
    url: 'https://github.com/anthropics/anthropic-sdk-python',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'Google Fonts · English Artistic Fonts',
    description: 'Playfair Display、Cinzel、Caveat、JetBrains Mono 内置英文字体资源',
    url: 'https://github.com/google/fonts',
    license: 'SIL OFL-1.1',
  ),
  OpenSourceCredit(
    name: 'LXGW WenKai / Zhuque Fangsong / ZCOOL / Ma Shan Zheng',
    description: '云端按需艺术中文字体商店（霞鹜文楷、朱雀仿宋、站酷小薇、马善政、龙藏体、钟齐志莽行书）',
    url: 'https://github.com/lxgw/LxgwWenKai',
    license: 'SIL OFL-1.1',
  ),
  OpenSourceCredit(
    name: 'LaMa (Large Mask Inpainting)',
    description: '高分辨率傅里叶卷积图像补全模型（按需下载用于 AI 魔法消除/去路人）',
    url: 'https://github.com/advimman/lama',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'MODNet',
    description: '轻量实时人像抠图与发丝分离模型（按需下载用于大光圈景深虚化与换背景）',
    url: 'https://github.com/ZHKKKe/MODNet',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'BiRefNet',
    description: '高精度二分图像主体分割模型（按需下载用于全品类物体高精抠图）',
    url: 'https://github.com/ZhengPeng7/BiRefNet',
    license: 'MIT',
  ),
];

const List<OpenSourceCredit> openSourceRuntimeCredits = [
  OpenSourceCredit(
    name: 'Flutter',
    description: '跨平台 UI 与运行时框架',
    url: 'https://github.com/flutter/flutter',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'Dart SDK',
    description: 'Dart 语言与运行时',
    url: 'https://github.com/dart-lang/sdk',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'LibRaw',
    description: '相机 RAW 解码',
    url: 'https://github.com/LibRaw/LibRaw',
    license: 'LGPL-2.1 / CDDL-1.0',
  ),
  OpenSourceCredit(
    name: 'ncnn',
    description: 'Android 端 Vulkan/CPU 神经网络推理后端参考',
    url: 'https://github.com/Tencent/ncnn',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'AndroidX Media3',
    description: '视频播放、抽帧与编辑',
    url: 'https://github.com/androidx/media',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'Kotlin',
    description: 'Android 原生层语言与运行时',
    url: 'https://github.com/JetBrains/kotlin',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'flutter_localizations',
    description: '多语言本地化委托与资源加载',
    url: 'https://github.com/flutter/flutter/tree/master/packages/flutter_localizations',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'animations',
    description: 'Material 动效转场组件库（FadeThrough / SharedAxis）',
    url: 'https://github.com/flutter/packages/tree/main/packages/animations',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'flutter_svg',
    description: 'SVG 图形渲染',
    url: 'https://github.com/dnfield/flutter_svg',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'image',
    description: '图像编码与处理',
    url: 'https://github.com/brendan-duncan/image',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'exif',
    description: 'EXIF 元数据读写',
    url: 'https://github.com/bigflood/dartexif',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'crypto',
    description: 'SHA-256 与摘要算法',
    url: 'https://github.com/dart-lang/crypto',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'intl',
    description: '国际化与日期格式化',
    url: 'https://github.com/dart-lang/i18n',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'path_provider',
    description: '平台目录定位',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'video_player',
    description: '视频播放支持',
    url: 'https://github.com/flutter/packages/tree/main/packages/video_player',
    license: 'BSD-3-Clause',
  ),
  OpenSourceCredit(
    name: 'archive',
    description: 'ZIP 压缩包与配方合集归档解压',
    url: 'https://github.com/brendan-duncan/archive',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'ONNX Runtime',
    description: 'Android 端侧神经网络推理运行时（XNNPACK）',
    url: 'https://github.com/microsoft/onnxruntime',
    license: 'MIT',
  ),
  OpenSourceCredit(
    name: 'Google ML Kit Face Mesh',
    description: '离线 468 点 3D 人脸网格检测（驱动自然瘦脸、大眼、黑眼圈与牙齿精修）',
    url: 'https://developers.google.com/ml-kit/vision/face-mesh-detection',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'Lucide Icons',
    description: '现代极简细线开源矢量图标集',
    url: 'https://lucide.dev',
    license: 'ISC',
  ),
];

/// Published design guidelines credited separately from bundled dependencies.
const List<OpenSourceCredit> designReferenceCredits = [
  OpenSourceCredit(
    name: 'PixelTart',
    description: '人像选区手工修正与原尺寸验收工作流参考',
    url: 'https://github.com/pengtiantai2/PixelTart-Public/blob/main/docs/ARCHITECTURE.md',
    license: '设计参考',
  ),
  OpenSourceCredit(
    name: 'FabSoften',
    description: '人像磨皮的边缘保护与皮肤纹理保留研究参考',
    url: 'https://research.samsung.com/research-papers/FabSoften-Face-Beautification-via-Dynamic-Skin-Smoothing-Guided',
    license: '设计参考',
  ),
  OpenSourceCredit(
    name: 'GPUPixel',
    description: '人像磨皮与提亮效果对照',
    url: 'https://github.com/pixpark/gpupixel',
    license: 'Apache-2.0',
  ),
  OpenSourceCredit(
    name: 'RapidRetouch',
    description: '频率分离与局部提亮参数设计参考',
    url: 'https://github.com/crispin81/RapidRetouch',
    license: 'AGPL-3.0',
  ),
  OpenSourceCredit(
    name: 'Apple HIG — Materials',
    description: '液态玻璃、内容层与控制层的视觉区分',
    url: 'https://developer.apple.com/design/human-interface-guidelines/materials',
    license: '设计参考',
  ),
  OpenSourceCredit(
    name: 'Apple HIG — Tab bars',
    description: '手机底部居中的悬浮页签与滚动内容',
    url: 'https://developer.apple.com/design/human-interface-guidelines/tab-bars',
    license: '设计参考',
  ),
  OpenSourceCredit(
    name: 'Apple HIG — Designing for iPhone Duo',
    description: '平板右侧纵向导航与独立控制区',
    url: 'https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo',
    license: '设计参考',
  ),
  OpenSourceCredit(
    name: 'Android Developers — Canonical layouts',
    description: '大屏相册列表与详情、编辑器画布与工具双栏',
    url: 'https://developer.android.com/develop/ui/compose/layouts/adaptive/canonical-layouts',
    license: '设计参考',
  ),
];

const List<OpenSourceCredit> openSourceCredits = [
  ...openSourceProjectCredits,
  ...openSourceRuntimeCredits,
  ...designReferenceCredits,
];
