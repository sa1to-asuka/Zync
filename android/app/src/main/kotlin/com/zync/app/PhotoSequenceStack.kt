package com.zync.app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import io.flutter.plugin.common.MethodCall
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.sqrt
import kotlin.math.pow
import kotlin.math.roundToInt

/** Processes oriented strips with a bounded working set. */
@Suppress("DEPRECATION")
internal object PhotoSequenceStack {
    private val active = ConcurrentHashMap<String, AtomicBoolean>()
    private val completion = ConcurrentHashMap<String, Double>()
    private val linear = FloatArray(256) { (it / 255.0).pow(2.2).toFloat() }
    private val encode = IntArray(4096) { ((it / 4095.0).pow(1 / 2.2) * 255).roundToInt() }
    private class Frame(
        private val path: String, val dx: Double, val dy: Double, keepDecoder: Boolean,
    ) : AutoCloseable {
        private val decoder = if (keepDecoder) BitmapRegionDecoder.newInstance(path, false) else null
        private val dimensions = BitmapFactory.Options().apply {
            inJustDecodeBounds = true
            BitmapFactory.decodeFile(path, this)
            require(outWidth > 0 && outHeight > 0)
        }
        val orientation = PhotoRegionGeometry.normalizeOrientation(
            runCatching { ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
                .getOrDefault(1),
        )
        val size = PhotoRegionGeometry.orientedSize(dimensions.outWidth, dimensions.outHeight, orientation)
        val offsetX get() = (dx * size.width).roundToInt()
        val offsetY get() = (dy * size.height).roundToInt()

        fun read(left: Int, top: Int, width: Int, height: Int): IntArray {
            return readAbsolute(left + offsetX, top + offsetY, width, height)
        }

        fun readAbsolute(left: Int, top: Int, width: Int, height: Int): IntArray {
            val bounds = PixelRect(left, top, left + width, top + height)
            val raw = PhotoRegionGeometry.rawRectForOriented(
                dimensions.outWidth, dimensions.outHeight, orientation, bounds,
            )
            val regionDecoder = decoder ?: requireNotNull(BitmapRegionDecoder.newInstance(path, false))
            val source = try {
                requireNotNull(regionDecoder.decodeRegion(
                    Rect(raw.left, raw.top, raw.right, raw.bottom), null,
                ))
            } finally {
                if (decoder == null) regionDecoder.recycle()
            }
            try {
                val matrix = Matrix().apply {
                    setValues(PhotoRegionGeometry.orientationMatrix(source.width, source.height, orientation))
                }
                val oriented = Bitmap.createBitmap(
                    source, 0, 0, source.width, source.height, matrix, false,
                )
                try {
                    check(oriented.width == width && oriented.height == height)
                    return IntArray(width * height).also {
                        oriented.getPixels(it, 0, width, 0, 0, width, height)
                    }
                } finally {
                    if (oriented !== source) oriented.recycle()
                }
            } finally {
                source.recycle()
            }
        }

        override fun close() { decoder?.recycle() }
    }

    fun cancel(job: String) {
        active[job]?.set(true)
    }

    fun progress(job: String): Double? = completion[job]

    fun render(call: MethodCall, memoryClassMb: Int): List<Int> {
        val job = requireNotNull(call.argument<String>("job"))
        val output = File(requireNotNull(call.argument<String>("output")))
        val items = requireNotNull(call.argument<List<Map<String, Any>>>("frames"))
        val mode = requireNotNull(call.argument<String>("mode"))
        require(mode in setOf("pixels", "superPixels", "stars", "trails"))
        require(items.size in 2..(if (mode == "stars" || mode == "trails") 512 else 64))
        val cancelled = AtomicBoolean(false)
        check(active.putIfAbsent(job, cancelled) == null)
        completion[job] = 0.0
        val frames = ArrayList<Frame>()
        try {
            for (item in items) {
                check(!cancelled.get())
                val x = (item["x"] as Number).toDouble()
                val y = (item["y"] as Number).toDouble()
                require(x.isFinite() && y.isFinite() && abs(x) <= .15 && abs(y) <= .15)
                frames.add(Frame(item["path"] as String, x, y, items.size <= 16))
            }
            val reference = frames.first().size
            require(frames.all { it.size == reference }) {
                "Full-resolution sources must have identical oriented dimensions"
            }
            if (mode == "superPixels") return superPixels(frames, output, cancelled) {
                completion[job] = it
            }
            val left = frames.maxOf { -it.offsetX }
            val top = frames.maxOf { -it.offsetY }
            val right = frames.minOf { reference.width - it.offsetX }
            val bottom = frames.minOf { reference.height - it.offsetY }
            val width = right - left
            val height = bottom - top
            require(width > 0 && height > 0)
            val rows = (memoryClassMb / 2).coerceIn(16, 160)
            SequencePng(output, width, height).use { png ->
                for (row in 0 until height step rows) {
                    check(!cancelled.get())
                    val count = minOf(rows, height - row)
                    val accumulated = FloatArray(width * count * 3)
                    for ((index, frame) in frames.withIndex()) {
                        check(!cancelled.get())
                        val pixels = frame.read(left, top + row, width, count)
                        for (i in pixels.indices) {
                            val sample = pixels[i]
                            val at = i * 3
                            accumulate(accumulated, at, sample, mode == "trails")
                        }
                        completion[job] =
                            (row + count * (index + 1.0) / (frames.size + 1)) / height
                    }
                    val divisor = if (mode == "trails") 1f else frames.size.toFloat()
                    png.writeRows(count) { i, bytes, at ->
                        val channel = i * 3
                        for (c in 0..2) bytes[at + c] = gamma(accumulated[channel + c] / divisor)
                    }
                }
                check(!cancelled.get())
            }
            return listOf(width, height)
        } catch (error: Throwable) {
            output.delete()
            throw error
        } finally {
            frames.forEach { it.close() }
            completion.remove(job)
            active.remove(job, cancelled)
        }
    }

    private fun gamma(value: Float): Byte =
        encode[(value * 4095).roundToInt().coerceIn(0, 4095)].toByte()

    private fun accumulate(sums: FloatArray, at: Int, sample: Int, trails: Boolean) {
        for (c in 0..2) {
            val value = linear[sample shr (16 - c * 8) and 255]
            sums[at + c] = if (trails) maxOf(sums[at + c], value) else sums[at + c] + value
        }
    }

    private data class Phase(val frame: Frame, val x: Double, val y: Double)

    private fun superPixels(
        frames: List<Frame>, output: File, cancelled: AtomicBoolean, progress: (Double) -> Unit,
    ): List<Int> {
        val reference = frames.first()
        val size = reference.size
        val patches = listOf(
            size.width / 2 to size.height / 2,
            size.width * 3 / 8 to size.height * 3 / 8,
            size.width * 5 / 8 to size.height * 5 / 8,
            size.width * 5 / 8 to size.height * 3 / 8,
            size.width * 3 / 8 to size.height * 5 / 8,
        )
        require(minOf(size.width, size.height) >= 256)
        val bases = patches.map { (x, y) -> reference.readAbsolute(x - 32, y - 32, 64, 64) }
        val phases = linkedMapOf(0 to Phase(reference, 0.0, 0.0))
        for ((index, frame) in frames.drop(1).withIndex()) {
            check(!cancelled.get())
            progress(.15 * (index + 1) / (frames.size - 1))
            val estimates = patches.mapIndexedNotNull { index, (x, y) ->
                val searchX = x - 40 + frame.offsetX
                val searchY = y - 40 + frame.offsetY
                if (searchX < 0 || searchY < 0 || searchX + 80 > size.width ||
                    searchY + 80 > size.height
                ) return@mapIndexedNotNull null
                val samples = frame.readAbsolute(searchX, searchY, 80, 80)
                estimatePhase(bases[index], samples)?.let { (dx, dy) ->
                    Phase(frame, frame.offsetX + dx, frame.offsetY + dy)
                }
            }
            val consensus = estimates.maxByOrNull { center ->
                estimates.count { abs(it.x - center.x) <= .3 && abs(it.y - center.y) <= .3 }
            } ?: continue
            val accepted = estimates.filter {
                abs(it.x - consensus.x) <= .3 && abs(it.y - consensus.y) <= .3
            }
            if (accepted.size < 2) continue
            val x = accepted.map { it.x }.average()
            val y = accepted.map { it.y }.average()
            fun bin(value: Double) = Math.floorMod((value * 3).roundToInt(), 3)
            phases.putIfAbsent(bin(x) + bin(y) * 3, Phase(frame, x, y))
        }
        require(phases.size >= 7 &&
            phases.keys.map { it % 3 }.distinct().size == 3 &&
            phases.keys.map { it / 3 }.distinct().size == 3
        ) { "Insufficient distinct subpixel samples" }
        val samples = phases.values.toList()
        val left = samples.maxOf { ceil(-it.x).toInt() } + 2
        val top = samples.maxOf { ceil(-it.y).toInt() } + 2
        val right = samples.minOf { floor(size.width - it.x).toInt() } - 2
        val bottom = samples.minOf { floor(size.height - it.y).toInt() } - 2
        val sourceWidth = right - left
        val sourceHeight = bottom - top
        require(sourceWidth > 0 && sourceHeight > 0)
        val scale = minOf(2.5, sqrt(200_000_000.0 / (sourceWidth.toLong() * sourceHeight)))
        val width = (sourceWidth * scale).toInt()
        val height = (sourceHeight * scale).toInt()
        require(width.toLong() * height in 100_000_001..200_000_000L) {
            "Input dimensions cannot produce a supported 100 MP reconstruction"
        }
        SequencePng(output, width, height).use { png ->
            for (row in 0 until height step 64) {
                check(!cancelled.get())
                val count = minOf(64, height - row)
                val sums = FloatArray(width * count * 4)
                for (phase in samples) {
                    check(!cancelled.get())
                    val x0 = floor(left + phase.x).toInt() - 1
                    val x1 = ceil(right + phase.x).toInt() + 1
                    val y0 = floor(top + row / scale + phase.y).toInt() - 1
                    val y1 = minOf(size.height, ceil(top + (row + count) / scale + phase.y).toInt() + 1)
                    val pitch = x1 - x0
                    val source = phase.frame.readAbsolute(x0, y0, pitch, y1 - y0)
                    for (sy in y0 until y1) {
                        val cy = (sy - phase.y - top) * scale - row
                        val dy = floor(cy).toInt()
                        for (sx in x0 until x1) {
                            val cx = (sx - phase.x - left) * scale
                            val dx = floor(cx).toInt()
                            val pixel = source[(sy - y0) * pitch + sx - x0]
                            val r = linear[pixel shr 16 and 255]
                            val g = linear[pixel shr 8 and 255]
                            val b = linear[pixel and 255]
                            for (y in maxOf(0, dy - 1)..minOf(count - 1, dy + 2)) {
                                val wy = (1.0 - abs(y - cy) / 1.6).coerceAtLeast(0.0)
                                for (x in maxOf(0, dx - 1)..minOf(width - 1, dx + 2)) {
                                    val weight = (wy * (1.0 - abs(x - cx) / 1.6).coerceAtLeast(0.0)).toFloat()
                                    val at = (y * width + x) * 4
                                    sums[at] += weight * r
                                    sums[at + 1] += weight * g
                                    sums[at + 2] += weight * b
                                    sums[at + 3] += weight
                                }
                            }
                        }
                    }
                }
                png.writeRows(count) { i, bytes, at ->
                    val channel = i * 4
                    val weight = sums[channel + 3]
                    check(weight > 0f)
                    for (c in 0..2) bytes[at + c] = gamma(sums[channel + c] / weight)
                }
                progress(.15 + .85 * (row + count) / height)
            }
        }
        return listOf(width, height)
    }

    private fun estimatePhase(reference: IntArray, samples: IntArray): Pair<Double, Double>? {
        val base = DoubleArray(reference.size) { luma(reference[it]).toDouble() }
        val candidate = DoubleArray(samples.size) { luma(samples[it]).toDouble() }
        fun score(dx: Double, dy: Double): Double {
            val ix = floor(dx).toInt()
            val iy = floor(dy).toInt()
            val fx = dx - ix
            val fy = dy - iy
            var a = 0.0
            var b = 0.0
            var aa = 0.0
            var bb = 0.0
            var ab = 0.0
            for (y in 0 until 64 step 2) for (x in 0 until 64 step 2) {
                val at = (y + 8 + iy) * 80 + x + 8 + ix
                val upper = candidate[at] * (1 - fx) + candidate[at + 1] * fx
                val lower = candidate[at + 80] * (1 - fx) + candidate[at + 81] * fx
                val u = base[y * 64 + x]
                val v = upper * (1 - fy) + lower * fy
                a += u
                b += v
                aa += u * u
                bb += v * v
                ab += u * v
            }
            val av = aa - a * a / 1024
            val bv = bb - b * b / 1024
            if (minOf(av, bv) < 1024 * 16) return -1.0
            return (ab - a * b / 1024) / sqrt(av * bv)
        }
        var best = .90
        var x = 0
        var y = 0
        for (dy in -6..6) for (dx in -6..6) {
            val value = score(dx.toDouble(), dy.toDouble())
            if (value <= best) continue
            best = value
            x = dx
            y = dy
        }
        if (best <= .90 || abs(x) == 6 || abs(y) == 6) return null
        var refinedX = x.toDouble()
        var refinedY = y.toDouble()
        if (best >= .99999) return refinedX to refinedY
        for (dy in -6..6) for (dx in -6..6) {
            val sx = x + dx / 12.0
            val sy = y + dy / 12.0
            val value = score(sx, sy)
            if (value <= best) continue
            best = value
            refinedX = sx
            refinedY = sy
        }
        return refinedX to refinedY
    }

    private fun luma(pixel: Int): Int =
        ((pixel shr 16 and 255) * 54 + (pixel shr 8 and 255) * 183 + (pixel and 255) * 19) shr 8
}
