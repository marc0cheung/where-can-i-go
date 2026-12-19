package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.util.JsonReader
import android.util.JsonToken
import androidx.compose.runtime.Immutable
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

internal const val GLOBE_MIN_ZOOM = 0.35
internal const val GLOBE_DEFAULT_ZOOM = 0.7
internal const val GLOBE_TO_MAP_ZOOM = 2.35
internal const val MAP_TO_GLOBE_ZOOM = 2.05
internal const val MAP_MIN_ZOOM = 1.6

internal data class GeoPoint(val longitude: Double, val latitude: Double)

internal class GlobeRotationMatrix(
    var m00: Float = 1f, var m01: Float = 0f, var m02: Float = 0f,
    var m10: Float = 0f, var m11: Float = 1f, var m12: Float = 0f,
    var m20: Float = 0f, var m21: Float = 0f, var m22: Float = 1f,
) {
    fun setCenter(latDeg: Double, lonDeg: Double): GlobeRotationMatrix {
        val latRad = Math.toRadians(latDeg)
        val lonRad = Math.toRadians(lonDeg)
        val sinLat = sin(latRad).toFloat()
        val cosLat = cos(latRad).toFloat()
        val sinLon = sin(lonRad).toFloat()
        val cosLon = cos(lonRad).toFloat()
        m00 = cosLon; m01 = 0f; m02 = -sinLon
        m10 = -sinLat * sinLon; m11 = cosLat; m12 = -sinLat * cosLon
        m20 = cosLat * sinLon; m21 = sinLat; m22 = cosLat * cosLon
        return this
    }

    companion object {
        fun fromCenter(latDeg: Double, lonDeg: Double): GlobeRotationMatrix =
            GlobeRotationMatrix().setCenter(latDeg, lonDeg)
    }
}

internal object GlobeCameraMath {
    private const val DEG_PER_RAD = 180.0 / PI

    fun normalizeLongitude(lonDeg: Double): Double {
        var wrapped = (lonDeg + 180.0) % 360.0
        if (wrapped < 0.0) wrapped += 360.0
        return wrapped - 180.0
    }

    fun clampLatitude(latDeg: Double): Double = latDeg.coerceIn(-85.0, 85.0)

    /** Signed shortest longitudinal delta from [fromLon] to [toLon] in [-180, 180]. */
    fun shortestLongitudeDelta(fromLon: Double, toLon: Double): Double =
        normalizeLongitude(toLon - fromLon)

    fun toUnitVector(lonDeg: Double, latDeg: Double): FloatArray {
        val lonRad = Math.toRadians(lonDeg)
        val latRad = Math.toRadians(latDeg)
        val cosLat = cos(latRad)
        return floatArrayOf(
            (cosLat * sin(lonRad)).toFloat(),
            sin(latRad).toFloat(),
            (cosLat * cos(lonRad)).toFloat(),
        )
    }

    /**
     * Globe radius in pixels for a given [zoom] and viewport [minDimensionPx].
     * At [GLOBE_DEFAULT_ZOOM] (0.7) the whole Earth fits comfortably with breathing room.
     */
    fun globeRadiusPx(zoom: Double, minDimensionPx: Float): Float {
        val baseRadius = minDimensionPx * 0.41f
        val scale = Math.pow(2.0, zoom - GLOBE_DEFAULT_ZOOM).toFloat()
        return baseRadius * scale
    }

    /**
     * Applies a single-finger drag of ([dxPx], [dyPx]) on a globe of radius [radiusPx].
     * Dragging left (dx < 0) rotates eastbound (longitude increases, e.g. Asia -> Pacific -> Americas).
     * Dragging down (dy > 0) tilts northward (latitude increases).
     */
    fun applyDrag(
        latDeg: Double,
        lonDeg: Double,
        dxPx: Float,
        dyPx: Float,
        radiusPx: Float,
    ): GeoPoint {
        if (radiusPx <= 1f) return GeoPoint(lonDeg, latDeg)
        val latRad = Math.toRadians(latDeg)
        val cosLat = cos(latRad).coerceAtLeast(0.35)
        val deltaLon = -(dxPx / radiusPx) * DEG_PER_RAD / cosLat
        val deltaLat = (dyPx / radiusPx) * DEG_PER_RAD
        return GeoPoint(
            longitude = normalizeLongitude(lonDeg + deltaLon),
            latitude = clampLatitude(latDeg + deltaLat),
        )
    }

