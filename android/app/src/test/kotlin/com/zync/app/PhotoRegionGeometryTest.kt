package com.zync.app

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class PhotoRegionGeometryTest {
    @Test
    fun orientedSizeSwapsAxesOnlyForQuarterTurnsAndReflections() {
        assertEquals(PixelRect(0, 0, 400, 300), PhotoRegionGeometry.orientedSize(400, 300, 1))
        assertEquals(PixelRect(0, 0, 400, 300), PhotoRegionGeometry.orientedSize(400, 300, 4))
        assertEquals(PixelRect(0, 0, 300, 400), PhotoRegionGeometry.orientedSize(400, 300, 5))
        assertEquals(PixelRect(0, 0, 300, 400), PhotoRegionGeometry.orientedSize(400, 300, 8))
        assertEquals(PixelRect(0, 0, 400, 300), PhotoRegionGeometry.orientedSize(400, 300, 99))
    }

    @Test
    fun everyOrientationRoundTripsAnOrientedCropToRawCoordinates() {
        val requested = PixelRect(20, 30, 120, 150)
        val expectedRaw = mapOf(
            1 to PixelRect(20, 30, 120, 150),
            2 to PixelRect(280, 30, 380, 150),
            3 to PixelRect(280, 150, 380, 270),
            4 to PixelRect(20, 150, 120, 270),
            5 to PixelRect(30, 20, 150, 120),
            6 to PixelRect(30, 180, 150, 280),
            7 to PixelRect(250, 180, 370, 280),
            8 to PixelRect(250, 20, 370, 120),
        )

        for ((orientation, expected) in expectedRaw) {
            val actual = PhotoRegionGeometry.rawRectForOriented(
                rawWidth = 400,
                rawHeight = 300,
                orientation = orientation,
                oriented = requested,
            )
            assertEquals("orientation $orientation", expected, actual)
            assertFalse(actual.isEmpty)
        }
    }

    @Test
    fun orientedCropIsClampedToTheVisualDamageBounds() {
        val actual = PhotoRegionGeometry.rawRectForOriented(
            rawWidth = 400,
            rawHeight = 300,
            orientation = 6,
            oriented = PixelRect(-20, 10, 900, 800),
        )
        assertEquals(PixelRect(10, 0, 400, 300), actual)
    }

    @Test
    fun matricesTurnSampledCropCornersIntoTheExpectedOrientedCorners() {
        assertArrayEquals(
            floatArrayOf(-1f, 0f, 40f, 0f, 1f, 0f, 0f, 0f, 1f),
            PhotoRegionGeometry.orientationMatrix(40, 30, 2),
            0f,
        )
        assertArrayEquals(
            floatArrayOf(0f, -1f, 30f, 1f, 0f, 0f, 0f, 0f, 1f),
            PhotoRegionGeometry.orientationMatrix(40, 30, 6),
            0f,
        )
        assertArrayEquals(
            floatArrayOf(0f, -1f, 30f, -1f, 0f, 40f, 0f, 0f, 1f),
            PhotoRegionGeometry.orientationMatrix(40, 30, 7),
            0f,
        )
    }
}
