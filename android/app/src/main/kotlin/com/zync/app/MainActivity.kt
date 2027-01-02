package com.zync.app

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.media.MediaScannerConnection
import android.media.MediaMetadataRetriever
import android.graphics.Bitmap
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.WindowManager
import android.webkit.MimeTypeMap
import android.provider.Settings
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.util.Log
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.app.Activity
import android.content.ContentValues
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.provider.MediaStore
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.util.ArrayDeque
import java.util.Collections
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import javax.net.SocketFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

/** 相机侧残留 PTP 会话关闭后，重新 OpenSession 前的等待时间。 */
private const val USB_PTP_FRESH_SESSION_DELAY_MS = 700L

/** 建立 USB PTP 会话的最大尝试次数（含首次）。 */
private const val USB_PTP_MAX_OPEN_ATTEMPTS = 3

/** 建立会话因传输错误重试前的基准退避时间，按尝试次数线性递增。 */
private const val USB_PTP_RETRY_DELAY_MS = 250L
private const val EXTRA_OPEN_EXPORTED = "com.zync.app.OPEN_EXPORTED"
private const val NAVIGATION_EVENT_CHANNEL = "com.zync.app/navigation_events"
private const val TRANSFER_COMPLETE_CHANNEL_ID = "zync_transfer_complete"
private const val TRANSFER_COMPLETE_NOTIFICATION_ID = 1002

private val USB_CAMERA_VENDOR_NAMES = mapOf(
    0x04B0 to "Nikon",
    0x04A9 to "Canon",
    0x054C to "Sony",
    0x04CB to "Fujifilm",
    0x04DA to "Panasonic",
    0x07B4 to "Olympus",
    0x1A98 to "Leica",
    0x2756 to "Hasselblad",
)

class MainActivity: FlutterActivity() {
    private data class PendingBleWrite(
        val gatt: BluetoothGatt,
        val completion: CompletableFuture<Boolean>
    )

    private data class BleWriteResult(val accepted: Boolean, val completed: Boolean)

    private val CHANNEL = "com.zync.app/native_camera"
    private val USB_EVENT_CHANNEL = "com.zync.app/usb_events"
    // 媒体 I/O 全局串行，最多一个任务；若并行导出成为瓶颈，可改为按 URI 串行。
    private val mediaExecutor = Executors.newSingleThreadExecutor()
    // USB PTP I/O 全局串行：bulk 传输是阻塞调用，绝不能占用平台主线程（否则连接期间 UI 会直接卡死）。
    private val usbExecutor = Executors.newSingleThreadExecutor()
    private val TAG = "ZyncNative"
    private val REQUEST_PICK_IMAGE = 1001
    private val REQUEST_PICK_FILE = 1003
    private val REQUEST_PICK_MULTI_FILES = 1004
    private val REQUEST_NOTIFICATION_PERMISSION = 1002
    private val ACTION_USB_PERMISSION = "com.zync.app.USB_PERMISSION"
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPickFileResult: MethodChannel.Result? = null
    private var pendingPickMultiFilesResult: MethodChannel.Result? = null
    private val pendingIncomingFilePaths = mutableListOf<String>()
    private var pendingFlutterLaunchAction: String? = null
    private var navigationEventSink: EventChannel.EventSink? = null
    private var methodChannel: MethodChannel? = null
    private var retouchBridge: RetouchBridge? = null
    private var denoiseBridge: DenoiseBridge? = null
    private lateinit var secureStorage: SecureStorageBridge
    private lateinit var cellularHttp: CellularHttpBridge

    private var wifiLock: WifiManager.WifiLock? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var cameraNetworkCallback: ConnectivityManager.NetworkCallback? = null
    private var boundCameraNetwork: Network? = null

    // Bluetooth
    private var bluetoothAdapter: BluetoothAdapter? = null
    @Volatile private var activeGatt: BluetoothGatt? = null
    private val bleExecutor = Executors.newSingleThreadExecutor()
    private val pendingBleWrites = ConcurrentHashMap<UUID, PendingBleWrite>()
    @Volatile private var bleMtu = 23
    @Volatile private var bleServicesReady = false
    private var isScanning = false
    private val scannedDevices = mutableMapOf<String, Map<String, Any>>()
    private var bleStatus = "disconnected"
    private var bleConnectedDeviceName: String? = null

    // USB PTP
    private var usbManager: UsbManager? = null
    private val usbSessions = ConcurrentHashMap<String, UsbPtpSession>()
    private var pendingUsbPermissionResult: MethodChannel.Result? = null
    private var pendingUsbPermissionDeviceName: String? = null
    private var usbPermissionReceiver: BroadcastReceiver? = null
    private var usbEventSink: EventChannel.EventSink? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureFlutterLaunchAction(intent)

        val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        bluetoothAdapter = bm?.adapter
        usbManager = getSystemService(Context.USB_SERVICE) as? UsbManager
        secureStorage = SecureStorageBridge(applicationContext)
        cellularHttp = CellularHttpBridge(applicationContext)
        registerUsbPermissionReceiver()

        // 请求关键运行时权限 (定位/近距离设备，以便系统允许读取 Wi-Fi SSID 与扫描 BLE)
        requestRuntimePermissions()