    /**
     * Unprojects a screen point ([screenX], [screenY]) onto the **front hemisphere** of the globe.
     * Returns null when the point is outside the globe disk; never returns a back-hemisphere point.
     */
    fun unproject(
        screenX: Float,
        screenY: Float,
        centerX: Float,
        centerY: Float,
        radiusPx: Float,
        centerLatDeg: Double,
        centerLonDeg: Double,
    ): GeoPoint? {
        if (radiusPx <= 1f) return null
        val xPrime = ((screenX - centerX) / radiusPx).toDouble()
        val yPrime = ((centerY - screenY) / radiusPx).toDouble()
        val r2 = xPrime * xPrime + yPrime * yPrime
        if (r2 > 1.0) return null
        val zPrime = sqrt((1.0 - r2).coerceAtLeast(0.0))

        val latRad = Math.toRadians(centerLatDeg)
        val lonRad = Math.toRadians(centerLonDeg)
        val sinLat = sin(latRad)
        val cosLat = cos(latRad)
        val sinLon = sin(lonRad)
        val cosLon = cos(lonRad)

        // Inverse of M is M^T
        val px = cosLon * xPrime - sinLat * sinLon * yPrime + cosLat * sinLon * zPrime
        val py = cosLat * yPrime + sinLat * zPrime
        val pz = -sinLon * xPrime - sinLat * cosLon * yPrime + cosLat * cosLon * zPrime

        val lat = Math.toDegrees(asin(py.coerceIn(-1.0, 1.0)))
        val lon = normalizeLongitude(Math.toDegrees(atan2(px, pz)))
        return GeoPoint(lon, lat)
    }
}

/**
 * A single clipped visible chain along the front hemisphere, in normalized disk coordinates
 * `(x', y')` where `x' in [-1, 1]` (right) and `y' in [-1, 1]` (up).
 */
internal class VisibleChain(
    val coords: FloatArray, // interleaved (x', y')
    val count: Int,
    val entryAngleDeg: Float, // screen angle in degrees (clockwise from +X, Android Canvas convention)
    val exitAngleDeg: Float,
)

/**
 * A closed loop for filling a horizon-clipped polygon.
 * Each segment is a [VisibleChain] followed by a CCW horizon arc (`arcSweepDeg <= 0`)
 * from that chain's exit angle to the next chain's entry angle.
 */
internal data class ClippedFillSegment(
    val chain: VisibleChain,
    val arcStartDeg: Float,
    val arcSweepDeg: Float,
)

internal sealed class HorizonClipResult {
    data object AllHidden : HorizonClipResult()
    class AllVisible(val coords: FloatArray, val count: Int) : HorizonClipResult()
    class Clipped(
        val strokeChains: List<VisibleChain>,
        val fillLoops: List<List<ClippedFillSegment>>,
    ) : HorizonClipResult()
}

internal object HorizonClipper {
    private const val EPS = 1e-6f
    private const val MAX_HORIZON_ARC_SWEEP_DEG = 180f

    /** Screen angle in degrees matching Android Canvas `arcTo` (0° = +X right, +90° = down, -90° = up). */
    private fun screenAngleDeg(xPrime: Float, yPrime: Float): Float =
        Math.toDegrees(atan2(-yPrime.toDouble(), xPrime.toDouble())).toFloat()

    /** Positive CCW angular distance from [fromDeg] to [toDeg] in screen coords (decreasing angle). */
    private fun ccwDeltaDeg(fromDeg: Float, toDeg: Float): Float {
        var delta = (fromDeg - toDeg) % 360f
        if (delta < 0f) delta += 360f
        return delta
    }

