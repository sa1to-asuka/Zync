# Zync

<p align="center">
  <img src="assets/icons/zync_logo.svg" width="112" height="112" alt="Zync 图标" />
</p>

<p align="center">
  <strong>面向尼康 Z 系列的无线/有线联机、AI 取景与调色、端侧 AI 精修消除、物理胶片与水印工坊。</strong>
</p>

<p align="center">
  <a href="README.md">English</a> |
  <a href="README.zh-CN.md">简体中文</a> |
  <a href="README.ja.md">日本語</a>
</p>

Zync 是一款使用 Flutter 与原生 Kotlin/C++ 开发的开源摄影工作站应用，围绕尼康 Z 系列相机（Z 30 / Z 50II / Z fc / Z f / Z 6 / Z 8 等）打造从拍摄到出片的完整闭环：通过 Wi-Fi PTP/IP（支持相机热点 AP 与局域网 STA 模式）或 USB OTG PTP 直连相机，完成实时取景遥控、AI 构图指导、相册浏览与断点续传下载、208 套机内 `.NP3` 优化校准写入与 11 场景云端样片预览、16-Bit RAW 与 SpektraFilm 物理胶片调色、端侧 AI 精修消除工作室（人像 15 项频域精雕 / PatchMatch 与 LaMa 魔法消除 / 手推液化 / MODNet 与 BiRefNet 抠图虚化）、AI 智能识图调色、自由排版艺术水印与 JPG/NEF 混选拼图导出。全程无需厂商账号或专用闭源 SDK。

Zync 4.0.0 全面更新手机和平板界面，采用玻璃质感的专业暗房设计，优化照片查看器与编辑工作台，并新增可保存的液态玻璃效果开关。

Zync 4.0.1 增加可保存的设备布局设置，手机查看照片时保持竖屏，并统一边拍边传开关配色。本版还改进蓝牙 GPS 同步，在照片详情显示 EXIF 经纬度，并将相机相册改为增量刷新。

- 项目地址：<https://github.com/sa1to-asuka/Zync>
- 当前版本：`4.2.0+37`
- 许可证：MIT
- 主要平台：Android（手机端 & 平板分栏自适应）
- 界面语言：简体中文 / English / 日本語

## 功能概览

| 模块 | 能力 |
| --- | --- |
| 相机连接 | Wi-Fi PTP/IP（AP 直连 + STA 局域网）、USB OTG PTP、BLE 蓝牙 GPS 0x2007 定位注入 |
| AI 取景指导 2.0 | BYOK 视觉/推理大模型识图分析，框选杂乱画面中最值得拍的局部构图与横竖屏比例，提供光影/机位/抓拍时机建议、一键对焦与曝光/.NP3 同步 |
| 拍摄台（实时取景） | 实时图传、触控/手动对焦、曝光三要素、包围曝光、焦点堆叠、机内 HDR、间隔拍摄、录像控制、峰值对焦、斑马纹与直方图 |
| 相机相册 & 传输 | 日期分组与极简 1:1 图墙、可配置的布局/筛选记忆、照片 EXIF 与尼康 MP4/MOV 视频拍摄日期自动识别、可见区域高清解码、NEF/NRW 内嵌 JPEG 分段预览、512 KB 断点续传与 `0x9431` 4 GiB+ 视频、按字节统计的传输队列 2.0、完整下载格式选择、边拍边传、前景保活及 JPG/PNG/NEF 混合拼图 |
| 设置中心 | 独立「相册与浏览」「无线与传输」分组，固定默认值与最近操作值分离，支持分组恢复、立即应用及 3.4.1 安全迁移 |
| 端侧精修消除 | 人像 15 项精雕（ML Kit 468 点人脸网格 + C++17 三频段小波磨皮 + 5 套预设）、魔法消除（多尺度 PatchMatch 纹理合成 + LaMa 512 AI 去路人、画笔/套索、1.0×–5.0× 双指缩放与 2.5× 实时放大镜）、手推液化、MODNet/BiRefNet FP16 主体抠图虚化，支持国内 ModelScope 优先与 6 线程分块高速按需下载 |
| AI 智能调色 2.0 | 将压缩画面与 Zync 大师滤镜 / SpektraFilm 物理胶片 / 内置预设目录发送给 AI，精选 Top 3 中文方案及本图微调参数，支持长按对比原图与自然语言微调 |
| 水印工坊 & 调色 | 横向 6 栏后期工作台（画框版式 / 预设调节 / 胶片模拟 / 精修消除 / 降噪 / 裁切几何）、16 款画廊模板、EXIF 自动解析与详细参数编辑、自由拖拽旋转艺术字/SVG 标识图层、云端免费商用中文字体、20 款 SpektraFilm 光学胶片模拟 |
| 色彩优化工作室 | 内置 **208 套** 8 大分类配方（含 121 套 `1dlut-z30-filters` 配方）、支持「我的收藏」置顶筛选、**11 场景云端高清样片**（APK 零占用、SHA-256 双层缓存刷新与后台 Isolate 零卡顿预览），支持 PTP/IP 读写机内 C1–C9 槽位（含 Flexible Color 0310 转码）与 257 点曲线预览 |
| 视频编辑器 | 多段剪辑时间线、`.cube` 3D LUT、色轮/关键帧调色、波形/矢量/直方图监看与 H.264/HEVC 4K 导出 |
| 系统体验 | 4 步首次启动引导、按需非打扰式 AI API Key 配置指南（设置页内直达添加档案）、AP 热点下 4G/5G 蜂窝穿透、Android Keystore 硬件加密密钥库、GitHub Release SHA-256 校验更新 |

