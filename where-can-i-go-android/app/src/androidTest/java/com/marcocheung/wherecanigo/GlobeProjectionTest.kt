package com.marcocheung.wherecanigo

import androidx.test.platform.app.InstrumentationRegistry
import com.marcocheung.wherecanigo.ui.GlobeGeometryLoader
import com.marcocheung.wherecanigo.ui.GlobeRotationMatrix
import com.marcocheung.wherecanigo.ui.HorizonClipResult
import com.marcocheung.wherecanigo.ui.HorizonClipper
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class GlobeProjectionTest {
    @Test
    fun bundledWorldCountriesNeverProduceFullGlobeHorizonArcs() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val countries = GlobeGeometryLoader.load(context)
        assertTrue("Expected bundled globe countries to load", countries.isNotEmpty())

        val scratch = FloatArray(24_000)
        // Includes the exact camera poses where simplified self-intersections previously triggered ~360° sweeps.
        val poses = listOf(
            20.0 to 15.0,
            20.0 to 9.6,
            20.0 to -13.0,
            20.0 to 38.6,
            10.0 to 6.0,
            15.0 to -21.0,
            5.0 to -27.0,
            10.0 to 123.0,
            50.0 to -105.0,
            45.0 to -96.0,
            -10.0 to -57.0,
            0.0 to -9.0,
            -70.0 to 0.0,
        )

        for ((lat, lon) in poses) {
            val rot = GlobeRotationMatrix.fromCenter(lat, lon)
            for (country in countries) {
                for (ring in country.rings) {
                    if (!ring.mayBeVisible(rot)) continue
                    val clipped = HorizonClipper.clipRing(ring.xyz, rot, scratch)
                    if (clipped is HorizonClipResult.Clipped) {
                        for (loop in clipped.fillLoops) {
                            for (segment in loop) {
                                assertTrue(
                                    "Unexpected horizon sweep ${segment.arcSweepDeg}° for ${country.code} at ($lat, $lon)",
                                    segment.arcSweepDeg <= 0f && abs(segment.arcSweepDeg) <= 180f,
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    @Test
    fun horizonClipperDoesNotWrapInvertedGrazingRing() {
        // Deliberately reversed (CW) tiny triangle straddling the horizon: must never sweep ~360°.
        val cwRing = listOf(
            89.9f to 0.0f,
            90.1f to -0.1f,
            90.1f to 0.1f,
        )
        val xyz = FloatArray(cwRing.size * 3)
        for (i in cwRing.indices) {
            val lonRad = Math.toRadians(cwRing[i].first.toDouble())
            val latRad = Math.toRadians(cwRing[i].second.toDouble())
            val cosLat = kotlin.math.cos(latRad)
            xyz[i * 3] = (cosLat * kotlin.math.sin(lonRad)).toFloat()
            xyz[i * 3 + 1] = kotlin.math.sin(latRad).toFloat()
            xyz[i * 3 + 2] = (cosLat * kotlin.math.cos(lonRad)).toFloat()
        }
        val rot = GlobeRotationMatrix.fromCenter(0.0, 0.0)
        val clipped = HorizonClipper.clipRing(xyz, rot)
        assertTrue("Expected clipped horizon result", clipped is HorizonClipResult.Clipped)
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