    /**
     * Clips a CCW closed ring of 3D unit vectors ([xyz], length = 3 * count) against the
     * front hemisphere `z' >= 0`.
     *
     * Guarantees:
     * - Border strokes (`strokeChains`) only contain front-hemisphere segments and stop cleanly on `r = 1`.
     * - Filled regions (`fillLoops`) connect exits to entries strictly along the horizon circle (`r = 1`)
     *   using CCW arcs, preventing stray chords across the ocean.
     */
    fun clipRing(
        xyz: FloatArray,
        rot: GlobeRotationMatrix,
        scratch: FloatArray? = null,
        chainScratch: FloatArray? = null,
    ): HorizonClipResult {
        val n = xyz.size / 3
        if (n < 3) return HorizonClipResult.AllHidden

        val projected = if (scratch != null && scratch.size >= xyz.size) scratch else FloatArray(xyz.size)
        var anyVisible = false
        var anyHidden = false

        var j = 0
        for (i in 0 until n) {
            val x = xyz[j]
            val y = xyz[j + 1]
            val z = xyz[j + 2]
            val xp = rot.m00 * x + rot.m01 * y + rot.m02 * z
            val yp = rot.m10 * x + rot.m11 * y + rot.m12 * z
            val zp = rot.m20 * x + rot.m21 * y + rot.m22 * z
            projected[j] = xp
            projected[j + 1] = yp
            projected[j + 2] = zp
            if (zp >= 0f) anyVisible = true else anyHidden = true
            j += 3
        }

        if (!anyVisible) return HorizonClipResult.AllHidden

        if (!anyHidden) {
            val out = FloatArray(n * 2)
            var s = 0
            var d = 0
            for (i in 0 until n) {
                out[d] = projected[s]
                out[d + 1] = projected[s + 1]
                s += 3
                d += 2
            }
            return HorizonClipResult.AllVisible(out, n)
        }

        // Mixed: find a hidden vertex to start from so every visible chain is contiguous (never split across index 0).
        var startIdx = 0
        for (i in 0 until n) {
            if (projected[i * 3 + 2] < 0f) {
                startIdx = i
                break
            }
        }

        val chains = mutableListOf<VisibleChain>()
        var inChain = false
        val requiredChainSize = (n + 2) * 2
        val chainBuf = if (chainScratch != null && chainScratch.size >= requiredChainSize) {
            chainScratch
        } else {
            FloatArray(requiredChainSize)
        }
        var chainCount = 0
        var entryAngle = 0f
        var hitX = 0f
        var hitY = 0f

        fun appendPoint(px: Float, py: Float) {
            val idx = chainCount * 2
            chainBuf[idx] = px
            chainBuf[idx + 1] = py
            chainCount++
        }

        fun computeHorizonIntersection(idxA: Int, idxB: Int) {
            val a = idxA * 3
            val b = idxB * 3
            val za = projected[a + 2]
            val zb = projected[b + 2]
            val denom = za - zb
            val t = if (abs(denom) < EPS) 0.5f else (za / denom).coerceIn(0f, 1f)
            val hx = projected[a] + t * (projected[b] - projected[a])
            val hy = projected[a + 1] + t * (projected[b + 1] - projected[a + 1])
            val len = sqrt(hx * hx + hy * hy)
            if (len > EPS) {
                hitX = hx / len
                hitY = hy / len
            } else {
                hitX = 1f
                hitY = 0f
            }
        }

        for (step in 0 until n) {
            val curr = (startIdx + step) % n
            val next = (curr + 1) % n
            val zCurr = projected[curr * 3 + 2]
            val zNext = projected[next * 3 + 2]

            if (zCurr < 0f && zNext >= 0f) {
                // Entering front hemisphere
                computeHorizonIntersection(curr, next)
                chainCount = 0
                inChain = true
                entryAngle = screenAngleDeg(hitX, hitY)
                appendPoint(hitX, hitY)
                appendPoint(projected[next * 3], projected[next * 3 + 1])
            } else if (zCurr >= 0f && zNext >= 0f && inChain) {
                // Continuing inside front hemisphere
                appendPoint(projected[next * 3], projected[next * 3 + 1])
            } else if (zCurr >= 0f && zNext < 0f && inChain) {
                // Exiting front hemisphere
                computeHorizonIntersection(curr, next)
                appendPoint(hitX, hitY)
                val exitAngle = screenAngleDeg(hitX, hitY)
                chains.add(
                    VisibleChain(
                        coords = chainBuf.copyOf(chainCount * 2),
                        count = chainCount,
                        entryAngleDeg = entryAngle,
                        exitAngleDeg = exitAngle,
                    ),
                )
                inChain = false
            }
        }

        if (chains.isEmpty()) return HorizonClipResult.AllHidden

        val fillLoops = stitchChainsAlongHorizon(chains)
        return HorizonClipResult.Clipped(strokeChains = chains, fillLoops = fillLoops)
    }

