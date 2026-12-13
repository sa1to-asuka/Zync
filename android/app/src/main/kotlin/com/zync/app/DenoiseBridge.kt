package com.zync.app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.BatteryManager
import android.os.Build
import android.os.Process
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.min

/** Official SCUNet real-photo PSNR weights, tiled at original resolution.
 * CPU EP is deliberate: no unsupported GPU/NNAPI operator fallback claims.
 * Tile origins align to the 64px network hierarchy. Inner 320px regions
 * overlap by 64px and blend with a tapered window to suppress seams.
 * Output is a disk-backed RGBA buffer, never a full-resolution float tensor.
 */
class DenoiseBridge(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    companion object {
        const val MODEL_ID = "scunet-color-real-psnr"
        private const val MODEL_SHA = "29d5cdecd49a635624d7b49c92eb9ee099fd9e87061fdd1899711705b9760f8e"
        private const val TILE = 384
        private const val HALO = 32
        private const val CORE = TILE - HALO * 2
        private const val STRIDE = 256
    }
    private val channel = MethodChannel(messenger, "com.zync.app/denoise")
    private val events = EventChannel(messenger, "com.zync.app/denoise_events")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val generation = AtomicLong()
    @Volatile private var disposed = false
    private var sink: EventChannel.EventSink? = null
    private var session: OrtSession? = null
    private val runLock = Any()
    private var activeRun: OrtSession.RunOptions? = null
    private val power by lazy { context.getSystemService(Context.POWER_SERVICE) as PowerManager }
    private val thermal = DenoiseThermalPolicy()
    private var thermalSampleAt = -10000L
    private var batteryCelsius: Float? = null
    private val environment by lazy { OrtEnvironment.getEnvironment() }

    init { channel.setMethodCallHandler(this); events.setStreamHandler(this) }
    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
    override fun onCancel(arguments: Any?) { sink = null }
    private fun emit(job: Long, stage: String, progress: Double) {
        main.post { if (!disposed && job == generation.get()) sink?.success(mapOf("stage" to stage, "progress" to progress)) }
    }
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "getModelStatus" -> result.success(mapOf("modelId" to MODEL_ID, "backend" to "onnx-cpu", "sha256" to MODEL_SHA))
            "cancel" -> { cancelActive(); result.success(null) }
            "runFull" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.isEmpty()) { result.error("INVALID_INPUT", "Empty image", null); return }
                cancelActive()
                val job = generation.get()
                val rawWidth = call.argument<Int>("width") ?: 0
                val rawHeight = call.argument<Int>("height") ?: 0
                executor.execute {
                    Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
                    var output: File? = null
                    var bitmap: Bitmap? = null
                    var wakeLock: PowerManager.WakeLock? = null
                    try {
                        val start = System.nanoTime()
                        checkJob(job)
                        awaitThermalBudget(job, 0.0)
                        wakeLock = (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
                            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Zync:Denoise").apply {
                                acquire(2 * 60 * 60 * 1000L)
                            }
                        emit(job, "model", 0.0)
                        val net = loadModel()
                        checkJob(job)
                        bitmap = if (rawWidth > 0 && rawHeight > 0) {
                            check(bytes.size.toLong() == rawWidth.toLong() * rawHeight * 4) { "Incomplete RAW pixels" }
                            Bitmap.createBitmap(rawWidth, rawHeight, Bitmap.Config.ARGB_8888).apply {
                                copyPixelsFromBuffer(ByteBuffer.wrap(bytes))
                            }
                        } else decodeOriented(bytes)
                        val image = bitmap
                        val width = image.width; val height = image.height
                        output = File.createTempFile("zync_scunet_", ".rgba", context.cacheDir)
                        val pixels = IntArray(TILE * TILE)
                        val input = ByteBuffer.allocateDirect(3 * TILE * TILE * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
                        val values = ByteBuffer.allocateDirect(3 * TILE * TILE * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
                        val row = ByteArray(width * 4)
                        val window = FloatArray(CORE) { i -> min(1f, min((i + 1) / 64f, (CORE - i) / 64f)) }
                        val xs = (-64 until width - HALO step STRIDE).toList()
                        val ys = (-64 until height - HALO step STRIDE).toList()
                        fun weights(size: Int, origins: List<Int>): FloatArray {
                            val sums = FloatArray(size)
                            for (origin in origins) for (i in 0 until CORE) {
                                val coordinate = origin + HALO + i
                                if (coordinate in 0 until size) sums[coordinate] += window[i]
                            }
                            return sums
                        }
                        val weightsX = weights(width, xs); val weightsY = weights(height, ys)
                        // A scanline ring bounds accumulation memory independently of height.
                        val accumulation = FloatArray(TILE * width * 3)
                        val tileCount = xs.size * ys.size
                        var done = 0
                        var flushed = 0
                        var inferenceTimeMs = 0L
                        OnnxTensor.createTensor(environment, input, longArrayOf(1, 3, TILE.toLong(), TILE.toLong())).use { tensor ->
                        OnnxTensor.createTensor(environment, values, longArrayOf(1, 3, TILE.toLong(), TILE.toLong())).use { outputTensor ->
                        RandomAccessFile(output, "rw").use { file ->
                            file.setLength(width.toLong() * height * 4)
                            fun flushRows(end: Int) {
                                while (flushed < end) {
                                    checkJob(job)
                                    val offset = (flushed % TILE) * width * 3
                                    for (x in 0 until width) {
                                        val weight = weightsX[x] * weightsY[flushed]
                                        for (c in 0..2) {
                                            val index = offset + x * 3 + c
                                            row[x * 4 + c] = (accumulation[index] / weight).coerceIn(0f, 255f).toInt().toByte()
                                            accumulation[index] = 0f
                                        }
                                        row[x * 4 + 3] = 255.toByte()
                                    }
                                    file.write(row)
                                    flushed++
                                }
                            }
                            for (top in ys) {
                            for (left in xs) {
                                checkJob(job)
                                awaitThermalBudget(job, done.toDouble() / tileCount)
                                val tileStart = SystemClock.elapsedRealtime()
                                // Clamp padding matches the upstream ReplicationPad2d.
                                val sx = left.coerceAtLeast(0)
                                val sy = top.coerceAtLeast(0)
                                val ex = min(width, left + TILE)
                                val ey = min(height, top + TILE)
                                val patchWidth = ex - sx; val patchHeight = ey - sy
                                image.getPixels(pixels, 0, patchWidth, sx, sy, patchWidth, patchHeight)
                                for (y in 0 until TILE) for (x in 0 until TILE) {
                                    val px = (left + x).coerceIn(0, width - 1) - sx
                                    val py = (top + y).coerceIn(0, height - 1) - sy
                                    val color = pixels[py * patchWidth + px]
                                    val index = y * TILE + x
                                    input.put(index, ((color ushr 16) and 255) / 255f)
                                    input.put(TILE * TILE + index, ((color ushr 8) and 255) / 255f)
                                    input.put(2 * TILE * TILE + index, (color and 255) / 255f)
                                }
                                OrtSession.RunOptions().use { run ->
                                    synchronized(runLock) { checkJob(job); activeRun = run }
                                    try {
                                    net.run(mapOf("input" to tensor), emptySet(), mapOf("output" to outputTensor), run).use {
                                        checkJob(job)
                                        for (y in maxOf(0, top + HALO) until min(height, top + TILE - HALO)) {
                                            val wy = window[y - top - HALO]
                                            for (x in maxOf(0, left + HALO) until min(width, left + TILE - HALO)) {
                                                val index = (y - top) * TILE + x - left
                                                val weight = wy * window[x - left - HALO]
                                                val offset = ((y % TILE) * width + x) * 3
                                                for (c in 0..2) accumulation[offset + c] += values.get(c * TILE * TILE + index).coerceIn(0f, 1f) * 255f * weight
                                            }
                                        }
                                    }
                                    } finally { synchronized(runLock) { activeRun = null } }
                                }
                                val computeMs = SystemClock.elapsedRealtime() - tileStart
                                inferenceTimeMs += computeMs
                                emit(job, "inference", (++done).toDouble() / tileCount)
                                if (done < tileCount) {
                                    val budget = thermalDecision()
                                    if (budget.pause) awaitThermalBudget(job, done.toDouble() / tileCount)
                                    else if (budget.dutyCycle < 1.0) {
                                        emit(job, "thermal-limited", done.toDouble() / tileCount)
                                        rest(job, budget.restMs(computeMs))
                                    }
                                }
                            }
                            flushRows(min(height, top + STRIDE + HALO).coerceAtLeast(0))
                            }
                            flushRows(height)
                        }
                        }
                        }
                        checkJob(job)
                        val payload = mapOf("outputPath" to output!!.absolutePath, "width" to width, "height" to height,
                            "modelId" to MODEL_ID, "processingTimeMs" to (System.nanoTime() - start) / 1000000,
                            "inferenceTimeMs" to inferenceTimeMs, "tileCount" to tileCount, "tileSize" to TILE, "isFallback" to false)
                        main.post {
                            if (disposed || job != generation.get()) {
                                output?.delete(); result.error("CANCELLED", "Cancelled", null)
                            } else result.success(payload)
                        }
                    } catch (t: Throwable) {
                        output?.delete()
                        main.post { result.error(if (job != generation.get()) "CANCELLED" else "DENOISE_FAILED", t.message ?: t.toString(), null) }
                    } finally {
                        bitmap?.recycle()
                        wakeLock?.let { if (it.isHeld) it.release() }
                    }
                }
            }
            "encodeJpeg" -> {
                val bytes = call.argument<ByteArray>("rgba")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val quality = (call.argument<Int>("quality") ?: 95).coerceIn(1, 100)
                if (width <= 0 || height <= 0 || bytes == null || bytes.size.toLong() != width.toLong() * height * 4) {
                    result.error("INVALID_PIXELS", "Invalid RGBA image", null); return
                }
                executor.execute {
                    try {
                        val image = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                        val encoded = try {
                            image.copyPixelsFromBuffer(ByteBuffer.wrap(bytes))
                            ByteArrayOutputStream().use { stream ->
                                check(image.compress(Bitmap.CompressFormat.JPEG, quality, stream)); stream.toByteArray()
                            }
                        } finally { image.recycle() }
                        main.post { result.success(encoded) }
                    } catch (t: Throwable) { main.post { result.error("ENCODE_FAILED", t.message, null) } }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun checkJob(job: Long) { check(!disposed && job == generation.get()) { "Cancelled" } }
    private fun loadModel(): OrtSession {
        session?.let { return it }
        val file = File(context.filesDir, "scunet-real-psnr-384-v2.onnx")
        fun digest(f: File): String {
            val hash = MessageDigest.getInstance("SHA-256")
            f.inputStream().use { stream -> val block = ByteArray(65536); while (true) { val n = stream.read(block); if (n < 0) break; hash.update(block, 0, n) } }
            return hash.digest().joinToString("") { "%02x".format(it) }
        }
        if (!file.exists() || digest(file) != MODEL_SHA) {
            context.assets.open("models/denoise/scunet_color_real_psnr.onnx").use { input -> file.outputStream().use { input.copyTo(it) } }
            check(digest(file) == MODEL_SHA) { "SCUNet model checksum mismatch" }
        }
        OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(min(2, Runtime.getRuntime().availableProcessors()))
            options.setInterOpNumThreads(1)
            options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
            options.addConfigEntry("mlas.disable_kleidiai", "1")
            options.addConfigEntry("session.intra_op.allow_spinning", "0")
            options.addConfigEntry("session.inter_op.allow_spinning", "0")
            return environment.createSession(file.absolutePath, options).also { session = it }
        }
    }
    private fun thermalDecision(): DenoiseThermalPolicy.Decision {
        val now = SystemClock.elapsedRealtime()
        if (now - thermalSampleAt >= 2000L) {
            thermalSampleAt = now
            val battery = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            batteryCelsius = battery?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
                ?.takeIf { it != Int.MIN_VALUE }?.div(10f)
        }
        val status = if (Build.VERSION.SDK_INT >= 29) power.currentThermalStatus else 0
        return thermal.update(status, batteryCelsius)
    }
    private fun awaitThermalBudget(job: Long, progress: Double) {
        while (thermalDecision().pause) {
            checkJob(job)
            emit(job, "cooling", progress)
            rest(job, 1000L)
        }
        checkJob(job)
    }
    private fun rest(job: Long, duration: Long) {
        val end = SystemClock.elapsedRealtime() + duration
        while (SystemClock.elapsedRealtime() < end) {
            checkJob(job)
            Thread.sleep(min(100L, end - SystemClock.elapsedRealtime()).coerceAtLeast(1L))
        }
        checkJob(job)
    }
    private fun cancelActive() {
        generation.incrementAndGet()
        synchronized(runLock) { activeRun?.let { runCatching { it.setTerminate(true) } } }
    }
    private fun decodeOriented(bytes: ByteArray): Bitmap {
        val source = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: error("Image decode failed")
        val orientation = try {
            ByteArrayInputStream(bytes).use { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
        } catch (_: java.io.IOException) { 1 }
        val matrix = Matrix()
        when (orientation) {
            2 -> matrix.setScale(-1f, 1f)
            3 -> matrix.setRotate(180f)
            4 -> matrix.setScale(1f, -1f)
            5 -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
            6 -> matrix.setRotate(90f)
            7 -> { matrix.setRotate(-90f); matrix.postScale(-1f, 1f) }
            8 -> matrix.setRotate(-90f)
        }
        if (matrix.isIdentity) return source
        return Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, false).also { source.recycle() }
    }
    fun dispose() {
        disposed = true; cancelActive()
        executor.execute { session?.close(); session = null }
        executor.shutdown()
        channel.setMethodCallHandler(null); events.setStreamHandler(null); sink = null
    }
}
