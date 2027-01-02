package com.zync.app

import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.facemesh.FaceMeshDetection
import com.google.mlkit.vision.facemesh.FaceMeshDetectorOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorCompletionService
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 端侧精修、ML Kit 468 点人脸网格、PatchMatch/LaMa 消除与 MODNet/BiRefNet 抠图桥接。
 */
class RetouchBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    data class ModelSpec(
        val id: String,
        val fileName: String,
        val urls: List<String>,
        val sizeBytes: Long,
        val license: String,
        val trainedSize: Int,
        val isInpaint: Boolean,
        val normMode: String = "zero_to_one", // zero_to_one | minus1_to_1 | imagenet
    )

    companion object {
        private const val TAG = "ZyncRetouch"
        private const val CHANNEL = "com.zync.app/retouch"
        private const val EVENT_CHANNEL = "com.zync.app/retouch_events"
        private const val PARALLEL_CHUNKS = 6
        private const val IO_BUF_SIZE = 256 * 1024

        val MODEL_SPECS = mapOf(
            "modnet" to ModelSpec(
                id = "modnet",
                fileName = "modnet_portrait_matting.onnx",
                urls = listOf(
                    "https://www.modelscope.cn/models/onnx-community/modnet-webnn/resolve/master/onnx/model.onnx",
                    "https://hf-mirror.com/onnx-community/modnet-webnn/resolve/main/onnx/model.onnx",
                    "https://huggingface.co/onnx-community/modnet-webnn/resolve/main/onnx/model.onnx",
                ),
                sizeBytes = 25_888_640L,
                license = "Apache-2.0",
                trainedSize = 512,
                isInpaint = false,
                normMode = "minus1_to_1",
            ),
            "lama_fast" to ModelSpec(
                id = "lama_fast",
                fileName = "LaMa_512_FAST.onnx",
                urls = listOf(
                    "https://hf-mirror.com/T8RIN/imagetoolbox-models/resolve/main/onnx/inpaint/lama/LaMa_512_FAST.onnx",
                    "https://huggingface.co/T8RIN/imagetoolbox-models/resolve/main/onnx/inpaint/lama/LaMa_512_FAST.onnx",
                ),
                sizeBytes = 182_789_586L,
                license = "Apache-2.0",
                trainedSize = 512,
                isInpaint = true,
            ),
            "birefnet_tiny" to ModelSpec(
                id = "birefnet_tiny",
                fileName = "birefnet_lite_fp16.onnx",
                urls = listOf(
                    "https://www.modelscope.cn/models/onnx-community/BiRefNet_lite-ONNX/resolve/master/onnx/model_fp16.onnx",
                    "https://hf-mirror.com/onnx-community/BiRefNet_lite-ONNX/resolve/main/onnx/model_fp16.onnx",
                    "https://huggingface.co/onnx-community/BiRefNet_lite-ONNX/resolve/main/onnx/model_fp16.onnx",
                ),
                sizeBytes = 114_538_221L,
                license = "MIT",
                trainedSize = 1024,
                isInpaint = false,
                normMode = "imagenet",
            ),
        )

        // MediaPipe / ML Kit 468 canonical face mesh landmark indices
        private val FACE_CONTOUR = intArrayOf(
            10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365,
            379, 378, 400, 377, 152, 148, 176, 149, 150, 136, 172, 58, 132, 93,
            234, 127, 162, 21, 54, 103, 67, 109,
        )
        private val BROW_LEFT = intArrayOf(70, 63, 105, 66, 107, 55, 65, 52, 53, 46)
        private val BROW_RIGHT = intArrayOf(336, 296, 334, 293, 300, 276, 283, 282, 295, 285)
        private val UNDER_EYE_LEFT = intArrayOf(33, 7, 163, 144, 145, 153, 154, 155, 133, 128, 121, 120, 119, 118, 117, 111)
        private val UNDER_EYE_RIGHT = intArrayOf(362, 382, 381, 380, 374, 373, 390, 249, 263, 340, 346, 347, 348, 349, 350, 357)
        private val NASOLABIAL_LEFT = intArrayOf(205, 50, 187, 207, 216, 212, 202, 204, 194, 32, 92, 206)
        private val NASOLABIAL_RIGHT = intArrayOf(425, 280, 411, 427, 436, 432, 422, 424, 418, 262, 322, 426)
        private val EYE_POLY_LEFT = intArrayOf(33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246)
        private val EYE_POLY_RIGHT = intArrayOf(362, 382, 381, 380, 374, 373, 390, 249, 263, 466, 388, 387, 386, 385, 384, 398)
        private val OUTER_LIPS = intArrayOf(61, 146, 91, 181, 84, 17, 314, 405, 321, 375, 291, 409, 270, 269, 267, 0, 37, 39, 40, 185)
        private val INNER_LIPS = intArrayOf(78, 191, 80, 81, 82, 13, 312, 311, 310, 415, 308, 324, 318, 402, 317, 14, 87, 178, 88, 95)
        private val JAW_LEFT = intArrayOf(132, 58, 172, 136, 150, 149, 176)
        private val JAW_RIGHT = intArrayOf(361, 288, 397, 365, 379, 378, 400)
        private val EYE_LEFT_BOUNDS = intArrayOf(33, 133, 159, 145)
        private val EYE_RIGHT_BOUNDS = intArrayOf(362, 263, 386, 374)

        @Volatile
        private var nativeReady: Boolean? = null

        private fun ensureNative(): Boolean {
            nativeReady?.let { return it }
            synchronized(this) {
                nativeReady?.let { return it }
                val ok = try {
                    System.loadLibrary("zync_retouch")
                    true
                } catch (t: Throwable) {
                    Log.w(TAG, "libzync_retouch unavailable: ${t.message}")
                    false
                }
                nativeReady = ok
                return ok
            }
        }

        @JvmStatic
        private external fun nativeSkinRetouch(
            rgba: ByteArray,
            w: Int,
            h: Int,
            params: FloatArray,
            faceContours: FloatArray,
            protectedFeatures: FloatArray,
            skinMaskStrokes: FloatArray,
            underEyePolys: FloatArray,
            nasolabialPolys: FloatArray,
            eyePolys: FloatArray,
            outerLipPolys: FloatArray,
            teethPolys: FloatArray,
        ): ByteArray?

        @JvmStatic
        private external fun nativeSkinMaskPreview(
            w: Int, h: Int, contours: FloatArray, protectedFeatures: FloatArray, strokes: FloatArray,
        ): ByteArray?

        @JvmStatic
        private external fun nativeTeleaInpaint(
            rgba: ByteArray,
            maskAlpha: ByteArray,
            w: Int,
            h: Int,
            radius: Int,
        ): ByteArray?

        @JvmStatic
        private external fun nativeLiquifyWarp(
            rgba: ByteArray,
            w: Int,
            h: Int,
            ops: FloatArray,
        ): ByteArray?

        @JvmStatic
        private external fun nativeCompositeMatte(
            rgba: ByteArray,
            matteAlpha: ByteArray,
            w: Int,
            h: Int,
            bokehRadius: Int,
            subjectExposure: Float,
            bgExposure: Float,
            bgMode: Int,
            bgColorArgb: Int,
        ): ByteArray?

        // IEEE-754 float32 -> float16 conversion for FP16 ONNX inputs
        fun floatToHalf(f: Float): Short {
            val fbits = java.lang.Float.floatToIntBits(f)
            val sign = (fbits ushr 16) and 0x8000
            var valBits = (fbits and 0x7fffffff) + 0x1000
            if (valBits >= 0x47800000) {
                if ((fbits and 0x7fffffff) >= 0x47800000) {
                    if (valBits < 0x7f800000) return (sign or 0x7c00).toShort()
                    return (sign or 0x7c00 or ((fbits and 0x007fffff) ushr 13)).toShort()
                }
                return (sign or 0x7bff).toShort()
            }
            if (valBits >= 0x38800000) {
                return (sign or ((valBits - 0x38000000) ushr 13)).toShort()
            }
            if (valBits < 0x33000000) return sign.toShort()
            valBits = (fbits and 0x7fffffff) ushr 23
            return (sign or ((((fbits and 0x7fffff) or 0x800000) + (0x800000 ushr (valBits - 102))) ushr (126 - valBits))).toShort()
        }

        // IEEE-754 float16 -> float32 conversion for FP16 ONNX outputs
        fun halfToFloat(hbits: Short): Float {
            val h = hbits.toInt() and 0xFFFF
            var mant = h and 0x03ff
            var exp = h and 0x7c00
            if (exp == 0x7c00) {
                exp = 0x3fc00
            } else if (exp != 0) {
                exp += 0x1c000
                if (mant == 0 && exp > 0x1c400) {
                    return java.lang.Float.intBitsToFloat(((h and 0x8000) shl 16) or (exp shl 13) or 0x3ff)
                }
            } else if (mant != 0) {
                exp = 0x1c400
                do {
                    mant = mant shl 1
                    exp -= 0x400
                } while ((mant and 0x400) == 0)
                mant = mant and 0x3ff
            }
            return java.lang.Float.intBitsToFloat(((h and 0x8000) shl 16) or ((exp or mant) shl 13))
        }
    }

    private val channel = MethodChannel(messenger, CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val renderExecutor = Executors.newSingleThreadExecutor()
    private val downloadCoordinatorExecutor = Executors.newFixedThreadPool(2)
    private val chunkPool = Executors.newFixedThreadPool(PARALLEL_CHUNKS * 2)
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    private val cancelFlags = ConcurrentHashMap<String, AtomicBoolean>()
    private val ortEnv: OrtEnvironment by lazy { OrtEnvironment.getEnvironment() }
    private var activeOrtModelId: String? = null
    private var activeOrtSession: OrtSession? = null

    private val modelsDir: File
        get() = File(context.filesDir, "retouch_models").apply { mkdirs() }

    private val cacheDir: File
        get() = File(context.filesDir, "retouch_cache").apply { mkdirs() }

    init {
        channel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun dispose() {
        cancelFlags.values.forEach { it.set(true) }
        renderExecutor.shutdown()
        downloadCoordinatorExecutor.shutdown()
        chunkPool.shutdown()
        runCatching { activeOrtSession?.close() }
        activeOrtSession = null
        activeOrtModelId = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(ensureNative())

            "getModelsStatus" -> {
                val status = mutableMapOf<String, Map<String, Any?>>()
                for ((id, spec) in MODEL_SPECS) {
                    val file = modelFileFor(spec)
                    val ready = file.exists() && file.length() > 1_000_000L
                    status[id] = mapOf(
                        "id" to id,
                        "downloaded" to ready,
                        "sizeBytes" to if (ready) file.length() else spec.sizeBytes,
                        "expectedBytes" to spec.sizeBytes,
                        "license" to spec.license,
                        "path" to file.absolutePath,
                    )
                }
                result.success(status)
            }

            "downloadModel" -> {
                val modelId = call.argument<String>("modelId") ?: ""
                val spec = MODEL_SPECS[modelId]
                if (spec == null) {
                    result.error("bad_model", "Unknown modelId: $modelId", null)
                    return
                }
                val flag = AtomicBoolean(false)
                cancelFlags[modelId]?.set(true)
                cancelFlags[modelId] = flag
                // Immediately return so MethodChannel caller never stalls; progress & errors flow on EventChannel.
                emitModelProgress(spec.id, "connecting", 0.0, 0L, spec.sizeBytes, 0L)
                result.success(mapOf("started" to true))
                downloadCoordinatorExecutor.execute {
                    downloadModelAsyncWorker(spec, flag)
                }
            }

            "cancelDownload" -> {
                val modelId = call.argument<String>("modelId") ?: ""
                cancelFlags[modelId]?.set(true)
                result.success(true)
            }

            "importModel" -> {
                val modelId = call.argument<String>("modelId") ?: ""
                val sourcePath = call.argument<String>("sourcePath") ?: ""
                val spec = MODEL_SPECS[modelId]
                if (spec == null || sourcePath.isBlank()) {
                    result.error("bad_args", "Invalid modelId or sourcePath", null)
                    return
                }
                downloadCoordinatorExecutor.execute {
                    val err = importModelSync(spec, File(sourcePath))
                    main.post {
                        if (err == null) {
                            result.success(mapOf("downloaded" to true, "path" to modelFileFor(spec).absolutePath))
                        } else {
                            result.error("import_failed", err, null)
                        }
                    }
                }
            }

            "deleteModel" -> {
                val modelId = call.argument<String>("modelId") ?: ""
                val spec = MODEL_SPECS[modelId]
                if (spec == null) {
                    result.success(false)
                    return
                }
                synchronized(this) {
                    if (activeOrtModelId == modelId) {
                        runCatching { activeOrtSession?.close() }
                        activeOrtSession = null
                        activeOrtModelId = null
                    }
                }
                val file = modelFileFor(spec)
                val part = File(file.parentFile, "${file.name}.part")
                part.delete()
                val deleted = !file.exists() || file.delete()
                result.success(deleted)
            }

            "detectFaceMesh" -> {
                val imageBytes = call.argument<ByteArray>("imageBytes")
                if (imageBytes == null || imageBytes.isEmpty()) {
                    result.error("bad_args", "Missing imageBytes", null)
                    return
                }
                renderExecutor.execute {
                    try {
                        val map = detectFaceMeshSync(imageBytes)
                        main.post { result.success(map) }
                    } catch (t: Throwable) {
                        Log.w(TAG, "detectFaceMesh failed: ${t.message}")
                        main.post { result.success(mapOf("faces" to emptyList<Any>(), "error" to (t.message ?: ""))) }
                    }
                }
            }

            "runMatting" -> {
                val modelId = call.argument<String>("modelId") ?: "modnet"
                val imageBytes = call.argument<ByteArray>("imageBytes")
                val outMaskPath = call.argument<String>("outMaskPath")
                    ?: File(cacheDir, "matte_${System.currentTimeMillis()}.png").absolutePath
                val spec = MODEL_SPECS[modelId]
                if (spec == null || spec.isInpaint || imageBytes == null || imageBytes.isEmpty()) {
                    result.error("bad_args", "Invalid matting model or imageBytes", null)
                    return
                }
                renderExecutor.execute {
                    try {
                        val path = runMattingSync(spec, imageBytes, File(outMaskPath))
                        main.post { result.success(mapOf("maskPath" to path)) }
                    } catch (t: Throwable) {
                        Log.e(TAG, "runMatting failed", t)
                        main.post { result.error("matting_failed", t.message ?: "Matting failed", null) }
                    }
                }
            }

            "skinMaskPreview" -> {
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                if (!ensureNative() || width !in 1..1024 || height !in 1..1024) {
                    result.success(null)
                    return
                }
                val faceMap = call.argument<Map<String, Any?>>("faceMesh")
                val strokes = packSkinMaskStrokes(call.argument<List<*>>("strokes"))
                renderExecutor.execute {
                    try {
                        val faces = readPortraitFaces(faceMap)
                        val alpha = nativeSkinMaskPreview(
                            width, height, facePolygons(faces, "faceContour"), skinProtectedPolygons(faces), strokes,
                        )
                        main.post { result.success(alpha) }
                    } catch (error: Exception) {
                        main.post { result.error("skin_mask_failed", error.message, null) }
                    }
                }
            }

            "applyRetouch" -> {
                if (!ensureNative()) {
                    result.error("unavailable", "Native retouch library unavailable", null)
                    return
                }
                val imageBytes = call.argument<ByteArray>("imageBytes")
                val stateMap = call.argument<Map<String, Any?>>("state") ?: emptyMap()
                val faceMap = call.argument<Map<String, Any?>>("faceMesh")
                val jpegQuality = call.argument<Int>("jpegQuality") ?: 95
                val lossless = call.argument<Boolean>("lossless") == true
                if (imageBytes == null || imageBytes.isEmpty()) {
                    result.error("bad_args", "Missing imageBytes", null)
                    return
                }
                renderExecutor.execute {
                    try {
                        val outBytes = applyRetouchSync(imageBytes, stateMap, faceMap, jpegQuality, lossless)
                        main.post { result.success(outBytes) }
                    } catch (t: Throwable) {
                        Log.e(TAG, "applyRetouch failed", t)
                        main.post { result.error("retouch_failed", t.message ?: "Retouch failed", null) }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun modelFileFor(spec: ModelSpec): File = File(modelsDir, spec.fileName)

    private fun emitModelProgress(
        modelId: String,
        status: String,
        progress: Double,
        downloadedBytes: Long,
        totalBytes: Long,
        speedBytesPerSec: Long = 0L,
        mirror: String = "",
        error: String = "",
    ) {
        main.post {
            eventSink?.success(
                mapOf(
                    "modelId" to modelId,
                    "status" to status,
                    "progress" to progress,
                    "downloadedBytes" to downloadedBytes,
                    "totalBytes" to totalBytes,
                    "speedBytesPerSec" to speedBytesPerSec,
                    "mirror" to mirror,
                    "error" to error,
                )
            )
        }
    }

    private data class ProbeResult(
        val mirrorBase: String,
        val resolvedUrl: String,
        val supportsRange: Boolean,
        val totalBytes: Long,
    )

    private fun probeMirror(urlStr: String, spec: ModelSpec): ProbeResult? {
        val conn = openConnectionWithRedirects(urlStr, rangeHeader = "bytes=0-0", connectTimeoutMs = 5500, readTimeoutMs = 8000)
        try {
            val code = conn.responseCode
            val resolved = conn.url.toString()
            if (code == 206) {
                val cr = conn.getHeaderField("Content-Range") ?: ""
                val total = cr.substringAfter('/', "").toLongOrNull() ?: spec.sizeBytes
                return ProbeResult(urlStr, resolved, total > 2_000_000L, total)
            }
            if (code in 200..299) {
                val len = conn.contentLengthLong.let { if (it > 0) it else spec.sizeBytes }
                val acceptRanges = (conn.getHeaderField("Accept-Ranges") ?: "").contains("bytes", ignoreCase = true)
                return ProbeResult(urlStr, resolved, acceptRanges && len > 2_000_000L, len)
            }
            return null
        } finally {
            conn.disconnect()
        }
    }

    private fun downloadModelAsyncWorker(spec: ModelSpec, cancelFlag: AtomicBoolean) {
        val target = modelFileFor(spec)
        if (target.exists() && target.length() > 1_000_000L) {
            emitModelProgress(spec.id, "completed", 1.0, target.length(), target.length(), 0L)
            return
        }
        val partFile = File(modelsDir, "${spec.fileName}.part")

        // Concurrent speed race across all mirrors to pick the fastest alive endpoint
        val ecs = ExecutorCompletionService<ProbeResult?>(chunkPool)
        val futures = spec.urls.map { url ->
            ecs.submit(Callable {
                if (cancelFlag.get()) return@Callable null
                try {
                    probeMirror(url, spec)
                } catch (t: Throwable) {
                    Log.w(TAG, "Probe failed for $url: ${t.message}")
                    null
                }
            })
        }

        val rankedProbes = mutableListOf<ProbeResult>()
        repeat(futures.size) {
            val f = runCatching { ecs.take().get() }.getOrNull()
            if (f != null) rankedProbes.add(f)
        }

        if (cancelFlag.get()) {
            partFile.delete()
            emitModelProgress(spec.id, "cancelled", 0.0, 0L, spec.sizeBytes)
            return
        }
        if (rankedProbes.isEmpty()) {
            emitModelProgress(spec.id, "error", 0.0, 0L, spec.sizeBytes, error = "All download mirrors unreachable")
            return
        }

        var lastError = "Download failed"
        for (probe in rankedProbes) {
            if (cancelFlag.get()) {
                partFile.delete()
                emitModelProgress(spec.id, "cancelled", 0.0, 0L, spec.sizeBytes)
                return
            }
            try {
                if (probe.supportsRange && probe.totalBytes > 2_000_000L) {
                    downloadParallelRanges(spec, probe, partFile, cancelFlag)
                } else {
                    downloadSingleStream(spec, probe.resolvedUrl, probe.totalBytes, partFile, cancelFlag)
                }
                if (cancelFlag.get()) {
                    partFile.delete()
                    emitModelProgress(spec.id, "cancelled", 0.0, 0L, spec.sizeBytes)
                    return
                }
                if (partFile.length() < 1_000_000L) {
                    lastError = "Downloaded file too small (${partFile.length()} bytes)"
                    partFile.delete()
                    continue
                }
                if (target.exists()) target.delete()
                if (!partFile.renameTo(target)) {
                    partFile.copyTo(target, overwrite = true)
                    partFile.delete()
                }
                emitModelProgress(
                    spec.id,
                    "completed",
                    1.0,
                    target.length(),
                    target.length(),
                    mirror = probe.mirrorBase,
                )
                return
            } catch (t: Throwable) {
                lastError = t.message ?: t.javaClass.simpleName
                Log.w(TAG, "Download error on ${probe.mirrorBase}: $lastError")
                partFile.delete()
            }
        }
        if (!cancelFlag.get()) {
            emitModelProgress(spec.id, "error", 0.0, 0L, spec.sizeBytes, error = lastError)
        }
    }

    private fun downloadParallelRanges(
        spec: ModelSpec,
        probe: ProbeResult,
        partFile: File,
        cancelFlag: AtomicBoolean,
    ) {
        val total = probe.totalBytes
        RandomAccessFile(partFile, "rw").use { raf ->
            raf.setLength(total)
        }

        val chunkCount = PARALLEL_CHUNKS
        val chunkSize = (total + chunkCount - 1) / chunkCount
        val written = AtomicLong(0L)
        val firstError = ConcurrentHashMap<Int, Throwable>()
        val done = AtomicBoolean(false)

        val progressFuture = chunkPool.submit {
            var lastBytes = 0L
            var lastTime = System.currentTimeMillis()
            var emaSpeed = 0L
            while (!done.get() && !cancelFlag.get()) {
                try {
                    Thread.sleep(150L)
                } catch (_: InterruptedException) {
                    break
                }
                val now = System.currentTimeMillis()
                val cur = written.get()
                val dt = max(1L, now - lastTime)
                val instSpeed = ((cur - lastBytes) * 1000L) / dt
                emaSpeed = if (emaSpeed == 0L) instSpeed else (emaSpeed * 6 + instSpeed * 4) / 10
                lastBytes = cur
                lastTime = now
                val p = (cur.toDouble() / total).coerceIn(0.0, 0.99)
                emitModelProgress(spec.id, "downloading", p, cur, total, emaSpeed, probe.mirrorBase)
            }
        }

        val workers = mutableListOf<Future<*>>()
        for (c in 0 until chunkCount) {
            val start = c * chunkSize
            val end = min(total - 1, (c + 1) * chunkSize - 1)
            if (start > end) continue
            workers.add(chunkPool.submit {
                var attempt = 0
                while (attempt < 3 && !cancelFlag.get()) {
                    attempt++
                    var chunkWrittenThisAttempt = 0L
                    try {
                        val rangeStart = start + chunkWrittenThisAttempt
                        val conn = openConnectionWithRedirects(
                            probe.resolvedUrl,
                            rangeHeader = "bytes=$rangeStart-$end",
                            connectTimeoutMs = 10_000,
                            readTimeoutMs = 30_000,
                        )
                        try {
                            val code = conn.responseCode
                            if (code != 206 && code != 200) {
                                throw IllegalStateException("HTTP $code on chunk $c")
                            }
                            BufferedInputStream(conn.inputStream, IO_BUF_SIZE).use { input ->
                                RandomAccessFile(partFile, "rw").use { raf ->
                                    raf.seek(start)
                                    val buf = ByteArray(IO_BUF_SIZE)
                                    var remaining = end - start + 1
                                    while (remaining > 0 && !cancelFlag.get()) {
                                        val toRead = min(buf.size.toLong(), remaining).toInt()
                                        val r = input.read(buf, 0, toRead)
                                        if (r <= 0) break
                                        raf.write(buf, 0, r)
                                        remaining -= r
                                        chunkWrittenThisAttempt += r
                                        written.addAndGet(r.toLong())
                                    }
                                    if (!cancelFlag.get() && remaining > 0) {
                                        throw IllegalStateException("Truncated chunk $c ($remaining left)")
                                    }
                                }
                            }
                            return@submit
                        } finally {
                            conn.disconnect()
                        }
                    } catch (t: Throwable) {
                        if (chunkWrittenThisAttempt > 0) {
                            written.addAndGet(-chunkWrittenThisAttempt)
                        }
                        if (attempt >= 3 || cancelFlag.get()) {
                            firstError[c] = t
                        }
                    }
                }
            })
        }

        try {
            workers.forEach { it.get() }
        } finally {
            done.set(true)
            progressFuture.cancel(true)
        }
        val err = firstError.values.firstOrNull()
        if (err != null) throw err
    }

    private fun downloadSingleStream(
        spec: ModelSpec,
        resolvedUrl: String,
        expectedTotal: Long,
        partFile: File,
        cancelFlag: AtomicBoolean,
    ) {
        val conn = openConnectionWithRedirects(resolvedUrl, connectTimeoutMs = 12_000, readTimeoutMs = 45_000)
        try {
            val code = conn.responseCode
            if (code !in 200..299) throw IllegalStateException("HTTP $code")
            val total = conn.contentLengthLong.let { if (it > 0) it else expectedTotal }
            BufferedInputStream(conn.inputStream, IO_BUF_SIZE).use { input ->
                FileOutputStream(partFile).use { output ->
                    val buf = ByteArray(IO_BUF_SIZE)
                    var written = 0L
                    var lastEmit = System.currentTimeMillis()
                    var lastBytes = 0L
                    var emaSpeed = 0L
                    while (!cancelFlag.get()) {
                        val read = input.read(buf)
                        if (read <= 0) break
                        output.write(buf, 0, read)
                        written += read
                        val now = System.currentTimeMillis()
                        if (now - lastEmit >= 150L || written == total) {
                            val dt = max(1L, now - lastEmit)
                            val instSpeed = ((written - lastBytes) * 1000L) / dt
                            emaSpeed = if (emaSpeed == 0L) instSpeed else (emaSpeed * 6 + instSpeed * 4) / 10
                            lastEmit = now
                            lastBytes = written
                            val p = if (total > 0) (written.toDouble() / total).coerceIn(0.0, 0.99) else 0.0
                            emitModelProgress(spec.id, "downloading", p, written, total, emaSpeed)
                        }
                    }
                    output.fd.sync()
                }
            }
        } finally {
            conn.disconnect()
        }
    }

    private fun openConnectionWithRedirects(
        startUrl: String,
        maxHops: Int = 8,
        rangeHeader: String? = null,
        connectTimeoutMs: Int = 12_000,
        readTimeoutMs: Int = 35_000,
    ): HttpURLConnection {
        var current = startUrl
        repeat(maxHops) {
            val conn = (URL(current).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = connectTimeoutMs
                readTimeout = readTimeoutMs
                setRequestProperty("User-Agent", "Zync-Android/3.2.0")
                if (rangeHeader != null) setRequestProperty("Range", rangeHeader)
            }
            val code = conn.responseCode
            if (code == 301 || code == 302 || code == 303 || code == 307 || code == 308) {
                val loc = conn.getHeaderField("Location")
                conn.disconnect()
                if (loc.isNullOrBlank()) throw IllegalStateException("Redirect missing Location header")
                current = URL(URL(current), loc).toString()
            } else {
                return conn
            }
        }
        throw IllegalStateException("Too many redirects")
    }

    private fun importModelSync(spec: ModelSpec, sourceFile: File): String? {
        if (!sourceFile.exists() || sourceFile.length() < 500_000L) {
            return "Invalid model file"
        }
        val tmp = File(modelsDir, "${spec.fileName}.import_tmp")
        try {
            sourceFile.copyTo(tmp, overwrite = true)
            val opts = OrtSession.SessionOptions().apply {
                addConfigEntry("mlas.disable_kleidiai", "1")
            }
            ortEnv.createSession(tmp.absolutePath, opts).use { session ->
                if (spec.isInpaint) {
                    val imgInfo = session.inputInfo["image"]?.info as? TensorInfo
                    val maskInfo = session.inputInfo["mask"]?.info as? TensorInfo
                    if (imgInfo == null || maskInfo == null || imgInfo.shape.size != 4 || maskInfo.shape.size != 4) {
                        return "Not a compatible LaMa ONNX inpaint model"
                    }
                } else {
                    if (session.inputInfo.isEmpty() || session.outputInfo.isEmpty()) {
                        return "Not a valid ONNX matting model"
                    }
                }
            }
            synchronized(this) {
                if (activeOrtModelId == spec.id) {
                    runCatching { activeOrtSession?.close() }
                    activeOrtSession = null
                    activeOrtModelId = null
                }
            }
            val target = modelFileFor(spec)
            if (target.exists()) target.delete()
            if (!tmp.renameTo(target)) {
                tmp.copyTo(target, overwrite = true)
                tmp.delete()
            }
            return null
        } catch (t: Throwable) {
            tmp.delete()
            return t.message ?: "Import failed"
        }
    }

    private fun getOrCreateSession(spec: ModelSpec): OrtSession {
        val file = modelFileFor(spec)
        if (!file.exists() || file.length() < 1_000_000L) {
            throw IllegalStateException("Model ${spec.id} is not downloaded")
        }
        synchronized(this) {
            if (activeOrtModelId == spec.id && activeOrtSession != null) {
                return activeOrtSession!!
            }
            runCatching { activeOrtSession?.close() }
            activeOrtSession = null
            activeOrtModelId = null

            val opts = OrtSession.SessionOptions().apply {
                addConfigEntry("mlas.disable_kleidiai", "1")
                runCatching { setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT) }
                val threads = min(4, max(2, Runtime.getRuntime().availableProcessors() / 2))
                runCatching { setIntraOpNumThreads(threads) }
                runCatching { setInterOpNumThreads(2) }
                runCatching { setMemoryPatternOptimization(true) }
            }
            val session = ortEnv.createSession(file.absolutePath, opts)
            activeOrtSession = session
            activeOrtModelId = spec.id
            return session
        }
    }

    private fun detectFaceMeshSync(imageBytes: ByteArray): Map<String, Any> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size, bounds)
        val srcW = bounds.outWidth
        val srcH = bounds.outHeight
        if (srcW <= 0 || srcH <= 0) return mapOf("faces" to emptyList<Any>())

        val maxSide = max(srcW, srcH)
        var sample = 1
        while (maxSide / (sample * 2) >= 720) sample *= 2
        val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
        val bmp = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size, decodeOpts)
            ?: return mapOf("faces" to emptyList<Any>())

        try {
            val detW = bmp.width.toFloat()
            val detH = bmp.height.toFloat()
            val options = FaceMeshDetectorOptions.Builder()
                .setUseCase(FaceMeshDetectorOptions.FACE_MESH)
                .build()
            val detector = FaceMeshDetection.getClient(options)
            val meshes = try {
                Tasks.await(detector.process(InputImage.fromBitmap(bmp, 0)))
            } finally {
                runCatching { detector.close() }
            }

            val sorted = meshes.sortedByDescending { it.boundingBox.width() * it.boundingBox.height() }
            val facesOut = mutableListOf<Map<String, Any>>()
            for (mesh in sorted.take(5)) {
                val ptByIdx = HashMap<Int, Pair<Float, Float>>(mesh.allPoints.size)
                for (pt in mesh.allPoints) {
                    ptByIdx[pt.index] = Pair(
                        (pt.position.x / detW).coerceIn(0f, 1f),
                        (pt.position.y / detH).coerceIn(0f, 1f),
                    )
                }
                val box = mesh.boundingBox
                val x0 = (box.left / detW).coerceIn(0f, 1f)
                val y0 = (box.top / detH).coerceIn(0f, 1f)
                val x1 = (box.right / detW).coerceIn(0f, 1f)
                val y1 = (box.bottom / detH).coerceIn(0f, 1f)

                fun extractPoly(indices: IntArray): List<Double> {
                    val list = mutableListOf<Double>()
                    for (idx in indices) {
                        val p = ptByIdx[idx] ?: continue
                        list.add(p.first.toDouble())
                        list.add(p.second.toDouble())
                    }
                    return list
                }

                fun pt2(idx: Int): List<Double> {
                    val p = ptByIdx[idx] ?: return emptyList()
                    return listOf(p.first.toDouble(), p.second.toDouble())
                }

                fun eyeCenterRadius(indices: IntArray): List<Double> {
                    var sx = 0f; var sy = 0f; var cnt = 0
                    var minX = 1f; var maxX = 0f; var minY = 1f; var maxY = 0f
                    for (idx in indices) {
                        val p = ptByIdx[idx] ?: continue
                        sx += p.first; sy += p.second; cnt++
                        minX = min(minX, p.first); maxX = max(maxX, p.first)
                        minY = min(minY, p.second); maxY = max(maxY, p.second)
                    }
                    if (cnt == 0) return emptyList()
                    val r = max(maxX - minX, maxY - minY) * 1.35f
                    return listOf((sx / cnt).toDouble(), (sy / cnt).toDouble(), r.toDouble())
                }

                val contour = extractPoly(FACE_CONTOUR)
                val browLeft = extractPoly(BROW_LEFT)
                val browRight = extractPoly(BROW_RIGHT)
                val eyeLeft = extractPoly(EYE_POLY_LEFT)
                val eyeRight = extractPoly(EYE_POLY_RIGHT)
                val outerLip = extractPoly(OUTER_LIPS)
                if (contour.size != FACE_CONTOUR.size * 2 ||
                    browLeft.size != BROW_LEFT.size * 2 ||
                    browRight.size != BROW_RIGHT.size * 2 ||
                    eyeLeft.size != EYE_POLY_LEFT.size * 2 ||
                    eyeRight.size != EYE_POLY_RIGHT.size * 2 ||
                    outerLip.size != OUTER_LIPS.size * 2 ||
                    min((x1 - x0) * detW, (y1 - y0) * detH) < 32f ||
                    contour.indices.step(2).count { i ->
                        contour[i] <= 0.0 || contour[i] >= 1.0 ||
                            contour[i + 1] <= 0.0 || contour[i + 1] >= 1.0
                    } > FACE_CONTOUR.size / 8
                ) continue

                val noseCenter = ptByIdx[4] ?: Pair((x0 + x1) * 0.5f, (y0 + y1) * 0.55f)
                facesOut.add(
                    mapOf(
                        "bbox" to listOf(x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble()),
                        "center" to listOf(noseCenter.first.toDouble(), noseCenter.second.toDouble()),
                        "leftEye" to eyeCenterRadius(EYE_LEFT_BOUNDS),
                        "rightEye" to eyeCenterRadius(EYE_RIGHT_BOUNDS),
                        "underEyeLeft" to extractPoly(UNDER_EYE_LEFT),
                        "underEyeRight" to extractPoly(UNDER_EYE_RIGHT),
                        "nasolabialLeft" to extractPoly(NASOLABIAL_LEFT),
                        "nasolabialRight" to extractPoly(NASOLABIAL_RIGHT),
                        "faceContour" to contour,
                        "browPolyLeft" to browLeft,
                        "browPolyRight" to browRight,
                        "eyePolyLeft" to eyeLeft,
                        "eyePolyRight" to eyeRight,
                        "outerLipPoly" to outerLip,
                        "teethPoly" to extractPoly(INNER_LIPS),
                        "jawLeft" to extractPoly(JAW_LEFT),
                        "jawRight" to extractPoly(JAW_RIGHT),
                        "chinTip" to pt2(152),
                        "foreheadTop" to pt2(10),
                        "noseWingLeft" to pt2(129),
                        "noseWingRight" to pt2(358),
                        "noseBridge" to pt2(6),
                    )
                )
            }
            return mapOf("faces" to facesOut)
        } finally {
            bmp.recycle()
        }
    }

    private fun runMattingSync(spec: ModelSpec, imageBytes: ByteArray, outFile: File): String {
        val rawBmp = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)
            ?: throw IllegalStateException("Cannot decode image for matting")
        val srcBmp = if (rawBmp.config == Bitmap.Config.ARGB_8888) rawBmp else {
            rawBmp.copy(Bitmap.Config.ARGB_8888, false).also { rawBmp.recycle() }
        }
        val origW = srcBmp.width
        val origH = srcBmp.height
        val dst = spec.trainedSize

        val scaled = Bitmap.createScaledBitmap(srcBmp, dst, dst, true)
        if (scaled !== srcBmp) srcBmp.recycle()

        val maskScaled = try {
            val session = getOrCreateSession(spec)
            val pixels = IntArray(dst * dst)
            scaled.getPixels(pixels, 0, dst, 0, 0, dst, dst)
            val plane = dst * dst
            val inputData = FloatArray(3 * plane)
            for (i in 0 until plane) {
                val p = pixels[i]
                val r = ((p shr 16) and 0xFF) / 255f
                val g = ((p shr 8) and 0xFF) / 255f
                val b = (p and 0xFF) / 255f
                when (spec.normMode) {
                    "minus1_to_1" -> {
                        inputData[i] = (r - 0.5f) / 0.5f
                        inputData[plane + i] = (g - 0.5f) / 0.5f
                        inputData[2 * plane + i] = (b - 0.5f) / 0.5f
                    }
                    "imagenet" -> {
                        inputData[i] = (r - 0.485f) / 0.229f
                        inputData[plane + i] = (g - 0.456f) / 0.224f
                        inputData[2 * plane + i] = (b - 0.406f) / 0.225f
                    }
                    else -> {
                        inputData[i] = r
                        inputData[plane + i] = g
                        inputData[2 * plane + i] = b
                    }
                }
            }

            val inputEntry = session.inputInfo.entries.first()
            val inputName = inputEntry.key
            val inputTensorInfo = inputEntry.value.info as? TensorInfo
            val shape = longArrayOf(1L, 3L, dst.toLong(), dst.toLong())
            val isFp16In = inputTensorInfo?.type == OnnxJavaType.FLOAT16

            val tensor = if (isFp16In) {
                val byteBuf = ByteBuffer.allocateDirect(inputData.size * 2).order(ByteOrder.nativeOrder())
                val sb = byteBuf.asShortBuffer()
                for (v in inputData) sb.put(floatToHalf(v))
                byteBuf.rewind()
                OnnxTensor.createTensor(ortEnv, byteBuf, shape, OnnxJavaType.FLOAT16)
            } else {
                OnnxTensor.createTensor(ortEnv, FloatBuffer.wrap(inputData), shape)
            }

            tensor.use {
                session.run(mapOf(inputName to tensor)).use { res ->
                    // Some BiRefNet exports emit multiple scales; pick the last highest-res tensor matching plane.
                    var chosen: OnnxTensor? = null
                    for (idx in 0 until res.size()) {
                        val t = res[idx] as? OnnxTensor ?: continue
                        chosen = t
                    }
                    val outTensor = chosen ?: throw IllegalStateException("Invalid matting output tensor")
                    val outType = (outTensor.info as? TensorInfo)?.type
                    val rawOut: FloatArray = if (outType == OnnxJavaType.FLOAT16) {
                        val bb = outTensor.byteBuffer.order(ByteOrder.nativeOrder())
                        val sb = bb.asShortBuffer()
                        FloatArray(sb.remaining()) { halfToFloat(sb.get()) }
                    } else {
                        val buf = outTensor.floatBuffer
                        FloatArray(buf.remaining()).also { buf.get(it) }
                    }

                    // Take the last plane-sized slice if multi-channel or direct [1,1,H,W]
                    val startOffset = if (rawOut.size >= plane) rawOut.size - plane else 0
                    var minV = Float.MAX_VALUE
                    var maxV = -Float.MAX_VALUE
                    for (k in startOffset until min(rawOut.size, startOffset + plane) step 37) {
                        minV = min(minV, rawOut[k])
                        maxV = max(maxV, rawOut[k])
                    }
                    val needSigmoid = minV < -0.15f || maxV > 1.15f
                    val maskPixels = IntArray(plane)
                    val copyLen = min(plane, rawOut.size - startOffset)
                    for (i in 0 until copyLen) {
                        val v = rawOut[startOffset + i]
                        val a01 = if (needSigmoid) (1f / (1f + exp(-v))) else v.coerceIn(0f, 1f)
                        val a = (a01 * 255f).roundToInt().coerceIn(0, 255)
                        maskPixels[i] = Color.argb(255, a, a, a)
                    }
                    Bitmap.createBitmap(maskPixels, dst, dst, Bitmap.Config.ARGB_8888)
                }
            }
        } finally {
            scaled.recycle()
        }

        val fullMask = if (maskScaled.width == origW && maskScaled.height == origH) {
            maskScaled
        } else {
            Bitmap.createScaledBitmap(maskScaled, origW, origH, true).also { maskScaled.recycle() }
        }
        try {
            outFile.parentFile?.mkdirs()
            FileOutputStream(outFile).use { fos ->
                fullMask.compress(Bitmap.CompressFormat.PNG, 100, fos)
            }
            return outFile.absolutePath
        } finally {
            fullMask.recycle()
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun readPortraitFaces(faceMap: Map<String, Any?>?): List<Map<String, Any?>> =
        (faceMap?.get("faces") as? List<Map<String, Any?>>).orEmpty()

    private fun facePolygons(faces: List<Map<String, Any?>>, vararg keys: String): FloatArray {
        val polygons = faces.flatMap { face ->
            keys.mapNotNull { key ->
                val raw = face[key] as? List<*> ?: return@mapNotNull null
                val points = raw.mapNotNull { (it as? Number)?.toFloat() }
                points.takeIf { it.size == raw.size && it.size >= 6 && it.size % 2 == 0 &&
                    it.all { point -> point.isFinite() && point in 0f..1f } }
            }
        }
        if (polygons.isEmpty()) return FloatArray(0)
        return buildList<Float> {
            add(polygons.size.toFloat())
            for (points in polygons) {
                add((points.size / 2).toFloat())
                addAll(points)
            }
        }.toFloatArray()
    }

    private fun skinProtectedPolygons(faces: List<Map<String, Any?>>): FloatArray =
        facePolygons(faces, "browPolyLeft", "browPolyRight", "eyePolyLeft", "eyePolyRight", "outerLipPoly")

    private fun packSkinMaskStrokes(strokes: List<*>?): FloatArray = buildList<Float> {
        for (raw in strokes.orEmpty().take(128)) {
            val map = raw as? Map<*, *> ?: continue
            val coordinates = map["points"] as? List<*> ?: continue
            if (coordinates.size !in 2..1024 || coordinates.size % 2 != 0) continue
            val points = coordinates.mapNotNull { (it as? Number)?.toFloat() }
            if (points.size != coordinates.size || points.any { !it.isFinite() || it !in 0f..1f }) continue
            val radius = (map["radius"] as? Number)?.toFloat() ?: continue
            if (!radius.isFinite() || radius !in 0.008f..0.09f) continue
            add(if (map["restores"] == true) 1f else 0f)
            add(radius)
            add((points.size / 2).toFloat())
            addAll(points)
        }
    }.toFloatArray()

    private fun applyRetouchSync(
        imageBytes: ByteArray,
        stateMap: Map<String, Any?>,
        faceMap: Map<String, Any?>?,
        jpegQuality: Int,
        lossless: Boolean,
    ): ByteArray {
        val decoded = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)
            ?: throw IllegalStateException("Unable to decode image")
        val bmp = if (decoded.config == Bitmap.Config.ARGB_8888) decoded else {
            decoded.copy(Bitmap.Config.ARGB_8888, false).also { decoded.recycle() }
        }
        val w = bmp.width
        val h = bmp.height
        var rgba = bitmapToRgbaBytes(bmp)
        bmp.recycle()

        // 1. Erase / Spot-Heal strokes (Multi-Scale PatchMatch for fastTelea & LaMa for aiLama)
        @Suppress("UNCHECKED_CAST")
        val eraseOps = (stateMap["eraseOps"] as? List<Map<String, Any?>>) ?: emptyList()
        if (eraseOps.isNotEmpty()) {
            val fastOps = eraseOps.filter { (it["engine"] as? String) != "aiLama" }
            val aiOps = eraseOps.filter { (it["engine"] as? String) == "aiLama" }

            if (fastOps.isNotEmpty()) {
                val mask = rasterizeEraseMask(w, h, fastOps)
                rgba = nativeTeleaInpaint(rgba, mask, w, h, 0) ?: rgba
            }
            if (aiOps.isNotEmpty()) {
                val lamaSpec = MODEL_SPECS["lama_fast"]
                if (lamaSpec != null && modelFileFor(lamaSpec).exists()) {
                    val mask = rasterizeEraseMask(w, h, aiOps)
                    rgba = runLaMaLocalContext(lamaSpec, rgba, mask, w, h) ?: rgba
                } else {
                    val mask = rasterizeEraseMask(w, h, aiOps)
                    rgba = nativeTeleaInpaint(rgba, mask, w, h, 0) ?: rgba
                }
            }
        }

        val portraitIntensity = ((stateMap["portraitIntensity"] as? Number)?.toFloat() ?: 1f)
            .coerceIn(0f, 1f)
        fun portraitValue(key: String): Float =
            ((stateMap[key] as? Number)?.toFloat() ?: 0f).coerceIn(0f, 1f) * portraitIntensity

        // 2. Liquify warps (ML Kit auto faceSlim/chinShrink/eyeEnlarge/noseSlim + manual strokes)
        val faceSlim = portraitValue("faceSlim")
        val chinShrink = portraitValue("chinShrink")
        val eyeEnlarge = portraitValue("eyeEnlarge")
        val noseSlim = portraitValue("noseSlim")
        @Suppress("UNCHECKED_CAST")
        val manualLiquify = (stateMap["liquifyStrokes"] as? List<Map<String, Any?>>) ?: emptyList()

        val liquifyFloats = mutableListOf<Float>()
        @Suppress("UNCHECKED_CAST")
        val faces = readPortraitFaces(faceMap)

        if (faces.isNotEmpty()) {
            for (face in faces) {
                @Suppress("UNCHECKED_CAST")
                val bbox = (face["bbox"] as? List<Number>)?.map { it.toFloat() } ?: continue
                @Suppress("UNCHECKED_CAST")
                val center = (face["center"] as? List<Number>)?.map { it.toFloat() } ?: continue
                if (bbox.size < 4 || center.size < 2) continue
                val faceWidth = max(0.05f, bbox[2] - bbox[0])

                if (faceSlim > 0.01f) {
                    val radiusNorm = (faceWidth * 0.44f).coerceIn(0.05f, 0.30f)
                    val maxDelta = faceWidth * 0.068f * faceSlim
                    for (key in listOf("jawLeft", "jawRight")) {
                        @Suppress("UNCHECKED_CAST")
                        val jawPts = (face[key] as? List<Number>)?.map { it.toFloat() } ?: continue
                        var i = 0
                        while (i + 1 < jawPts.size) {
                            val jx = jawPts[i]
                            val jy = jawPts[i + 1]
                            val dx = center[0] - jx
                            val dy = (center[1] + faceWidth * 0.08f) - jy
                            val len = max(1e-4f, hypot(dx, dy))
                            val ex = (jx + dx / len * maxDelta).coerceIn(0f, 1f)
                            val ey = (jy + dy / len * maxDelta * 0.55f).coerceIn(0f, 1f)
                            liquifyFloats.add(0f) // push
                            liquifyFloats.add(jx)
                            liquifyFloats.add(jy)
                            liquifyFloats.add(ex)
                            liquifyFloats.add(ey)
                            liquifyFloats.add(radiusNorm)
                            liquifyFloats.add(1.0f)
                            i += 2
                        }
                    }
                }

                if (chinShrink > 0.01f) {
                    @Suppress("UNCHECKED_CAST")
                    val chinTip = (face["chinTip"] as? List<Number>)?.map { it.toFloat() }
                    if (chinTip != null && chinTip.size >= 2) {
                        val delta = faceWidth * 0.06f * chinShrink
                        liquifyFloats.add(0f) // push chin slightly up
                        liquifyFloats.add(chinTip[0])
                        liquifyFloats.add(chinTip[1])
                        liquifyFloats.add(chinTip[0])
                        liquifyFloats.add((chinTip[1] - delta).coerceIn(0f, 1f))
                        liquifyFloats.add((faceWidth * 0.38f).coerceIn(0.05f, 0.25f))
                        liquifyFloats.add(1.0f)
                    }
                    // Subtle overall face-width pinch centered on lower face
                    liquifyFloats.add(1f)
                    liquifyFloats.add(center[0])
                    liquifyFloats.add((center[1] + faceWidth * 0.14f).coerceIn(0f, 1f))
                    liquifyFloats.add(center[0])
                    liquifyFloats.add(center[1])
                    liquifyFloats.add((faceWidth * 0.65f).coerceIn(0.08f, 0.45f))
                    liquifyFloats.add((chinShrink * 0.45f).coerceIn(0f, 1f))
                }

                if (eyeEnlarge > 0.01f) {
                    for (key in listOf("leftEye", "rightEye")) {
                        @Suppress("UNCHECKED_CAST")
                        val eye = (face[key] as? List<Number>)?.map { it.toFloat() } ?: continue
                        if (eye.size < 3) continue
                        val rad = (eye[2] * 1.15f).coerceIn(0.025f, 0.14f)
                        liquifyFloats.add(2f) // bloat
                        liquifyFloats.add(eye[0])
                        liquifyFloats.add(eye[1])
                        liquifyFloats.add(eye[0])
                        liquifyFloats.add(eye[1])
                        liquifyFloats.add(rad)
                        liquifyFloats.add((eyeEnlarge * 0.90f).coerceIn(0f, 1f))
                    }
                }

                if (noseSlim > 0.01f) {
                    @Suppress("UNCHECKED_CAST")
                    val nL = (face["noseWingLeft"] as? List<Number>)?.map { it.toFloat() }
                    @Suppress("UNCHECKED_CAST")
                    val nR = (face["noseWingRight"] as? List<Number>)?.map { it.toFloat() }
                    if (nL != null && nL.size >= 2 && nR != null && nR.size >= 2) {
                        val noseW = max(0.02f, abs(nR[0] - nL[0]))
                        val nMidX = (nL[0] + nR[0]) * 0.5f
                        val delta = noseW * 0.16f * noseSlim
                        val rad = (noseW * 0.95f).coerceIn(0.02f, 0.12f)
                        // Push left wing inward
                        liquifyFloats.addAll(listOf(0f, nL[0], nL[1], nL[0] + delta, nL[1], rad, 1f))
                        // Push right wing inward
                        liquifyFloats.addAll(listOf(0f, nR[0], nR[1], nR[0] - delta, nR[1], rad, 1f))
                        // Subtle nasal bridge pinch
                        liquifyFloats.addAll(listOf(1f, nMidX, (nL[1] + nR[1]) * 0.5f, nMidX, nL[1], rad * 1.2f, noseSlim * 0.4f))
                    }
                }
            }
        }

        for (st in manualLiquify) {
            val modeStr = st["mode"] as? String ?: "push"
            val modeCode = when (modeStr) {
                "pinch" -> 1f
                "bloat" -> 2f
                else -> 0f
            }
            liquifyFloats.add(modeCode)
            liquifyFloats.add((st["startX"] as? Number)?.toFloat() ?: 0.5f)
            liquifyFloats.add((st["startY"] as? Number)?.toFloat() ?: 0.5f)
            liquifyFloats.add((st["endX"] as? Number)?.toFloat() ?: 0.5f)
            liquifyFloats.add((st["endY"] as? Number)?.toFloat() ?: 0.5f)
            liquifyFloats.add((st["radiusNorm"] as? Number)?.toFloat() ?: 0.12f)
            liquifyFloats.add((st["strength"] as? Number)?.toFloat() ?: 0.5f)
        }
        // 3. 10-channel Skin & Facial Retouch
        val skinSmooth = portraitValue("skinSmooth")
        val skinWhiten = portraitValue("skinWhiten")
        val skinRosy = portraitValue("skinRosy")
        val shineReduction = portraitValue("shineReduction")
        val denoise = portraitValue("denoise")
        val darkCircle = portraitValue("darkCircle")
        val nasolabial = portraitValue("nasolabial")
        val eyeBrighten = portraitValue("eyeBrighten")
        val teethWhiten = portraitValue("teethWhiten")
        val lipEnhance = portraitValue("lipEnhance")

        val skinParams = floatArrayOf(
            skinSmooth,
            skinWhiten,
            skinRosy,
            shineReduction,
            denoise,
            darkCircle,
            nasolabial,
            eyeBrighten,
            teethWhiten,
            lipEnhance,
            portraitValue("blemishFade"),
        )
        if (skinParams.any { it > 0.01f }) {
            rgba = nativeSkinRetouch(
                rgba,
                w,
                h,
                skinParams,
                facePolygons(faces, "faceContour"),
                skinProtectedPolygons(faces),
                packSkinMaskStrokes(stateMap["skinMaskStrokes"] as? List<*>),
                facePolygons(faces, "underEyeLeft", "underEyeRight"),
                facePolygons(faces, "nasolabialLeft", "nasolabialRight"),
                facePolygons(faces, "eyePolyLeft", "eyePolyRight"),
                facePolygons(faces, "outerLipPoly"),
                facePolygons(faces, "teethPoly"),
            ) ?: rgba
        }

        // Finish local color and texture edits in mesh coordinates before
        // warping both the original pixels and the applied corrections.
        if (liquifyFloats.size >= 7) {
            rgba = nativeLiquifyWarp(rgba, w, h, liquifyFloats.toFloatArray()) ?: rgba
        }

        // 4. Matte Compositing (Bokeh / Exposure split / Background swap)
        val matteMaskPath = stateMap["matteMaskPath"] as? String
        val bokehStrength = (stateMap["bokehStrength"] as? Number)?.toFloat() ?: 0f
        val subjectExp = (stateMap["subjectExposure"] as? Number)?.toFloat() ?: 0f
        val bgExp = (stateMap["bgExposure"] as? Number)?.toFloat() ?: 0f
        val bgModeStr = stateMap["bgMode"] as? String ?: "bokeh"
        var encodePng = lossless

        if (!matteMaskPath.isNullOrBlank()) {
            val maskFile = File(matteMaskPath)
            if (maskFile.exists() && (bokehStrength > 0.01f || abs(subjectExp) > 0.01f ||
                    abs(bgExp) > 0.01f || bgModeStr != "bokeh")
            ) {
                val matteAlpha = loadScaledMatteAlpha(maskFile, w, h)
                if (matteAlpha != null) {
                    val (bgModeCode, bgColorArgb) = when (bgModeStr) {
                        "solidWhite" -> 1 to Color.WHITE
                        "solidGray" -> 1 to Color.rgb(228, 230, 234)
                        "solidBlue" -> 1 to Color.rgb(67, 142, 219)
                        "transparent" -> {
                            encodePng = true
                            2 to 0
                        }
                        else -> 0 to 0
                    }
                    val bokehPx = if (bgModeCode == 0) {
                        (bokehStrength * min(w, h) * 0.022f).roundToInt().coerceIn(0, 48)
                    } else 0
                    rgba = nativeCompositeMatte(
                        rgba,
                        matteAlpha,
                        w,
                        h,
                        bokehPx,
                        subjectExp,
                        bgExp,
                        bgModeCode,
                        bgColorArgb,
                    ) ?: rgba
                }
            }
        }

        val outBmp = rgbaBytesToBitmap(rgba, w, h)
        return try {
            val baos = ByteArrayOutputStream()
            val fmt = if (encodePng) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG
            outBmp.compress(fmt, if (encodePng) 100 else jpegQuality.coerceIn(75, 100), baos)
            baos.toByteArray()
        } finally {
            outBmp.recycle()
        }
    }

    private fun rasterizeEraseMask(w: Int, h: Int, ops: List<Map<String, Any?>>): ByteArray {
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val strokePaint = Paint().apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            isAntiAlias = false
        }
        val fillPaint = Paint().apply {
            color = Color.WHITE
            style = Paint.Style.FILL
            isAntiAlias = false
        }
        val minDim = min(w, h).toFloat()
        for (op in ops) {
            val isLasso = (op["isLasso"] as? Boolean) ?: false
            val rNorm = (op["brushRadiusNorm"] as? Number)?.toFloat() ?: 0.03f
            val rPx = max(4f, rNorm * minDim * 2f)
            strokePaint.strokeWidth = rPx
            @Suppress("UNCHECKED_CAST")
            val pts = (op["points"] as? List<Number>)?.map { it.toFloat() } ?: continue
            if (pts.size < 2) continue
            if (pts.size < 4) {
                canvas.drawCircle(pts[0] * w, pts[1] * h, rPx * 0.5f, fillPaint)
                continue
            }
            val path = Path()
            path.moveTo(pts[0] * w, pts[1] * h)
            var i = 2
            while (i + 1 < pts.size) {
                path.lineTo(pts[i] * w, pts[i + 1] * h)
                i += 2
            }
            if (isLasso) {
                path.close()
                canvas.drawPath(path, fillPaint)
            } else {
                canvas.drawPath(path, strokePaint)
            }
        }
        val pixels = IntArray(w * h)
        bmp.getPixels(pixels, 0, w, 0, 0, w, h)
        bmp.recycle()
        return ByteArray(w * h) {
            if (((pixels[it] shr 16) and 0xFF) > 127) 255.toByte() else 0
        }
    }

    private fun runLaMaLocalContext(
        spec: ModelSpec,
        rgba: ByteArray,
        maskAlpha: ByteArray,
        w: Int,
        h: Int,
    ): ByteArray? {
        var minX = w; var minY = h; var maxX = -1; var maxY = -1
        for (y in 0 until h) {
            val rowOff = y * w
            for (x in 0 until w) {
                if ((maskAlpha[rowOff + x].toInt() and 0xFF) > 127) {
                    if (x < minX) minX = x
                    if (x > maxX) maxX = x
                    if (y < minY) minY = y
                    if (y > maxY) maxY = y
                }
            }
        }
        if (maxX < minX) return rgba

        val boxW = maxX - minX + 1
        val boxH = maxY - minY + 1
        val side = min(max(w, h), max(512, (max(boxW, boxH) * 2.5f).roundToInt()))
        val cx = (minX + maxX) / 2
        val cy = (minY + maxY) / 2
        val cropW = min(w, side)
        val cropH = min(h, side)
        val x0 = (cx - cropW / 2).coerceIn(0, max(0, w - cropW))
        val y0 = (cy - cropH / 2).coerceIn(0, max(0, h - cropH))

        val cropPixels = IntArray(cropW * cropH)
        val maskCropPixels = IntArray(cropW * cropH)
        for (y in 0 until cropH) {
            val sy = y0 + y
            for (x in 0 until cropW) {
                val si = sy * w + (x0 + x)
                val o = si * 4
                val r = rgba[o].toInt() and 0xFF
                val g = rgba[o + 1].toInt() and 0xFF
                val b = rgba[o + 2].toInt() and 0xFF
                cropPixels[y * cropW + x] = Color.rgb(r, g, b)
                val m = if ((maskAlpha[si].toInt() and 0xFF) > 127) 255 else 0
                maskCropPixels[y * cropW + x] = Color.rgb(m, m, m)
            }
        }

        val cropBmp = Bitmap.createBitmap(cropPixels, cropW, cropH, Bitmap.Config.ARGB_8888)
        val maskCropBmp = Bitmap.createBitmap(maskCropPixels, cropW, cropH, Bitmap.Config.ARGB_8888)
        val inImg = Bitmap.createScaledBitmap(cropBmp, 512, 512, true)
        val inMask = Bitmap.createScaledBitmap(maskCropBmp, 512, 512, false)
        cropBmp.recycle()
        maskCropBmp.recycle()

        val resultPatch: Bitmap
        try {
            val session = getOrCreateSession(spec)
            val plane = 512 * 512
            val imgPx = IntArray(plane)
            val mskPx = IntArray(plane)
            inImg.getPixels(imgPx, 0, 512, 0, 0, 512, 512)
            inMask.getPixels(mskPx, 0, 512, 0, 0, 512, 512)

            val imgData = FloatArray(3 * plane)
            val mskData = FloatArray(plane)
            val binaryMask = BooleanArray(plane) { ((mskPx[it] shr 16) and 0xFF) > 127 }
            val dilatedMask = BooleanArray(plane)
            for (y in 0 until 512) {
                for (x in 0 until 512) {
                    var hit = false
                    for (dy in -3..3) {
                        val ny = y + dy
                        if (ny !in 0 until 512) continue
                        for (dx in -3..3) {
                            val nx = x + dx
                            if (nx in 0 until 512 && binaryMask[ny * 512 + nx]) {
                                hit = true
                                break
                            }
                        }
                        if (hit) break
                    }
                    dilatedMask[y * 512 + x] = hit
                }
            }

            for (i in 0 until plane) {
                val p = imgPx[i]
                imgData[i] = ((p shr 16) and 0xFF) / 255f
                imgData[plane + i] = ((p shr 8) and 0xFF) / 255f
                imgData[2 * plane + i] = (p and 0xFF) / 255f
                mskData[i] = if (dilatedMask[i]) 1f else 0f
            }

            val imgTensor = OnnxTensor.createTensor(ortEnv, FloatBuffer.wrap(imgData), longArrayOf(1L, 3L, 512L, 512L))
            val mskTensor = OnnxTensor.createTensor(ortEnv, FloatBuffer.wrap(mskData), longArrayOf(1L, 1L, 512L, 512L))
            resultPatch = imgTensor.use {
                mskTensor.use {
                    session.run(mapOf("image" to imgTensor, "mask" to mskTensor)).use { res ->
                        val outTensor = res[0] as? OnnxTensor
                            ?: throw IllegalStateException("LaMa output is not OnnxTensor")
                        val buf = outTensor.floatBuffer
                        val data = FloatArray(buf.remaining())
                        buf.get(data)
                        var maxSample = 0f
                        for (k in data.indices step 97) maxSample = max(maxSample, data[k])
                        val scale = if (maxSample <= 1.5f) 255f else 1f
                        val outPx = IntArray(plane)
                        for (i in 0 until plane) {
                            val r = (data[i] * scale).roundToInt().coerceIn(0, 255)
                            val g = (data[plane + i] * scale).roundToInt().coerceIn(0, 255)
                            val b = (data[2 * plane + i] * scale).roundToInt().coerceIn(0, 255)
                            outPx[i] = Color.rgb(r, g, b)
                        }
                        Bitmap.createBitmap(outPx, 512, 512, Bitmap.Config.ARGB_8888)
                    }
                }
            }
        } finally {
            inImg.recycle()
            inMask.recycle()
        }

        val fullPatch = Bitmap.createScaledBitmap(resultPatch, cropW, cropH, true)
        resultPatch.recycle()
        val patchPx = IntArray(cropW * cropH)
        fullPatch.getPixels(patchPx, 0, cropW, 0, 0, cropW, cropH)
        fullPatch.recycle()

        val featherRad = max(3, min(14, (max(cropW, cropH) * 0.012f).roundToInt()))
        val bx0 = max(x0, minX - featherRad) - x0
        val by0 = max(y0, minY - featherRad) - y0
        val bx1 = min(x0 + cropW - 1, maxX + featherRad) - x0
        val by1 = min(y0 + cropH - 1, maxY + featherRad) - y0
        val bw = bx1 - bx0 + 1
        val bh = by1 - by0 + 1
        val hBlur = FloatArray(bw * bh)
        val featherMask = FloatArray(bw * bh)
        val invK = 1f / (2 * featherRad + 1)
        for (ry in 0 until bh) {
            val sy = y0 + by0 + ry
            for (rx in 0 until bw) {
                val sx = x0 + bx0 + rx
                var sum = 0f
                for (dx in -featherRad..featherRad) {
                    val nx = (sx + dx).coerceIn(0, w - 1)
                    if ((maskAlpha[sy * w + nx].toInt() and 0xFF) > 127) sum += 1f
                }
                hBlur[ry * bw + rx] = sum * invK
            }
        }
        for (rx in 0 until bw) {
            for (ry in 0 until bh) {
                var sum = 0f
                for (dy in -featherRad..featherRad) {
                    val ny = (ry + dy).coerceIn(0, bh - 1)
                    sum += hBlur[ny * bw + rx]
                }
                featherMask[ry * bw + rx] = sum * invK
            }
        }

        val out = rgba.copyOf()
        for (ry in 0 until bh) {
            val cy = by0 + ry
            val sy = y0 + cy
            for (rx in 0 until bw) {
                val cx = bx0 + rx
                val sx = x0 + cx
                val si = sy * w + sx
                val direct = (maskAlpha[si].toInt() and 0xFF) > 127
                val weight = if (direct) 1f else (featherMask[ry * bw + rx] * 2.2f).coerceIn(0f, 1f)
                if (weight > 0.01f) {
                    val p = patchPx[cy * cropW + cx]
                    val pr = (p shr 16) and 0xFF
                    val pg = (p shr 8) and 0xFF
                    val pb = p and 0xFF
                    val o = si * 4
                    out[o] = (((rgba[o].toInt() and 0xFF) * (1f - weight) + pr * weight)).roundToInt().coerceIn(0, 255).toByte()
                    out[o + 1] = (((rgba[o + 1].toInt() and 0xFF) * (1f - weight) + pg * weight)).roundToInt().coerceIn(0, 255).toByte()
                    out[o + 2] = (((rgba[o + 2].toInt() and 0xFF) * (1f - weight) + pb * weight)).roundToInt().coerceIn(0, 255).toByte()
                }
            }
        }
        return out
    }

    private fun loadScaledMatteAlpha(maskFile: File, targetW: Int, targetH: Int): ByteArray? {
        val raw = BitmapFactory.decodeFile(maskFile.absolutePath) ?: return null
        val scaled = if (raw.width == targetW && raw.height == targetH) {
            raw
        } else {
            Bitmap.createScaledBitmap(raw, targetW, targetH, true).also { raw.recycle() }
        }
        val px = IntArray(targetW * targetH)
        scaled.getPixels(px, 0, targetW, 0, 0, targetW, targetH)
        scaled.recycle()
        return ByteArray(px.size) { ((px[it] shr 16) and 0xFF).toByte() }
    }

    private fun bitmapToRgbaBytes(bmp: Bitmap): ByteArray {
        val buf = ByteBuffer.allocate(bmp.byteCount)
        bmp.copyPixelsToBuffer(buf)
        return buf.array()
    }

    private fun rgbaBytesToBitmap(rgba: ByteArray, w: Int, h: Int): Bitmap {
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        bmp.copyPixelsFromBuffer(ByteBuffer.wrap(rgba))
        return bmp
    }
}