    /**
     * Pairs each chain's exit on the horizon with the nearest entry encountered when
     * traveling CCW along the horizon circle (decreasing screen angle).
     *
     * Pairs globally by smallest CCW arc first so simple multi-chain rings follow the exact
     * circular exit->entry alternation around the horizon, and clamps any wraparound arc
     * (> 180° from numerical horizon grazing or pinched loops) so a ring can never sweep a
     * ~360° arc across the whole globe.
     */
    private fun stitchChainsAlongHorizon(chains: List<VisibleChain>): List<List<ClippedFillSegment>> {
        val k = chains.size
        if (k == 1) {
            val c = chains[0]
            val delta = ccwDeltaDeg(c.exitAngleDeg, c.entryAngleDeg)
            val sweep = if (delta <= MAX_HORIZON_ARC_SWEEP_DEG) -delta else 0f
            return listOf(listOf(ClippedFillSegment(c, c.exitAngleDeg, sweep)))
        }

        val nextChain = IntArray(k) { -1 }
        val arcSweeps = FloatArray(k)
        val exitUsed = BooleanArray(k)
        val entryUsed = BooleanArray(k)

        repeat(k) {
            var bestI = -1
            var bestJ = -1
            var bestDelta = Float.MAX_VALUE
            for (i in 0 until k) {
                if (exitUsed[i]) continue
                val exitAngle = chains[i].exitAngleDeg
                for (j in 0 until k) {
                    if (entryUsed[j]) continue
                    val delta = ccwDeltaDeg(exitAngle, chains[j].entryAngleDeg)
                    if (delta < bestDelta) {
                        bestDelta = delta
                        bestI = i
                        bestJ = j
                    }
                }
            }
            if (bestI >= 0 && bestJ >= 0) {
                exitUsed[bestI] = true
                entryUsed[bestJ] = true
                nextChain[bestI] = bestJ
                arcSweeps[bestI] = if (bestDelta <= MAX_HORIZON_ARC_SWEEP_DEG) -bestDelta else 0f
            }
        }

        val visited = BooleanArray(k)
        val loops = mutableListOf<List<ClippedFillSegment>>()
        for (start in 0 until k) {
            if (visited[start]) continue
            val loop = mutableListOf<ClippedFillSegment>()
            var curr = start
            while (curr >= 0 && !visited[curr]) {
                visited[curr] = true
                loop.add(ClippedFillSegment(chains[curr], chains[curr].exitAngleDeg, arcSweeps[curr]))
                curr = nextChain[curr]
            }
            if (loop.isNotEmpty()) loops.add(loop)
        }
        return loops
    }
}

@Immutable
internal class GlobeRing(
    val xyz: FloatArray,
    val lonLat: FloatArray,
    val minLon: Float,
    val maxLon: Float,
    val minLat: Float,
    val maxLat: Float,
    val centerX: Float,
    val centerY: Float,
    val centerZ: Float,
    val cosBoundingRadius: Float,
    val area: Double,
) {
    /** Fast 1-dot-product check: returns false if the entire ring is guaranteed on the back hemisphere. */
    fun mayBeVisible(rot: GlobeRotationMatrix): Boolean {
        if (cosBoundingRadius <= 0f) return true
        val cz = rot.m20 * centerX + rot.m21 * centerY + rot.m22 * centerZ
        // Visible if angular distance from center to front pole < pi/2 + boundingRadius,
        // i.e. cz > -sin(boundingRadius) = -sqrt(1 - cos^2).
        val sinBound = sqrt((1f - cosBoundingRadius * cosBoundingRadius).coerceAtLeast(0f))
        return cz >= -sinBound - 0.02f
    }

    /** Exact planar ray-casting point-in-polygon test on unwrapped lon/lat coordinates. */
    fun containsGeoPoint(lonDeg: Double, latDeg: Double): Boolean {
        if (latDeg < minLat || latDeg > maxLat) return false
        // Shift query longitude by -360, 0, or +360 to match this ring's unwrapped longitude span.
        var queryLon = lonDeg
        if (queryLon < minLon) queryLon += 360.0
        if (queryLon > maxLon) queryLon -= 360.0
        if (queryLon < minLon || queryLon > maxLon) return false

        val count = lonLat.size / 2
        var inside = false
        var prevIdx = (count - 1) * 2
        for (i in 0 until count) {
            val currIdx = i * 2
            val ax = lonLat[prevIdx].toDouble()
            val ay = lonLat[prevIdx + 1].toDouble()
            val bx = lonLat[currIdx].toDouble()
            val by = lonLat[currIdx + 1].toDouble()
            if ((ay > latDeg) != (by > latDeg) &&
                queryLon < (bx - ax) * (latDeg - ay) / (by - ay) + ax
            ) {
                inside = !inside
            }
            prevIdx = currIdx
        }
        return inside
    }
}

@Immutable
internal class GlobeCountry(
    val code: String,
    val rings: List<GlobeRing>,
    val totalArea: Double,
    val markerLon: Double,
    val markerLat: Double,
    val markerX: Float,
    val markerY: Float,
    val markerZ: Float,
    val mainland: MainlandBounds?,
)

internal object GlobeGeometryLoader {
    private const val SIMPLIFY_TOLERANCE_DEG = 0.28f
    private const val MIN_ISLET_SPAN_DEG = 0.14f

    @Volatile
    private var cached: List<GlobeCountry>? = null

