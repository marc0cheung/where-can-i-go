package com.marcocheung.wherecanigo

import com.marcocheung.wherecanigo.ui.GlobeGeometryLoader
import com.marcocheung.wherecanigo.ui.GlobeRotationMatrix
import com.marcocheung.wherecanigo.ui.HorizonClipResult
import com.marcocheung.wherecanigo.ui.HorizonClipper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

class GlobeProjectionUnitTest {
    @Test
    fun simplifyRingRetainsLastDistinctVertex() {
        val ring = listOf(
            0f to 0f,
            0.05f to 0f,
            1f to 0f,
            1.02f to 0f,
            1f to 1f,
            0.5f to 1f,
            0f to 1f,
        )
        val simplified = GlobeGeometryLoader.simplifyRing(ring, 0.4f)
        assertEquals(0f to 1f, simplified.last())
    }

    @Test
    fun horizonClipperDoesNotWrapInvertedGrazingRing() {
        val cwRing = listOf(
            86f to 10f,
            94f to 10f,
            94f to -10f,
            86f to -10f,
        )
        val xyz = FloatArray(cwRing.size * 3)
        for (i in cwRing.indices) {
            val lonRad = Math.toRadians(cwRing[i].first.toDouble())
            val latRad = Math.toRadians(cwRing[i].second.toDouble())
            val cosLat = cos(latRad)
            xyz[i * 3] = (cosLat * sin(lonRad)).toFloat()
            xyz[i * 3 + 1] = sin(latRad).toFloat()
            xyz[i * 3 + 2] = (cosLat * cos(lonRad)).toFloat()
        }
        val rot = GlobeRotationMatrix.fromCenter(0.0, 0.0)
        val clipped = HorizonClipper.clipRing(xyz, rot)
        assertTrue("Expected clipped result", clipped is HorizonClipResult.Clipped)
        val result = clipped as HorizonClipResult.Clipped
        for (loop in result.fillLoops) {
            for (segment in loop) {
                assertTrue(
                    "Inverted grazing ring wrapped to ${segment.arcSweepDeg}°",
                    abs(segment.arcSweepDeg) <= 180f,
                )
            }
        }
    }
}