        // 预注册相机专用网络回调 (允许无外网 Wi-Fi 保持连接)
        requestCameraWifiNetwork()

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, USB_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    usbEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    usbEventSink = null
                }
            }
        )

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NAVIGATION_EVENT_CHANNEL
        ).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    navigationEventSink = events
                    emitPendingLaunchAction()
                }

                override fun onCancel(arguments: Any?) {
                    navigationEventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.zync.app/photo_viewer")
            .setMethodCallHandler { call, result ->
                if (call.method != "setImmersive") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val controller = WindowCompat.getInsetsController(window, window.decorView)
                val bars = WindowInsetsCompat.Type.systemBars()
                if (call.arguments == true) {
                    controller.systemBarsBehavior =
                        WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    controller.hide(bars)
                } else {
                    controller.show(bars)
                    controller.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
                }
                result.success(null)
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "setAppLocale" -> {
                    val code = call.argument<String>("locale") ?: "en"
                    TransferKeepAliveService.currentLocaleCode = code
                    result.success(true)
                }
                // Wi-Fi 强绑定与网络状态
                "bindCameraWifi" -> {
                    val targetHost = call.argument<String>("targetHost")
                    val mode = call.argument<String>("mode")
                    val res = bindProcessToCameraWifi(targetHost, mode)
                    result.success(res)
                }
                "unbindWifi" -> {
                    unbindProcessWifi()
                    result.success(mapOf("success" to true))
                }
                "getWifiInfo" -> {
                    result.success(getWifiDetails())
                }
                "discoverPtpCameras" -> {
                    discoverPtpCameras(call.argument<Int>("timeoutMs") ?: 4000, result)
                }
                "scanLanPtpHosts" -> {
                    val port = call.argument<Int>("port") ?: 15740
                    val timeoutMs = call.argument<Int>("timeoutMs") ?: 420
                    val preferred = call.argument<List<*>>("preferredHosts")
                        ?.mapNotNull { it?.toString()?.trim() }
                        ?.filter { it.isNotEmpty() }
                        ?: emptyList()
                    val staSubMode = call.argument<String>("staSubMode") ?: "router"
                    scanLanPtpHosts(port, timeoutMs, preferred, staSubMode, result)
                }
                "getLocalIpv4" -> {
                    result.success(localIpv4Address())
                }
                "openWifiSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_WIFI_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }


                // 蓝牙 BLE 操作
                "isBluetoothEnabled" -> {
                    result.success(bluetoothAdapter?.isEnabled == true)
                }
                "openBluetoothSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }
                "startBleScan" -> {
                    startBleScan(result)
                }
                "stopBleScan" -> {
                    stopBleScan()
                    result.success(true)
                }
                "getScannedBleDevices" -> {
                    result.success(scannedDevices.values.toList())
                }
                "connectBleDevice" -> {
                    val address = call.argument<String>("address")
                    if (address.isNullOrBlank()) {
                        result.error("INVALID_ARG", "Device address cannot be empty", null)
                    } else {
                        connectBleDevice(address, result)
                    }
                }
                "disconnectBleDevice" -> {
                    disconnectBleDevice()
                    result.success(true)
                }
                "sendBleShutterCommand" -> {
                    val cmd = call.argument<String>("command") ?: "shutter"
                    bleExecutor.execute {
                        val success = sendBleCommand(cmd)
                        runOnUiThread { result.success(mapOf("success" to success)) }
                    }
                }
                "sendBleLocationPayload" -> {
                    val geoBytes = call.argument<ByteArray>("geoPayload")
                    val timeBytes = call.argument<ByteArray>("timePayload")
                    if (geoBytes == null || geoBytes.size != 41) {
                        result.error("INVALID_PAYLOAD", "GEO 载荷必须为 41 字节", null)
                    } else {
                        bleExecutor.execute {
                            val res = sendBleLocationPayload(geoBytes, timeBytes)
                            runOnUiThread { result.success(res) }
                        }
                    }
                }
                "getCurrentLocation" -> {
                    result.success(getCurrentLocationFix())
                }
                "getBleStatus" -> {
                    result.success(mapOf(
                        "status" to if (bleServicesReady) "connected" else bleStatus,
                        "deviceName" to (bleConnectedDeviceName ?: "")
                    ))
                }
                "getDevicePowerInfo" -> {
                    result.success(getDevicePowerInfo())
                }
                "notifyMediaScan" -> {
                    val path = call.argument<String>("path")
                    if (!path.isNullOrBlank()) {
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(path),
                            null
                        ) { p, uri ->
                            Log.d(TAG, "MediaScanner scanned $p -> $uri")
                        }
                    }
                    result.success(true)
                }
                // 传输保活前台服务 (后台/锁屏不被回收)
                "startTransferKeepAlive" -> {
                    startTransferKeepAlive(call.argument<String>("title") ?: "Zync 正在传输")
                    result.success(true)
                }
                "updateTransferKeepAlive" -> {
                    updateTransferKeepAlive(
                        call.argument<Int>("completed") ?: 0,
                        call.argument<Int>("total") ?: 0,
                        call.argument<Boolean>("paused") ?: false,
                        call.argument<String>("title"),
                    )
                    result.success(true)
                }
                "stopTransferKeepAlive" -> {
                    stopTransferKeepAlive()
                    result.success(true)
                }
                "notifyTransferComplete" -> {
                    showTransferCompleteNotification(
                        call.argument<String>("title") ?: getString(R.string.transfer_default_title),
                        call.argument<String>("message") ?: getString(R.string.transfer_finished)
                    )
                    result.success(true)
                }
                "consumeLaunchAction" -> {
                    val action = pendingFlutterLaunchAction
                    pendingFlutterLaunchAction = null
                    result.success(action)
                }
                "requestNotificationPermission" -> {
                    requestNotificationPermission()
                    result.success(true)
                }
                "openBackgroundPermissionSettings" ->
                    result.success(openBackgroundPermissionSettings(call.argument<String>("setting")))
                "writeTextFile" -> {
                    val text = call.argument<String>("text").orEmpty()
                    val suggested = call.argument<String>("fileName")?.takeIf { it.isNotBlank() }
                        ?: "zync_export.txt"
                    try {
                        val dir = File(getExternalFilesDir(null) ?: cacheDir, "exports")
                        if (!dir.exists()) dir.mkdirs()
                        val safe = suggested.replace(Regex("[^A-Za-z0-9._-]"), "_")
                        val target = File(dir, safe)
                        target.writeText(text)
                        result.success(target.absolutePath)
                    } catch (e: Exception) {
                        result.error("WRITE_TEXT_ERROR", e.localizedMessage, null)
                    }
                }
                "setKeepScreenOn" -> {
                    // 取景期间阻止屏幕休眠；与前台服务的 CPU 唤醒锁是两回事。
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "pickFile" -> {
                    pendingPickFileResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf(
                                    "application/octet-stream",
                                    "font/ttf",
                                    "font/otf",
                                    "application/x-font-ttf",
                                    "application/x-font-otf",
                                    "application/font-sfnt",
                                    "text/plain",
                                    "image/png",
                                    "image/jpeg",
                                    "video/*",
                                ),
                            )
                        }
                        startActivityForResult(intent, REQUEST_PICK_FILE)
                    } catch (e: Exception) {
                        pendingPickFileResult = null
                        result.error("PICK_FILE_ERROR", e.localizedMessage, null)
                    }
                }
                "pickMultipleFiles" -> {
                    pendingPickMultiFilesResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                        }
                        startActivityForResult(intent, REQUEST_PICK_MULTI_FILES)
                    } catch (e: Exception) {
                        pendingPickMultiFilesResult = null
                        result.error("PICK_MULTI_FILE_ERROR", e.localizedMessage, null)
                    }
                }
                "shareFile" -> {
                    val filePath = call.argument<String>("filePath")
                    val title = call.argument<String>("title") ?: "Share"
                    if (filePath.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        try {
                            val file = File(filePath)
                            if (!file.exists()) {
                                result.success(false)
                            } else {
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "$packageName.fileprovider",
                                    file
                                )
                                val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = MimeTypeMap.getSingleton()
                                        .getMimeTypeFromExtension(file.extension.lowercase())
                                        ?: "application/octet-stream"
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(Intent.createChooser(shareIntent, title))
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "consumeIncomingFiles" -> {
                    captureIntentFiles(intent)
                    val out = ArrayList(pendingIncomingFilePaths)
                    pendingIncomingFilePaths.clear()
                    result.success(out)
                }
                "pickImage" -> {
                    if (pendingPickResult != null) {
                        result.error("ALREADY_ACTIVE", "Pick operation in progress", null)
                    } else {
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
                        intent.type = "image/*"
                        try {
                            startActivityForResult(intent, REQUEST_PICK_IMAGE)
                        } catch (e: Exception) {
                            val fallback = Intent(Intent.ACTION_GET_CONTENT)
                            fallback.type = "image/*"
                            startActivityForResult(fallback, REQUEST_PICK_IMAGE)
                        }
                    }
                }
                "saveImageToGallery" -> {
                    val srcPath = call.argument<String>("srcPath")
                    if (srcPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path is empty", null)
                    } else {
                        val file = File(srcPath)
                        if (!file.exists()) {
                            result.error("NOT_FOUND", "File does not exist", null)
                        } else {
                            mediaTask(result) { saveImageToPublicPictures(file) ?: throw java.io.IOException("MediaStore 保存失败") }
                        }
                    }
                }
                "listSavedMedia" -> mediaTask(result) { listSavedMedia() }
                "savedMetadataBlock" -> mediaTask(result) {
                    val uri = Uri.parse(requireNotNull(call.argument<String>("uri")))
                    val offset = requireNotNull(call.argument<Number>("offset")).toLong()
                    val length = requireNotNull(call.argument<Int>("length"))
                    require(uri.scheme == "content" && uri.authority == "media")
                    require(offset >= 0 && length in 1..4096)
                    contentResolver.openFileDescriptor(uri, "r")?.let { descriptor ->
                        android.os.ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { stream ->
                            stream.channel.position(offset)
                            ByteArray(length).also { java.io.DataInputStream(stream).readFully(it) }
                        }
                    }
                }
                "savedThumbnail" -> mediaTask(result) {
                    if (Build.VERSION.SDK_INT < 29) return@mediaTask null
                    val uri = Uri.parse(requireNotNull(call.argument<String>("uri")))
                    require(uri.scheme == "content" && uri.authority == "media")
                    val bitmap = contentResolver.loadThumbnail(uri, android.util.Size(480, 480), null)
                    try {
                        val out = java.io.ByteArrayOutputStream()
                        if (bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)) out.toByteArray() else null
                    } finally {
                        bitmap.recycle()
                    }
                }
                "materializeMedia" -> {
                    val uri = call.argument<String>("uri")
                    mediaTask(result) { materializeMedia(uri ?: "") }
                }
                "findMediaUris" -> {
                    val fileNames = call.argument<List<*>>("fileNames")?.filterIsInstance<String>() ?: emptyList()
                    result.success(findMediaUrisByNames(fileNames))
                }
                "overwriteMedia" -> {
                    val mediaUri = call.argument<String>("mediaUri")
                    val srcPath = call.argument<String>("srcPath")
                    if (mediaUri.isNullOrBlank() || srcPath.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        mediaTask(result) { overwriteMediaEntry(mediaUri, srcPath) }
                    }
                }
                "deleteMedia" -> {
                    val target = call.argument<String>("target")
                    if (target.isNullOrBlank()) {
                        result.error("INVALID_TARGET", "Target is empty", null)
                    } else {
                        result.success(deleteMediaTarget(target))
                    }
                }
                "photoSize", "photoRegion" -> mediaTask(result) { PhotoRegions.read(call) }
                "renderPhotoStack" -> mediaTask(result) {
                    val manager = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
                    PhotoSequenceStack.render(call, manager.memoryClass)
                }
                "cancelPhotoStack" -> {
                    call.argument<String>("job")?.let(PhotoSequenceStack::cancel)
                    result.success(null)
                }
                "photoStackProgress" ->
                    result.success(call.argument<String>("job")?.let(PhotoSequenceStack::progress))
                "photoMemory" -> result.success((getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager).memoryClass)
                "availableSpace" -> mediaTask(result) { (getExternalFilesDir(null) ?: filesDir).usableSpace }
                "savedLength" -> mediaTask(result) {
                    val target = requireNotNull(call.argument<String>("target"))
                    if (target.startsWith("content://")) {
                        contentResolver.openFileDescriptor(Uri.parse(target), "r")?.use { it.statSize }
                    } else File(target).length()
                }
                "saveMediaToGallery" -> {
                    val srcPath = call.argument<String>("srcPath")
                    val fileName = call.argument<String>("fileName")
                    val subDir = call.argument<String>("subDir")
                    if (srcPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path is empty", null)
                    } else {
                        val file = File(srcPath)
                        if (!file.exists()) {
                            result.error("NOT_FOUND", "File does not exist", null)
                        } else {
                            mediaTask(result) {
                            saveMediaToPublic(file, fileName ?: file.name, subDir)
                                ?: throw java.io.IOException("MediaStore 保存失败")
                        }
                        }
                    }
                }
                "getVideoThumbnail" -> {
                    val path = call.argument<String>("path")
                    val width = call.argument<Int>("width") ?: 360
                    val height = call.argument<Int>("height") ?: 360
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path is empty", null)
                    } else {
                        mediaTask(result) { extractVideoThumbnail(path, width, height) }
                    }
                }
                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path is empty", null)
                    } else {
                        try {
                            val file = File(filePath)
                            if (!file.exists()) {
                                result.error("NOT_FOUND", "File does not exist", null)
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                result.success(openBackgroundPermissionSettings("install"))
                            } else {
                                val apkUri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                    FileProvider.getUriForFile(
                                        this,
                                        "${applicationContext.packageName}.fileprovider",
                                        file
                                    )
                                } else {
                                    Uri.fromFile(file)
                                }

                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(apkUri, "application/vnd.android.package-archive")
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(intent)
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            Log.e(TAG, "Failed to start APK installation", e)
                            result.error("INSTALL_ERROR", e.localizedMessage, null)
                        }
                    }
                }
                "openUrlInBrowser" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("INVALID_URL", "URL is empty", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("BROWSER_ERROR", e.localizedMessage, null)
                        }
                    }
                }
                // USB PTP over OTG
                "listUsbDevices" -> result.success(listUsbDevices())
                // 诊断用：不做任何过滤，把系统枚举到的所有 USB 设备原样返回。
                // 「连不上相机」时先看这里是不是空的，就能区分是系统没枚举到，
                // 还是枚举到了但我们没通过能力判定。
                "listUsbDiagnostics" -> result.success(usbDiagnostics())
                "requestUsbPermission" -> {
                    val deviceName = call.argument<String>("deviceName")
                    if (deviceName.isNullOrBlank()) {
                        result.error("INVALID_ARG", "deviceName 不能为空", null)
                    } else {
                        requestUsbPermission(deviceName, result)
                    }
                }
                "usbOpenSession" -> {
                    val deviceName = call.argument<String>("deviceName")
                    usbAsync(result, "USB_OPEN_FAILED") { openUsbSession(deviceName) }
                }
                "usbCloseSession" -> {
                    val deviceId = call.argument<String>("deviceId") ?: pendingUsbPermissionDeviceName
                    usbAsync(result, "USB_CLOSE_FAILED") {
                        closeUsbSession(deviceId)
                        true
                    }
                }
                "usbQueryDeviceInfo" -> {
                    val deviceId = call.argument<String>("deviceId")
                    usbAsync(result, "USB_QUERY_FAILED", deviceId) { queryUsbDeviceInfo(requireUsbSession(deviceId)) }
                }
                "usbExecuteOperation" -> {
                    val deviceId = call.argument<String>("deviceId")
                    val opCode = call.argument<Int>("opCode") ?: 0
                    val params = intArrayOf(*(call.argument<List<Int>>("params")?.toIntArray() ?: IntArray(0)))
                    usbAsync(result, "USB_OPERATION_FAILED", deviceId) {
                        requireUsbSession(deviceId).executeOperation(opCode, params)
                        true
                    }
                }
                "usbExecuteDataIn" -> {
                    val deviceId = call.argument<String>("deviceId")
                    val opCode = call.argument<Int>("opCode") ?: 0
                    val params = intArrayOf(*(call.argument<List<Int>>("params")?.toIntArray() ?: IntArray(0)))
                    usbAsync(result, "USB_DATA_IN_FAILED", deviceId) {
                        requireUsbSession(deviceId).executeDataIn(opCode, params)
                    }
                }
                "usbExecuteDataOut" -> {
                    val deviceId = call.argument<String>("deviceId")
                    val opCode = call.argument<Int>("opCode") ?: 0
                    val params = intArrayOf(*(call.argument<List<Int>>("params")?.toIntArray() ?: IntArray(0)))
                    val data = call.argument<ByteArray>("data")
                    if (data == null) {
                        result.error("INVALID_ARG", "data 不能为空", null)
                    } else {
                        usbAsync(result, "USB_DATA_OUT_FAILED", deviceId) {
                            requireUsbSession(deviceId).executeDataOut(opCode, data, params)
                            true
                        }
                    }
                }
                // 安全密钥存储 (Android Keystore AES-256-GCM) 与 AP 蜂窝网络旁路请求
                "secureWriteSecret" -> {
                    val key = call.argument<String>("key")
                    val value = call.argument<String>("value")
                    if (key.isNullOrBlank() || value == null) {
                        result.error("INVALID_ARG", "key/value 不能为空", null)
                    } else {
                        try {
                            secureStorage.write(key, value)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SECURE_WRITE_FAILED", e.localizedMessage, null)
                        }
                    }
                }
                "secureReadSecret" -> {
                    val key = call.argument<String>("key")
                    if (key.isNullOrBlank()) {
                        result.success(null)
                    } else {
                        result.success(secureStorage.read(key))
                    }
                }
                "secureDeleteSecret" -> {
                    val key = call.argument<String>("key")
                    if (!key.isNullOrBlank()) {
                        secureStorage.delete(key)
                    }
                    result.success(true)
                }
                "httpRequestOverCellular" -> {
                    val method = call.argument<String>("method") ?: "POST"
                    val url = call.argument<String>("url") ?: ""
                    val rawHeaders = call.argument<Map<*, *>>("headers") ?: emptyMap<Any, Any>()
                    val headers = rawHeaders.entries
                        .mapNotNull { (k, v) -> if (k != null && v != null) "$k" to "$v" else null }
                        .toMap()
                    val body = call.argument<String>("body")
                    val timeoutMs = call.argument<Int>("timeoutMs") ?: 45000
                    if (url.isBlank()) {
                        result.error("INVALID_URL", "URL 不能为空", null)
                    } else {
                        cellularHttp.execute(method, url, headers, body, timeoutMs) { map ->
                            runOnUiThread { result.success(map) }
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        // 专业照片/视频原生桥：RAW 解码、精修与 Media3 视频导出。
        RawProcessorBridge(flutterEngine.dartExecutor.binaryMessenger)
        SpektrafilmBridge(flutterEngine.dartExecutor.binaryMessenger)
        retouchBridge = RetouchBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        denoiseBridge = DenoiseBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        VideoEditorBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }
    // ==================== USB PTP over OTG ====================

    private fun findUsbDeviceByName(deviceName: String): UsbDevice? =
        usbManager?.deviceList?.values?.firstOrNull { it.deviceName == deviceName }

    /** 枚举可连接或可切换到 PTP 的 USB 相机。 */
    private fun listUsbDevices(): List<Map<String, Any>> {
        val mgr = usbManager ?: return emptyList()
        return mgr.deviceList.values
            .filter { isSupportedCameraDevice(it) }
            .map { device ->
                val productName = try { device.productName } catch (_: Exception) { null }
                val vendorName = USB_CAMERA_VENDOR_NAMES[device.vendorId]
                val ptpReady = hasPtpInterface(device)
                val storageOnly = !ptpReady && hasStorageInterface(device)
                mapOf(
                    "deviceName" to device.deviceName,
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "name" to (productName ?: vendorName ?: "USB Camera"),
                    "hasPermission" to mgr.hasPermission(device),
                    "isNikon" to (device.vendorId == 0x04B0),
                    "isCamera" to true,
                    "vendorName" to (vendorName ?: "PTP Camera"),
                    "ptpReady" to ptpReady,
                    "storageOnly" to storageOnly,
                )
            }
    }

    private fun usbDiagnostics(): List<Map<String, Any>> {
        val mgr = usbManager ?: return emptyList()
        return try {
            mgr.deviceList.values.map { device ->
                mapOf(
                    "deviceName" to device.deviceName,
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "deviceClass" to device.deviceClass,
                    "interfaceCount" to device.interfaceCount,
                    "productName" to (runCatching { device.productName }.getOrNull() ?: ""),
                    "manufacturerName" to (runCatching { device.manufacturerName }.getOrNull() ?: ""),
                    "hasPtp" to hasPtpInterface(device),
                    "hasStorage" to hasStorageInterface(device),
                    "hasPermission" to mgr.hasPermission(device),
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun hasPtpInterface(device: UsbDevice): Boolean =
        (0 until device.interfaceCount).any { index ->
            val iface = device.getInterface(index)
            if (iface.interfaceClass != UsbConstants.USB_CLASS_STILL_IMAGE) return@any false
            var hasIn = false
            var hasOut = false
            for (epIndex in 0 until iface.endpointCount) {
                val ep = iface.getEndpoint(epIndex)
                if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                    if (ep.direction == UsbConstants.USB_DIR_IN) hasIn = true
                    if (ep.direction == UsbConstants.USB_DIR_OUT) hasOut = true
                }
            }
            hasIn && hasOut
        }

    private fun hasStorageInterface(device: UsbDevice): Boolean =
        (0 until device.interfaceCount).any { index ->
            device.getInterface(index).interfaceClass == UsbConstants.USB_CLASS_MASS_STORAGE
        }

    private fun isSupportedCameraDevice(device: UsbDevice): Boolean {
        if (USB_CAMERA_VENDOR_NAMES.containsKey(device.vendorId)) return true
        return (0 until device.interfaceCount).any { index ->
            device.getInterface(index).interfaceClass == UsbConstants.USB_CLASS_STILL_IMAGE
        }
    }

    private fun registerUsbPermissionReceiver() {
        if (usbPermissionReceiver != null) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                when (intent.action) {
                    ACTION_USB_PERMISSION -> {
                        val res = pendingUsbPermissionResult
                        val deviceName = pendingUsbPermissionDeviceName
                        pendingUsbPermissionResult = null
                        pendingUsbPermissionDeviceName = null
                        val fromIntent =
                            intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                        // 部分 ROM 不回填 EXTRA_PERMISSION_GRANTED，以实际权限为准再判定。
                        val granted = fromIntent || deviceName?.let { name ->
                            findUsbDeviceByName(name)?.let { usbManager?.hasPermission(it) }
                        } == true
                        res?.success(granted)
                    }
                    UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                        @Suppress("DEPRECATION")
                        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                        } else {
                            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE) as? UsbDevice
                        }
                        if (device != null) closeUsbSessionForDevice(device)
                    }
                }
            }
        }
        usbPermissionReceiver = receiver
        val filter = IntentFilter(ACTION_USB_PERMISSION).apply {
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(receiver, filter)
        }
    }

    private fun emitUsbEvent(deviceName: String, bytes: ByteArray) {
        val payload = bytes.copyOf()
        Handler(Looper.getMainLooper()).post {
            usbEventSink?.success(mapOf("deviceName" to deviceName, "data" to payload))
        }
    }

    private fun closeUsbSessionForDevice(device: UsbDevice) {
        val suffix = ":${device.deviceName}"
        val ids = usbSessions.keys.filter { it.endsWith(suffix) }
        if (ids.isEmpty()) return
        for (id in ids) {
            try {
                usbSessions.remove(id)?.close()
            } catch (_: Exception) {}
        }
        // 通知 Dart 层这是「被动掉线」而非用户主动断开，供自动重连状态机接入。
        Handler(Looper.getMainLooper()).post {
            usbEventSink?.success(
                mapOf("deviceName" to device.deviceName, "detached" to true)
            )
        }
    }

    private fun requestUsbPermission(deviceName: String, result: MethodChannel.Result) {        val mgr = usbManager
        if (mgr == null) {
            result.error("USB_UNAVAILABLE", "UsbManager 不可用", null)
            return
        }
        val device = findUsbDeviceByName(deviceName)
        if (device == null) {
            result.error("USB_NOT_FOUND", "未找到设备: $deviceName", null)
            return
        }
        if (mgr.hasPermission(device)) {
            result.success(true)
            return
        }
        registerUsbPermissionReceiver()
        pendingUsbPermissionDeviceName = deviceName
        pendingUsbPermissionResult = result
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pi = PendingIntent.getBroadcast(
            this, 0, Intent(ACTION_USB_PERMISSION).setPackage(packageName), flags
        )
        mgr.requestPermission(device, pi)
    }

    /**
     * 把 USB PTP 操作丢到后台线程执行：bulk 读写是阻塞调用（单次超时最长 15s），
     * 在主线程执行会直接卡死 UI，甚至触发 ANR。
     */
    private fun <T> usbAsync(
        result: MethodChannel.Result,
        errorCode: String,
        recoverDeviceId: String? = null,
        block: () -> T,
    ) {
        usbExecutor.execute {
            val outcome = runCatching { block() }
            runOnUiThread {
                outcome
                    .onSuccess { value -> result.success(value) }
                    .onFailure { e ->
                        Log.e(TAG, "$errorCode: ${e.message}", e)
                        // 传输层错误（IO）时清除端点 halt 并丢弃会话，下次调用重建。
                        if (recoverDeviceId != null && e is IOException) {
                            runCatching { usbExecutor.execute { recoverUsbSession(recoverDeviceId) } }
                        }
                        result.error(errorCode, e.message ?: errorCode, null)
                    }
            }
        }
    }

    /** 传输层出错后的恢复：清 bulk IN/OUT 的 halt 并丢弃会话，等待下次重建。 */
    private fun recoverUsbSession(deviceId: String) {
        val session = usbSessions.remove(deviceId) ?: return
        Log.w(TAG, "[USB] 传输层错误，重建会话 id=$deviceId")
        runCatching { session.recoverAfterTransportFailure() }
        runCatching { session.close() }
    }

    /** 选中的 PTP 接口与端点。 */
    private class UsbPtpInterface(
        val iface: UsbInterface,
        val epIn: UsbEndpoint,
        val epOut: UsbEndpoint,
        val epEvent: UsbEndpoint?,
    )

    /**
     * 选择承载 PTP 的接口：优先「静态图像类 class 6 / subclass 1 / protocol 1」，
     * 其次 class 6、厂商自定义类，最后兜底任意含 Bulk IN + Bulk OUT 的接口。
     * 同时把每个接口/端点写进日志，方便现场判断相机是否真的处于 PTP 模式。
     */
    private fun selectBulkInterface(device: UsbDevice): UsbPtpInterface? {
        val candidates = (0 until device.interfaceCount).map { device.getInterface(it) }
        for (iface in candidates) {
            Log.d(
                TAG,
                "[USB] iface id=${iface.id} alt=${iface.alternateSetting} class=${iface.interfaceClass} " +
                    "subclass=${iface.interfaceSubclass} protocol=${iface.interfaceProtocol} " +
                    "endpoints=${iface.endpointCount}"
            )
        }
        val ranked = candidates.sortedByDescending { iface ->
            when {
                iface.interfaceClass == 6 && iface.interfaceSubclass == 1 && iface.interfaceProtocol == 1 -> 2
                iface.interfaceClass == 6 -> 1
                else -> 0
            }
        }
        for (iface in ranked) {
            var epIn: UsbEndpoint? = null
            var epOut: UsbEndpoint? = null
            var epEvent: UsbEndpoint? = null
            for (i in 0 until iface.endpointCount) {
                val ep = iface.getEndpoint(i)
                if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                    if (ep.direction == UsbConstants.USB_DIR_IN && epIn == null) epIn = ep
                    if (ep.direction == UsbConstants.USB_DIR_OUT && epOut == null) epOut = ep
                } else if (ep.type == UsbConstants.USB_ENDPOINT_XFER_INT &&
                    ep.direction == UsbConstants.USB_DIR_IN && epEvent == null
                ) {
                    epEvent = ep
                }
            }
            if (epIn != null && epOut != null) {
                if (iface.interfaceClass != 6) {
                    Log.w(TAG, "[USB] 未找到静态图像类接口，回退使用 class=${iface.interfaceClass} 的 Bulk 接口")
                }
                return UsbPtpInterface(iface, epIn, epOut, epEvent)
            }
        }
        return null
    }

    /** 设备描述符摘要（接口/端点），失败时随错误信息一起回传，便于远程定位。 */
    private fun describeUsbDevice(device: UsbDevice): String {
        val ifaces = (0 until device.interfaceCount).joinToString(" ") { index ->
            val iface = device.getInterface(index)
            val eps = (0 until iface.endpointCount).joinToString(",") { i ->
                val ep = iface.getEndpoint(i)
                "0x${Integer.toHexString(ep.address)}/type${ep.type}"
            }
            "if${iface.id}alt${iface.alternateSetting}:c${iface.interfaceClass}/s${iface.interfaceSubclass}" +
                "/p${iface.interfaceProtocol}[$eps]"
        }
        return "vid=0x${Integer.toHexString(device.vendorId)} pid=0x${Integer.toHexString(device.productId)} " +
            "ifaces=${device.interfaceCount} $ifaces"
    }

    /**
     * 打开 USB PTP 会话：选择 Bulk 接口 -> claim -> OpenSession。
     * 失败时把现场信息（接口拓扑 + 步骤轨迹）一起带回 Flutter，便于定位问题。
     */
    private fun openUsbSession(deviceName: String?): String {
        if (deviceName.isNullOrBlank()) throw IllegalArgumentException("deviceName 不能为空")
        // 命中缓存时先确认会话仍然可用，避免返回半死会话。
        usbSessions.entries.firstOrNull { it.key.endsWith(":$deviceName") }?.let { (id, session) ->
            if (session.isAlive) return id
            usbSessions.remove(id)
            runCatching { session.close() }
        }
        val mgr = usbManager ?: throw IllegalStateException("UsbManager 不可用")
        val device = findUsbDeviceByName(deviceName) ?: throw IllegalStateException("未找到设备: $deviceName")
        if (!mgr.hasPermission(device)) throw IllegalStateException("缺少 USB 权限，请先授权")
        val selected = selectBulkInterface(device)
        if (selected == null) {
            val modeHint = if (hasStorageInterface(device)) {
                "相机当前处于大容量存储模式，请在相机菜单切换为 PTP"
            } else {
                "未找到可用的 PTP Bulk IN/OUT 端点"
            }
            throw IllegalStateException("$modeHint：${describeUsbDevice(device)}")
        }

        val trace = mutableListOf<String>()
        var lastError: Exception? = null
        // 相机冷启动时首次 OpenSession/事件清空可能超时，或残留会话需要先关闭；
        // 这里对传输类错误做有限次整会话重试（每次重新 openDevice + claim + OpenSession）。
        for (attempt in 1..USB_PTP_MAX_OPEN_ATTEMPTS) {
            var session: UsbPtpSession? = null
            try {
                val connection: UsbDeviceConnection = mgr.openDevice(device)
                    ?: throw IllegalStateException("openDevice 失败")
                val created = UsbPtpSession(
                    device = device,
                    connection = connection,
                    iface = selected.iface,
                    epIn = selected.epIn,
                    epOut = selected.epOut,
                    epEvent = selected.epEvent,
                    onEvent = { bytes -> emitUsbEvent(device.deviceName, bytes) },
                    onLog = { message ->
                        trace.add(message)
                        Log.d(TAG, "[USB] $message")
                    },
                )
                session = created
                created.open()
                if (created.openFreshSession()) {
                    val id = created.deviceId
                    usbSessions[id] = created
                    Log.d(TAG, "[USB] PTP 会话已建立 id=$id attempt=$attempt")
                    return id
                }
                Log.d(TAG, "[USB] 相机侧残留 PTP 会话已清理，attempt=$attempt")
                created.close()
                session = null
                if (attempt < USB_PTP_MAX_OPEN_ATTEMPTS) {
                    Thread.sleep(USB_PTP_FRESH_SESSION_DELAY_MS)
                }
            } catch (e: Exception) {
                lastError = e
                runCatching { session?.close() }
                Log.d(TAG, "[USB] 建立会话失败 attempt=$attempt: ${e.message}")
                if (attempt < USB_PTP_MAX_OPEN_ATTEMPTS) {
                    Thread.sleep(USB_PTP_RETRY_DELAY_MS * attempt)
                }
            }
        }
        val detail = if (trace.isEmpty()) "" else "；步骤: ${trace.joinToString(" | ")}"
        throw IllegalStateException(
            "USB PTP 会话建立失败（已重试 $USB_PTP_MAX_OPEN_ATTEMPTS 次）：" +
                "${lastError?.message ?: "unknown"}$detail；${describeUsbDevice(device)}",
            lastError
        )
    }

    private fun requireUsbSession(deviceId: String?): UsbPtpSession {
        val id = deviceId ?: usbSessions.keys.firstOrNull()
            ?: throw IllegalStateException("USB 会话未建立")
        return usbSessions[id] ?: throw IllegalStateException("USB 会话不存在: $id")
    }

    private fun closeUsbSession(deviceId: String?) {
        val ids = if (deviceId != null && usbSessions.containsKey(deviceId)) {
            listOf(deviceId)
        } else {
            usbSessions.keys.toList()
        }
        for (id in ids) {
            try {
                usbSessions.remove(id)?.close()
            } catch (_: Exception) {}
        }
    }

    private fun queryUsbDeviceInfo(session: UsbPtpSession): Map<String, Any> {
        val raw = session.executeDataIn(0x1001) // GetDeviceInfo
        return mapOf("raw" to raw)
    }

    private fun getDevicePowerInfo(): Map<String, Any> {
        var level = 100
        var isCharging = false
        var isPowerSaveMode = false

        try {
            val bm = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP && bm != null) {
                level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            } else {
                val ifilter = android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED)
                val batteryStatus = registerReceiver(null, ifilter)
                val rawLevel = batteryStatus?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val scale = batteryStatus?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                if (rawLevel >= 0 && scale > 0) {
                    level = (rawLevel * 100 / scale.toFloat()).toInt()
                }
            }

            val ifilter = android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED)
            val batteryStatus = registerReceiver(null, ifilter)
            val status = batteryStatus?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
            isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL

            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP && pm != null) {
                isPowerSaveMode = pm.isPowerSaveMode
            }
        } catch (e: Exception) {
            Log.e(TAG, "getDevicePowerInfo error: $e")
        }

        return mapOf(
            "level" to level,
            "isCharging" to isCharging,
            "isPowerSaveMode" to isPowerSaveMode
        )
    }


    private fun requestRuntimePermissions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val list = mutableListOf<String>()
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                list.add(Manifest.permission.ACCESS_FINE_LOCATION)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                if (checkSelfPermission(Manifest.permission.NEARBY_WIFI_DEVICES) != PackageManager.PERMISSION_GRANTED) {
                    list.add(Manifest.permission.NEARBY_WIFI_DEVICES)
                }
            }

            if (list.isNotEmpty()) {
                requestPermissions(list.toTypedArray(), 1001)
            }
        }
    }

    /**
     * 注册无外网相机 Wi-Fi 网络请求，防止蜂窝数据把无网 Wi-Fi 顶掉。
     */
    private fun requestCameraWifiNetwork() {
        if (cameraNetworkCallback != null) return
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .build()

            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    Log.d(TAG, "[network-bind] requestNetwork onAvailable: $network")
                }

                override fun onLost(network: Network) {
                    Log.d(TAG, "[network-bind] requestNetwork onLost: $network")
                    if (boundCameraNetwork == network) {
                        boundCameraNetwork = null
                    }
                }
            }
            cameraNetworkCallback = callback
            try {
                cm.requestNetwork(request, callback)
            } catch (e: Exception) {
                Log.e(TAG, "requestNetwork exception: $e")
            }
        }
    }

    /**
     * 将当前 App 进程网络强行绑定到相机 Wi-Fi 接口，或为手机个人热点释放错误绑定。
     *
     * - 相机热点 (`mode == "hotspot"`) 或同一路由器 STA (`mode == "sta_router"`)：
     *   优先寻找包含 [targetHost] 子网的 `TRANSPORT_WIFI` 网络并绑定；
     * - 手机个人热点 STA (`mode == "sta_hotspot"`) 或 [targetHost] 落在手机自身热点网口 (`ap*`/`swlan*`)：
     *   热点接口不在 `ConnectivityManager.allNetworks` 的 `TRANSPORT_WIFI` 客户端列表里，
     *   必须 `bindProcessToNetwork(null)` 走系统本地直连路由，绝不能误绑到另一个客户端 Wi-Fi。
     */
    private fun bindProcessToCameraWifi(targetHost: String?, mode: String? = null): Map<String, Any> {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val isHotspotTarget = mode == "sta_hotspot" ||
            (!targetHost.isNullOrBlank() && isHostOnLocalHotspotInterface(targetHost) && findWifiNetwork(cm, targetHost, strictMatch = true) == null)

        var bound = false
        var selectedNetwork: Network? = null
        if (isHotspotTarget) {
            cm.bindProcessToNetwork(null)
            boundCameraNetwork = null
        } else {
            requestCameraWifiNetwork()
            val strict = mode == "sta_router" && !targetHost.isNullOrBlank()
            val wifiNetwork = findWifiNetwork(cm, targetHost, strictMatch = strict)
            if (wifiNetwork != null) {
                bound = cm.bindProcessToNetwork(wifiNetwork)
                if (bound) {
                    boundCameraNetwork = wifiNetwork
                    selectedNetwork = wifiNetwork
                }
            } else {
                cm.bindProcessToNetwork(null)
                boundCameraNetwork = null
            }
        }
        Log.d(
            TAG,
            "[network-bind] mode=${mode ?: "auto"} hotspotTarget=$isHotspotTarget " +
                "bindProcessToNetwork=$bound target=$targetHost network=$selectedNetwork"
        )
        acquireLocks()
        val res = getWifiDetails().toMutableMap()
        res["bound"] = bound
        return res
    }
    private fun unbindProcessWifi() {
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cameraNetworkCallback?.let {
                try {
                    cm.unregisterNetworkCallback(it)
                } catch (_: Exception) {}
            }
            cameraNetworkCallback = null
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                cm.bindProcessToNetwork(null)
            }
            boundCameraNetwork = null
            wifiLock?.let {
                if (it.isHeld) it.release()
            }
            wakeLock?.let {
                if (it.isHeld) it.release()
            }
        } catch (e: Exception) {
            Log.e(TAG, "unbindProcessWifi error: $e")
        }
    }

    private fun acquireLocks() {
        try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            if (wifiLock == null) {
                @Suppress("DEPRECATION")
                wifiLock = wm.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "Zync:WifiLock")
                wifiLock?.setReferenceCounted(false)
            }
            wifiLock?.acquire()

            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Zync:WakeLock")
                wakeLock?.setReferenceCounted(false)
            }
            wakeLock?.acquire(3600 * 1000L) // 最长保活 1 小时
        } catch (e: Exception) {
            Log.e(TAG, "acquireLocks error: $e")
        }
    }

    private fun getWifiDetails(): Map<String, Any> {
        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

        var isConnected = false
        var ssid = "<unknown>"
        var gatewayIp = "192.168.1.1" // 默认优先匹配用户相机 192.168.1.1 网关
        var localIp = "192.168.1.2"

        try {
            @Suppress("DEPRECATION")
            val wifiInfo = wm.connectionInfo
            if (wifiInfo != null) {
                val currentSsid = wifiInfo.ssid
                if (!currentSsid.isNullOrBlank() && currentSsid != "<unknown ssid>" && currentSsid != "0x") {
                    ssid = currentSsid.replace("\"", "")
                    isConnected = true
                }
                val ipInt = wifiInfo.ipAddress
                if (ipInt != 0) {
                    localIp = formatIpAddress(ipInt)
                    isConnected = true
                }
            }

            @Suppress("DEPRECATION")
            val dhcp = wm.dhcpInfo
            if (dhcp != null && dhcp.gateway != 0) {
                gatewayIp = formatIpAddress(dhcp.gateway)
                isConnected = true
            }

            // Android 10+ 从 LinkProperties 读取路由网关
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                for (net in cm.allNetworks) {
                    val caps = cm.getNetworkCapabilities(net)
                    if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                        isConnected = true
                        val linkProps = cm.getLinkProperties(net)
                        if (linkProps != null) {
                            for (route in linkProps.routes) {
                                if (route.isDefaultRoute && route.gateway != null) {
                                    val gw = route.gateway?.hostAddress
                                    if (!gw.isNullOrBlank() && gw != "0.0.0.0") {
                                        gatewayIp = gw
                                    }
                                }
                            }
                        }
                        break
                    }
                }
            }

            // 如果 SSID 由于系统隐私权限返回 <unknown>，但已检测到相机网卡，友好显示机型网段
            if (ssid == "<unknown>" && isConnected) {
                ssid = "相机 Wi-Fi (${gatewayIp.substringBeforeLast(".")}.x)"
            }
        } catch (e: Exception) {
            Log.e(TAG, "getWifiDetails error: $e")
        }

        return mapOf(
            "connected" to isConnected,
            "ssid" to ssid,
            "gateway" to gatewayIp,
            "ip" to localIp
        )
    }

    private fun formatIpAddress(ip: Int): String {
        return String.format(
            "%d.%d.%d.%d",
            ip and 0xff,
            (ip shr 8) and 0xff,
            (ip shr 16) and 0xff,
            (ip shr 24) and 0xff
        )
    }

    /**
     * 手机当前可用的局域网 IPv4，优先 Wi-Fi / 热点接口。
     *
     * 手机自己开热点时 WifiManager 往往拿不到 AP 侧地址，这里直接枚举网卡，
     * 供「自动查找」推导 /24 网段做端口扫描。
     */
    private fun localIpv4Address(): String {
        try {
            val interfaces = Collections.list(NetworkInterface.getNetworkInterfaces())
                .sortedByDescending { nif ->
                    val name = nif.name.lowercase()
                    when {
                        name.startsWith("wlan") -> 4
                        name.startsWith("ap") || name.startsWith("swlan") -> 3
                        name.startsWith("rndis") -> 2
                        name.startsWith("eth") -> 1
                        else -> 0
                    }
                }
            for (nif in interfaces) {
                if (!nif.isUp || nif.isLoopback) continue
                for (address in Collections.list(nif.inetAddresses)) {
                    if (address !is Inet4Address || address.isLoopbackAddress) continue
                    val ip = address.hostAddress ?: continue
                    if (ip.startsWith("192.168.") ||
                        ip.startsWith("10.") ||
                        ip.startsWith("172.")
                    ) {
                        return ip
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "localIpv4Address error: $e")
        }
        return ""
    }

    /**
     * 扫描局域网里的 PTP/IP 相机。
     *
     * 尼康 Z 在「连接至电脑」模式下通过 Bonjour 广播 `_ptp._tcp.local`，
     * TXT 里的 apps=PAIR 表示正等待配对。
     *
     * 注意 Android NsdManager 的两个已知限制：
     * 1. `resolveService` 不能并发调用，否则后续请求会直接失败 (`FAILURE_ALREADY_ACTIVE = 3`)，必须入队串行解析；
     * 2. NSD 回调运行在内部 Binder 线程，MethodChannel `result.success` 必须切回主线程。
     */
    @Suppress("DEPRECATION")
    private fun discoverPtpCameras(timeoutMs: Int, result: MethodChannel.Result) {
        val nsd = applicationContext.getSystemService(Context.NSD_SERVICE) as? NsdManager
        if (nsd == null) {
            result.success(emptyList<Map<String, Any>>())
            return
        }

        val found = mutableListOf<Map<String, Any>>()
        val seen = mutableSetOf<String>()
        val resolveQueue = ArrayDeque<NsdServiceInfo>()
        val lock = Any()
        var resolving = false
        var finished = false
        val handler = Handler(Looper.getMainLooper())
        var listener: NsdManager.DiscoveryListener? = null

        fun finish() {
            handler.post {
                val snapshot: List<Map<String, Any>>
                synchronized(lock) {
                    if (finished) return@post
                    finished = true
                    resolveQueue.clear()
                    snapshot = found.toList()
                }
                handler.removeCallbacksAndMessages(null)
                listener?.let { runCatching { nsd.stopServiceDiscovery(it) } }
                result.success(snapshot)
            }
        }

        fun resolveNext() {
            val nextService: NsdServiceInfo = synchronized(lock) {
                if (finished || resolving || resolveQueue.isEmpty()) return
                resolving = true
                resolveQueue.removeFirst()
            }
            try {
                nsd.resolveService(nextService, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                        Log.w(TAG, "resolve ${info.serviceName} failed: $errorCode")
                        synchronized(lock) { resolving = false }
                        resolveNext()
                    }

                    override fun onServiceResolved(info: NsdServiceInfo) {
                        try {
                            val host = info.host?.hostAddress
                            if (!host.isNullOrBlank() && !host.contains(':')) {
                                val port = if (info.port > 0) info.port else 15740
                                val key = "$host:$port"
                                val attrs = info.attributes ?: emptyMap()
                                val apps = runCatching {
                                    attrs["apps"]?.toString(Charsets.UTF_8)?.trim()
                                }.getOrNull().orEmpty()
                                val model = runCatching {
                                    attrs["model"]?.toString(Charsets.UTF_8)?.trim()
                                }.getOrNull().orEmpty()
                                val guid = runCatching {
                                    attrs["guid"]?.toString(Charsets.UTF_8)?.trim()
                                }.getOrNull().orEmpty()
                                synchronized(lock) {
                                    if (!finished && seen.add(key)) {
                                        found.add(
                                            mapOf(
                                                "name" to (info.serviceName ?: ""),
                                                "host" to host,
                                                "port" to port,
                                                "pairing" to (apps.equals("PAIR", ignoreCase = true)),
                                                "model" to model,
                                                "guid" to guid,
                                                "source" to "bonjour"
                                            )
                                        )
                                    }
                                }
                            }
                        } finally {
                            synchronized(lock) { resolving = false }
                            resolveNext()
                        }
                    }
                })
            } catch (e: Exception) {
                Log.w(TAG, "resolveService exception: $e")
                synchronized(lock) { resolving = false }
                resolveNext()
            }
        }

        listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) {}

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                Log.w(TAG, "_ptp._tcp discovery failed: $errorCode")
                finish()
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
                Log.w(TAG, "_ptp._tcp stop failed: $errorCode")
            }

            override fun onDiscoveryStopped(serviceType: String) {}

            override fun onServiceLost(serviceInfo: NsdServiceInfo) {}

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                synchronized(lock) {
                    if (finished) return
                    resolveQueue.addLast(serviceInfo)
                }
                resolveNext()
            }
        }

        try {
            nsd.discoverServices("_ptp._tcp.", NsdManager.PROTOCOL_DNS_SD, listener)
            handler.postDelayed({ finish() }, timeoutMs.coerceIn(1000, 15000).toLong())
        } catch (e: Exception) {
            Log.w(TAG, "discoverServices error: $e")
            finish()
        }
    }

    /**
     * 原生多子网 PTP/IP (15740) 并发扫描：
     * - 属于 `TRANSPORT_WIFI` 的子网使用对应 `Network.socketFactory`，防止蜂窝数据抢走无外网 Wi-Fi 路由；
     * - 属于手机热点 (`ap*`/`swlan*`) 的子网使用本地默认 Socket；
     * - 优先探测 [preferredHosts]，并统计同网段有 TCP 响应（含 RST 拒绝）的对端数量供 AP 隔离诊断。
     */
    @Suppress("DEPRECATION")
    private fun scanLanPtpHosts(
        port: Int,
        timeoutMs: Int,
        preferredHosts: List<String>,
        staSubMode: String,
        result: MethodChannel.Result,
    ) {
        Thread({
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            val wifiDetails = getWifiDetails()
            val wifiConnected = wifiDetails["connected"] as? Boolean ?: false
            val wifiSsid = wifiDetails["ssid"] as? String ?: ""
            val wifiGateway = wifiDetails["gateway"] as? String ?: ""

            // prefix ("192.168.1.") -> SocketFactory? (null 表示走系统本地路由，用于手机个人热点)
            val subnetFactories = LinkedHashMap<String, SocketFactory?>()
            val ownIps = LinkedHashSet<String>()
            var hasHotspotInterface = false

            // 1. 收集所有 TRANSPORT_WIFI 网络的子网与对应 SocketFactory
            if (cm != null) {
                runCatching {
                    for (network in cm.allNetworks) {
                        val caps = cm.getNetworkCapabilities(network) ?: continue
                        if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
                        val lp = cm.getLinkProperties(network) ?: continue
                        val factory = runCatching { network.socketFactory }.getOrNull()
                        for (la in lp.linkAddresses) {
                            val addr = la.address as? Inet4Address ?: continue
                            if (addr.isLoopbackAddress || addr.isLinkLocalAddress) continue
                            val ip = addr.hostAddress ?: continue
                            if (!isPrivateIpv4String(ip)) continue
                            ownIps.add(ip)
                            val prefix = ip.substringBeforeLast('.') + "."
                            subnetFactories.putIfAbsent(prefix, factory)
                        }
                    }
                }
            }

            // 2. 收集所有活跃网卡（特别是手机开启个人热点时的 ap0 / swlan0 / wlan1）
            runCatching {
                val interfaces = Collections.list(NetworkInterface.getNetworkInterfaces())
                for (nif in interfaces) {
                    if (!nif.isUp || nif.isLoopback) continue
                    val name = nif.name.lowercase()
                    val isHotspotNif = name.startsWith("ap") || name.startsWith("swlan") ||
                        (name.startsWith("wlan") && (!wifiConnected || name != "wlan0"))
                    for (addr in Collections.list(nif.inetAddresses)) {
                        if (addr !is Inet4Address || addr.isLoopbackAddress || addr.isLinkLocalAddress) continue
                        val ip = addr.hostAddress ?: continue
                        if (!isPrivateIpv4String(ip)) continue
                        ownIps.add(ip)
                        val prefix = ip.substringBeforeLast('.') + "."
                        if (isHotspotNif || !subnetFactories.containsKey(prefix)) {
                            if (name.startsWith("ap") || name.startsWith("swlan")) {
                                hasHotspotInterface = true
                            }
                            subnetFactories.putIfAbsent(prefix, null)
                        }
                    }
                }
            }
            if (!hasHotspotInterface && ownIps.size > (if (wifiConnected) 1 else 0)) {
                hasHotspotInterface = true
            }

            // 3. 若用户指定了历史 IP 但其网段不在上述列表，也加入候选
            for (pref in preferredHosts) {
                if (isPrivateIpv4String(pref) && pref.count { it == '.' } == 3) {
                    val prefix = pref.substringBeforeLast('.') + "."
                    if (!subnetFactories.containsKey(prefix)) {
                        val matchedNet = if (staSubMode == "hotspot" || cm == null) null
                            else findWifiNetwork(cm, pref, strictMatch = false)
                        subnetFactories[prefix] = matchedNet?.let { runCatching { it.socketFactory }.getOrNull() }
                    }
                }
            }

            // 构建探测目标列表：历史 IP 优先，随后按子网扫描 1..254
            val orderedTargets = ArrayList<Pair<String, SocketFactory?>>()
            val addedHosts = HashSet<String>()

            for (pref in preferredHosts) {
                val h = pref.trim()
                if (!isPrivateIpv4String(h) || ownIps.contains(h)) continue
                val prefix = h.substringBeforeLast('.') + "."
                val factory = subnetFactories[prefix]
                if (addedHosts.add(h)) {
                    orderedTargets.add(h to factory)
                }
            }

            for ((prefix, factory) in subnetFactories) {
                for (i in 1..254) {
                    val h = "$prefix$i"
                    if (ownIps.contains(h)) continue
                    if (addedHosts.add(h)) {
                        orderedTargets.add(h to factory)
                    }
                }
            }

            val foundHosts = Collections.synchronizedList(ArrayList<String>())
            val respondingPeers = AtomicInteger(0)

            if (orderedTargets.isNotEmpty()) {
                val poolSize = minOf(48, orderedTargets.size)
                val pool = Executors.newFixedThreadPool(poolSize)
                try {
                    val tasks = orderedTargets.map { (host, factory) ->
                        Callable {
                            val socket = runCatching { factory?.createSocket() ?: Socket() }.getOrNull()
                                ?: return@Callable
                            try {
                                socket.tcpNoDelay = true
                                socket.connect(InetSocketAddress(host, port), timeoutMs.coerceIn(150, 3000))
                                foundHosts.add(host)
                                respondingPeers.incrementAndGet()
                            } catch (e: java.net.ConnectException) {
                                // 收到 TCP RST (Connection refused) 说明该 IP 在局域网内真实在线且非 AP 隔离
                                respondingPeers.incrementAndGet()
                            } catch (_: Exception) {
                            } finally {
                                runCatching { socket.close() }
                            }
                        }
                    }
                    pool.invokeAll(tasks)
                } catch (_: Exception) {
                } finally {
                    pool.shutdownNow()
                }
            }

            val sortedHosts = foundHosts.distinct().sortedBy { ipv4ToLong(it) ?: 0L }
            val scannedSubnets = subnetFactories.keys.map { "${it}0/24" }

            runOnUiThread {
                result.success(
                    mapOf(
                        "hosts" to sortedHosts,
                        "scannedSubnets" to scannedSubnets,
                        "wifiConnected" to wifiConnected,
                        "wifiSsid" to wifiSsid,
                        "wifiGateway" to wifiGateway,
                        "hasHotspotInterface" to hasHotspotInterface,
                        "respondingPeerCount" to respondingPeers.get(),
                    )
                )
            }
        }, "zync-lan-scan").start()
    }

    private fun isPrivateIpv4String(ip: String): Boolean {
        val parts = ip.trim().split('.')
        if (parts.size != 4) return false
        val nums = parts.map { it.toIntOrNull() ?: return false }
        if (nums.any { it !in 0..255 }) return false
        return nums[0] == 10 ||
            (nums[0] == 192 && nums[1] == 168) ||
            (nums[0] == 172 && nums[1] in 16..31)
    }

    private fun isHostOnLocalHotspotInterface(targetHost: String): Boolean {
        val targetLong = ipv4ToLong(targetHost) ?: return false
        return try {
            val interfaces = Collections.list(NetworkInterface.getNetworkInterfaces())
            for (nif in interfaces) {
                if (!nif.isUp || nif.isLoopback) continue
                val name = nif.name.lowercase()
                if (!name.startsWith("ap") && !name.startsWith("swlan") && !name.startsWith("rndis")) continue
                for (ia in nif.interfaceAddresses) {
                    val addr = ia.address as? Inet4Address ?: continue
                    val localLong = ipv4ToLong(addr.hostAddress ?: continue) ?: continue
                    val prefix = ia.networkPrefixLength.toInt().coerceIn(0, 32)
                    val mask = if (prefix == 0) 0L else (0xFFFFFFFFL shl (32 - prefix)) and 0xFFFFFFFFL
                    if ((targetLong and mask) == (localLong and mask)) return true
                }
            }
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun findWifiNetwork(
        cm: ConnectivityManager,
        targetHost: String?,
        strictMatch: Boolean = false,
    ): Network? {
        for (network in cm.allNetworks) {
            val caps = cm.getNetworkCapabilities(network) ?: continue
            if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
            val linkProperties = cm.getLinkProperties(network)
            if (targetHost.isNullOrBlank()) return network
            if (linkProperties != null && networkContainsHost(linkProperties, targetHost)) return network
        }
        if (!strictMatch) {
            for (network in cm.allNetworks) {
                val caps = cm.getNetworkCapabilities(network) ?: continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return network
            }
            val active = cm.activeNetwork
            val caps = active?.let { cm.getNetworkCapabilities(it) }
            if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true) return active
        }
        return null
    }

    private fun networkContainsHost(linkProperties: LinkProperties, target: String): Boolean {
        val targetLong = ipv4ToLong(target) ?: return false
        for (linkAddress in linkProperties.linkAddresses) {
            val localLong = ipv4ToLong(linkAddress.address.hostAddress ?: continue) ?: continue
            val prefixLength = linkAddress.prefixLength
            if (prefixLength !in 0..32) continue
            val mask = if (prefixLength == 0) 0L else (0xFFFFFFFFL shl (32 - prefixLength)) and 0xFFFFFFFFL
            if ((targetLong and mask) == (localLong and mask)) return true
        }
        return false
    }

    private fun ipv4ToLong(ip: String): Long? {
        val parts = ip.split('.').map { it.toLongOrNull() ?: return null }
        if (parts.size != 4 || parts.any { it !in 0..255 }) return null
        return (parts[0] shl 24) or (parts[1] shl 16) or (parts[2] shl 8) or parts[3]
    }

    // ==========================================
    // 蓝牙 BLE 扫描与快门控制
    // ==========================================
    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult?) {
            result?.device?.let { device ->
                val name = try { device.name } catch (e: SecurityException) { null } ?: "未知设备"
                val address = device.address
                val rssi = result.rssi
                val isNikon = name.startsWith("NIKON", true) ||
                        name.startsWith("Nikon", true) ||
                        name.contains("Z ", true) ||
                        name.contains("Z6", true) ||
                        name.contains("Z7", true) ||
                        name.contains("Z5", true) ||
                        name.contains("Z8", true) ||
                        name.contains("Z9", true) ||
                        name.contains("Z50", true) ||
                        name.contains("Z30", true) ||
                        name.contains("Zfc", true) ||
                        name.contains("D850", true) ||
                        name.contains("D780", true) ||
                        name.contains("D7500", true) ||
                        name.contains("D5600", true) ||
                        name.contains("ML-L7", true) ||
                        name.contains("Camera", true)

                scannedDevices[address] = mapOf(
                    "name" to name,
                    "address" to address,
                    "rssi" to rssi,
                    "isNikon" to isNikon
                )
            }
        }

        override fun onScanFailed(errorCode: Int) {
            Log.e(TAG, "BLE Scan failed: $errorCode")
            isScanning = false
        }
    }

    private fun startBleScan(result: MethodChannel.Result) {
        val scanner = bluetoothAdapter?.bluetoothLeScanner
        if (scanner == null) {
            result.error("NO_SCANNER", "Bluetooth LE Scanner 不可用或未开启蓝牙", null)
            return
        }
        scannedDevices.clear()
        try {
            val settings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .build()
            scanner.startScan(null, settings, scanCallback)
            isScanning = true
            result.success(true)
        } catch (e: SecurityException) {
            result.error("PERMISSION_DENIED", "缺少蓝牙扫描权限: ${e.message}", null)
        } catch (e: Exception) {
            result.error("SCAN_ERROR", e.message, null)
        }
    }

    private fun stopBleScan() {
        if (isScanning) {
            try {
                bluetoothAdapter?.bluetoothLeScanner?.stopScan(scanCallback)
            } catch (e: Exception) {
                Log.e(TAG, "stopBleScan error: $e")
            }
            isScanning = false
        }
    }

    private fun connectBleDevice(address: String, result: MethodChannel.Result) {
        stopBleScan()
        val device = try {
            bluetoothAdapter?.getRemoteDevice(address)
        } catch (e: Exception) {
            result.error("DEVICE_NOT_FOUND", e.message, null)
            return
        }

        if (device == null) {
            result.error("DEVICE_NOT_FOUND", "设备不存在: $address", null)
            return
        }

        bleStatus = "connecting"
        bleConnectedDeviceName = try { device.name } catch (e: SecurityException) { null } ?: address

        try {
            activeGatt?.let { previous ->
                failPendingBleWrites(previous)
                previous.close()
            }
            bleServicesReady = false
            activeGatt = device.connectGatt(this, false, object : BluetoothGattCallback() {
                override fun onConnectionStateChange(gatt: BluetoothGatt?, status: Int, newState: Int) {
                    if (gatt !== activeGatt) {
                        if (newState == BluetoothProfile.STATE_DISCONNECTED && gatt != null) {
                            failPendingBleWrites(gatt)
                        }
                        return
                    }
                    if (newState == BluetoothProfile.STATE_CONNECTED) {
                        bleStatus = "connecting"
                        bleMtu = 23
                        bleServicesReady = false
                        Log.d(TAG, "BLE 已连接，协商 MTU 517 并发现服务...")
                        try {
                            val mtuRequested = gatt?.requestMtu(517) ?: false
                            if (!mtuRequested) {
                                gatt?.discoverServices()
                            }
                        } catch (e: SecurityException) {
                            Log.e(TAG, "requestMtu/discoverServices SecurityException: $e")
                        }
                    } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                        bleStatus = "disconnected"
                        bleServicesReady = false
                        bleConnectedDeviceName = null
                        if (gatt != null) failPendingBleWrites(gatt)
                        Log.d(TAG, "BLE 已断开连接")
                    }
                }

                override fun onMtuChanged(gatt: BluetoothGatt?, mtu: Int, status: Int) {
                    if (gatt !== activeGatt) return
                    Log.d(TAG, "BLE MTU 已协商: mtu=$mtu, status=$status")
                    if (status == BluetoothGatt.GATT_SUCCESS) bleMtu = mtu
                    try {
                        gatt?.discoverServices()
                    } catch (e: SecurityException) {
                        Log.e(TAG, "discoverServices SecurityException: $e")
                    }
                }

                override fun onCharacteristicWrite(
                    gatt: BluetoothGatt?,
                    characteristic: BluetoothGattCharacteristic?,
                    status: Int
                ) {
                    val uuid = characteristic?.uuid ?: return
                    val pending = pendingBleWrites[uuid] ?: return
                    if (pending.gatt === gatt && pendingBleWrites.remove(uuid, pending)) {
                        pending.completion.complete(status == BluetoothGatt.GATT_SUCCESS)
                    }
                }

                override fun onServicesDiscovered(gatt: BluetoothGatt?, status: Int) {
                    if (gatt !== activeGatt) return
                    bleServicesReady = status == BluetoothGatt.GATT_SUCCESS
                    bleStatus = if (bleServicesReady) "connected" else "connecting"
                    Log.d(TAG, "BLE 服务发现完成: status=$status, count=${gatt?.services?.size}")
                }
            }, BluetoothDevice.TRANSPORT_LE)

            result.success(mapOf("status" to "connecting", "name" to bleConnectedDeviceName))
        } catch (e: SecurityException) {
            result.error("PERMISSION_DENIED", "缺少蓝牙连接权限: ${e.message}", null)
        } catch (e: Exception) {
            result.error("CONNECT_ERROR", e.message, null)
        }
    }

    private fun disconnectBleDevice() {
        val gatt = activeGatt
        if (gatt != null) {
            failPendingBleWrites(gatt)
            runCatching { gatt.disconnect() }
            runCatching { gatt.close() }
        }
        activeGatt = null
        bleServicesReady = false
        bleStatus = "disconnected"
        bleConnectedDeviceName = null
    }

    private fun findNikonCharacteristic(gatt: BluetoothGatt, targetUuidStr: String): BluetoothGattCharacteristic? {
        val targetUuid = runCatching { UUID.fromString(targetUuidStr) }.getOrNull() ?: return null
        val lssServiceUuid = UUID.fromString("0000de00-3dd4-4255-8d62-6dc7b9bd5561")
        gatt.getService(lssServiceUuid)?.getCharacteristic(targetUuid)?.let { return it }
        for (service in gatt.services) {
            service.getCharacteristic(targetUuid)?.let { return it }
        }
        return null
    }

    /** Initiate one write and wait for its ATT completion before the next BLE operation. */
    private fun writeGattBytesAndAwait(
        gatt: BluetoothGatt,
        ch: BluetoothGattCharacteristic,
        data: ByteArray
    ): BleWriteResult {
        val writeType = when {
            ch.properties and BluetoothGattCharacteristic.PROPERTY_WRITE != 0 ->
                BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
            ch.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE != 0 ->
                BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
            else -> return BleWriteResult(accepted = false, completed = false)
        }
        val completion = CompletableFuture<Boolean>()
        val pending = PendingBleWrite(gatt, completion)
        pendingBleWrites[ch.uuid] = pending
        return try {
            val accepted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                gatt.writeCharacteristic(ch, data, writeType) == BluetoothGatt.GATT_SUCCESS
            } else {
                @Suppress("DEPRECATION")
                ch.writeType = writeType
                @Suppress("DEPRECATION")
                ch.value = data
                @Suppress("DEPRECATION")
                gatt.writeCharacteristic(ch)
            }
            if (!accepted) {
                pendingBleWrites.remove(ch.uuid, pending)
                BleWriteResult(accepted = false, completed = false)
            } else {
                BleWriteResult(accepted = true, completed = completion.get(6, TimeUnit.SECONDS))
            }
        } catch (e: Exception) {
            pendingBleWrites.remove(ch.uuid, pending)
            Log.e(TAG, "BLE write did not complete for ${ch.uuid}: $e")
            BleWriteResult(accepted = true, completed = false)
        }
    }

    private fun failPendingBleWrites(gatt: BluetoothGatt) {
        for ((uuid, pending) in pendingBleWrites.entries) {
            if (pending.gatt === gatt && pendingBleWrites.remove(uuid, pending)) {
                pending.completion.complete(false)
            }
        }
    }

    private fun sendBleCommand(command: String): Boolean {
        val gatt = activeGatt ?: return false
        val data = when (command) {
            "half_press" -> byteArrayOf(0x01)
            "shutter" -> byteArrayOf(0x02)
            "record_video" -> byteArrayOf(0x03)
            "wifi_enable" -> byteArrayOf(0x01, 0x01, 0x00, 0x00)
            else -> byteArrayOf(0x00)
        }
        // 优先匹配尼康 LSS 控制特征 (0x2021 / 0x2008)
        val preferredUuids = if (command == "wifi_enable") {
            listOf(
                "00002008-3dd4-4255-8d62-6dc7b9bd5561",
                "00002021-3dd4-4255-8d62-6dc7b9bd5561"
            )
        } else {
            listOf(
                "00002021-3dd4-4255-8d62-6dc7b9bd5561",
                "00002008-3dd4-4255-8d62-6dc7b9bd5561"
            )
        }
        for (uuid in preferredUuids) {
            val ch = findNikonCharacteristic(gatt, uuid)
            if (ch != null) {
                val write = writeGattBytesAndAwait(gatt, ch, data)
                if (write.accepted) return write.completed
            }
        }
        for (service in gatt.services) {
            for (ch in service.characteristics) {
                val props = ch.properties
                if ((props and BluetoothGattCharacteristic.PROPERTY_WRITE != 0) ||
                    (props and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE != 0)) {
                    val write = writeGattBytesAndAwait(gatt, ch, data)
                    if (write.accepted) return write.completed
                }
            }
        }
        return false
    }

    /**
     * 向尼康 BLE LSS 0x2007 (charLocationInformation) 特征写入 41 字节 GPS 地理信息载荷，
     * 并可选向 0x2006 (charCurrentTime) 同步 7 字节时间载荷（参考 gkoh/furble 与 hurui200320/nsg）。
     */
    private fun sendBleLocationPayload(geoPayload: ByteArray, timePayload: ByteArray?): Map<String, Any> {
        val gatt = activeGatt ?: return mapOf(
            "success" to false,
            "reason" to "BLE_NOT_CONNECTED"
        )
        if (geoPayload.size != 41) return mapOf(
            "success" to false,
            "reason" to "INVALID_GEO_PAYLOAD"
        )
        if (!bleServicesReady) return mapOf(
            "success" to false,
            "reason" to "BLE_SERVICES_NOT_READY"
        )
        val geoCh = findNikonCharacteristic(gatt, "00002007-3dd4-4255-8d62-6dc7b9bd5561")
            ?: return mapOf(
                "success" to false,
                "reason" to "GEO_CHAR_NOT_FOUND"
            )
        if (geoCh.properties and BluetoothGattCharacteristic.PROPERTY_WRITE == 0 &&
            geoCh.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE == 0) {
            return mapOf("success" to false, "reason" to "GEO_CHAR_NOT_WRITABLE")
        }
        if (bleMtu - 3 < geoPayload.size) return mapOf(
            "success" to false,
            "reason" to "MTU_TOO_SMALL",
            "mtu" to bleMtu
        )
        var timeWritten = false
        if (timePayload != null && timePayload.size == 7) {
            val timeCh = findNikonCharacteristic(gatt, "00002006-3dd4-4255-8d62-6dc7b9bd5561")
            if (timeCh != null) {
                val timeWrite = writeGattBytesAndAwait(gatt, timeCh, timePayload)
                timeWritten = timeWrite.completed
                if (timeWrite.accepted && !timeWrite.completed) return mapOf(
                    "success" to false,
                    "reason" to "TIME_WRITE_FAILED",
                    "timeSynced" to false,
                    "mtu" to bleMtu
                )
            }
        }

        return mapOf(
            "success" to writeGattBytesAndAwait(gatt, geoCh, geoPayload).completed,
            "characteristic" to "0x2007",
            "timeSynced" to timeWritten,
            "mtu" to bleMtu
        )
    }

    /**
     * 使用 Android 原生 LocationManager 读取手机最新定位（GPS / Network / Passive）。
     * 若尚未授予精确位置权限，会触发一次运行时权限申请。
     */
    private fun getCurrentLocationFix(): Map<String, Any> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val fineGranted = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            val coarseGranted = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
            if (!fineGranted && !coarseGranted) {
                requestPermissions(
                    arrayOf(
                        Manifest.permission.ACCESS_FINE_LOCATION,
                        Manifest.permission.ACCESS_COARSE_LOCATION
                    ),
                    1002
                )
                return mapOf("success" to false, "reason" to "PERMISSION_REQUIRED")
            }
        }
        return try {
            val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return mapOf("success" to false, "reason" to "NO_LOCATION_SERVICE")
            val providers = listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            )
            var bestLocation: Location? = null
            for (provider in providers) {
                val loc = runCatching { lm.getLastKnownLocation(provider) }.getOrNull() ?: continue
                if (bestLocation == null || loc.time > bestLocation!!.time ||
                    (loc.hasAccuracy() && bestLocation!!.hasAccuracy() && loc.accuracy < bestLocation!!.accuracy)
                ) {
                    bestLocation = loc
                }
            }
            if (bestLocation == null) {
                return mapOf("success" to false, "reason" to "LOCATION_UNAVAILABLE")
            }
            mapOf(
                "success" to true,
                "latitude" to bestLocation.latitude,
                "longitude" to bestLocation.longitude,
                "altitude" to if (bestLocation.hasAltitude()) bestLocation.altitude else 0.0,
                "accuracy" to if (bestLocation.hasAccuracy()) bestLocation.accuracy.toDouble() else 0.0,
                "timestamp" to bestLocation.time
            )
        } catch (e: SecurityException) {
            mapOf("success" to false, "reason" to "PERMISSION_DENIED")
        } catch (e: Exception) {
            mapOf("success" to false, "reason" to (e.message ?: "UNKNOWN_ERROR"))
        }
    }

    private fun copyUriToCache(uri: Uri, fallbackName: String = "recipe.NP3"): String? {
        return try {
            val name = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (idx >= 0 && cursor.moveToFirst()) cursor.getString(idx) else null
            } ?: uri.lastPathSegment ?: fallbackName
            val safe = name.replace(Regex("[^A-Za-z0-9._\\u4e00-\\u9fa5-]"), "_")
            val temp = File(cacheDir, "picked_${System.nanoTime()}_$safe")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(temp).use { output -> input.copyTo(output) }
            }
            if (temp.exists() && temp.length() > 0L) temp.absolutePath else null
        } catch (_: Exception) {
            null
        }
    }

    private fun captureIntentFiles(srcIntent: Intent?) {
        if (srcIntent == null) return
        val action = srcIntent.action ?: return
        val uris = mutableListOf<Uri>()
        when (action) {
            Intent.ACTION_VIEW -> {
                srcIntent.data?.let { uris.add(it) }
            }
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                val streamUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    srcIntent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    srcIntent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
                if (streamUri != null) uris.add(streamUri)
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                @Suppress("DEPRECATION")
                val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    srcIntent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    srcIntent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                }
                if (list != null) uris.addAll(list)
            }
        }
        for (u in uris) {
            val path = copyUriToCache(u)
            if (path != null && !pendingIncomingFilePaths.contains(path)) {
                pendingIncomingFilePaths.add(path)
            }
        }
        srcIntent.action = null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureIntentFiles(intent)
        captureFlutterLaunchAction(intent)
    }

    private fun captureFlutterLaunchAction(srcIntent: Intent?) {
        if (srcIntent?.getBooleanExtra(EXTRA_OPEN_EXPORTED, false) != true) return
        pendingFlutterLaunchAction = "exported"
        srcIntent.removeExtra(EXTRA_OPEN_EXPORTED)
        emitPendingLaunchAction()
    }

    private fun emitPendingLaunchAction() {
        val action = pendingFlutterLaunchAction ?: return
        val sink = navigationEventSink ?: return
        pendingFlutterLaunchAction = null
        sink.success(action)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_PICK_MULTI_FILES) {
            val res = pendingPickMultiFilesResult
            pendingPickMultiFilesResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val paths = mutableListOf<String>()
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        val u = clip.getItemAt(i)?.uri ?: continue
                        copyUriToCache(u)?.let { paths.add(it) }
                    }
                } else {
                    data.data?.let { u ->
                        copyUriToCache(u)?.let { paths.add(it) }
                    }
                }
                res?.success(paths)
            } else {
                res?.success(emptyList<String>())
            }
        }
        if (requestCode == REQUEST_PICK_FILE) {
            val res = pendingPickFileResult
            pendingPickFileResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                try {
                    val name = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0 && cursor.moveToFirst()) cursor.getString(idx) else null
                    } ?: "picked_lut.cube"
                    val safe = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
                    val temp = File(cacheDir, "picked_${System.currentTimeMillis()}_$safe")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(temp).use { output -> input.copyTo(output) }
                    }
                    res?.success(temp.absolutePath)
                } catch (e: Exception) {
                    res?.error("PICK_FILE_ERROR", e.localizedMessage, null)
                }
            } else {
                res?.success(null)
            }
        }
        if (requestCode == REQUEST_PICK_IMAGE) {
            val res = pendingPickResult
            pendingPickResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                try {
                    val inputStream = contentResolver.openInputStream(uri)
                    val tempFile = File(cacheDir, "picked_photo_${System.currentTimeMillis()}.jpg")
                    val outputStream = FileOutputStream(tempFile)
                    inputStream?.copyTo(outputStream)
                    inputStream?.close()
                    outputStream.close()
                    res?.success(tempFile.absolutePath)
                } catch (e: Exception) {
                    res?.error("PICK_ERROR", e.localizedMessage, null)
                }
            } else {
                res?.success(null)
            }
        }
    }

    /**
     * 用本地文件字节覆盖已有 MediaStore 条目的内容。
     * 仅对本应用写入的条目可靠；异常或 0 字节写入返回 false，由 Dart 回退到另存。
     */
    private fun mediaTask(result: MethodChannel.Result, work: () -> Any?) {
        mediaExecutor.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                val code = if (e is IllegalStateException) "OVERWRITE_RESTORE_FAILED" else "MEDIA_READ_FAILED"
                runOnUiThread { result.error(code, e.message, null) }
            }
        }
    }

    private fun listSavedMedia(): List<Map<String, Any>> {
        val collection = MediaStore.Files.getContentUri("external")
        val pathColumn = if (Build.VERSION.SDK_INT >= 29) MediaStore.MediaColumns.RELATIVE_PATH else MediaStore.MediaColumns.DATA
        val columns = arrayOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE, MediaStore.MediaColumns.DATE_MODIFIED, pathColumn,
            MediaStore.Images.ImageColumns.DATE_TAKEN)
        val found = mutableListOf<Map<String, Any>>()
        val selection = buildString {
            append("($pathColumn LIKE ? OR $pathColumn LIKE ?)")
            if (Build.VERSION.SDK_INT >= 29) append(" AND ${MediaStore.MediaColumns.IS_PENDING} = 0")
            if (Build.VERSION.SDK_INT >= 30) append(" AND ${MediaStore.MediaColumns.IS_TRASHED} = 0")
        }
        contentResolver.query(collection, columns, selection, arrayOf("%/Zync/%", "Zync/%"), null)?.use { c ->
            while (c.moveToNext()) {
                val path = c.getString(4) ?: continue
                if (!path.replace('\\', '/').split('/').any { it.equals("Zync", true) }) continue
                val name = c.getString(1) ?: continue
                if (name.startsWith(".") || c.getLong(2) <= 0L) continue
                if (!Regex("(?i).*\\.(jpg|jpeg|png|nef|nrw|mov|mp4)$").matches(name)) continue
                val uri = if (Build.VERSION.SDK_INT < 29) path else
                    Uri.withAppendedPath(resolveSaveTarget(name).first, c.getLong(0).toString()).toString()
                found.add(mapOf("uri" to uri, "taken" to c.getLong(5),
                    "name" to name, "size" to c.getLong(2), "modified" to c.getLong(3) * 1000L,
                    "path" to if (Build.VERSION.SDK_INT < 29) path else ""))
            }
        }
        return found
    }

    private fun materializeMedia(target: String): String? {
        val uri = Uri.parse(target)
        require(uri.scheme == "content" && uri.authority == "media") { "无效的媒体 URI" }
        val dir = File(cacheDir, "saved_media").apply { mkdirs() }
        val digest = MessageDigest.getInstance("SHA-256").digest(target.toByteArray()).joinToString("") { "%02x".format(it) }
        var size = 0L
        var modified = 0L
        var name = "image.jpg"
        contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.SIZE, MediaStore.MediaColumns.DATE_MODIFIED,
            MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (!c.moveToFirst()) return null
            size = c.getLong(0); modified = c.getLong(1); name = c.getString(2) ?: name
        } ?: return null
        val ext = name.substringAfterLast('.', "jpg").lowercase().filter { it.isLetterOrDigit() }
        val dest = File(dir, "${digest}_${modified}_${size}.$ext")
        if (dest.exists() && dest.length() == size && size > 0) {
            dest.setLastModified(System.currentTimeMillis())
            return dest.absolutePath
        }
        val partial = File(dir, dest.name + ".part")
        try {
            contentResolver.openInputStream(uri)?.use { input -> FileOutputStream(partial).use { input.copyTo(it) } } ?: return null
            if (partial.length() != size || size == 0L) throw java.io.IOException("本地媒体长度不完整")
            if (!partial.renameTo(dest)) throw java.io.IOException("本地缓存保存失败")
            // 仅删除此 URI 的旧缓存；其他照片由应用缓存生命周期管理。
            dir.listFiles()?.filter { it.name.startsWith(digest + "_") && it != dest }?.forEach { it.delete() }
            // 缓存上限 128MiB，单张更大的当前照片保留；严格限额需改为流式读取。
            val cached = dir.listFiles()?.filter { it.isFile }?.sortedBy { it.lastModified() } ?: emptyList()
            var total = cached.sumOf { it.length() }
            for (file in cached) {
                if (total <= 128L * 1024 * 1024) break
                if (file == dest) continue
                val length = file.length()
                if (file.delete()) total -= length
            }
            return dest.absolutePath
        } finally { partial.delete() }
    }

    private fun mediaMatchesFile(uri: Uri, file: File): Boolean {
        fun digest(input: java.io.InputStream): ByteArray {
            val hash = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            while (true) { val n = input.read(buffer); if (n < 0) break; hash.update(buffer, 0, n) }
            return hash.digest()
        }
        val expected = FileInputStream(file).use { digest(it) }
        val actual = contentResolver.openInputStream(uri)?.use { digest(it) } ?: return false
        return expected.contentEquals(actual)
    }

    private fun overwriteMediaEntry(mediaUri: String, srcPath: String): Boolean {
        val srcFile = File(srcPath)
        if (!srcFile.exists() || srcFile.length() == 0L) return false
        val uri = Uri.parse(mediaUri)
        if (uri.scheme != "content" || uri.authority != "media") return false
        if (Build.VERSION.SDK_INT >= 29) {
            contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.OWNER_PACKAGE_NAME), null, null, null)?.use { c ->
                if (!c.moveToFirst() || c.getString(0) != packageName) return false
            } ?: return false
        }
        var keepBackup = false
        val backupDir = File(filesDir, "photo_backups").apply { mkdirs() }
        val backup = File.createTempFile("zync_original_", ".bak", backupDir)
        try {
            contentResolver.openInputStream(uri)?.use { input -> FileOutputStream(backup).use { input.copyTo(it) } } ?: return false
            try {
                contentResolver.openOutputStream(uri, "wt")?.use { out -> FileInputStream(srcFile).use { it.copyTo(out) } }
                    ?: return false
                if (!mediaMatchesFile(uri, srcFile)) throw java.io.IOException("覆盖校验失败")
                val values = ContentValues().apply { put(MediaStore.MediaColumns.DATE_MODIFIED, System.currentTimeMillis() / 1000) }
                contentResolver.update(uri, values, null, null)
                val digest = MessageDigest.getInstance("SHA-256").digest(mediaUri.toByteArray()).joinToString("") { "%02x".format(it) }
                File(cacheDir, "saved_media").listFiles()?.filter { it.name.startsWith(digest + "_") }?.forEach { it.delete() }
                return true
            } catch (writeError: Exception) {
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { out -> FileInputStream(backup).use { it.copyTo(out) } }
                        ?: throw java.io.IOException("无法恢复原图")
                    if (!mediaMatchesFile(uri, backup)) throw java.io.IOException("原图恢复校验失败")
                } catch (restoreError: Exception) {
                    // 恢复失败时保留备份，供用户恢复；绝不能静默另存后报告成功。
                    keepBackup = true
                    throw IllegalStateException("原图恢复失败；备份位于 " + backup.absolutePath, restoreError)
                }
                return false
            }
        } catch (e: IllegalStateException) { throw e
        } catch (e: Exception) { Log.e(TAG, "overwrite failed", e); return false
        } finally { if (!keepBackup) backup.delete() }
    }

    /**
     * 批量按文件名反查 MediaStore URI。
     * 每个媒体集合只查询一次，返回 fileName -> URI；只接受 Zync 目录，避免误删同名系统文件。
     */
    private fun findMediaUrisByNames(fileNames: List<String>): Map<String, String> {
        if (fileNames.isEmpty()) return emptyMap()
        val wanted = fileNames.toSet()
        val result = mutableMapOf<String, String>()
        val projection = arrayOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.RELATIVE_PATH
        )
        val collections = listOf(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
            MediaStore.Files.getContentUri("external")
        )
        for (collection in collections) {
            try {
                contentResolver.query(collection, projection, null, null, null)?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(MediaStore.MediaColumns._ID)
                    val nameIdx = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
                    val relIdx = cursor.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
                    while (cursor.moveToNext()) {
                        if (idIdx < 0 || nameIdx < 0) continue
                        val name = cursor.getString(nameIdx) ?: continue
                        if (name !in wanted || result.containsKey(name)) continue
                        val relative = if (relIdx >= 0) cursor.getString(relIdx) else null
                        if (relative != null && !relative.contains("Zync", ignoreCase = true)) continue
                        result[name] = Uri.withAppendedPath(collection, cursor.getLong(idIdx).toString()).toString()
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "findMediaUrisByNames failed: " + e.message)
            }
        }
        return result
    }

    /**
     * 删除公共媒体库条目（content:// URI，Android 10+ 无需存储权限）或旧系统绝对路径文件。
     * 返回 true 表示条目/文件已不存在或删除成功。
     */
    private fun deleteMediaTarget(target: String): Boolean {
        return try {
            if (target.startsWith("content://")) {
                val uri = Uri.parse(target)
                val deleted = contentResolver.delete(uri, null, null)
                deleted > 0
            } else {
                val file = File(target)
                if (file.exists()) file.delete() else true
            }
        } catch (e: Exception) {
            Log.e(TAG, "deleteMediaTarget failed: " + e.message)
            false
        }
    }

    /**
     * 按媒体类型选择公共集合与目录。
     * 统一落在 DCIM/Zync：DCIM 是相机目录，系统与厂商相册一定会索引，
     * 也与应用内提示「保存路径: /DCIM/Zync」保持一致。
     */
    /** 把用户输入的文件夹名收敛成安全的相对路径片段。 */
    private fun sanitizeSubDir(raw: String?): String {
        if (raw.isNullOrBlank()) return "Zync"
        val unsafe = Regex("[\\\\:*?\"<>|]")
        val cleaned = raw.trim()
            .replace('\\', '/')
            .split('/')
            .map { it.trim() }
            .filter { it.isNotEmpty() && it != "." && it != ".." }
            .map { part -> unsafe.replace(part, "_").take(40) }
            .joinToString("/")
        return if (cleaned.isEmpty()) "Zync" else cleaned
    }

    private fun resolveSaveTarget(
        fileName: String,
        subDir: String? = null,
    ): Triple<Uri, String, String?> {
        val lower = fileName.lowercase()
        val mime = when {
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".nef") || lower.endsWith(".nrw") -> "image/x-nikon-nef"
            lower.endsWith(".mp4") -> "video/mp4"
            lower.endsWith(".mov") -> "video/quicktime"
            else -> "image/jpeg"
        }
        val isVideo = lower.endsWith(".mp4") || lower.endsWith(".mov")
        val isRaw = lower.endsWith(".nef") || lower.endsWith(".nrw")
        val relativePath = "DCIM/" + sanitizeSubDir(subDir) + "/"
        return when {
            isVideo -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, relativePath, mime)
            // Android 10+ 分区存储：DCIM 仅允许 Images 与 Video 集合，NEF/NRW 属于原生 Raw 图片，归属 MediaStore.Images
            isRaw -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, relativePath, mime)
            else -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, relativePath, mime)
        }
    }

    private fun mimeForFileName(fileName: String): String = resolveSaveTarget(fileName).third ?: "image/jpeg"

    /** 按调用方给定的文件名（可覆盖临时 .part 名）保存到公共媒体库。 */
    private fun saveMediaToPublic(
        srcFile: File,
        fileName: String,
        subDir: String? = null,
    ): String? {
        return saveMediaToPublicInternal(srcFile, fileName, subDir)
    }

    /**
     * 将应用私有文件保存进系统公共媒体库（Android 10+ 走 MediaStore，无需存储权限）。
     * 返回公共 MediaStore Uri 字符串；失败返回 null，由调用方标记任务失败。
     */
    private fun saveImageToPublicPictures(srcFile: File, subDir: String? = null): String? =
        saveMediaToPublicInternal(srcFile, srcFile.name, subDir)

    private fun saveMediaToPublicInternal(
        srcFile: File,
        fileName: String,
        subDir: String? = null,
    ): String? {
        val (collection, relativePath, mime) = resolveSaveTarget(fileName, subDir)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mime ?: "application/octet-stream")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                var uri = contentResolver.insert(collection, values)
                if (uri == null && (fileName.lowercase().endsWith(".nef") || fileName.lowercase().endsWith(".nrw"))) {
                    // 兼容少数对自定义 RAW MIME 过滤严格的 ROM，先尝试以通用 image/* 插入
                    values.put(MediaStore.MediaColumns.MIME_TYPE, "image/*")
                    uri = contentResolver.insert(collection, values)
                }
                if (uri == null) return null
                try {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        FileInputStream(srcFile).use { input -> input.copyTo(out) }
                    } ?: run {
                        contentResolver.delete(uri, null, null)
                        return null
                    }
                    check(contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } == srcFile.length())
                    values.clear()
                    values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                    check(contentResolver.update(uri, values, null, null) > 0)
                    // 部分 ROM 在 IS_PENDING 翻转时不会解析新文件元数据，
                    // 导致手机相册看不到拍摄参数（焦距/ISO/快门/光圈）；
                    // 这里按真实路径再走一次媒体扫描，与「用读卡器拷进 DCIM」完全同一条链路。
                    scanSavedMedia(relativePath, fileName)
                    return uri.toString()
                } catch (e: Exception) {
                    contentResolver.delete(uri, null, null)
                    throw e
                }
            } else {
                val targetDir = File("/storage/emulated/0/DCIM/" + sanitizeSubDir(subDir))
                if (!targetDir.exists()) targetDir.mkdirs()
                val name = File(fileName).name
                var targetFile = File(targetDir, name)
                var suffix = 1
                while (!targetFile.createNewFile()) {
                    targetFile = File(targetDir, "${File(name).nameWithoutExtension} (${suffix++}).${File(name).extension}")
                }
                try {
                    FileInputStream(srcFile).use { input ->
                        FileOutputStream(targetFile).use { output -> input.copyTo(output) }
                    }
                    check(targetFile.length() == srcFile.length())
                } catch (e: Exception) {
                    targetFile.delete()
                    throw e
                }
                MediaScannerConnection.scanFile(applicationContext, arrayOf(targetFile.absolutePath), null, null)
                return targetFile.absolutePath
            }
        } catch (e: Exception) {
            Log.e(TAG, "saveImageToPublicPictures failed: ${e.message}")
        }
        return null
    }

    /** 保存完成后按真实路径触发媒体扫描，让系统/厂商相册重新解析 EXIF 拍摄参数。 */
    private fun scanSavedMedia(relativePath: String, fileName: String) {
        try {
            val target = File(File(Environment.getExternalStorageDirectory(), relativePath), fileName)
            if (!target.exists()) {
                Log.w(TAG, "scanSavedMedia skipped, not found: ${target.absolutePath}")
                return
            }
            MediaScannerConnection.scanFile(applicationContext, arrayOf(target.absolutePath), null, null)
            Log.d(TAG, "media scan requested: ${target.absolutePath} hasExif=${fileHasExif(target)}")
        } catch (e: Exception) {
            Log.w(TAG, "scanSavedMedia skipped: ${e.message}")
        }
    }

    /** 粗略检测 JPEG 是否带 EXIF（APP1 "Exif\\0\\0"），仅用于日志定位导出丢失参数的问题。 */
    private fun fileHasExif(file: File): Boolean {
        return try {
            FileInputStream(file).use { input ->
                val head = ByteArray(minOf(file.length(), 128L * 1024L).toInt())
                val read = input.read(head)
                if (read <= 0) return false
                val marker = byteArrayOf(0x45, 0x78, 0x69, 0x66, 0x00, 0x00) // Exif\0\0
                for (i in 0..(read - marker.size)) {
                    var matched = true
                    for (j in marker.indices) {
                        if (head[i + j] != marker[j]) {
                            matched = false
                            break
                        }
                    }
                    if (matched) return true
                }
                false
            }
        } catch (e: Exception) {
            false
        }
    }

    /** 提取视频首帧缩略图并缓存为 JPEG 文件，返回缩略图本地文件绝对路径。 */
    private fun extractVideoThumbnail(videoPath: String, width: Int, height: Int): String? {
        val thumbDir = File(cacheDir, "video_thumbs")
        if (!thumbDir.exists()) thumbDir.mkdirs()
        val hash = (videoPath + "_fit2_" + width + "_" + height).hashCode().toString()
        val target = File(thumbDir, "thumb_$hash.jpg")
        if (target.exists() && target.length() > 0) return target.absolutePath

        val retriever = MediaMetadataRetriever()
        return try {
            if (videoPath.startsWith("content://")) {
                retriever.setDataSource(applicationContext, Uri.parse(videoPath))
            } else {
                retriever.setDataSource(videoPath)
            }
            val bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(
                    100000L, // 0.1s
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    width,
                    height
                ) ?: retriever.frameAtTime
            } else {
                retriever.frameAtTime
            } ?: return null

            try {
                FileOutputStream(target).use { out ->
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
                }
                target.absolutePath
            } finally {
                bitmap.recycle()
            }
        } catch (e: Exception) {
            Log.w(TAG, "extractVideoThumbnail failed: ${e.message}")
            null
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    /**
     * 传输保活：启动前台服务。
     * Android 12+ 禁止后台启动前台服务，此时静默降级为「仅进程内传输」，绝不中断传输流程。
     */
    private fun startTransferKeepAlive(title: String) {
        try {
            val intent = Intent(this, TransferKeepAliveService::class.java).apply {
                action = TransferKeepAliveService.ACTION_START
                putExtra(TransferKeepAliveService.EXTRA_TITLE, title)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (e: Exception) {
            Log.w(TAG, "startTransferKeepAlive skipped: $e")
        }
    }

    private fun updateTransferKeepAlive(completed: Int, total: Int, paused: Boolean, title: String?) {
        if (!TransferKeepAliveService.isRunning) return
        try {
            val intent = Intent(this, TransferKeepAliveService::class.java).apply {
                action = TransferKeepAliveService.ACTION_UPDATE
                putExtra(TransferKeepAliveService.EXTRA_COMPLETED, completed)
                putExtra(TransferKeepAliveService.EXTRA_TOTAL, total)
                putExtra(TransferKeepAliveService.EXTRA_PAUSED, paused)
                putExtra(TransferKeepAliveService.EXTRA_TITLE, title)
            }
            startService(intent)
        } catch (e: Exception) {
            Log.w(TAG, "updateTransferKeepAlive skipped: $e")
        }
    }

    private fun stopTransferKeepAlive() {
        try {
            stopService(Intent(this, TransferKeepAliveService::class.java))
        } catch (e: Exception) {
            // 服务未在运行或系统限制时忽略即可（通知会随进程结束消失）
            Log.w(TAG, "stopTransferKeepAlive skipped: $e")
        }
    }

    private fun openBackgroundPermissionSettings(setting: String?): Boolean {
        val appUri = Uri.fromParts("package", packageName, null)
        val appDetails = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, appUri)
        val target = when (setting) {
            "battery" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            "data" -> Intent(Settings.ACTION_IGNORE_BACKGROUND_DATA_RESTRICTIONS_SETTINGS, appUri)
            "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else appDetails
            "install" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, appUri)
            } else appDetails
            else -> appDetails
        }
        return listOf(target, appDetails).distinctBy { it.action }.any { intent ->
            runCatching { startActivity(intent) }.isSuccess
        }
    }

    private fun showTransferCompleteNotification(title: String, message: String) {
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = android.app.NotificationChannel(
                    TRANSFER_COMPLETE_CHANNEL_ID,
                    getString(R.string.transfer_complete_channel_name),
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = getString(R.string.transfer_complete_channel_desc)
                }
                manager.createNotificationChannel(channel)
            }
            val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra(EXTRA_OPEN_EXPORTED, true)
            }
            val contentIntent = launch?.let {
                PendingIntent.getActivity(
                    this,
                    1002,
                    it,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            }
            val notification = NotificationCompat.Builder(this, TRANSFER_COMPLETE_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(message)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .apply { if (contentIntent != null) setContentIntent(contentIntent) }
                .build()
            manager.notify(TRANSFER_COMPLETE_NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            Log.w(TAG, "showTransferCompleteNotification failed: $e")
        }
    }

    /** Android 13+ 首次传输时申请通知权限；被拒绝也不影响前台服务继续运行。 */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        try {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_NOTIFICATION_PERMISSION
            )
        } catch (e: Exception) {
            Log.w(TAG, "requestNotificationPermission skipped: $e")
        }
    }

    override fun onDestroy() {
        retouchBridge?.dispose()
        retouchBridge = null
        denoiseBridge?.dispose()
        denoiseBridge = null
        mediaExecutor.shutdown()
        bleExecutor.shutdownNow()
        disconnectBleDevice()
        super.onDestroy()
        if (cameraNetworkCallback != null) {
            try {
                val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                cm.unregisterNetworkCallback(cameraNetworkCallback!!)
            } catch (_: Exception) {}
        }
        unbindProcessWifi()
        // USB 会话的关闭同样放到 USB 线程串行执行，避免与在途的 bulk 传输互相踩踏。
        runCatching { usbExecutor.execute { closeUsbSession(null) } }
        usbExecutor.shutdown()
        try {
            usbPermissionReceiver?.let { unregisterReceiver(it) }
        } catch (_: Exception) {}
        usbPermissionReceiver = null
    }
}