    @Synchronized
    fun load(context: Context): List<GlobeCountry> {
        cached?.let { return it }
        val byCode = LinkedHashMap<String, MutableList<List<Pair<Float, Float>>>>()

        JsonReader(context.assets.open("world-countries.geojson").reader()).use { reader ->
            reader.beginObject()
            while (reader.hasNext()) {
                if (reader.nextName() != "features") {
                    reader.skipValue()
                    continue
                }
                reader.beginArray()
                while (reader.hasNext()) {
                    var code: String? = null
                    val featureOuterRings = mutableListOf<List<Pair<Float, Float>>>()
                    reader.beginObject()
                    while (reader.hasNext()) {
                        when (reader.nextName()) {
                            "properties" -> code = readMapCountryCode(reader)
                            "geometry" -> readGeometryOuterRings(reader, featureOuterRings)
                            else -> reader.skipValue()
                        }
                    }
                    reader.endObject()
                    if (code != null && featureOuterRings.isNotEmpty()) {
                        byCode.getOrPut(code) { mutableListOf() }.addAll(featureOuterRings)
                    }
                }
                reader.endArray()
            }
            reader.endObject()
        }

        val countries = byCode.mapNotNull { (code, rawRings) ->
            buildGlobeCountry(code, rawRings)
        }.sortedByDescending { it.totalArea } // Draw larger countries first so enclaves appear on top

        cached = countries
        return countries
    }

    /**
     * Hit-tests a front-hemisphere geographic point against [countries].
     * Tests smallest-area countries first so enclaves (e.g. Lesotho, San Marino) win over enclosing countries.
     */
    fun findCountryAt(lonDeg: Double, latDeg: Double, countries: List<GlobeCountry>): String? {
        for (i in countries.lastIndex downTo 0) {
            val country = countries[i]
            for (ring in country.rings) {
                if (ring.containsGeoPoint(lonDeg, latDeg)) return country.code
            }
        }
        return null
    }

    internal fun buildGlobeRing(rawPoints: List<Pair<Float, Float>>, simplifyToleranceDeg: Float): GlobeRing? {
        if (rawPoints.size < 3) return null

        // Unwrap longitudes consecutively before simplifying so antimeridian-crossing rings stay continuous.
        val rawUnwrapped = ArrayList<Pair<Float, Float>>(rawPoints.size)
        var prevLon = rawPoints[0].first
        rawUnwrapped.add(prevLon to rawPoints[0].second)
        for (i in 1 until rawPoints.size) {
            var lon = rawPoints[i].first
            while (lon - prevLon > 180f) lon -= 360f
            while (lon - prevLon < -180f) lon += 360f
            rawUnwrapped.add(lon to rawPoints[i].second)
            prevLon = lon
        }

        val unwrapped = simplifyRing(rawUnwrapped, simplifyToleranceDeg)
        if (unwrapped.size < 3) return null

        // Compute signed area in unwrapped (lon, lat); enforce CCW (signedArea > 0).
        var signedArea2 = 0.0
        for (i in unwrapped.indices) {
            val a = unwrapped[i]
            val b = unwrapped[(i + 1) % unwrapped.size]
            signedArea2 += a.first.toDouble() * b.second.toDouble() - b.first.toDouble() * a.second.toDouble()
        }
        val ordered = if (signedArea2 < 0.0) unwrapped.asReversed() else unwrapped
        val area = abs(signedArea2) * 0.5

        val n = ordered.size
        val xyz = FloatArray(n * 3)
        val lonLat = FloatArray(n * 2)
        var minLon = Float.POSITIVE_INFINITY
        var maxLon = Float.NEGATIVE_INFINITY
        var minLat = Float.POSITIVE_INFINITY
        var maxLat = Float.NEGATIVE_INFINITY
        var sx = 0.0
        var sy = 0.0
        var sz = 0.0

        for (i in 0 until n) {
            val (lon, lat) = ordered[i]
            lonLat[i * 2] = lon
            lonLat[i * 2 + 1] = lat
            if (lon < minLon) minLon = lon
            if (lon > maxLon) maxLon = lon
            if (lat < minLat) minLat = lat
            if (lat > maxLat) maxLat = lat

            val lonRad = Math.toRadians(lon.toDouble())
            val latRad = Math.toRadians(lat.toDouble())
            val cosLat = cos(latRad)
            val x = (cosLat * sin(lonRad)).toFloat()
            val y = sin(latRad).toFloat()
            val z = (cosLat * cos(lonRad)).toFloat()
            xyz[i * 3] = x
            xyz[i * 3 + 1] = y
            xyz[i * 3 + 2] = z
            sx += x
            sy += y
            sz += z
        }

        val cLen = sqrt(sx * sx + sy * sy + sz * sz)
        val cx: Float
        val cy: Float
        val cz: Float
        val cosBound: Float
        if (cLen > 1e-4) {
            cx = (sx / cLen).toFloat()
            cy = (sy / cLen).toFloat()
            cz = (sz / cLen).toFloat()
            var minDot = 1f
            for (i in 0 until n) {
                val dot = xyz[i * 3] * cx + xyz[i * 3 + 1] * cy + xyz[i * 3 + 2] * cz
                if (dot < minDot) minDot = dot
            }
            cosBound = minDot.coerceIn(-1f, 1f)
        } else {
            // Very large ring spanning opposite sides of the sphere -> never cull.
            cx = 0f; cy = 0f; cz = 1f; cosBound = -1f
        }

        return GlobeRing(
            xyz = xyz,
            lonLat = lonLat,
            minLon = minLon,
            maxLon = maxLon,
            minLat = minLat,
            maxLat = maxLat,
            centerX = cx,
            centerY = cy,
            centerZ = cz,
            cosBoundingRadius = cosBound,
            area = area,
        )
    }

