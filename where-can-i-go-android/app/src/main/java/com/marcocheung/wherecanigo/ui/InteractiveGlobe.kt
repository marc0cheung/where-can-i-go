package com.marcocheung.wherecanigo.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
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
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

private val GraticuleLatitudes = doubleArrayOf(-60.0, -30.0, 0.0, 30.0, 60.0)
private val GraticuleLongitudes = doubleArrayOf(-150.0, -120.0, -90.0, -60.0, -30.0, 0.0, 30.0, 60.0, 90.0, 120.0, 150.0, 180.0)
private const val GRATICULE_LON_STEPS = 72
private const val GRATICULE_LAT_STEPS = 36

/** Precomputed unit-sphere vectors for all parallels and meridians (zero per-frame trig). */
private val GraticuleCurves: Array<FloatArray> = buildList {
    for (latDeg in GraticuleLatitudes) {
        val latRad = latDeg * PI / 180.0
        val sinLat = sin(latRad).toFloat()
        val cosLat = cos(latRad).toFloat()
        val pts = FloatArray((GRATICULE_LON_STEPS + 1) * 3)
        for (s in 0..GRATICULE_LON_STEPS) {
            val lonRad = (-180.0 + s * (360.0 / GRATICULE_LON_STEPS)) * PI / 180.0
            pts[s * 3] = (cosLat * sin(lonRad)).toFloat()
            pts[s * 3 + 1] = sinLat
            pts[s * 3 + 2] = (cosLat * cos(lonRad)).toFloat()
        }
        add(pts)
    }
    for (lonDeg in GraticuleLongitudes) {
        val lonRad = lonDeg * PI / 180.0
        val sinLon = sin(lonRad).toFloat()
        val cosLon = cos(lonRad).toFloat()
        val pts = FloatArray((GRATICULE_LAT_STEPS + 1) * 3)
        for (s in 0..GRATICULE_LAT_STEPS) {
            val latRad = (-90.0 + s * (180.0 / GRATICULE_LAT_STEPS)) * PI / 180.0
            val cosLat = cos(latRad).toFloat()
            pts[s * 3] = cosLat * sinLon
            pts[s * 3 + 1] = sin(latRad).toFloat()
            pts[s * 3 + 2] = cosLat * cosLon
        }
        add(pts)
    }
}.toTypedArray()

private const val INERTIA_MIN_START_SPEED_PX = 50f
private const val INERTIA_MAX_START_SPEED_PX = 6000f
private const val INERTIA_STOP_SPEED_PX = 6f
private const val INERTIA_FRICTION_PER_SEC = 2.1f
private const val INERTIA_MAX_RELEASE_PAUSE_MS = 100L
private const val MIN_SEG_SQ = 2.25f

private val EnclaveCodes = setOf("LSO", "SMR", "VAT", "SWZ", "GMB", "BRN")

private class JobHolder(var job: Job? = null) {
    fun cancel() {
        job?.cancel()
        job = null
    }
}

private class GlobeBrushCache {
    private var width = -1f
    private var height = -1f
    private var cx = -1f
    private var cy = -1f
    private var radius = -1f
    private var isDark = false
    private var centerColor = Color.Unspecified
    private var edgeColor = Color.Unspecified
    private var rimColor = Color.Unspecified

    lateinit var backdrop: Brush
    lateinit var shadow: Brush
    lateinit var halo: Brush
    lateinit var shading: Brush
    var shadowCenter: Offset = Offset.Zero
    var center: Offset = Offset.Zero
    var shadowRadius = 0f
    var haloRadius = 0f