## AI 引擎（BYOK 自带密钥）

Zync 内置开放式 **OpenAI 兼容** 与 **Anthropic 兼容** 多模态接口客户端，支持用户填入自己的 API Key 驱动云端「AI 取景指导」与「AI 智能调色」（与端侧离线 ONNX Runtime / Google ML Kit 人像精修及魔法消除完全解耦、互不依赖）：

- **快捷服务商模板**：一键填入 DeepSeek 官方、阿里云百炼（Qwen-VL）、智谱清言（GLM-4V）、硅基流动（SiliconFlow）、火山方舟（豆包视觉）、Google Gemini、OpenAI 官方、Anthropic Claude、OpenRouter 与本地局域网 Ollama。
- **相机热点蜂窝穿透**：当手机连接相机纯内网 Wi-Fi AP 时，可通过 Android 原生 `CellularHttpBridge` 单请求借道 4G/5G 移动数据调用云端 AI，不打断相机 PTP 连接。
- **DeepSeek 纯文本/推理桥接与截断修复**：当端点仅支持纯文本对话（如 `deepseek-chat`、`deepseek-reasoner`）时，自动在本地后台计算 3×3 空间亮度/色彩/Sobel 边缘显著性遥测并转为纯文本推理；内置未闭合 `<think>` 剥离与截断 JSON 自动闭合挽救。
- **密钥本地硬件隔离**：所有 API Key 使用 Android Keystore（AES-256-GCM）独立加密保存，绝不写入明文 JSON 配置文件，并在日志输出时自动脱敏。

## 连接方式

### Wi-Fi PTP/IP

支持两种连接方式：**相机热点（AP 直连）**由手机直接加入相机开启的 Wi-Fi 热点，以及 **局域网（STA 配对）**通过 `_ptp._tcp` Bonjour 发现与无线配对握手序列接入已有局域网。Wi-Fi 传输使用独立的 Command 与 Event TCP 通道，支持配置端口、心跳间隔与 `0x000D` 探活保活，以降低相机在传输过程中休眠的概率。

### USB PTP

使用 USB OTG 数据线连接相机，并将相机设置为 PTP 模式。Zync 通过 Android USB Host API 建立标准 Still Image 会话，可浏览相机、接收事件和下载文件。USB 与 Wi-Fi 共用同一套传输队列和导出历史。

### 蓝牙 LSS

蓝牙低功耗 LSS 通道属于实验功能，入口默认隐藏，不是 Wi-Fi 或 USB 常规传输的必要条件。

## 主要功能

### 拍摄台（实时取景）

- 通过 Wi-Fi PTP/IP 或 USB PTP 拉取相机取景画面，并在手机上释放快门。
- 读取并写入曝光模式、光圈、快门速度、ISO 与曝光补偿。每次写入都会回读比对，相机静默忽略的修改会被如实报告，而不会假装成功。
- 点击取景画面移动对焦点，或按对焦按钮对画面中心对焦。
- 拍摄是否成功以相机对象列表中是否出现新 handle 为准，不以快门响应码为准。超时按「可能尚未完成」提示，绝不自动重试。
- 拍到的照片可通过现有「边拍边传」开关自动加入传输队列。
- 光圈、快门速度、ISO 与曝光补偿用滑条调节：拖动时只预览数值，松手才写相机。
- 只开放当前档位允许的参数。A 档下快门速度与 ISO 会置灰并给出说明，而不是静默失败。
- 峰值对焦、斑马纹、亮度直方图、构图网格与参考线都在本机根据取景画面计算，不影响导出的照片。
- 按住手动对焦箭头可以平滑推拉焦点，按 AF 按钮会执行一次真正的自动对焦。
- 间隔拍摄：设置间隔、张数与开始延时后自动连拍，照片同样走「边拍边传」。
- 机内 HDR：由相机拍两张合成一张 JPEG（`0xD130`–`0xD133`），可选择同时把两张原片留在卡上。
- 包围曝光 / 焦点包围拍完后，可选择在 App 内合成一张。原片始终留在相机存储卡，合成图是分享级分辨率，写入你指定的文件夹。
- 拍照 / 录像模式切换：在手机上启停录像，显示 REC 计时与双声道电平；直接在机身按红色录像键时，界面也会同步（取景帧头带录像标志）。
- 包围曝光：EV / 快门 / ISO 三轴任选，设置张数与步长；无论正常结束、中途停止还是相机拒绝写入，都会还原到拍摄前的参数。
- 焦点包围：按固定步长推进对焦马达并逐张拍摄，可设置拍完回到起点。
- 手机端取景是从主页网格进入的全屏工具，平板端是带侧栏的双栏工作台。实时取景与遥控拍摄已在尼康 Z 30 上验证，其他机型可能表现不同，界面会明确提示。

### 相机相册