    private fun buildGlobeCountry(
        code: String,
        rawRings: List<List<Pair<Float, Float>>>,
    ): GlobeCountry? {
        // Compute spans on unwrapped longitudes so tiny antimeridian islets don't appear ~360° wide.
        val ringsWithSpan = rawRings.mapNotNull { ring ->
            if (ring.size < 3) return@mapNotNull null
            var prevLon = ring[0].first
            var minLon = prevLon
            var maxLon = prevLon
            var minLat = ring[0].second
            var maxLat = ring[0].second
            for (i in 1 until ring.size) {
                var lon = ring[i].first
                while (lon - prevLon > 180f) lon -= 360f
                while (lon - prevLon < -180f) lon += 360f
                if (lon < minLon) minLon = lon
                if (lon > maxLon) maxLon = lon
                val lat = ring[i].second
                if (lat < minLat) minLat = lat
                if (lat > maxLat) maxLat = lat
                prevLon = lon
            }
            val span = max(maxLon - minLon, maxLat - minLat)
            ring to span
        }
        val largestSpan = ringsWithSpan.maxOfOrNull { it.second } ?: return null
        val kept = mutableListOf<GlobeRing>()
        for ((raw, span) in ringsWithSpan) {
            val isLargest = span >= largestSpan - 1e-4f
            if (!isLargest && span < MIN_ISLET_SPAN_DEG) continue
            val tol = if (span < 1.2f) 0.04f else SIMPLIFY_TOLERANCE_DEG
            buildGlobeRing(raw, tol)?.let(kept::add)
        }
        if (kept.isEmpty()) return null

        val mainRing = kept.maxBy { it.area }
        val totalArea = kept.sumOf { it.area }
        val lonSpan = mainRing.maxLon - mainRing.minLon
        val (west, east) = if (lonSpan > 180f) {
            -180.0 to 180.0
        } else {
            val w = GlobeCameraMath.normalizeLongitude(mainRing.minLon.toDouble())
            val e = GlobeCameraMath.normalizeLongitude(mainRing.maxLon.toDouble())
            if (w <= e) w to e else {
                // Keep antimeridian-crossing small bounds within [-180, 180] using the wider side.
                if (180.0 - w >= e + 180.0) w to 180.0 else -180.0 to e
            }
        }
        val mainland = MainlandBounds(
            north = mainRing.maxLat.toDouble().coerceIn(-85.0, 85.0),
            east = max(west, east),
            south = mainRing.minLat.toDouble().coerceIn(-85.0, 85.0),
            west = min(west, east),
        )
        val marker = representativePoint(mainRing)
        val markerVec = GlobeCameraMath.toUnitVector(marker.longitude, marker.latitude)
        return GlobeCountry(
            code = code,
            rings = kept,
            totalArea = totalArea,
            markerLon = marker.longitude,
            markerLat = marker.latitude,
            markerX = markerVec[0],
            markerY = markerVec[1],
            markerZ = markerVec[2],
            mainland = mainland,
        )
    }

    private fun representativePoint(ring: GlobeRing): GeoPoint {
        val midLon = (ring.minLon + ring.maxLon) * 0.5
        val midLat = (ring.minLat + ring.maxLat) * 0.5
        if (ring.containsGeoPoint(midLon, midLat)) {
            return GeoPoint(GlobeCameraMath.normalizeLongitude(midLon), midLat)
        }
        // Sample a small grid inside bounding box to find an interior point.
        for (row in 1..7) {
            val lat = ring.minLat + (ring.maxLat - ring.minLat) * (row / 8.0)
            for (col in 1..7) {
                val lon = ring.minLon + (ring.maxLon - ring.minLon) * (col / 8.0)
                if (ring.containsGeoPoint(lon, lat)) {
                    return GeoPoint(GlobeCameraMath.normalizeLongitude(lon), lat)
                }
            }
        }
        return GeoPoint(
            GlobeCameraMath.normalizeLongitude(ring.lonLat[0].toDouble()),
            ring.lonLat[1].toDouble(),
        )
    }

