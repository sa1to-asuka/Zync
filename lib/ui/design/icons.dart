import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Zync 4.0 统一现代细线图标映射层（Lucide Icons）。
/// 全部界面通过 [ZIcons] 引用语义图标，确保全应用线宽、圆端与视觉重心统一。
abstract final class ZIcons {
  // 主导航
  static const IconData connect = LucideIcons.radio;
  static const IconData capture = LucideIcons.aperture;
  static const IconData gallery = LucideIcons.images;
  static const IconData pictureControl = LucideIcons.palette;
  static const IconData watermark = LucideIcons.sparkles;
  static const IconData settings = LucideIcons.slidersHorizontal;
  static const IconData sidebarCollapse = LucideIcons.panelLeftClose;
  static const IconData sidebarExpand = LucideIcons.panelLeftOpen;

  // 通用操作
  static const IconData back = LucideIcons.arrowLeft;
  static const IconData close = LucideIcons.x;
  static const IconData check = LucideIcons.check;
  static const IconData checkCircle = LucideIcons.circleCheck;
  static const IconData alertCircle = LucideIcons.circleAlert;
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData chevronLeft = LucideIcons.chevronLeft;
  static const IconData info = LucideIcons.info;
  static const IconData delete = LucideIcons.trash2;
  static const IconData refresh = LucideIcons.refreshCw;
  static const IconData plus = LucideIcons.plus;
  static const IconData minus = LucideIcons.minus;
  static const IconData search = LucideIcons.search;
  static const IconData filter = LucideIcons.listFilter;
  static const IconData share = LucideIcons.share2;

  // 相机与连接
  static const IconData camera = LucideIcons.camera;
  static const IconData wifi = LucideIcons.wifi;
  static const IconData usb = LucideIcons.usb;
  static const IconData battery = LucideIcons.battery;
  static const IconData storage = LucideIcons.hardDrive;
  static const IconData focus = LucideIcons.focus;
  static const IconData grid = LucideIcons.grid3x3;
  static const IconData timer = LucideIcons.timer;
  static const IconData video = LucideIcons.video;
  static const IconData zap = LucideIcons.zap;

  // 传输与文件
  static const IconData download = LucideIcons.download;
  static const IconData cloudDownload = LucideIcons.cloudDownload;
  static const IconData upload = LucideIcons.upload;
  static const IconData transfer = LucideIcons.arrowUpDown;
  static const IconData pause = LucideIcons.pause;
  static const IconData play = LucideIcons.play;
  static const IconData priorityTop = LucideIcons.arrowUpToLine;
  static const IconData dragHandle = LucideIcons.gripVertical;
  static const IconData folder = LucideIcons.folder;
  static const IconData folderOpen = LucideIcons.folderOpen;

  // 修图、调色、胶片与水印工坊
  static const IconData edit = LucideIcons.slidersHorizontal;
  static const IconData grade = LucideIcons.palette;
  static const IconData film = LucideIcons.film;
  static const IconData retouch = LucideIcons.wandSparkles;
  static const IconData eraser = LucideIcons.eraser;
  static const IconData denoise = LucideIcons.sparkles;
  static const IconData crop = LucideIcons.crop;
  static const IconData collage = LucideIcons.layoutGrid;
  static const IconData layers = LucideIcons.layers;
  static const IconData stamp = LucideIcons.stamp;
  static const IconData text = LucideIcons.type;
  static const IconData undo = LucideIcons.undo2;
  static const IconData redo = LucideIcons.redo2;
  static const IconData rotateLeft = LucideIcons.rotateCcw;
  static const IconData rotateRight = LucideIcons.rotateCw;
  static const IconData compare = LucideIcons.contrast;
  static const IconData eye = LucideIcons.eye;
  static const IconData eyeOff = LucideIcons.eyeOff;
  static const IconData export = LucideIcons.arrowDownToLine;
  static const IconData image = LucideIcons.image;

  // 设置与系统
  static const IconData sun = LucideIcons.sun;
  static const IconData moon = LucideIcons.moon;
  static const IconData language = LucideIcons.globe;
  static const IconData cpu = LucideIcons.cpu;
  static const IconData shield = LucideIcons.shield;
  static const IconData logs = LucideIcons.bug;
  static const IconData glass = LucideIcons.sparkles;
  static const IconData settingsGear = LucideIcons.settings;
  static const IconData expand = LucideIcons.maximize2;
  static const IconData collapse = LucideIcons.minimize2;
}
