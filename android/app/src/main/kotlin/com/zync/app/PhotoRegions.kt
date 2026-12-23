package com.zync.app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import io.flutter.plugin.common.MethodCall
import java.io.ByteArrayOutputStream

/** Coordinates on the channel are in oriented, full-resolution pixels. */
@Suppress("DEPRECATION")
internal object PhotoRegions {
    fun read(call: MethodCall): Any {
        val path = requireNotNull(call.argument<String>("path"))
        val decoder = requireNotNull(BitmapRegionDecoder.newInstance(path, false))
        try {
            val orientation = runCatching {
                ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)
            }.getOrDefault(1)
            val normalizedOrientation = PhotoRegionGeometry.normalizeOrientation(orientation)
            val orientedBounds = PhotoRegionGeometry.orientedSize(
                decoder.width,
                decoder.height,
                normalizedOrientation,
            )
            if (call.method == "photoSize") {
                return listOf(orientedBounds.width, orientedBounds.height)
            }
            val coords = requireNotNull(call.argument<List<Int>>("rect"))
            require(coords.size == 4)
            val requested = PixelRect(coords[0], coords[1], coords[2], coords[3])
            val rawRegion = PhotoRegionGeometry.rawRectForOriented(
                decoder.width,
                decoder.height,
                normalizedOrientation,
                requested,
            )
            require(!rawRegion.isEmpty)
            val region = Rect()
            region.set(rawRegion.left, rawRegion.top, rawRegion.right, rawRegion.bottom)
            val opts = BitmapFactory.Options().apply {
                inSampleSize = (call.argument<Int>("sample") ?: 1).coerceAtLeast(1)
            }
            require(
                region.width().toLong() * region.height() <=
                    4_200_000L * opts.inSampleSize * opts.inSampleSize,
            )
            val bitmap = requireNotNull(decoder.decodeRegion(region, opts))
            try {
                val matrix = Matrix().apply {
                    setValues(
                        PhotoRegionGeometry.orientationMatrix(
                            bitmap.width,
                            bitmap.height,
                            normalizedOrientation,
                        ),
                    )
                }
                val oriented = Bitmap.createBitmap(
                    bitmap,
                    0,
                    0,
                    bitmap.width,
                    bitmap.height,
                    matrix,
                    false,
                )
                try {
                    val data = ByteArrayOutputStream()
                    check(oriented.compress(Bitmap.CompressFormat.PNG, 100, data))
                    return data.toByteArray()
                } finally {
                    if (oriented !== bitmap) oriented.recycle()
                }
            } finally {
                bitmap.recycle()
            }
        } finally {
            decoder.recycle()
        }
    }
}