    internal fun simplifyRing(
        ring: List<Pair<Float, Float>>,
        tolDeg: Float,
    ): List<Pair<Float, Float>> {
        val rawSize = ring.size
        if (rawSize <= 6 || tolDeg <= 0f) return ring
        val tol2 = tolDeg * tolDeg
        var keptIndices = ArrayList<Int>(rawSize / 4 + 4)
        keptIndices.add(0)
        var last = ring[0]
        for (i in 1 until rawSize) {
            val p = ring[i]
            val dx = p.first - last.first
            val dy = p.second - last.second
            if (dx * dx + dy * dy >= tol2) {
                keptIndices.add(i)
                last = p
            }
        }
        if (keptIndices.size < 3) {
            val target = max(3, min(rawSize, 6))
            return List(target) { k -> ring[(k.toLong() * rawSize / target).toInt().coerceAtMost(rawSize - 1)] }
        }

        // Locally refine any simplified edges that cross each other so narrow peninsulas and islets
        // never form reversed-winding bowties that would flicker when crossing the globe horizon.
        for (pass in 0 until 12) {
            val badEdges = findSelfIntersectingEdges(ring, keptIndices) ?: break
            val refined = ArrayList<Int>(keptIndices.size + badEdges.size)
            val m = keptIndices.size
            var changed = false
            for (e in 0 until m) {
                val i0 = keptIndices[e]
                refined.add(i0)
                if (badEdges[e]) {
                    val span = if (e < m - 1) keptIndices[e + 1] - i0 else rawSize - i0
                    if (span > 1) {
                        val mid = i0 + span / 2
                        if (mid < rawSize) {
                            refined.add(mid)
                            changed = true
                        }
                    }
                }
            }
            if (!changed) break
            keptIndices = refined
        }
        return keptIndices.map { ring[it] }
    }

    /** Returns a per-edge flag array marking edges involved in a proper crossing, or null if simple. */
    private fun findSelfIntersectingEdges(
        ring: List<Pair<Float, Float>>,
        indices: List<Int>,
    ): BooleanArray? {
        val n = indices.size
        if (n < 4) return null
        val xMin = FloatArray(n)
        val xMax = FloatArray(n)
        val yMin = FloatArray(n)
        val yMax = FloatArray(n)
        val order = Array(n) { it }
        for (i in 0 until n) {
            val a = ring[indices[i]]
            val b = ring[indices[(i + 1) % n]]
            xMin[i] = min(a.first, b.first)
            xMax[i] = max(a.first, b.first)
            yMin[i] = min(a.second, b.second)
            yMax[i] = max(a.second, b.second)
        }
        order.sortWith { a, b -> xMin[a].compareTo(xMin[b]) }

        var bad: BooleanArray? = null
        for (idx in 0 until n) {
            val i = order[idx]
            val iMaxX = xMax[i]
            val iMinY = yMin[i]
            val iMaxY = yMax[i]
            val a = ring[indices[i]]
            val b = ring[indices[(i + 1) % n]]
            for (jdx in idx + 1 until n) {
                val j = order[jdx]
                if (xMin[j] > iMaxX) break
                val diff = abs(i - j)
                if (diff <= 1 || diff == n - 1) continue
                if (yMax[j] < iMinY || yMin[j] > iMaxY) continue
                val c = ring[indices[j]]
                val d = ring[indices[(j + 1) % n]]
                if (segmentsProperlyIntersect(a, b, c, d)) {
                    val flags = bad ?: BooleanArray(n).also { bad = it }
                    flags[i] = true
                    flags[j] = true
                }
            }
        }
        return bad
    }

