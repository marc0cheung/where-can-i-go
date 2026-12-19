package com.marcocheung.wherecanigo.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.sin

private val GraticuleLatitudes = doubleArrayOf(-60.0, -30.0, 0.0, 30.0, 60.0)
private val GraticuleLongitudes = doubleArrayOf(-150.0, -120.0, -90.0, -60.0, -30.0, 0.0, 30.0, 60.0, 90.0, 120.0, 150.0, 180.0)
private const val INERTIA_MIN_START_SPEED_PX = 80f
private const val INERTIA_MAX_START_SPEED_PX = 6000f
private const val INERTIA_STOP_SPEED_PX = 12f
private const val INERTIA_FRICTION_PER_SEC = 2.8f
private const val INERTIA_MAX_RELEASE_PAUSE_MS = 100L

@Composable
internal fun InteractiveGlobe(
    countries: List<GlobeCountry>,
    camera: MapCamera,
    selectedCode: String?,
    categoryByCode: Map<String, VisaCategory>,
    visitedCodes: Set<String>,
    topPaddingPx: Float,
    bottomPaddingPx: Float,
    isDark: Boolean,
    oceanColor: Color,
    backdropCenterColor: Color,
    backdropEdgeColor: Color,
    borderColor: Color,
    rimColor: Color,
    highlightColor: Color,
    onCountryTap: (String) -> Unit,
    onZoomCrossedToMap: () -> Unit,
    onUserInteractionStart: () -> Unit,
    modifier: Modifier = Modifier,
    cancelInertiaToken: Int = 0,
) {
    val coroutineScope = rememberCoroutineScope()
    val currentCountries by rememberUpdatedState(countries)
    val currentVisited by rememberUpdatedState(visitedCodes)
    val currentTopPadding by rememberUpdatedState(topPaddingPx)
    val currentBottomPadding by rememberUpdatedState(bottomPaddingPx)
    val currentOnTap by rememberUpdatedState(onCountryTap)
    val currentOnCrossToMap by rememberUpdatedState(onZoomCrossedToMap)
    val currentOnInteract by rememberUpdatedState(onUserInteractionStart)

    var viewportSize by remember { mutableStateOf(IntSize.Zero) }
    var inertiaJob by remember { mutableStateOf<Job?>(null) }
    val fillPath = remember { Path() }
    val borderPath = remember { Path() }
    val selectedBorderPath = remember { Path() }
    val graticulePath = remember { Path() }
    val scratch = remember { FloatArray(24_000) }

    LaunchedEffect(cancelInertiaToken) {
        inertiaJob?.cancel()
        inertiaJob = null
    }
    DisposableEffect(Unit) {
        onDispose {
            inertiaJob?.cancel()
            inertiaJob = null
        }
    }

    fun globeMetrics(width: Float, height: Float, topPad: Float, bottomPad: Float): Triple<Float, Float, Float> {
        val effectiveTop = topPad.coerceIn(0f, height * 0.15f)
        val effectiveBottom = bottomPad.coerceIn(0f, height * 0.55f)
        val visibleHeight = (height - effectiveTop - effectiveBottom).coerceAtLeast(height * 0.35f)
        val cx = width * 0.5f
        val cy = effectiveTop + visibleHeight * 0.53f
        val radius = GlobeCameraMath.globeRadiusPx(camera.zoom, min(width, visibleHeight))
        return Triple(cx, cy, radius)
    }

    fun launchInertiaFling(initialVx: Float, initialVy: Float) {
        inertiaJob?.cancel()
        val rawSpeed = hypot(initialVx, initialVy)
        if (rawSpeed < INERTIA_MIN_START_SPEED_PX) return
        val scale = if (rawSpeed > INERTIA_MAX_START_SPEED_PX) INERTIA_MAX_START_SPEED_PX / rawSpeed else 1f
        var vx = initialVx * scale
        var vy = initialVy * scale

        inertiaJob = coroutineScope.launch {
            var prevNanos = withFrameNanos { it }
            while (hypot(vx, vy) >= INERTIA_STOP_SPEED_PX) {
                val frameNanos = withFrameNanos { it }
                val dt = ((frameNanos - prevNanos) / 1_000_000_000f).coerceIn(0f, 0.05f)
                prevNanos = frameNanos
                if (dt <= 0f) continue

                val w = viewportSize.width.toFloat()
                val h = viewportSize.height.toFloat()
                if (w <= 0f || h <= 0f) break
                val (_, _, radius) = globeMetrics(w, h, currentTopPadding, currentBottomPadding)

                val moved = GlobeCameraMath.applyDrag(
                    camera.latitude,
                    camera.longitude,
                    vx * dt,
                    vy * dt,
                    radius,
                )
                camera.latitude = moved.latitude
                camera.longitude = moved.longitude

                val decay = exp(-INERTIA_FRICTION_PER_SEC * dt)
                vx *= decay
                vy *= decay
            }
        }
    }

    Canvas(
        modifier = modifier
            .fillMaxSize()
            .onSizeChanged { viewportSize = it }
            .pointerInput(Unit) {
                val touchSlop = viewConfiguration.touchSlop
                val markerHitRadiusPx = 18.dp.toPx()
                val velocityTracker = VelocityTracker()
                awaitEachGesture {
                    val firstDown = awaitFirstDown(requireUnconsumed = false)
                    inertiaJob?.cancel()
                    inertiaJob = null
                    currentOnInteract()
                    val downPos = firstDown.position
                    var movedBeyondSlop = false
                    var multiTouchOccurred = false
                    var prevSinglePos = downPos
                    var prevCentroid = Offset.Zero
                    var prevSpread = 0f
                    var hadMultiFrame = false
                    var lastSingleMoveUptimeMs = firstDown.uptimeMillis
                    var releaseUptimeMs = firstDown.uptimeMillis
                    velocityTracker.resetTracking()
                    velocityTracker.addPosition(firstDown.uptimeMillis, downPos)

                    while (true) {
                        val event = awaitPointerEvent()
                        val pressed = event.changes.filter { it.pressed }
                        if (pressed.isEmpty()) {
                            event.changes.firstOrNull()?.let { releaseUptimeMs = it.uptimeMillis }
                            break
                        }

                        val w = viewportSize.width.toFloat()
                        val h = viewportSize.height.toFloat()
                        if (w <= 0f || h <= 0f) continue
                        val (_, _, radius) = globeMetrics(w, h, currentTopPadding, currentBottomPadding)

                        if (pressed.size >= 2) {
                            multiTouchOccurred = true
                            movedBeyondSlop = true
                            velocityTracker.resetTracking()
                            var sumX = 0f
                            var sumY = 0f
                            for (p in pressed) {
                                sumX += p.position.x
                                sumY += p.position.y
                            }
                            val centroid = Offset(sumX / pressed.size, sumY / pressed.size)
                            var spreadSum = 0f
                            for (p in pressed) {
                                spreadSum += hypot(p.position.x - centroid.x, p.position.y - centroid.y)
                            }
                            val spread = spreadSum / pressed.size

                            if (hadMultiFrame && prevSpread > 1f && spread > 1f) {
                                val panX = centroid.x - prevCentroid.x
                                val panY = centroid.y - prevCentroid.y
                                if (panX != 0f || panY != 0f) {
                                    val moved = GlobeCameraMath.applyDrag(
                                        camera.latitude,
                                        camera.longitude,
                                        panX,
                                        panY,
                                        radius,
                                    )
                                    camera.latitude = moved.latitude
                                    camera.longitude = moved.longitude
                                }
                                val zoomFactor = (spread / prevSpread).toDouble()
                                if (zoomFactor > 0.01) {
                                    val nextZoom = (camera.zoom + ln(zoomFactor) / ln(2.0))
                                        .coerceIn(GLOBE_MIN_ZOOM, GLOBE_TO_MAP_ZOOM + 0.15)
                                    camera.zoom = nextZoom
                                    if (nextZoom >= GLOBE_TO_MAP_ZOOM) {
                                        pressed.forEach { it.consume() }
                                        currentOnCrossToMap()
                                        break
                                    }
                                }
                            }
                            prevCentroid = centroid
                            prevSpread = spread
                            hadMultiFrame = true
                            pressed.forEach { if (it.positionChanged()) it.consume() }
                        } else {
                            hadMultiFrame = false
                            val pointer = pressed[0]
                            val pos = pointer.position
                            if (!movedBeyondSlop && hypot(pos.x - downPos.x, pos.y - downPos.y) > touchSlop) {
                                movedBeyondSlop = true
                            }
                            if (movedBeyondSlop && !multiTouchOccurred) {
                                val dx = pos.x - prevSinglePos.x
                                val dy = pos.y - prevSinglePos.y
                                if (dx != 0f || dy != 0f) {
                                    val moved = GlobeCameraMath.applyDrag(
                                        camera.latitude,
                                        camera.longitude,
                                        dx,
                                        dy,
                                        radius,
                                    )
                                    camera.latitude = moved.latitude
                                    camera.longitude = moved.longitude
                                    velocityTracker.addPosition(pointer.uptimeMillis, pos)
                                    lastSingleMoveUptimeMs = pointer.uptimeMillis
                                    pointer.consume()
                                }
                            }
                            prevSinglePos = pos
                        }
                    }

                    if (movedBeyondSlop && !multiTouchOccurred &&
                        releaseUptimeMs - lastSingleMoveUptimeMs <= INERTIA_MAX_RELEASE_PAUSE_MS
                    ) {
                        val velocity = velocityTracker.calculateVelocity()
                        launchInertiaFling(velocity.x, velocity.y)
                    } else if (!movedBeyondSlop && !multiTouchOccurred) {
                        val w = viewportSize.width.toFloat()
                        val h = viewportSize.height.toFloat()
                        if (w > 0f && h > 0f) {
                            val (cx, cy, radius) = globeMetrics(w, h, currentTopPadding, currentBottomPadding)
                            val rot = GlobeRotationMatrix.fromCenter(camera.latitude, camera.longitude)
                            // 1. Check front-hemisphere visited markers first (matches MapLibre layer priority).
                            var tappedCode: String? = null
                            if (currentVisited.isNotEmpty()) {
                                var bestDist = markerHitRadiusPx
                                for (country in currentCountries) {
                                    if (country.code !in currentVisited) continue
                                    val zp = rot.m20 * country.markerX + rot.m21 * country.markerY + rot.m22 * country.markerZ
                                    if (zp <= 0.04f) continue
                                    val xp = rot.m00 * country.markerX + rot.m01 * country.markerY + rot.m02 * country.markerZ
                                    val yp = rot.m10 * country.markerX + rot.m11 * country.markerY + rot.m12 * country.markerZ
                                    val sx = cx + radius * xp
                                    val sy = cy - radius * yp
                                    val dist = hypot(downPos.x - sx, downPos.y - sy)
                                    if (dist < bestDist) {
                                        bestDist = dist
                                        tappedCode = country.code
                                    }
                                }
                            }
                            // 2. Unproject strictly to the front hemisphere and hit-test country polygons.
                            if (tappedCode == null) {
                                val geo = GlobeCameraMath.unproject(
                                    screenX = downPos.x,
                                    screenY = downPos.y,
                                    centerX = cx,
                                    centerY = cy,
                                    radiusPx = radius,
                                    centerLatDeg = camera.latitude,
                                    centerLonDeg = camera.longitude,
                                )
                                if (geo != null) {
                                    tappedCode = GlobeGeometryLoader.findCountryAt(
                                        lonDeg = geo.longitude,
                                        latDeg = geo.latitude,
                                        countries = currentCountries,
                                    )
                                }
                            }
                            tappedCode?.let(currentOnTap)
                        }
                    }
                }
            },
    ) {
        val width = size.width
        val height = size.height
        if (width <= 0f || height <= 0f) return@Canvas

        val (cx, cy, radius) = globeMetrics(width, height, topPaddingPx, bottomPaddingPx)
        val center = Offset(cx, cy)
        val horizonOval = Rect(cx - radius, cy - radius, cx + radius, cy + radius)
        val rot = GlobeRotationMatrix.fromCenter(camera.latitude, camera.longitude)

        // 1. Travel-atlas radial backdrop + subtle grounded shadow and atmospheric halo
        val backdropRadius = hypot(width, height) * 0.65f
        drawRect(
            brush = Brush.radialGradient(
                0.0f to backdropCenterColor,
                0.55f to backdropCenterColor,
                1.0f to backdropEdgeColor,
                center = center,
                radius = backdropRadius,
            ),
        )
        drawCircle(
            brush = Brush.radialGradient(
                0.65f to Color.Black.copy(alpha = if (isDark) 0.34f else 0.10f),
                1.0f to Color.Transparent,
                center = Offset(cx, cy + radius * 0.08f),
                radius = radius * 1.12f,
            ),
            radius = radius * 1.12f,
            center = Offset(cx, cy + radius * 0.08f),
        )
        drawCircle(
            brush = Brush.radialGradient(
                0.80f to rimColor.copy(alpha = if (isDark) 0.22f else 0.16f),
                1.0f to Color.Transparent,
                center = center,
                radius = radius * 1.10f,
            ),
            radius = radius * 1.10f,
            center = center,
        )

        // 2. Ocean sphere with subtle 3D cartographic shading
        drawCircle(color = oceanColor, radius = radius, center = center)
        drawCircle(
            brush = Brush.radialGradient(
                0.0f to Color.White.copy(alpha = if (isDark) 0.10f else 0.22f),
                0.65f to Color.Transparent,
                1.0f to Color.Black.copy(alpha = if (isDark) 0.26f else 0.13f),
                center = Offset(cx - radius * 0.26f, cy - radius * 0.28f),
                radius = radius * 1.26f,
            ),
            radius = radius,
            center = center,
        )

        // 3. Subtle graticule lines clipped to front hemisphere
        graticulePath.reset()
        appendGraticule(graticulePath, rot, cx, cy, radius)
        drawPath(
            path = graticulePath,
            color = rimColor.copy(alpha = if (isDark) 0.24f else 0.32f),
            style = Stroke(width = 0.75.dp.toPx()),
        )

        // 4. Countries (sorted largest-first so enclaves draw cleanly on top)
        val borderStroke = Stroke(
            width = 0.75.dp.toPx(),
            cap = StrokeCap.Round,
            join = StrokeJoin.Round,
        )
        selectedBorderPath.reset()

        for (country in countries) {
            val fillColor = (categoryByCode[country.code] ?: VisaCategory.VisaRequired).color
            val isSelected = country.code == selectedCode
            fillPath.reset()
            borderPath.reset()
            var hasDrawable = false

            for (ring in country.rings) {
                if (!ring.mayBeVisible(rot)) continue
                when (val clipped = HorizonClipper.clipRing(ring.xyz, rot, scratch)) {
                    is HorizonClipResult.AllHidden -> Unit
                    is HorizonClipResult.AllVisible -> {
                        hasDrawable = true
                        val c = clipped.coords
                        val count = clipped.count
                        val x0 = cx + radius * c[0]
                        val y0 = cy - radius * c[1]
                        fillPath.moveTo(x0, y0)
                        borderPath.moveTo(x0, y0)
                        if (isSelected) selectedBorderPath.moveTo(x0, y0)
                        for (i in 1 until count) {
                            val sx = cx + radius * c[i * 2]
                            val sy = cy - radius * c[i * 2 + 1]
                            fillPath.lineTo(sx, sy)
                            borderPath.lineTo(sx, sy)
                            if (isSelected) selectedBorderPath.lineTo(sx, sy)
                        }
                        fillPath.close()
                        borderPath.close()
                        if (isSelected) selectedBorderPath.close()
                    }
                    is HorizonClipResult.Clipped -> {
                        hasDrawable = true
                        // Fill loops follow exact CCW arcs along the horizon circle (zero stray chords).
                        for (loop in clipped.fillLoops) {
                            var started = false
                            for (segment in loop) {
                                val c = segment.chain.coords
                                val count = segment.chain.count
                                if (count < 2) continue
                                val x0 = cx + radius * c[0]
                                val y0 = cy - radius * c[1]
                                if (!started) {
                                    fillPath.moveTo(x0, y0)
                                    started = true
                                } else {
                                    fillPath.lineTo(x0, y0)
                                }
                                for (i in 1 until count) {
                                    fillPath.lineTo(cx + radius * c[i * 2], cy - radius * c[i * 2 + 1])
                                }
                                if (segment.arcSweepDeg < -0.05f && segment.arcSweepDeg > -180.05f) {
                                    fillPath.arcTo(
                                        rect = horizonOval,
                                        startAngleDegrees = segment.arcStartDeg,
                                        sweepAngleDegrees = segment.arcSweepDeg,
                                        forceMoveTo = false,
                                    )
                                }
                            }
                            if (started) fillPath.close()
                        }
                        // Border strokes draw ONLY front-hemisphere segments (never along the horizon).
                        for (chain in clipped.strokeChains) {
                            val c = chain.coords
                            val count = chain.count
                            if (count < 2) continue
                            val x0 = cx + radius * c[0]
                            val y0 = cy - radius * c[1]
                            borderPath.moveTo(x0, y0)
                            if (isSelected) selectedBorderPath.moveTo(x0, y0)
                            for (i in 1 until count) {
                                val sx = cx + radius * c[i * 2]
                                val sy = cy - radius * c[i * 2 + 1]
                                borderPath.lineTo(sx, sy)
                                if (isSelected) selectedBorderPath.lineTo(sx, sy)
                            }
                        }
                    }
                }
            }

            if (hasDrawable) {
                drawPath(path = fillPath, color = fillColor)
                drawPath(path = borderPath, color = borderColor, style = borderStroke)
            }
        }

        // 5. Selected country highlight border on top
        if (selectedCode != null && !selectedBorderPath.isEmpty) {
            drawPath(
                path = selectedBorderPath,
                color = highlightColor,
                style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
        }

        // 6. Visited country markers (front hemisphere only)
        if (visitedCodes.isNotEmpty()) {
            val markerRadius = 5.dp.toPx()
            val markerStroke = Stroke(width = 2.dp.toPx())
            for (country in countries) {
                if (country.code !in visitedCodes) continue
                val zp = rot.m20 * country.markerX + rot.m21 * country.markerY + rot.m22 * country.markerZ
                if (zp <= 0.04f) continue
                val xp = rot.m00 * country.markerX + rot.m01 * country.markerY + rot.m02 * country.markerZ
                val yp = rot.m10 * country.markerX + rot.m11 * country.markerY + rot.m12 * country.markerZ
                val alpha = (zp / 0.18f).coerceIn(0f, 1f)
                val pos = Offset(cx + radius * xp, cy - radius * yp)
                drawCircle(color = highlightColor.copy(alpha = alpha), radius = markerRadius, center = pos)
                drawCircle(color = borderColor.copy(alpha = alpha), radius = markerRadius, center = pos, style = markerStroke)
            }
        }

        // 7. Clean rim outline
        drawCircle(
            color = rimColor.copy(alpha = if (isDark) 0.55f else 0.65f),
            radius = radius,
            center = center,
            style = Stroke(width = 1.dp.toPx()),
        )
    }
}

private fun appendGraticule(
    path: Path,
    rot: GlobeRotationMatrix,
    cx: Float,
    cy: Float,
    radius: Float,
) {
    // Parallels (constant latitude)
    val lonSteps = 72
    for (latDeg in GraticuleLatitudes) {
        val latRad = latDeg * PI / 180.0
        val sinLat = sin(latRad).toFloat()
        val cosLat = cos(latRad).toFloat()
        var penDown = false
        for (s in 0..lonSteps) {
            val lonRad = (-180.0 + s * (360.0 / lonSteps)) * PI / 180.0
            val x = (cosLat * sin(lonRad)).toFloat()
            val z = (cosLat * cos(lonRad)).toFloat()
            val zp = rot.m20 * x + rot.m21 * sinLat + rot.m22 * z
            if (zp >= 0f) {
                val xp = rot.m00 * x + rot.m01 * sinLat + rot.m02 * z
                val yp = rot.m10 * x + rot.m11 * sinLat + rot.m12 * z
                val sx = cx + radius * xp
                val sy = cy - radius * yp
                if (!penDown) {
                    path.moveTo(sx, sy)
                    penDown = true
                } else {
                    path.lineTo(sx, sy)
                }
            } else {
                penDown = false
            }
        }
    }
    // Meridians (constant longitude)
    val latSteps = 36
    for (lonDeg in GraticuleLongitudes) {
        val lonRad = lonDeg * PI / 180.0
        val sinLon = sin(lonRad).toFloat()
        val cosLon = cos(lonRad).toFloat()
        var penDown = false
        for (s in 0..latSteps) {
            val latRad = (-90.0 + s * (180.0 / latSteps)) * PI / 180.0
            val y = sin(latRad).toFloat()
            val cosLat = cos(latRad).toFloat()
            val x = cosLat * sinLon
            val z = cosLat * cosLon
            val zp = rot.m20 * x + rot.m21 * y + rot.m22 * z
            if (zp >= 0f) {
                val xp = rot.m00 * x + rot.m01 * y + rot.m02 * z
                val yp = rot.m10 * x + rot.m11 * y + rot.m12 * z
                val sx = cx + radius * xp
                val sy = cy - radius * yp
                if (!penDown) {
                    path.moveTo(sx, sy)
                    penDown = true
                } else {
                    path.lineTo(sx, sy)
                }
            } else {
                penDown = false
            }
        }
    }
}
