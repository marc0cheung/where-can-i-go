package com.marcocheung.wherecanigo.ui

import android.content.ComponentCallbacks2
import android.content.res.Configuration
import android.util.Log
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.IconButton
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.style.layers.BackgroundLayer
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.json.JSONObject
import org.maplibre.android.style.layers.PropertyFactory
import java.io.IOException
import java.util.Locale

data class MapCountry(val code: String, val name: String)

/** A one-shot camera request; `id` makes repeated requests for the same country distinct. */
data class FlyRequest(val code: String, val id: Long = System.nanoTime())

class MapCamera {
    var latitude by mutableDoubleStateOf(20.0)
    var longitude by mutableDoubleStateOf(15.0)
    var zoom by mutableDoubleStateOf(0.7)
    var bearing by mutableDoubleStateOf(0.0)

    companion object {
        val Saver = listSaver<MapCamera, Double>(
            save = { listOf(it.latitude, it.longitude, it.zoom, it.bearing) },
            restore = {
                MapCamera().apply {
                    latitude = it[0]
                    longitude = it[1]
                    zoom = it[2]
                    bearing = it[3]
                }
            },
        )
    }
}

private const val COUNTRY_CODE = MAP_ISO3

internal fun countryCodeFilter(codes: Set<String>): Expression {
    val byCode = if (codes.isEmpty()) {
        Expression.eq(Expression.get(COUNTRY_CODE), Expression.literal(""))
    } else {
        // The JNI bridge accepts literal arrays, not Kotlin/Java collections.
        Expression.`in`(Expression.get(COUNTRY_CODE), Expression.literal(codes.toTypedArray()))
    }
    val names = mapCodeByName.filterValues { it in codes }.keys
    return if (names.isEmpty()) byCode else Expression.any(byCode,
        Expression.`in`(Expression.get("name"), Expression.literal(names.toTypedArray())))
}

private const val STYLE = """{
  "version": 8,
  "sources": {
    "countries": {
      "type": "geojson",
      "data": "asset://world-countries.geojson",
      "attribution": "Natural Earth · Public domain / PDDL"
    }
  },
  "layers": [
    {"id":"ocean","type":"background","paint":{"background-color":"#d8e6f4"}},
    {"id":"land","type":"fill","source":"countries","paint":{"fill-color":"#7c8595"}},
    {"id":"visa-free","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#2e7d32"}},
    {"id":"visa-on-arrival","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#e65100"}},
    {"id":"my-visa","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#8cb894"}},
    {"id":"eta","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#0077b6"}},
    {"id":"borders","type":"line","source":"countries","paint":{"line-color":"#ffffff","line-width":0.7}},
    {"id":"selected","type":"line","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"line-color":"#0b57d0","line-width":2.5}}
  ]
}"""