- **日期分组倒序时间线**：相机卡与已导出双视图均按拍摄/修改日期由新到旧分组展示（当年显示如 `12月17日`，跨年显示如 `2025年12月1日`，缺失日期归类到底部「未知日期」）。
- **极简 1:1 照片墙**：彻底移除卡片上的文件名（如 `DSC_0253.JPG`）、文件大小（如 `6.4 MB`）及重复的「已导出」/「未同步」角标，仅在必要时克制提示 `RAW`/`JPG+RAW`/`MP4`、已同步微标或编辑态（覆盖/另存）。
- **存储卡空间进度条**：通过标准 PTP `GetStorageInfo (0x1005)` 读取存储卡容量与剩余空间，在相机卡顶部显示如 `5.4GB/256GB` 与圆角进度条（支持双卡槽汇总与删图后自动刷新，不支持时自动隐藏）。
- **高效多选与预览**：支持跨日期分组长按滑动多选、多选态下日期标题右侧一键全选/取消当日，以及已导出相册下拉刷新。
- 相册通过本地预览、相机缩略图或 PTP 分段读取的内嵌 JPEG 浏览 NEF/NRW。纯 RAW 照片支持缩放预览，双格式照片使用 JPEG 进行 100% 验焦。完整 RAW 可通过下载或「RAW 调色」使用。
- 使用 `BitmapRegionDecoder` 只解码可见区域，解除旧的 2048 像素清晰度限制；完整处理 8 种 EXIF 方向，双击倍率、最大倍率和相邻照片预加载均可配置，支持真实 100% 像素验焦，并在高清画面替换时保持当前观察位置。
- 协调单击、双指缩放、双击、横向翻页与全图下拉关闭手势。支持仅 JPEG、仅 RAW、JPEG+RAW、JPEG 优先与补齐缺失格式下载，选择面板会预览文件数、预计字节数与跳过数量。
- 在相机能力支持时删除本地或相机侧文件；大图查看器右上角提供「处理」快捷入口，一键直达后期工作台，支持 JPG / PNG / NEF（RAW）混选创建自由拖拽缩放拼图（自动跳过视频）。

### 传输引擎

- 通过 `GetPartialObject` 按 512 KB 分块流式下载。
- 传输队列 2.0 持久化任务顺序、断点字节、暂停与重试状态，App 被杀或重连后从准确断点继续；相机 ObjectHandle 综合存储卡、文件名、拍摄时间与大小重新匹配，无法唯一匹配时明确提示。
- 按真实字节显示整体与当前文件进度、实时速度、剩余时间及已传输容量，并分为传输中、等待中、失败和已完成。支持拖动排序、指定照片优先、单项暂停/继续/取消/重试。
- 超过 4 GiB 的文件自动改用 `0x9431 GetPartialObject64`，长视频不会在 32 位偏移边界被截断。
- Wi-Fi 掉线或 USB 拔出时保留队列及用户单项暂停状态，重连后刷新 Handle 并恢复可继续任务。临时错误采用有限次数退避重试，存储不足、权限异常或原文件丢失会显示对应处理提示。
- 下载前检查可用空间，严格校验临时文件与最终文件长度；按存储卡、文件名、拍摄时间、大小和来源联合识别重复文件，本地文件缺失或损坏时允许重新下载。
- 后台传输使用前台服务与常驻进度通知，锁屏或切换应用后可继续执行。
- 监听 `ObjectAdded` 事件，可在拍摄后自动回传照片。
- 导出文件保存到 `/DCIM/Zync`，并记录导出历史。

### 水印工坊

