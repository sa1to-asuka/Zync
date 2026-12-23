package com.zync.app

internal data class PixelRect(
    val left: Int,
    val top: Int,
    val right: Int,
    val bottom: Int,
) {
    val width: Int
        get() = right - left

    val height: Int
        get() = bottom - top

    val isEmpty: Boolean
        get() = width <= 0 || height <= 0
}

/**
 * Converts between raw TIFF coordinates and EXIF-oriented display pixels.
 *
 * EXIF orientation values 2, 4, 5 and 7 are reflections. Treating them as
 * rotations produces mirrored focus points after a crop, so every transform
 * is expressed here explicitly and covered by JVM unit tests.
 */
internal object PhotoRegionGeometry {
    private const val NORMAL = 1

    fun normalizeOrientation(orientation: Int): Int =
        if (orientation in 1..8) orientation else NORMAL

    fun orientedSize(rawWidth: Int, rawHeight: Int, orientation: Int): PixelRect {
        val normalized = normalizeOrientation(orientation)
        val swapAxes = normalized >= 5
        val width = if (swapAxes) rawHeight else rawWidth
        val height = if (swapAxes) rawWidth else rawHeight
        return PixelRect(0, 0, width, height)
    }

    fun rawRectForOriented(
        rawWidth: Int,
        rawHeight: Int,
        orientation: Int,
        oriented: PixelRect,
    ): PixelRect {
        val normalized = normalizeOrientation(orientation)
        val bounds = orientedSize(rawWidth, rawHeight, normalized)
        val left = oriented.left.coerceIn(0, bounds.right)
        val top = oriented.top.coerceIn(0, bounds.bottom)
        val right = oriented.right.coerceIn(left, bounds.right)
        val bottom = oriented.bottom.coerceIn(top, bounds.bottom)

        val (leftX, topY) = orientedToRaw(
            left,
            top,
            rawWidth,
            rawHeight,
            normalized,
        )
        val (rightX, bottomY) = orientedToRaw(
            right,
            bottom,
            rawWidth,
            rawHeight,
            normalized,
        )
        return PixelRect(
            left = minOf(leftX, rightX),
            top = minOf(topY, bottomY),
            right = maxOf(leftX, rightX),
            bottom = maxOf(topY, bottomY),
        )
    }

    /**
     * Android Matrix values for turning one raw crop into an oriented tile.
     * [sourceWidth] and [sourceHeight] are the sampled bitmap dimensions.
     */
    fun orientationMatrix(
        sourceWidth: Int,
        sourceHeight: Int,
        orientation: Int,
    ): FloatArray {
        val w = sourceWidth.toFloat()
        val h = sourceHeight.toFloat()
        return when (normalizeOrientation(orientation)) {
            2 -> floatArrayOf(-1f, 0f, w, 0f, 1f, 0f, 0f, 0f, 1f)
            3 -> floatArrayOf(-1f, 0f, w, 0f, -1f, h, 0f, 0f, 1f)
            4 -> floatArrayOf(1f, 0f, 0f, 0f, -1f, h, 0f, 0f, 1f)
            5 -> floatArrayOf(0f, 1f, 0f, 1f, 0f, 0f, 0f, 0f, 1f)
            6 -> floatArrayOf(0f, -1f, h, 1f, 0f, 0f, 0f, 0f, 1f)
            7 -> floatArrayOf(0f, -1f, h, -1f, 0f, w, 0f, 0f, 1f)
            8 -> floatArrayOf(0f, 1f, 0f, -1f, 0f, w, 0f, 0f, 1f)
            else -> floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)
        }
    }

    private fun orientedToRaw(
        x: Int,
        y: Int,
        rawWidth: Int,
        rawHeight: Int,
        orientation: Int,
    ): Pair<Int, Int> = when (orientation) {
        2 -> rawWidth - x to y
        3 -> rawWidth - x to rawHeight - y
        4 -> x to rawHeight - y
        5 -> y to x
        6 -> y to rawHeight - x
        7 -> rawWidth - y to rawHeight - x
        8 -> rawWidth - y to x
        else -> x to y
    }
}