@Composable
fun WorldMap(
    camera: MapCamera,
    selectedCode: String?,
    categoryByCode: Map<String, VisaCategory>,
    onCountrySelected: (MapCountry) -> Unit,
    modifier: Modifier = Modifier,
    flyRequest: FlyRequest? = null,
    cameraBottomPadding: androidx.compose.ui.unit.Dp = 0.dp,
    visitedCodes: Set<String> = emptySet(),
    overlay: @Composable BoxScope.() -> Unit = {},
) {
    if (LocalInspectionMode.current) {
        Box(modifier) { Text(stringResource(R.string.map_preview)) }
        return
    }
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val onSelected by rememberUpdatedState(onCountrySelected)
    val selection by rememberUpdatedState(selectedCode)
    var loading by remember { mutableStateOf(true) }
    var rendered by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var retry by remember { mutableStateOf(0) }
    var countryNames by remember { mutableStateOf<Map<String, String>?>(null) }
    var globeCountries by remember { mutableStateOf<List<GlobeCountry>?>(null) }
    var isGlobeMode by remember { mutableStateOf(camera.zoom < GLOBE_TO_MAP_ZOOM) }
    val currentIsGlobeMode by rememberUpdatedState(isGlobeMode)
    var isProgrammaticCameraMove by remember { mutableStateOf(false) }
    val currentProgrammaticMove by rememberUpdatedState(isProgrammaticCameraMove)
    var cameraAnimJob by remember { mutableStateOf<Job?>(null) }
    var cancelInertiaToken by remember { mutableStateOf(0) }
    var containerSize by remember { mutableStateOf(IntSize.Zero) }
    val currentLocale = LocalConfiguration.current.locales[0]
    val mapError by rememberUpdatedState(stringResource(R.string.map_error))
    val zoomInDescription = stringResource(R.string.zoom_in)
    val zoomOutDescription = stringResource(R.string.zoom_out)
    val colors = MaterialTheme.colorScheme
    val isDark = colors.surface.luminance() < colors.onSurface.luminance()
    val oceanColor = if (isDark) Color(0xFF20323F) else Color(0xFFCBDCE7)
    val backdropCenterColor = if (isDark) Color(0xFF1C2126) else Color(0xFFF1EDE5)
    val backdropEdgeColor = if (isDark) Color(0xFF0E1113) else Color(0xFFD9D2C5)
    val borderColor = if (isDark) Color(0xFF273138) else Color(0xFFF8F6F2)
    val rimColor = if (isDark) Color(0xFF496476) else Color(0xFF8EA7B8)
    val highlightColor = colors.primary
    val ocean = oceanColor.toArgb()
    val border = borderColor.toArgb()
    val highlight = highlightColor.toArgb()
    val topPaddingPx = WindowInsets.statusBars.getTop(density).toFloat()
    var nativeMap by remember { mutableStateOf<MapLibreMap?>(null) }
    val rawBottomPaddingPx = with(density) { cameraBottomPadding.toPx() }
    val animatedBottomPaddingPx by animateFloatAsState(
        targetValue = rawBottomPaddingPx,
        animationSpec = tween(durationMillis = 220, easing = FastOutSlowInEasing),
        label = "globe-bottom-padding",
    )
    val currentBottomPaddingPx by rememberUpdatedState(animatedBottomPaddingPx)

    fun effectiveMapBottomPadding(): Double {
        val h = containerSize.height.toFloat().takeIf { it > 0f } ?: mapViewHeightFallback(context)
        return currentBottomPaddingPx.coerceIn(0f, h * 0.55f).toDouble()
    }

    fun enterMapMode(targetZoom: Double = camera.zoom) {
        val map = nativeMap ?: return
        cancelInertiaToken++
        val nextZoom = targetZoom.coerceAtLeast(GLOBE_TO_MAP_ZOOM)
        camera.zoom = nextZoom
        camera.bearing = 0.0
        isProgrammaticCameraMove = true
        map.moveCamera(
            CameraUpdateFactory.newCameraPosition(
                CameraPosition.Builder()
                    .target(LatLng(camera.latitude, camera.longitude))
                    .zoom(nextZoom)
                    .bearing(0.0)
                    .padding(0.0, 0.0, 0.0, effectiveMapBottomPadding())
                    .build(),
            ),
        )
        isGlobeMode = false
        isProgrammaticCameraMove = false
    }

    fun enterGlobeMode(targetZoom: Double? = null) {
        nativeMap?.let { map ->
            map.cameraPosition.target?.let {
                camera.latitude = GlobeCameraMath.clampLatitude(it.latitude)
                camera.longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
            }
            val syncedZoom = targetZoom ?: map.cameraPosition.zoom
            camera.zoom = syncedZoom.coerceIn(GLOBE_MIN_ZOOM, MAP_TO_GLOBE_ZOOM)
            camera.bearing = 0.0
            map.cancelTransitions()
        } ?: run {
            if (targetZoom != null) camera.zoom = targetZoom.coerceIn(GLOBE_MIN_ZOOM, MAP_TO_GLOBE_ZOOM)
        }
        isGlobeMode = true
    }

    fun animateGlobeCamera(
        targetLat: Double,
        targetLon: Double,
        targetZoom: Double,
        durationMs: Int = 360,
        onComplete: (() -> Unit)? = null,
    ) {
        cancelInertiaToken++
        cameraAnimJob?.cancel()
        val startLat = camera.latitude
        val startLon = camera.longitude
        val startZoom = camera.zoom
        val deltaLon = GlobeCameraMath.shortestLongitudeDelta(startLon, targetLon)
        val clampedTargetLat = GlobeCameraMath.clampLatitude(targetLat)
        cameraAnimJob = scope.launch {
            val anim = Animatable(0f)
            anim.animateTo(1f, tween(durationMs, easing = FastOutSlowInEasing)) {
                val t = value.toDouble()
                camera.latitude = startLat + (clampedTargetLat - startLat) * t
                camera.longitude = GlobeCameraMath.normalizeLongitude(startLon + deltaLon * t)
                camera.zoom = startZoom + (targetZoom - startZoom) * t
            }
            onComplete?.invoke()
        }
    }

    LaunchedEffect(retry, currentLocale) {
        try {
            val (names, loadedGlobe) = withContext(Dispatchers.IO) {
                val loaded = GlobeGeometryLoader.load(context)
                require(loaded.isNotEmpty()) {
                    "Bundled country geometry is empty"
                }
                val data = context.assets.open("countries.json").bufferedReader().use {
                    JSONArray(it.readText())
                }
                val localizedNames = buildMap {
                    for (index in 0 until data.length()) {
                        val country = data.getJSONObject(index)
                        val localized = Locale.Builder().setRegion(country.getString("iso2"))
                            .build().getDisplayCountry(currentLocale)
                        put(country.getString("code"), localized.ifBlank { country.getString("name") })
                    }
                }
                localizedNames to loaded
            }
            countryNames = names
            globeCountries = loadedGlobe
            error = null
        } catch (failure: IOException) {
            Log.e("WorldMap", "Cannot read bundled map", failure)
            error = mapError
            loading = false
        } catch (failure: IllegalArgumentException) {
            Log.e("WorldMap", "Invalid bundled geometry", failure)
            error = mapError
            loading = false
        } catch (failure: org.json.JSONException) {
            Log.e("WorldMap", "Invalid bundled country names", failure)
            error = mapError
            loading = false
        }
    }

    val mapView = remember(context, retry) {
        MapLibre.getInstance(context)
        val options = MapLibreMapOptions.createFromAttributes(context).textureMode(true)
        MapView(context, options).apply { onCreate(null) }
    }
    LaunchedEffect(countryNames, selectedCode) {
        selectedCode?.let { code ->
            countryNames?.get(code)?.let { name -> onSelected(MapCountry(code, name)) }
        }
    }
    DisposableEffect(mapView, lifecycle) {
        var started = false
        var resumed = false
        fun syncLifecycle() {
            val shouldStart = lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)
            val shouldResume = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
            if (resumed && !shouldResume) {
                mapView.onPause()
                resumed = false
            }
            if (started && !shouldStart) {
                mapView.onStop()
                started = false
            }
            if (!started && shouldStart) {
                mapView.onStart()
                started = true
            }
            if (!resumed && shouldResume) {
                mapView.onResume()
                resumed = true
            }
        }
        val observer = LifecycleEventObserver { _, _ -> syncLifecycle() }
        val memoryCallback = object : ComponentCallbacks2 {
            override fun onConfigurationChanged(newConfig: Configuration) = Unit
            override fun onLowMemory() = mapView.onLowMemory()
            override fun onTrimMemory(level: Int) {
                if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) mapView.onLowMemory()
            }
        }
        lifecycle.addObserver(observer)
        context.registerComponentCallbacks(memoryCallback)
        syncLifecycle()
        onDispose {
            cameraAnimJob?.cancel()
            lifecycle.removeObserver(observer)
            context.unregisterComponentCallbacks(memoryCallback)
            if (resumed) mapView.onPause()
            if (started) mapView.onStop()
            nativeMap = null
            mapView.onDestroy()
        }
    }

    LaunchedEffect(mapView, countryNames != null) {
        if (countryNames == null || error != null) return@LaunchedEffect
        loading = true
        rendered = false
        mapView.addOnDidFinishRenderingMapListener { fully ->
            if (fully) rendered = true
        }
        mapView.addOnDidFailLoadingMapListener { message ->
            Log.e("WorldMap", "Map loading failed: $message")
            error = mapError
            loading = false
        }
        mapView.getMapAsync { map ->
            nativeMap = map
            map.setMinZoomPreference(MAP_MIN_ZOOM)
            map.uiSettings.apply {
                isLogoEnabled = false
                isAttributionEnabled = false
                isTiltGesturesEnabled = false
            }
            val initialZoom = camera.zoom.coerceAtLeast(GLOBE_TO_MAP_ZOOM)
            map.cameraPosition = CameraPosition.Builder()
                .target(LatLng(camera.latitude, camera.longitude))
                .zoom(initialZoom)
                .bearing(camera.bearing)
                .padding(0.0, 0.0, 0.0, effectiveMapBottomPadding())
                .build()
            map.addOnCameraMoveListener {
                if (currentIsGlobeMode || currentProgrammaticMove) return@addOnCameraMoveListener
                val position = map.cameraPosition
                position.target?.let {
                    camera.latitude = GlobeCameraMath.clampLatitude(it.latitude)
                    camera.longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
                }
                camera.zoom = position.zoom
                camera.bearing = position.bearing
                if (position.zoom <= MAP_TO_GLOBE_ZOOM) {
                    enterGlobeMode(position.zoom)
                }
            }
            map.addOnCameraIdleListener {
                if (currentIsGlobeMode || currentProgrammaticMove) return@addOnCameraIdleListener
                val position = map.cameraPosition
                position.target?.let {
                    camera.latitude = GlobeCameraMath.clampLatitude(it.latitude)
                    camera.longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
                }
                camera.zoom = position.zoom
                camera.bearing = position.bearing
                if (position.zoom <= MAP_TO_GLOBE_ZOOM) {
                    enterGlobeMode(position.zoom)
                }
            }
            map.addOnMapClickListener { point ->
                if (currentIsGlobeMode) return@addOnMapClickListener false
                val features = map.queryRenderedFeatures(map.projection.toScreenLocation(point), "visited-markers", "land")
                val code = features.firstNotNullOfOrNull { feature ->
                    mapCountryCode(feature.properties()?.get(COUNTRY_CODE)?.asString,
                        feature.properties()?.get("name")?.asString)
                        ?.takeIf { countryNames?.containsKey(it) == true }
                }
                if (code != null) {
                    countryNames?.get(code)?.let { onSelected(MapCountry(code, it)) }
                    true
                } else false
            }
            map.setStyle(Style.Builder().fromJson(STYLE)) {
                loading = false
                error = null
            }
        }
    }
    LaunchedEffect(nativeMap, selectedCode, categoryByCode, ocean, border, highlight, loading) {
        nativeMap?.style?.let { style ->
            style.getLayerAs<BackgroundLayer>("ocean")?.setProperties(PropertyFactory.backgroundColor(ocean))
            style.getLayerAs<FillLayer>("land")?.setProperties(PropertyFactory.fillColor(VisaCategory.VisaRequired.color.toArgb()))
            mapOf(
                VisaCategory.VisaFree to "visa-free",
                VisaCategory.VisaOnArrival to "visa-on-arrival",
                VisaCategory.MyVisa to "my-visa",
                VisaCategory.Eta to "eta",
            ).forEach { (category, layerId) ->
                val codes = categoryByCode.filterValues { it == category }.keys
                val filter = countryCodeFilter(codes)
                style.getLayerAs<FillLayer>(layerId)?.apply {
                    setProperties(PropertyFactory.fillColor(category.color.toArgb()))
                    setFilter(filter)
                }
            }
            style.getLayerAs<LineLayer>("borders")?.setProperties(PropertyFactory.lineColor(border))
            style.getLayerAs<LineLayer>("selected")?.apply {
                setProperties(PropertyFactory.lineColor(highlight))
                setFilter(countryCodeFilter(setOfNotNull(selection)))
            }
        }
    }

    LaunchedEffect(nativeMap, loading, visitedCodes, highlight, border) {
        val map = nativeMap ?: return@LaunchedEffect
        if (loading) return@LaunchedEffect
        try {
            val markers = if (visitedCodes.isEmpty()) emptyMap() else withContext(Dispatchers.IO) {
                MiniMapOutlines.load(context).associate { it.code to it.marker }
            }
            val features = JSONArray(visitedCodes.mapNotNull { code ->
                markers[code]?.let { (longitude, latitude) ->
                    JSONObject().put("type", "Feature").put("properties", JSONObject().put(COUNTRY_CODE, code))
                        .put("geometry", JSONObject().put("type", "Point")
                            .put("coordinates", JSONArray(listOf(longitude, latitude))))
                }
            })
            map.style?.let { style ->
                val points = JSONObject().put("type", "FeatureCollection").put("features", features).toString()
                val source = style.getSourceAs<GeoJsonSource>("visited-countries")
                if (source == null) style.addSource(GeoJsonSource("visited-countries", points)) else source.setGeoJson(points)
                if (style.getLayer("visited-markers") == null) style.addLayer(CircleLayer("visited-markers", "visited-countries"))
                style.getLayerAs<CircleLayer>("visited-markers")?.setProperties(
                    PropertyFactory.circleRadius(5f), PropertyFactory.circleColor(highlight),
                    PropertyFactory.circleStrokeColor(border), PropertyFactory.circleStrokeWidth(2f))
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
        catch (failure: Exception) { AppState.get(context).reportError(R.string.map_error, failure) }
    }

    LaunchedEffect(nativeMap, flyRequest, loading, globeCountries) {
        val request = flyRequest ?: return@LaunchedEffect
        val map = nativeMap ?: return@LaunchedEffect
        if (loading) return@LaunchedEffect
        val targetCountry = globeCountries?.firstOrNull { it.code == request.code }
        val mainland = targetCountry?.mainland ?: try {
            withContext(Dispatchers.IO) { MiniMapOutlines.load(context).firstOrNull { it.code == request.code }?.mainland }
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
        catch (failure: Exception) { Log.e("WorldMap", "Cannot compute country bounds", failure); null }
            ?: return@LaunchedEffect

        val bounds = LatLngBounds.from(mainland.north, mainland.east, mainland.south, mainland.west)
        val densityValue = density.density
        val padding = (48 * densityValue).toInt()
        val viewportHeight = containerSize.height.takeIf { it > 0 } ?: mapView.height
        val bottom = (padding + cameraBottomPadding.value * densityValue).toInt()
            .coerceAtMost((viewportHeight * 0.65f).toInt()).coerceAtLeast(padding)

        val targetLat = targetCountry?.markerLat ?: ((mainland.north + mainland.south) * 0.5)
        val targetLon = targetCountry?.markerLon ?: ((mainland.east + mainland.west) * 0.5)

        if (currentIsGlobeMode) {
            animateGlobeCamera(
                targetLat = targetLat,
                targetLon = targetLon,
                targetZoom = GLOBE_TO_MAP_ZOOM,
                durationMs = 620,
            ) {
                enterMapMode(GLOBE_TO_MAP_ZOOM)
                isProgrammaticCameraMove = true
                map.animateCamera(
                    CameraUpdateFactory.newLatLngBounds(bounds, padding, padding, padding, bottom),
                    580,
                    object : MapLibreMap.CancelableCallback {
                        override fun onCancel() { isProgrammaticCameraMove = false }
                        override fun onFinish() {
                            isProgrammaticCameraMove = false
                            val pos = map.cameraPosition
                            pos.target?.let {
                                camera.latitude = GlobeCameraMath.clampLatitude(it.latitude)
                                camera.longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
                            }
                            camera.zoom = pos.zoom
                            camera.bearing = pos.bearing
                        }
                    },
                )
            }
        } else {
            isProgrammaticCameraMove = true
            map.animateCamera(
                CameraUpdateFactory.newLatLngBounds(bounds, padding, padding, padding, bottom),
                1100,
                object : MapLibreMap.CancelableCallback {
                    override fun onCancel() { isProgrammaticCameraMove = false }
                    override fun onFinish() {
                        isProgrammaticCameraMove = false
                        val pos = map.cameraPosition
                        pos.target?.let {
                            camera.latitude = GlobeCameraMath.clampLatitude(it.latitude)
                            camera.longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
                        }
                        camera.zoom = pos.zoom
                        camera.bearing = pos.bearing
                    }
                },
            )
        }
    }

    val controlsReady = !loading && (rendered || (isGlobeMode && globeCountries != null)) && error == null

    Box(
        modifier
            .onSizeChanged { containerSize = it }
            .testTag("world-map")
            .semantics {
                stateDescription = "${camera.latitude},${camera.longitude},${camera.zoom}"
            },
    ) {
        key(mapView) {
            AndroidView(
                factory = { mapView },
                modifier = Modifier.fillMaxSize().graphicsLayer {
                    alpha = if (isGlobeMode) 0f else 1f
                },
            )
        }
        val loadedGlobe = globeCountries
        if (isGlobeMode && loadedGlobe != null && error == null) {
            InteractiveGlobe(
                countries = loadedGlobe,
                camera = camera,
                selectedCode = selectedCode,
                categoryByCode = categoryByCode,
                visitedCodes = visitedCodes,
                topPaddingPx = topPaddingPx,
                bottomPaddingPx = animatedBottomPaddingPx,
                isDark = isDark,
                oceanColor = oceanColor,
                backdropCenterColor = backdropCenterColor,
                backdropEdgeColor = backdropEdgeColor,
                borderColor = borderColor,
                rimColor = rimColor,
                highlightColor = highlightColor,
                onCountryTap = { code ->
                    countryNames?.get(code)?.let { name -> onSelected(MapCountry(code, name)) }
                },
                onZoomCrossedToMap = { enterMapMode(camera.zoom) },
                onUserInteractionStart = { cameraAnimJob?.cancel() },
                cancelInertiaToken = cancelInertiaToken,
                modifier = Modifier.fillMaxSize().testTag("interactive-globe"),
            )
        }
        AnimatedVisibility(
            visible = controlsReady,
            enter = fadeIn(tween(220)) + scaleIn(tween(220), initialScale = 0.9f),
            exit = fadeOut(tween(150)) + scaleOut(tween(150), targetScale = 0.9f),
            modifier = Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(top = 12.dp, end = 12.dp),
        ) {
            Surface(
                modifier = Modifier.testTag("map-controls"),
                shape = RoundedCornerShape(16.dp),
                color = listItemColor(),
                contentColor = colors.onSurface,
                border = BorderStroke(1.dp, colors.outlineVariant.copy(alpha = 0.6f)),
                shadowElevation = 3.dp,
            ) {
                Column {
                    IconButton(onClick = {
                        if (isGlobeMode) {
                            val nextZoom = (camera.zoom + 0.8).coerceAtMost(GLOBE_TO_MAP_ZOOM)
                            animateGlobeCamera(camera.latitude, camera.longitude, nextZoom, 260) {
                                if (nextZoom >= GLOBE_TO_MAP_ZOOM) enterMapMode(GLOBE_TO_MAP_ZOOM)
                            }
                        } else {
                            nativeMap?.animateCamera(CameraUpdateFactory.zoomIn())
                        }
                    }, modifier = Modifier.testTag("map-zoom-in")) {
                        Text("+", modifier = Modifier.semantics {
                            contentDescription = zoomInDescription
                        })
                    }
                    IconButton(onClick = {
                        if (isGlobeMode) {
                            val nextZoom = (camera.zoom - 0.6).coerceAtLeast(GLOBE_MIN_ZOOM)
                            animateGlobeCamera(camera.latitude, camera.longitude, nextZoom, 260)
                        } else {
                            val currentZoom = nativeMap?.cameraPosition?.zoom ?: camera.zoom
                            if (currentZoom - 1.0 <= MAP_TO_GLOBE_ZOOM) {
                                val targetZoom = (currentZoom - 1.0).coerceAtLeast(GLOBE_MIN_ZOOM)
                                enterGlobeMode(MAP_TO_GLOBE_ZOOM)
                                animateGlobeCamera(camera.latitude, camera.longitude, targetZoom, 280)
                            } else {
                                nativeMap?.animateCamera(CameraUpdateFactory.zoomOut())
                            }
                        }
                    }, modifier = Modifier.testTag("map-zoom-out")) {
                        Text("−", modifier = Modifier.semantics {
                            contentDescription = zoomOutDescription
                        })
                    }
                    IconButton(onClick = {
                        if (!isGlobeMode) enterGlobeMode()
                        animateGlobeCamera(20.0, 15.0, GLOBE_DEFAULT_ZOOM, 420)
                    }, modifier = Modifier.testTag("map-reset")) {
                        Icon(
                            androidx.compose.ui.res.painterResource(R.drawable.ic_globe),
                            contentDescription = stringResource(R.string.world_reset),
                        )
                    }
                }
            }
        }
        overlay()
        AnimatedVisibility(
            visible = loading || error != null,
            enter = fadeIn(tween(200)),
            exit = fadeOut(tween(180)),
            modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 12.dp, start = 16.dp, end = 16.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(20.dp),
            ) {
                Column(
                    Modifier.padding(16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (error != null) {
                        Text(error!!, modifier = Modifier.testTag("map-error"))
                        TextButton(onClick = {
                            countryNames = null
                            globeCountries = null
                            error = null
                            loading = true
                            retry++
                        }) { Text(stringResource(R.string.retry)) }
                    } else {
                        CircularProgressIndicator(Modifier.size(24.dp))
                        Text(stringResource(R.string.map_loading))
                    }
                }
            }
        }
    }
}

private fun mapViewHeightFallback(context: android.content.Context): Float =
    context.resources.displayMetrics.heightPixels.toFloat()