    fun update(
        width: Float,
        height: Float,
        cx: Float,
        cy: Float,
        radius: Float,
        isDark: Boolean,
        backdropCenter: Color,
        backdropEdge: Color,
        rimColor: Color,
    ) {
        if (this.width == width && this.height == height && this.cx == cx && this.cy == cy &&
            this.radius == radius && this.isDark == isDark &&
            this.centerColor == backdropCenter && this.edgeColor == backdropEdge && this.rimColor == rimColor
        ) return
        this.width = width
        this.height = height
        this.cx = cx
        this.cy = cy
        this.radius = radius
        this.isDark = isDark
        this.centerColor = backdropCenter
        this.edgeColor = backdropEdge
        this.rimColor = rimColor

        center = Offset(cx, cy)
        shadowCenter = Offset(cx, cy + radius * 0.08f)
        shadowRadius = radius * 1.12f
        haloRadius = radius * 1.10f

        backdrop = Brush.radialGradient(
            0.0f to backdropCenter,
            0.55f to backdropCenter,
            1.0f to backdropEdge,
            center = center,
            radius = hypot(width, height) * 0.65f,
        )
        shadow = Brush.radialGradient(
            0.65f to Color.Black.copy(alpha = if (isDark) 0.34f else 0.10f),
            1.0f to Color.Transparent,
            center = shadowCenter,
            radius = shadowRadius,
        )
        halo = Brush.radialGradient(
            0.80f to rimColor.copy(alpha = if (isDark) 0.22f else 0.16f),
            1.0f to Color.Transparent,
            center = center,
            radius = haloRadius,
        )
        shading = Brush.radialGradient(
            0.0f to Color.White.copy(alpha = if (isDark) 0.10f else 0.22f),
            0.65f to Color.Transparent,
            1.0f to Color.Black.copy(alpha = if (isDark) 0.26f else 0.13f),
            center = Offset(cx - radius * 0.26f, cy - radius * 0.28f),
            radius = radius * 1.26f,
        )
    }
}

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
    onZoomCrossedToMap: () -> Boolean,
    onUserInteractionStart: () -> Unit,
    modifier: Modifier = Modifier,
    cancelInertiaToken: Int = 0,
) {
    val coroutineScope = rememberCoroutineScope()
    val density = LocalDensity.current
    val currentCountries by rememberUpdatedState(countries)
    val currentVisited by rememberUpdatedState(visitedCodes)
    val currentTopPadding by rememberUpdatedState(topPaddingPx)
    val currentBottomPadding by rememberUpdatedState(bottomPaddingPx)
    val currentOnTap by rememberUpdatedState(onCountryTap)
    val currentOnCrossToMap by rememberUpdatedState(onZoomCrossedToMap)
    val currentOnInteract by rememberUpdatedState(onUserInteractionStart)

    var viewportSize by remember { mutableStateOf(IntSize.Zero) }
    var pointerDown by remember { mutableStateOf(false) }
    var inertiaActive by remember { mutableStateOf(false) }
    val isInteracting = pointerDown || inertiaActive
    val inertia = remember { JobHolder() }
    val categoryPaths = remember { Array(VisaCategory.entries.size) { Path() } }
    val enclavePath = remember { Path() }
    val borderPath = remember { Path() }
    val selectedBorderPath = remember { Path() }
    val graticulePath = remember { Path() }
    val scratch = remember { FloatArray(24_000) }
    val chainScratch = remember { FloatArray(16_000) }
    val rotation = remember { GlobeRotationMatrix() }
    val brushes = remember { GlobeBrushCache() }

    val graticuleStroke = remember(density) { with(density) { Stroke(width = 0.75.dp.toPx()) } }
    val borderStroke = remember(density) {
        with(density) { Stroke(width = 0.75.dp.toPx(), join = StrokeJoin.Bevel) }
    }
    val selectedStroke = remember(density) {
        with(density) { Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round) }
    }
    val markerStroke = remember(density) { with(density) { Stroke(width = 2.dp.toPx()) } }
    val rimStroke = remember(density) { with(density) { Stroke(width = 1.dp.toPx()) } }
    val markerRadiusPx = remember(density) { with(density) { 5.dp.toPx() } }

    fun cancelInertia() {
        inertia.cancel()
        inertiaActive = false
    }

    LaunchedEffect(cancelInertiaToken) { cancelInertia() }
    DisposableEffect(Unit) { onDispose { cancelInertia() } }

    fun globeCenterX(width: Float) = width * 0.5f
    fun globeCenterY(height: Float, topPad: Float, bottomPad: Float): Float {
        val effectiveTop = topPad.coerceIn(0f, height * 0.15f)
        val effectiveBottom = bottomPad.coerceIn(0f, height * 0.55f)
        val visibleHeight = (height - effectiveTop - effectiveBottom).coerceAtLeast(height * 0.35f)
        return effectiveTop + visibleHeight * 0.53f
    }
    fun globeRadius(width: Float, height: Float, topPad: Float, bottomPad: Float): Float {
        val effectiveTop = topPad.coerceIn(0f, height * 0.15f)
        val effectiveBottom = bottomPad.coerceIn(0f, height * 0.55f)
        val visibleHeight = (height - effectiveTop - effectiveBottom).coerceAtLeast(height * 0.35f)
        return GlobeCameraMath.globeRadiusPx(camera.zoom, min(width, visibleHeight))
    }

    fun launchInertiaFling(initialVx: Float, initialVy: Float) {
        cancelInertia()
        val rawSpeed = hypot(initialVx, initialVy)
        if (rawSpeed < INERTIA_MIN_START_SPEED_PX) return
        val scale = if (rawSpeed > INERTIA_MAX_START_SPEED_PX) INERTIA_MAX_START_SPEED_PX / rawSpeed else 1f
        var vx = initialVx * scale
        var vy = initialVy * scale

        inertiaActive = true
        val job = coroutineScope.launch {
            try {
                var prevNanos = withFrameNanos { it }
                while (hypot(vx, vy) >= INERTIA_STOP_SPEED_PX) {
                    val frameNanos = withFrameNanos { it }
                    val dt = ((frameNanos - prevNanos) / 1_000_000_000f).coerceIn(0f, 0.05f)
                    prevNanos = frameNanos
                    if (dt <= 0f) continue

                    val w = viewportSize.width.toFloat()
                    val h = viewportSize.height.toFloat()
                    if (w <= 0f || h <= 0f) break
                    val radius = globeRadius(w, h, currentTopPadding, currentBottomPadding)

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
            } finally {
                if (inertia.job === coroutineContext[Job]) inertiaActive = false
            }
        }
        inertia.job = job
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .onSizeChanged { viewportSize = it }
            .pointerInput(camera) {
                val dragSlop = viewConfiguration.touchSlop * 0.45f
                val markerHitRadiusPx = 18.dp.toPx()
                val velocityTracker = VelocityTracker()
                awaitEachGesture {
                    val firstDown = awaitFirstDown(requireUnconsumed = true)
                    cancelInertia()
                    currentOnInteract()
                    pointerDown = true
                    try {
                        val downPos = firstDown.position
                        var movedBeyondSlop = false
                        var multiTouchOccurred = false
                        var prevSinglePos = downPos
                        var prevCentroid = Offset.Zero
                        var prevSpread = 0f
                        var hadMultiFrame = false
                        var lastSingleMoveUptimeMs = firstDown.uptimeMillis
                        var releaseUptimeMs = firstDown.uptimeMillis
                        var upConsumed = false
                        velocityTracker.resetTracking()
                        velocityTracker.addPosition(firstDown.uptimeMillis, downPos)

                        while (true) {
                            val event = awaitPointerEvent()
                            val pressed = event.changes.filter { it.pressed }
                            if (pressed.isEmpty()) {
                                event.changes.firstOrNull()?.let {
                                    releaseUptimeMs = it.uptimeMillis
                                    upConsumed = it.isConsumed
                                }
                                break
                            }

                            val w = viewportSize.width.toFloat()
                            val h = viewportSize.height.toFloat()
                            if (w <= 0f || h <= 0f) continue
                            val radius = globeRadius(w, h, currentTopPadding, currentBottomPadding)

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
                                            if (currentOnCrossToMap()) break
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
                                if (!movedBeyondSlop && hypot(pos.x - downPos.x, pos.y - downPos.y) > dragSlop) {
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
                                        for (hSample in pointer.historical) {
                                            velocityTracker.addPosition(hSample.uptimeMillis, hSample.position)
                                        }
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
                        } else if (!movedBeyondSlop && !multiTouchOccurred && !upConsumed) {
                            val w = viewportSize.width.toFloat()
                            val h = viewportSize.height.toFloat()
                            if (w > 0f && h > 0f) {
                                val cx = globeCenterX(w)
                                val cy = globeCenterY(h, currentTopPadding, currentBottomPadding)
                                val radius = globeRadius(w, h, currentTopPadding, currentBottomPadding)
                                val rot = GlobeRotationMatrix.fromCenter(camera.latitude, camera.longitude)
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
                    } finally {
                        pointerDown = false
                    }
                }
            },
    ) {
        // Static rotation-invariant sphere backdrop (cached on GPU offscreen layer during drag & fling)
        Canvas(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen },
        ) {
            val width = size.width
            val height = size.height
            if (width <= 0f || height <= 0f) return@Canvas

            val cx = globeCenterX(width)
            val cy = globeCenterY(height, topPaddingPx, bottomPaddingPx)
            val radius = globeRadius(width, height, topPaddingPx, bottomPaddingPx)
            brushes.update(width, height, cx, cy, radius, isDark, backdropCenterColor, backdropEdgeColor, rimColor)

            // 1. Travel-atlas radial backdrop + subtle grounded shadow and atmospheric halo
            drawRect(brush = brushes.backdrop)
            drawCircle(brush = brushes.shadow, radius = brushes.shadowRadius, center = brushes.shadowCenter)
            drawCircle(brush = brushes.halo, radius = brushes.haloRadius, center = brushes.center)

            // 2. Ocean sphere with subtle 3D cartographic shading
            drawCircle(color = oceanColor, radius = radius, center = brushes.center)
            drawCircle(brush = brushes.shading, radius = radius, center = brushes.center)
        }

        // Dynamic rotating foreground: Auto during drag/fling to avoid FBO copy overhead, Offscreen when stationary
        Canvas(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    compositingStrategy = if (isInteracting) CompositingStrategy.Auto else CompositingStrategy.Offscreen
                },
        ) {
            val width = size.width
            val height = size.height
            if (width <= 0f || height <= 0f) return@Canvas

            val cx = globeCenterX(width)
            val cy = globeCenterY(height, topPaddingPx, bottomPaddingPx)
            val radius = globeRadius(width, height, topPaddingPx, bottomPaddingPx)
            val center = Offset(cx, cy)
            val horizonOval = Rect(cx - radius, cy - radius, cx + radius, cy + radius)
            rotation.setCenter(camera.latitude, camera.longitude)

            // 3. Subtle graticule lines with interpolated horizon crossings (zero popping)
            graticulePath.reset()
            appendGraticule(graticulePath, rotation, cx, cy, radius)
            drawPath(
                path = graticulePath,
                color = rimColor.copy(alpha = if (isDark) 0.24f else 0.32f),
                style = graticuleStroke,
            )

            // 4. Batch all non-enclave countries into 5 category paths (5 drawPath calls total)
            val minSegSq = if (isInteracting) 9.0f else MIN_SEG_SQ
            for (p in categoryPaths) p.reset()
            borderPath.reset()
            selectedBorderPath.reset()

            fun appendCountry(country: GlobeCountry, fillTarget: Path, isSelected: Boolean): Boolean {
                var hasDrawable = false
                for (ring in country.rings) {
                    if (!ring.mayBeVisible(rotation)) continue
                    when (val clipped = HorizonClipper.clipRing(ring.xyz, rotation, scratch, chainScratch)) {
                        is HorizonClipResult.AllHidden -> Unit
                        is HorizonClipResult.AllVisible -> {
                            hasDrawable = true
                            val c = clipped.coords
                            val count = clipped.count
                            val lastIdx = count - 1
                            val x0 = cx + radius * c[0]
                            val y0 = cy - radius * c[1]
                            fillTarget.moveTo(x0, y0)
                            borderPath.moveTo(x0, y0)
                            if (isSelected) selectedBorderPath.moveTo(x0, y0)
                            var lastX = x0
                            var lastY = y0
                            for (i in 1 until count) {
                                val sx = cx + radius * c[i * 2]
                                val sy = cy - radius * c[i * 2 + 1]
                                val dx = sx - lastX
                                val dy = sy - lastY
                                if (i == lastIdx || dx * dx + dy * dy >= minSegSq) {
                                    fillTarget.lineTo(sx, sy)
                                    borderPath.lineTo(sx, sy)
                                    if (isSelected) selectedBorderPath.lineTo(sx, sy)
                                    lastX = sx
                                    lastY = sy
                                }
                            }
                            fillTarget.close()
                            borderPath.close()
                            if (isSelected) selectedBorderPath.close()
                        }
                        is HorizonClipResult.Clipped -> {
                            hasDrawable = true
                            for (loop in clipped.fillLoops) {
                                var started = false
                                var lastX = 0f
                                var lastY = 0f
                                for (segment in loop) {
                                    val c = segment.chain.coords
                                    val count = segment.chain.count
                                    if (count < 2) continue
                                    val lastIdx = count - 1
                                    val x0 = cx + radius * c[0]
                                    val y0 = cy - radius * c[1]
                                    if (!started) {
                                        fillTarget.moveTo(x0, y0)
                                        started = true
                                    } else {
                                        fillTarget.lineTo(x0, y0)
                                    }
                                    lastX = x0
                                    lastY = y0
                                    for (i in 1 until count) {
                                        val sx = cx + radius * c[i * 2]
                                        val sy = cy - radius * c[i * 2 + 1]
                                        val dx = sx - lastX
                                        val dy = sy - lastY
                                        if (i == lastIdx || dx * dx + dy * dy >= minSegSq) {
                                            fillTarget.lineTo(sx, sy)
                                            lastX = sx
                                            lastY = sy
                                        }
                                    }
                                    if (segment.arcSweepDeg < -0.05f && segment.arcSweepDeg > -180.05f) {
                                        fillTarget.arcTo(
                                            rect = horizonOval,
                                            startAngleDegrees = segment.arcStartDeg,
                                            sweepAngleDegrees = segment.arcSweepDeg,
                                            forceMoveTo = false,
                                        )
                                    }
                                }
                                if (started) fillTarget.close()
                            }
                            for (chain in clipped.strokeChains) {
                                val c = chain.coords
                                val count = chain.count
                                if (count < 2) continue
                                val lastIdx = count - 1
                                val x0 = cx + radius * c[0]
                                val y0 = cy - radius * c[1]
                                borderPath.moveTo(x0, y0)
                                if (isSelected) selectedBorderPath.moveTo(x0, y0)
                                var lastX = x0
                                var lastY = y0
                                for (i in 1 until count) {
                                    val sx = cx + radius * c[i * 2]
                                    val sy = cy - radius * c[i * 2 + 1]
                                    val dx = sx - lastX
                                    val dy = sy - lastY
                                    if (i == lastIdx || dx * dx + dy * dy >= minSegSq) {
                                        borderPath.lineTo(sx, sy)
                                        if (isSelected) selectedBorderPath.lineTo(sx, sy)
                                        lastX = sx
                                        lastY = sy
                                    }
                                }
                            }
                        }
                    }
                }
                return hasDrawable
            }

            for (country in countries) {
                if (country.code in EnclaveCodes) continue
                val category = categoryByCode[country.code] ?: VisaCategory.VisaRequired
                appendCountry(country, categoryPaths[category.ordinal], country.code == selectedCode)
            }

            // Draw batched fills in fixed layer order
            val drawOrder = arrayOf(
                VisaCategory.VisaRequired,
                VisaCategory.VisaFree,
                VisaCategory.VisaOnArrival,
                VisaCategory.Eta,
                VisaCategory.MyVisa,
            )
            for (category in drawOrder) {
                val path = categoryPaths[category.ordinal]
                if (!path.isEmpty) drawPath(path = path, color = category.color)
            }

            // Draw enclaves on top regardless of surrounding country's category
            for (country in countries) {
                if (country.code !in EnclaveCodes) continue
                enclavePath.reset()
                if (appendCountry(country, enclavePath, country.code == selectedCode)) {
                    val color = (categoryByCode[country.code] ?: VisaCategory.VisaRequired).color
                    drawPath(path = enclavePath, color = color)
                }
            }

            if (!borderPath.isEmpty) {
                drawPath(path = borderPath, color = borderColor, style = borderStroke)
            }

            // 5. Selected country highlight border on top
            if (selectedCode != null && !selectedBorderPath.isEmpty) {
                drawPath(path = selectedBorderPath, color = highlightColor, style = selectedStroke)
            }

            // 6. Visited country markers (front hemisphere only)
            if (visitedCodes.isNotEmpty()) {
                for (country in countries) {
                    if (country.code !in visitedCodes) continue
                    val zp = rotation.m20 * country.markerX + rotation.m21 * country.markerY + rotation.m22 * country.markerZ
                    if (zp <= 0.04f) continue
                    val xp = rotation.m00 * country.markerX + rotation.m01 * country.markerY + rotation.m02 * country.markerZ
                    val yp = rotation.m10 * country.markerX + rotation.m11 * country.markerY + rotation.m12 * country.markerZ
                    val alpha = (zp / 0.18f).coerceIn(0f, 1f)
                    val pos = Offset(cx + radius * xp, cy - radius * yp)
                    drawCircle(color = highlightColor.copy(alpha = alpha), radius = markerRadiusPx, center = pos)
                    drawCircle(color = borderColor.copy(alpha = alpha), radius = markerRadiusPx, center = pos, style = markerStroke)
                }
            }

            // 7. Clean rim outline
            drawCircle(
                color = rimColor.copy(alpha = if (isDark) 0.55f else 0.65f),
                radius = radius,
                center = center,
                style = rimStroke,
            )
        }
    }
}

private fun appendGraticule(
    path: Path,
    rot: GlobeRotationMatrix,
    cx: Float,
    cy: Float,
    radius: Float,
) {
    for (curve in GraticuleCurves) {
        val count = curve.size / 3
        var prevXp = 0f
        var prevYp = 0f
        var prevZp = -1f
        var penDown = false

        for (i in 0 until count) {
            val base = i * 3
            val x = curve[base]
            val y = curve[base + 1]
            val z = curve[base + 2]
            val xp = rot.m00 * x + rot.m01 * y + rot.m02 * z
            val yp = rot.m10 * x + rot.m11 * y + rot.m12 * z
            val zp = rot.m20 * x + rot.m21 * y + rot.m22 * z

            if (i > 0 && ((prevZp < 0f && zp >= 0f) || (prevZp >= 0f && zp < 0f))) {
                val denom = prevZp - zp
                val t = if (abs(denom) < 1e-6f) 0.5f else (prevZp / denom).coerceIn(0f, 1f)
                var hx = prevXp + t * (xp - prevXp)
                var hy = prevYp + t * (yp - prevYp)
                val len = sqrt(hx * hx + hy * hy)
                if (len > 1e-6f) {
                    hx /= len
                    hy /= len
                    val hSx = cx + radius * hx
                    val hSy = cy - radius * hy
                    if (zp >= 0f) {
                        path.moveTo(hSx, hSy)
                        penDown = true
                    } else if (penDown) {
                        path.lineTo(hSx, hSy)
                        penDown = false
                    }
                }
            }

            if (zp >= 0f) {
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

            prevXp = xp
            prevYp = yp
            prevZp = zp
        }
    }
}