- 采用防误滑的横向 6 栏后期工作台（**画框版式 / 预设调节 / 胶片模拟 / 精修消除 / 降噪 / 裁切几何**），调节滑杆或切换模型时不会误切标签页。
- 提供 16 款画廊风格模板，包括高斯虚化边框、拍立得相纸、暗色玻璃、杂志字幕、胶片齿孔、渐变字幕和极简细线等样式。
- 可调整边框比例、强调色、卡片底色、圆角、透明度、字体与间距，并支持自由拖拽、缩放与旋转艺术文字与 SVG 品牌标识图层（内置 4 款 SIL OFL 英文字体 + 云端按需下载 6 款免费商用艺术中文字体）。
- 分别控制机型、镜头、曝光参数、拍摄日期与地理信息的显示状态，从 EXIF 自动读取机身、镜头、光圈、快门、ISO 与拍摄时间，并在导出时写回 EXIF 块。
- 提供 95、92、85 三档 JPEG 导出质量及 PNG 无损/透明输出。
- 将「胶片滤镜」与「参数精调」合并为统一的**预设调节**面板：顶部预设流、可折叠分组滑块、预设切换 250ms 平滑过渡，并支持自建预设的保存、重命名、覆盖与删除。
- **胶片模拟**使用独立的原生 [spektrafilm](https://github.com/andreavolpato/spektrafilm) 光谱引擎移植：20 款真实底片、8 种印相纸、负片直扫，包含实测 H&D 密度曲线、DIR 抑制剂、红光晕、银盐颗粒与放大机滤色配光。

### 本地照片降噪

Build 27 优化：使用 384 像素分块与 256 像素步长减少重复推理，复用输入输出缓冲区；默认两线程并关闭线程空转。根据系统温控状态与电池温度降低持续负载，过热时显示暂停降温，恢复后自动续跑。模型权重与原图分辨率不变。电脑基准中单位像素耗时较旧版四线程方案减少约 35%，该数据不代表手机实测速度或温度；降温等待会延长总耗时。

进入 **水印工坊 → 降噪**（精修消除与裁切几何之间），启用后调整强度并导出。现已随包提供官方 **SCUNet 实拍 PSNR** 权重（1795 万参数，约 71 MiB ONNX），通过 ONNX Runtime CPU 离线进行原尺寸推理。分块对齐网格并重叠加权拼接；预览、强度调节与局部对比复用全尺寸结果。首次处理可能需要数分钟，尚无手机实测耗时。NEF/NRW 完整 LibRaw 解码后进行 RGB AI 降噪，不是 Bayer RAW 模型，也不使用内嵌 JPEG 替代原片。通过 **查看原图 → 点击区域** 打开正方形左右对比，拖动任一侧同步移动区域。中性 RAW 导出缓存解码像素并省去中间 PNG/JPEG 编解码。FFDNet、NAFNet、MIRNetv2 与 ncnn 仍为研究参考。

### 端侧精修消除工作室

- **人像精修（3 大分类 × 15 项精雕参数 + 5 套一键预设）**：通过 Google ML Kit 离线 468 点 3D 人脸网格精确定位面部区域，结合 C++17 三频段小波皮肤分离保留毛孔微纹理的同时柔化瑕疵。支持 **美肤匀净**（频域磨皮、淡化瑕疵、冷白提亮、红润气色、去油光、皮肤降噪）、**五官精雕**（淡化黑眼圈、淡化法令纹、亮眼眼神光、牙齿美白、自然润唇）、**骨相美型**（自然瘦脸、精致小脸、自然大眼、立体瘦鼻）及 `原图 / 原生质感 / 清透冷白 / 立体上镜 / 男士清爽` 预设。 合照可选择全部人脸或单张人脸，总强度可独立调节。
- **魔法消除（纹理合成点修 + LaMa AI 去路人）**：内置 C++17 多尺度金字塔 Coarse-to-Fine PatchMatch 纹理合成点修（离线免模型即用，消除大块杂物不糊成马赛克）与 ONNX Runtime `LaMa 512` 端侧 AI 消除双引擎；支持 **画笔涂抹 / 套索圈选**、AI 多笔叠加待确认应用、画布 **双指捏合缩放与拖拽（1.0×–5.0×）** 及涂抹时自动避让的 **2.5× 实时放大镜浮窗**。
- **手推液化**：提供推拉、收缩、膨胀三种物理形变笔刷，支持笔刷半径与推拉力度自由调节，可配合双指缩放进行精细轮廓微调。
- **主体抠图与背景虚化（MODNet + BiRefNet FP16）**：支持 `MODNet 人像（24.7 MB）` 与 `BiRefNet 高精全品类（109.2 MB FP16）` 双端侧分割模型；提取主体后可调节大光圈背景虚化、主体亮度与背景亮度，或一键切换纯白、浅灰、证件蓝与透明背景。
- **端侧模型按需高速管理**：所有端侧 AI 大模型均不打入安装包，按需下载至应用私有目录；`MODNet` 与 `BiRefNet FP16` 优先使用国内阿里云 ModelScope 镜像并搭配 hf-mirror / HuggingFace 并发测速选路，底层采用 6 线程 HTTP `Range` 并行分块下载与 `MB/s` 实时速率显示，同时支持本地 `.onnx / .ort` 导入与最多 10 步无损撤销/重做。

### 色彩优化工作室

- 通过 PTP/IP（`0x90CC` / `0x90CD`）读写机内自定义优化校准，写入 C1–C9 槽位并回读校验。
- 内置 **208 套**覆盖人像写真、风光自然、街拍纪实、胶片复古、电影感、日系清新、城市夜景、经典黑白 8 大分类的 `.NP3` 配方（其中收录开源项目 `1dlut-z30-filters` 全部 121 套社区/影调配方），支持 **「我的收藏」** 筛选置顶、快捷移除与一键恢复内置配方，并支持从文件管理器、微信、QQ 导入 NP3/NCP、重命名、分享导出或批量分配写入 C1–C9。
- 可将已有槽位设为相机当前优化校准（`0xD200`），或把机内槽位读回手机备份，支持解析 Flexible Color（0310）配方并一键转换为标准 NP3 后写入。
- 提供 **11 场景 GitHub 云端高清样片**（APK 零体积占用，覆盖人像、街景、樱花、自然、大海、星空、夕日、风景、夜景、猫咪、美食），采用本地版本号 + SHA-256 双层缓存更新与后台 Isolate（`compute`）+ GPU `ColorMatrix` 零卡顿渲染，支持左右拖拽对比与 257 点阶调曲线实时预览。

### 视频编辑器

- 多段素材时间线，支持裁剪、排序、拼接与章节标记。
- 曝光、影调、色轮、关键帧调色，并支持 `.cube` LUT。
- 波形图、矢量示波器、RGB 分量与直方图监看。
- 导出 1080p 或 4K，H.264 / HEVC 编码；HDR 输入会映射为 SDR。

### 调色与图像编辑

- 按胶片风格组织色彩预设，并提供经典胶卷外观。
- 可微调曝光、对比度、高光、阴影、色温、色调、饱和度、锐化、暗角与颗粒。
- 调色结果可与水印模板组合导出。
- 保存前可对比编辑结果与原始照片。

### 自适应界面与返回逻辑

- 支持深色、浅色及跟随系统三种主题模式。
- 手机窄屏使用底部导航；窗口宽度达到 600 dp 后切换为左侧导航栏。
- 返回操作先关闭编辑器和弹窗，再退出多选等页面内部状态，然后回到「连接」页；首页连续两次返回才会退出应用。

### 设置中心

- **相册与浏览**：分别设置相机与本地相册布局、固定筛选、双击倍率、最大倍率、高清细节自动加载、相邻照片预加载、RAW 加载时机、RAW 极速预览和删除确认。
- **无线与传输**：设置后台保活与心跳、手动同步格式与询问、记忆开关、中断恢复、失败重试、完成通知、边拍边传与 RAW 同步。
- 每项记忆开关都把固定默认值与最近确认值分开保存。关闭记忆时使用固定默认值；在设置中修改时会同时更新当前记忆值；取消下载选择弹窗仍保留上一次确认的选择。
- 恢复默认仅影响当前分组。升级时继承 3.4.1 的连接、边拍边传、布局和筛选偏好，缺失或无效字段使用安全默认值。

## 使用流程

1. 开启尼康 Z 系列相机的 Wi-Fi，或使用 OTG 数据线连接相机。
2. 打开 **连接**，建立 Wi-Fi PTP/IP 或 USB PTP 会话。
3. 打开 **相机相册**，选择文件并加入传输队列。
4. 打开 **水印工坊**，应用模板、调色和自定义署名。
5. 将完成的 JPEG 导出到手机。

## 兼容性

- 面向尼康 Z 系列微单相机。
- Android 7.0（API 24）及以上。
- Wi-Fi 模式支持相机热点 AP 直连，以及与相机处于同一局域网下的 STA 模式（需相机支持并开启无线网络配置）。
- USB 模式要求手机支持 OTG，且相机提供标准 PTP Still Image 接口与 Bulk IN/OUT 端点。
- 实际表现可能随机型、固件、数据线和 Android USB 控制器而异，欢迎提交真机反馈。
- iOS 与桌面端尚未完整验证。

Zync 是独立开发的第三方项目，与尼康官方无关联，不使用尼康专有 SDK。「Nikon」「Z SERIES」等名称仅用于说明兼容范围，相关商标归各自权利人所有。

## 构建环境

- 支持 Dart 3.0 及以上的 Flutter SDK；项目声明最低 Flutter 版本为 3.10。
- Android compile SDK 36。
- JDK 17。
- Android NDK `28.2.13676358` 与 CMake `3.22.1`（用于原生 LibRaw RAW 解码、SpektraFilm 光谱胶片及 C++17 精修消除引擎）。

## 快速开始

```bash
git clone https://github.com/sa1to-asuka/Zync.git
cd Zync
flutter pub get
flutter run
```

## 构建应用

推荐在 Android 手机端使用分架构包（`arm64-v8a` 约 95 MB，`armeabi-v7a` 约 80 MB）；也可构建双架构通用包（`arm64-v8a + armeabi-v7a`，约 224 MB，云端高清样片与端侧 AI 大模型均按需下载、不计入安装包体积）：

```bash
# 分架构构建 Release APK（arm64-v8a / armeabi-v7a）
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64

# 构建 ARM 双架构通用 Release APK
flutter build apk --release --target-platform android-arm,android-arm64
```

产物位置：

```text
build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
build/app/outputs/flutter-apk/app-release.apk
```

### Windows 构建路径

Flutter Release AOT 构建无法处理包含非 ASCII 字符的项目路径（如中文目录名）。如果出现路径异常，可用 `subst` 挂载纯 ASCII 盘符后构建：

```powershell
subst S: "D:\path\to\Zync"
Set-Location S:\
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

### Release 签名

如果缺少 `android/key.properties`，构建会回退到 Debug 签名，仅适合本地调试。正式分发前请配置自己的 keystore：

```bash
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties
```

然后在 `android/key.properties` 中填写密码和路径。该文件与 `*.jks` 均已加入 Git 忽略列表。

### 安装失败排查

发布主要包体：`Zync-release-<ver>-arm64-v8a.apk`（arm64，现代 64 位手机推荐）、`Zync-release-<ver>.apk`（通用版）以及 `Zync-release-<ver>-armeabi-v7a.apk`（老旧 32 位设备）。在仅支持 64 位的手机上安装 32 位包会因架构不匹配失败。

如果 Android 拒绝安装：

1. 先卸载旧的 Zync。没有配置正式密钥库时构建会退回调试签名，换机或换密钥打包无法覆盖安装。
2. 为你使用的浏览器或文件管理器打开「安装未知应用」权限。
3. 若提示签名冲突，请先卸载旧版本再安装。

### Release 资产与更新校验

Zync 从 <https://github.com/sa1to-asuka/Zync/releases> 检查更新。发布时请上传 APK 和同名 SHA-256 文件：

```text
Zync-release-4.0.1.apk
Zync-release-4.0.1-arm64-v8a.apk
Zync-release-4.0.1-armeabi-v7a.apk
Zync-release-4.0.1.apk.sha256
Zync-release-4.0.1-arm64-v8a.apk.sha256
Zync-release-4.0.1-armeabi-v7a.apk.sha256
```

每个校验文件使用对应 APK 文件名：

```text
<sha256>  Zync-release-4.0.1.apk
<sha256>  Zync-release-4.0.1-arm64-v8a.apk
<sha256>  Zync-release-4.0.1-armeabi-v7a.apk
```

应用内更新会在安装前校验文件完整性，校验失败时不会继续安装。

### 测试与静态检查

```bash
flutter test
dart analyze
```

## 项目结构

```text
zync/
├── assets/
│   ├── fonts/               内置英文字体
│   ├── icons/               应用图标与相机品牌 SVG 标识
│   └── recipes/             内置 NP3 / 1dlut-z30-filters 配方库
├── cloud_assets/pc_preview/ GitHub 托管的 11 场景色彩优化云端高清样片与清单
├── android/                 Android 宿主、USB PTP、BLE、ONNX/ML Kit 桥接及 C++ RAW/精修引擎
├── lib/
│   ├── core/                常量、设置、主题与通用工具
│   ├── protocol/            PTP/IP、USB PTP 与相机驱动层
│   ├── engine/              传输、AI 引擎、端侧精修、色彩优化、水印、视频与更新逻辑
│   └── ui/                  页面、组件与自适应导航
├── test/                    单元测试、组件测试与设计门禁测试
├── docs/                    协议说明与版本记录
└── pubspec.yaml
```

协议层、业务引擎与界面层保持分离。相机能力通过驱动接口暴露，便于后续增加新的传输方式或机型适配，而不影响界面层。

## 协议依据

Wi-Fi 与 USB 传输遵循公开的 Picture Transfer Protocol 模型：

- ISO 15740 / PIMA 15740：PTP 操作码、数据集、响应以及 USB Bulk-Only 容器。
- [gPhoto PTP/IP 文档](http://www.gphoto.org/doc/ptpip.php)：PTP/IP 包类型、握手行为与数据阶段布局。
- [Android USB Host API](https://developer.android.com/guide/topics/connectivity/usb/host)：USB 设备发现、接口、端点与批量传输。
- [libgphoto2](https://github.com/gphoto/libgphoto2)：公开的 PTP/IP 与尼康操作行为资料。

更多实现说明见 `docs/protocol-sources.md`。Zync 的协议实现不包含从第三方项目复制而来的源代码。

## 开源致谢

感谢以下项目的维护者与贡献者。各项目的版权与许可证归原作者所有。

### 核心项目与协议参考

| 项目 | 用途 | 许可证 |
| --- | --- | --- |
| [ImageToolbox](https://github.com/T8RIN/ImageToolbox) | 图像处理、滤镜、端侧 ONNX 模型管理、LaMa 消除与抠图架构参考 | Apache-2.0 |
| [Recipe Lab](https://github.com/voxivoid/recipe-lab-sony-pmca) | 色彩配方与胶片外观数据结构参考 | GPL-3.0 |
| [Spektrafilm](https://github.com/andreavolpato/spektrafilm) | 独立原生光谱胶片引擎：H&D 密度曲线、DIR 抑制剂、红光晕、银盐颗粒与印相纸冲印 | 代码 GPL-3.0 / 档案 CC BY-SA 4.0 |
| [NICO](https://github.com/haecksenwerk/nico) | USB 实时取景、对焦点选择与曝光属性读写参考 | MIT |
| [OpenCine](https://github.com/erik-sutton95/OpenCine) | Z 系列能力分级、PTP/IP `0x000D` 探活、`0x9431` 分块与取景帧头遥测解析参考 | Apache-2.0 |
| [OpenZCine](https://github.com/erik-sutton95/OpenZCine) | 断线重连状态机：单次超时、总恢复预算、退避与重连风暴防抖参考 | Apache-2.0 |
| [digiCamControl](https://github.com/dukus/digiCamControl) | 包围曝光序列生成、参数还原与 A-B 点焦点堆叠交互参考 | MIT |
| [airnef](https://github.com/besi/airnef) | 断点续传状态校验思路参考，未复用其源代码 | GPL-3.0 |
| [Shotdeck](https://github.com/Fluoro-Antimonic-Acid/Shotdeck) | 实时取景、拍摄与对象落盘确认行为参考 | GPL-3.0 |
| [LutCameraPro](https://github.com/laodamanbaout/LutCameraPro-) | PTP/IP 取景与连接边界参考 | Apache-2.0 |
| [1dlut-z30-filters](https://github.com/haotiandi1011-lgtm/1dlut-z30-filters) | Z 30 影调曲线负载结构、121 套社区/影调配方与 C1–C9 回读校验参考 | MIT |
| [aero-shutter](https://github.com/subhashraveendran/aero-shutter) | Wi-Fi PTP/IP 导入行为参考 | MIT |
| [NikonCameraControl](https://github.com/youdangshi/NikonCameraControl) | Android 遥控与传输流程参考 | MIT |
| [SnapBridge-Enhanced](https://github.com/MXWF0/SnapBridge-Enhanced) | 尼康连接流程与交互参考 | 仓库当前未声明许可证 |
| [nsg](https://github.com/hurui200320/nsg) | 尼康协议与设备能力参考 | AGPL-3.0 |
| [libgphoto2](https://github.com/gphoto/libgphoto2) | PTP/IP 与尼康操作码参考 | LGPL-2.1 |
| [ptplibrary](https://github.com/laheller/ptplibrary) | PTP/IP 与 USB PTP 行为参考 | 仓库当前未声明许可证 |
| [ptpip](https://github.com/mmattes/ptpip) | PTP/IP 实现参考 | Apache-2.0 |
| [libptp](https://github.com/Fimagena/libptp) | PTP/IP 与 USB PTP 实现参考 | LGPL-2.1 |
| [NikonCopy](https://github.com/Zephyrion-Yuan/NikonCopy) | Android USB OTG PTP 文件访问参考 | 仓库当前未声明许可证 |
| [furble](https://github.com/gkoh/furble) | 尼康 BLE 快门控制与 0x2007 经纬度定位同步参考 | MIT |
| [nikongeotag](https://github.com/rjmendez/nikongeotag) | 尼康 BLE smart-device 协议参考 | GPL-3.0 |
| [semi-utils](https://github.com/leslievan/semi-utils) | 相机 EXIF 水印模板（标准框、圆角阴影、极简参数、品牌匹配与地理坐标）设计参考 | Apache-2.0 |
| [Copicseal (可图匠)](https://github.com/copicseal/copicseal) | 相机参数边框、经典白边、无框与复古时间戳水印排版参考 | Apache-2.0 |
| [PicSeal](https://github.com/pipiqiang/PicSeal) | 相机设备自动识别、品牌风格水印生成与 EXIF 保留参考 | MIT |
| [camera-watermark](https://github.com/myWsq/camera-watermark) | 单反/微单 EXIF 合成相机水印与参数自定义交互参考 | MIT |
| [zf-capture-one-helper](https://github.com/open-nikonz/zf-capture-one-helper) | 尼康 Z 系列 `_ptp._tcp` Bonjour 广播字段与 STA 无线配对握手序列参考 | Apache-2.0 |
| [openai-openapi](https://github.com/openai/openai-openapi) | Zync AI 实时取景指导与智能识图调色 OpenAI 兼容多模态接口规范参考 | MIT |
| [anthropic-sdk-python](https://github.com/anthropics/anthropic-sdk-python) | Zync AI 实时取景指导与智能识图调色 Anthropic Messages 接口协议参考 | Apache-2.0 |
| [Google Fonts · English Artistic Fonts](https://github.com/google/fonts) | Playfair Display、Cinzel、Caveat、JetBrains Mono 内置英文字体资源 | SIL OFL-1.1 |
| [LXGW WenKai / Zhuque Fangsong / ZCOOL / Ma Shan Zheng](https://github.com/lxgw/LxgwWenKai) | 云端按需艺术中文字体商店（霞鹜文楷、朱雀仿宋、站酷小薇、马善政、龙藏体、钟齐志莽行书） | SIL OFL-1.1 |
| [LaMa (Large Mask Inpainting)](https://github.com/advimman/lama) | 高分辨率傅里叶卷积图像补全模型（按需下载用于 AI 魔法消除/去路人） | Apache-2.0 |
| [MODNet](https://github.com/ZHKKKe/MODNet) | 轻量实时人像抠图与发丝分离模型（按需下载用于大光圈景深虚化与换背景） | Apache-2.0 |
| [BiRefNet](https://github.com/ZhengPeng7/BiRefNet) | 高精度二分图像主体分割模型（按需下载用于全品类物体高精抠图） | MIT |

### 色彩优化配方与预览素材

| 项目 | 用途 | 许可证 |
| --- | --- | --- |
| [Z30-Recipes](https://github.com/yekong-nasa/Z30-Recipes) | 尼康 Z30 PTP/IP（0x90CC/0x90CD/0xD200）机内优化校准读写与 NP3/NCP 解析参考 | MIT |
| [NikonNP3](https://github.com/Timor88/NikonNP3) | 尼康 NP3 创意色彩配方合集与分类标签参考 | 社区共享 |
| [nikon-flexible-color-picture-control](https://github.com/ssssota/nikon-flexible-color-picture-control) | 尼康 Flexible Color NP3（0310）二进制偏移与色彩混合器结构解析参考 | MIT |
| [Nikon Imaging（ニコンイメージング）](https://www.nikon-image.com/) | 色彩优化近似效果预览官方样片素材（Z 30 / Z fc / Z f / Z 8 实拍样片） | Nikon 官方样片展示许可 |
| [Pakutaso（ぱくたそ）](https://www.pakutaso.com/) | 色彩优化近似效果预览云端人像、街景、樱花、自然、大海、星空与夕日样片素材致谢 | Pakutaso 免费素材许可 |
| [影视飓风（YSJF）](https://www.ysjf.com/index) | 色彩优化近似效果预览风光与自然样片素材致谢 | 免费样片素材许可 |

### 运行时与基础依赖

| 项目 | 用途 | 许可证 |
| --- | --- | --- |
| [Flutter](https://github.com/flutter/flutter) | 跨平台 UI 与运行时 | BSD-3-Clause |
| [Dart SDK](https://github.com/dart-lang/sdk) | Dart 语言与运行时 | BSD-3-Clause |
| [LibRaw](https://github.com/LibRaw/LibRaw) | 相机 RAW 解码 | LGPL-2.1 / CDDL-1.0 |
| [SCUNet](https://github.com/cszn/SCUNet) | 随包提供的实拍 PSNR 权重与原尺寸神经网络降噪 | Apache-2.0 |
| [FFDNet](https://github.com/cszn/FFDNet) | 端侧降噪功能的快速灵活图像降噪算法参考 | 未声明许可证 |
| [NAFNet](https://github.com/megvii-research/NAFNet) | 图像恢复与降噪网络结构参考 | [MIT / Apache-2.0（BasicSR）](https://github.com/megvii-research/NAFNet/blob/main/LICENSE) |
| [MIRNetv2](https://github.com/swz30/MIRNetv2) | 低光增强与图像降噪研究参考 | [Academic Public License（非商业）](https://github.com/swz30/MIRNetv2/blob/main/LICENSE.md) |
| [ncnn](https://github.com/Tencent/ncnn) | Android Vulkan/CPU 神经网络推理后端参考 | BSD-3-Clause |
| [AndroidX Media3](https://github.com/androidx/media) | 视频播放、抽帧与编辑 | Apache-2.0 |
| [Kotlin](https://github.com/JetBrains/kotlin) | Android 原生语言与运行时 | Apache-2.0 |
| [flutter_svg](https://github.com/dnfield/flutter_svg) | SVG 渲染 | MIT |
| [image](https://github.com/brendan-duncan/image) | 图像编码与处理 | MIT |
| [exif](https://github.com/bigflood/dartexif) | EXIF 元数据读写 | MIT |
| [crypto](https://github.com/dart-lang/crypto) | SHA-256 与摘要算法 | BSD-3-Clause |
| [intl](https://github.com/dart-lang/i18n) | 国际化与日期格式 | BSD-3-Clause |
| [path_provider](https://github.com/flutter/packages/tree/main/packages/path_provider) | 平台目录定位 | BSD-3-Clause |
| [video_player](https://github.com/flutter/packages/tree/main/packages/video_player) | 视频播放支持 | BSD-3-Clause |
| [archive](https://github.com/brendan-duncan/archive) | ZIP 压缩包与配方合集归档解压 | MIT |
| [flutter_localizations](https://github.com/flutter/flutter/tree/master/packages/flutter_localizations) | 多语言本地化委托与资源加载 | BSD-3-Clause |
| [animations](https://github.com/flutter/packages/tree/main/packages/animations) | Material 动效转场组件库（FadeThrough / SharedAxis） | BSD-3-Clause |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | Android 端侧神经网络推理运行时（XNNPACK） | MIT |
| [Google ML Kit Face Mesh](https://developers.google.com/ml-kit/vision/face-mesh-detection) | 离线 468 点 3D 人脸网格检测（驱动自然瘦脸、大眼、黑眼圈与牙齿精修） | Apache-2.0 |
| [PixelTart](https://github.com/pengtiantai2/PixelTart-Public/blob/main/docs/ARCHITECTURE.md) | 人像选区手工修正与原尺寸验收工作流参考 | 设计参考 |
| [FabSoften](https://research.samsung.com/research-papers/FabSoften-Face-Beautification-via-Dynamic-Skin-Smoothing-Guided) | 人像磨皮的边缘保护与皮肤纹理保留研究参考 | 论文参考 |
| [GPUPixel](https://github.com/pixpark/gpupixel) | 人像磨皮与提亮效果对照 | Apache-2.0 |
| [RapidRetouch](https://github.com/crispin81/RapidRetouch) | 频率分离与局部提亮参数设计参考 | AGPL-3.0 |

Zync 4.1.0 的相机卡与「已导出」都支持折叠拍摄序列。自动分组优先使用拍摄批次和尼康连续驱动标记，并核对精确拍摄间隔。工作台会先将相机卡原片同步到本地，再提供可预览的视频合成、像素堆栈，以及最多 512 张的星空堆栈和星轨模式。像素堆栈在原片分辨率和亚像素采样充分时可重建导出超过 1 亿像素的 PNG。

Zync 4.2.0 改进连拍分组与合成预览，新增可视化美肤选区和手工修正，并改善后台更新及相机传输。Android 相册播放器、视频编辑器和合成预览统一使用原生视频视图，修复有进度但画面黑屏的问题。

### 相机序列参考项目

| 项目 | 参考内容 | 上游许可证 |
| --- | --- | --- |
| [ExifTool](https://github.com/exiftool/exiftool) | 尼康和 EXIF 元数据字段参考 | Perl Artistic License / GPL |
| [focus-stack](https://github.com/PetteriAimonen/focus-stack) | 对焦堆栈与帧对齐参考 | MIT |
| [OpenCV](https://github.com/opencv/opencv) | 图像配准算法研究参考 | Apache-2.0 |
| [STScI Drizzle](https://github.com/spacetelescope/drizzle) | 亚像素配准与星空重采样研究参考 | BSD-3-Clause |
| [Handheld Multi-Frame Super-Resolution](https://github.com/Jamy-L/Handheld-Multi-Frame-Super-Resolution) | 手持连拍多帧超分辨率研究参考 | MIT |

### 界面设计参考

Zync 4.0.0 的界面设计参考了以下公开指南。

- [Apple HIG — Materials](https://developer.apple.com/design/human-interface-guidelines/materials) · 液态玻璃、内容层与控制层的视觉区分
- [Apple HIG — Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) · 手机底部居中的悬浮页签与滚动内容
- [Apple HIG — Designing for iPhone Duo](https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo) · 平板右侧纵向导航与独立控制区
- [Android Developers — Canonical layouts](https://developer.android.com/develop/ui/compose/layouts/adaptive/canonical-layouts) · 大屏相册列表与详情、编辑器画布与工具双栏

应用内也可通过 **设置 → 关于 Zync → 项目与许可 → 开源致谢** 查看同一份致谢数据。当前未声明许可证的项目会如实标注，不会被描述为已开源许可。

## 贡献者

- [sa1to-asuka](https://github.com/sa1to-asuka) — 作者与维护者
- Claude（Anthropic）— 协助实现、测试与文档的 AI 结对编程助手

## 开源许可

Zync 使用 [MIT License](LICENSE) 开源。欢迎在 <https://github.com/sa1to-asuka/Zync> 提交 Issue 或 Pull Request。