    private fun segmentsProperlyIntersect(
        a: Pair<Float, Float>,
        b: Pair<Float, Float>,
        c: Pair<Float, Float>,
        d: Pair<Float, Float>,
    ): Boolean {
        val ax = a.first.toDouble()
        val ay = a.second.toDouble()
        val bx = b.first.toDouble()
        val by = b.second.toDouble()
        val cx = c.first.toDouble()
        val cy = c.second.toDouble()
        val dx = d.first.toDouble()
        val dy = d.second.toDouble()
        val d1 = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        val d2 = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax)
        if ((d1 >= 0.0 && d2 >= 0.0) || (d1 <= 0.0 && d2 <= 0.0)) return false
        val d3 = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx)
        val d4 = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx)
        return (d3 < 0.0 && d4 > 0.0) || (d3 > 0.0 && d4 < 0.0)
    }

    private fun readGeometryOuterRings(
        reader: JsonReader,
        outRings: MutableList<List<Pair<Float, Float>>>,
    ) {
        if (reader.peek() == JsonToken.NULL) {
            reader.skipValue()
            return
        }
        var type: String? = null
        reader.beginObject()
        while (reader.hasNext()) {
            when (reader.nextName()) {
                "type" -> type = reader.nextString()
                "coordinates" -> when (type) {
                    "Polygon" -> readPolygonOuterRing(reader, outRings)
                    "MultiPolygon" -> {
                        reader.beginArray()
                        while (reader.hasNext()) readPolygonOuterRing(reader, outRings)
                        reader.endArray()
                    }
                    null -> readUnknownCoordinateDepth(reader, outRings)
                    else -> reader.skipValue()
                }
                else -> reader.skipValue()
            }
        }
        reader.endObject()
    }

    private fun readPolygonOuterRing(
        reader: JsonReader,
        outRings: MutableList<List<Pair<Float, Float>>>,
    ) {
        reader.beginArray()
        var isOuter = true
        while (reader.hasNext()) {
            if (isOuter) {
                val ring = readCoordinateRing(reader)
                if (ring.size >= 3) outRings.add(ring)
                isOuter = false
            } else {
                reader.skipValue()
            }
        }
        reader.endArray()
    }

    private fun readUnknownCoordinateDepth(
        reader: JsonReader,
        outRings: MutableList<List<Pair<Float, Float>>>,
    ) {
        // Fallback if "coordinates" appears before "type" in JSON
        reader.beginArray()
        if (!reader.hasNext()) {
            reader.endArray()
            return
        }
        // Peek depth: Polygon = [[[lon,lat],...]], MultiPolygon = [[[[lon,lat],...]]]
        reader.beginArray()
        if (reader.hasNext() && reader.peek() == JsonToken.BEGIN_ARRAY) {
            reader.beginArray()
            if (reader.hasNext() && reader.peek() == JsonToken.NUMBER) {
                // This was a Polygon's outer ring's first point!
                val ring = mutableListOf<Pair<Float, Float>>()
                val lon = reader.nextDouble().toFloat()
                val lat = reader.nextDouble().toFloat()
                while (reader.hasNext()) reader.skipValue()
                reader.endArray()
                if (lon.isFinite() && lat.isFinite()) ring.add(lon to lat)
                while (reader.hasNext()) {
                    val pt = readPoint(reader)
                    if (pt.first.isFinite() && pt.second.isFinite()) ring.add(pt)
                }
                reader.endArray()
                if (ring.size > 1 && ring.first() == ring.last()) ring.removeAt(ring.lastIndex)
                if (ring.size >= 3) outRings.add(ring)
                while (reader.hasNext()) reader.skipValue() // holes
                reader.endArray()
                return
            } else {
                // MultiPolygon: we are inside polygon[0]'s outer ring
                val ring = mutableListOf<Pair<Float, Float>>()
                while (reader.hasNext()) {
                    val pt = readPoint(reader)
                    if (pt.first.isFinite() && pt.second.isFinite()) ring.add(pt)
                }
                reader.endArray()
                if (ring.size > 1 && ring.first() == ring.last()) ring.removeAt(ring.lastIndex)
                if (ring.size >= 3) outRings.add(ring)
                while (reader.hasNext()) reader.skipValue() // holes of polygon[0]
                reader.endArray()
                while (reader.hasNext()) readPolygonOuterRing(reader, outRings)
                reader.endArray()
                return
            }
        }
        while (reader.hasNext()) reader.skipValue()
        reader.endArray()
        while (reader.hasNext()) reader.skipValue()
        reader.endArray()
    }

    private fun readPoint(reader: JsonReader): Pair<Float, Float> {
        reader.beginArray()
        val lon = if (reader.hasNext()) reader.nextDouble().toFloat() else Float.NaN
        val lat = if (reader.hasNext()) reader.nextDouble().toFloat() else Float.NaN
        while (reader.hasNext()) reader.skipValue()
        reader.endArray()
        return lon to lat
    }

    private fun readCoordinateRing(reader: JsonReader): List<Pair<Float, Float>> {
        val ring = mutableListOf<Pair<Float, Float>>()
        reader.beginArray()
        while (reader.hasNext()) {
            val pt = readPoint(reader)
            if (pt.first.isFinite() && pt.second.isFinite()) ring.add(pt)
        }
        reader.endArray()
        // Drop closing duplicate vertex if identical to first
        if (ring.size > 1 && ring.first() == ring.last()) ring.removeAt(ring.lastIndex)
        return ring
    }
}
