package com.zync.app

import java.io.DataOutputStream
import java.io.File
import java.io.OutputStream
import java.util.zip.CRC32
import java.util.zip.Deflater
import java.util.zip.DeflaterOutputStream

/** Streams RGB scanlines as PNG without allocating a full-resolution bitmap. */
internal class SequencePng(file: File, private val width: Int, height: Int) : AutoCloseable {
    private val output = DataOutputStream(file.outputStream().buffered())
    private val deflater = Deflater(Deflater.BEST_SPEED)
    private val scanline = ByteArray(width * 3 + 1)
    private val stream = DeflaterOutputStream(object : OutputStream() {
        override fun write(value: Int) = write(byteArrayOf(value.toByte()))
        override fun write(bytes: ByteArray, offset: Int, length: Int) {
            chunk("IDAT", bytes, offset, length)
        }
    }, deflater, 64 * 1024)

    init {
        output.writeLong(0x89504e470d0a1a0aUL.toLong())
        val dimensions = java.nio.ByteBuffer.allocate(13)
            .putInt(width).putInt(height).put(8.toByte()).put(2.toByte()).array()
        chunk("IHDR", dimensions)
        chunk("sRGB", byteArrayOf(0))
    }

    fun writeRows(rows: Int, pixel: (Int, ByteArray, Int) -> Unit) {
        for (y in 0 until rows) {
            for (x in 0 until width) pixel(y * width + x, scanline, x * 3 + 1)
            // PNG Sub filter, working backwards so the preceding sample is unfiltered.
            scanline[0] = 1
            for (i in scanline.lastIndex downTo 4) {
                scanline[i] = (scanline[i] - scanline[i - 3]).toByte()
            }
            stream.write(scanline)
        }
    }

    private fun chunk(
        name: String, bytes: ByteArray, offset: Int = 0, length: Int = bytes.size,
    ) {
        val tag = name.toByteArray(Charsets.US_ASCII)
        val crc = CRC32()
        crc.update(tag)
        crc.update(bytes, offset, length)
        output.writeInt(length)
        output.write(tag)
        output.write(bytes, offset, length)
        output.writeInt(crc.value.toInt())
    }

    override fun close() {
        try {
            stream.finish()
            chunk("IEND", byteArrayOf())
        } finally {
            deflater.end()
            output.close()
        }
    }
}
