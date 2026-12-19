package com.marcocheung.wherecanigo.ui

import android.content.ComponentCallbacks2
import android.content.Context
import android.content.res.Configuration
import android.util.Log
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.statusBars
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInteropFilter
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.BackgroundLayer
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.sources.GeoJsonSource
import java.io.IOException
import java.util.IllformedLocaleException
import java.util.Locale

data class MapCountry(val code: String, val name: String)

internal val MapCameraProviderKey = SemanticsPropertyKey<() -> String>("MapCameraProvider")

/** A one-shot camera request; `id` makes repeated requests for the same country distinct. */
data class FlyRequest(val code: String, val id: Long = System.nanoTime())

private const val DEFAULT_CAMERA_LAT = 20.0
private const val DEFAULT_CAMERA_LON = 15.0

@Stable
class MapCamera {
    var latitude by mutableDoubleStateOf(DEFAULT_CAMERA_LAT)
    var longitude by mutableDoubleStateOf(DEFAULT_CAMERA_LON)
    var zoom by mutableDoubleStateOf(GLOBE_DEFAULT_ZOOM)
    var bearing by mutableDoubleStateOf(0.0)

    fun syncFrom(position: CameraPosition) {
        position.target?.let {
            latitude = GlobeCameraMath.clampLatitude(it.latitude)
            longitude = GlobeCameraMath.normalizeLongitude(it.longitude)
        }
        zoom = position.zoom
        bearing = position.bearing
    }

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
    return if (names.isEmpty()) byCode else Expression.any(
        byCode,
        Expression.`in`(Expression.get("name"), Expression.literal(names.toTypedArray())),
    )
}

private fun buildMapStyleJson(oceanHex: String, borderHex: String, highlightHex: String): String = """{
  "version": 8,
  "sources": {
    "countries": {
      "type": "geojson",
      "data": "asset://world-countries.geojson",
      "attribution": "Natural Earth · Public domain / PDDL"
    }
  },
  "layers": [
    {"id":"ocean","type":"background","paint":{"background-color":"$oceanHex"}},
    {"id":"land","type":"fill","source":"countries","paint":{"fill-color":"#B8B2A6"}},
    {"id":"visa-free","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#2F7A57"}},
    {"id":"visa-on-arrival","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#C9822B"}},
    {"id":"my-visa","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#7B619E"}},
    {"id":"eta","type":"fill","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"fill-color":"#3D75A8"}},
    {"id":"borders","type":"line","source":"countries","paint":{"line-color":"$borderHex","line-width":0.7}},
    {"id":"selected","type":"line","source":"countries","filter":["==","ISO3166-1-Alpha-3",""],
      "paint":{"line-color":"$highlightHex","line-width":2.5}}
  ]
}"""

private fun Color.toHexRgb(): String = String.format(Locale.ROOT, "#%06X", 0xFFFFFF and toArgb())

private class CameraAnimJobHolder(var job: Job? = null) {
    fun cancel() {
        job?.cancel()
        job = null
    }
}

@Composable
fun WorldMap(
    camera: MapCamera,
    selectedCode: String?,
    categoryByCode: Map<String, VisaCategory>,
    onCountrySelected: (MapCountry) -> Unit,
    modifier: Modifier = Modifier,
    flyRequest: FlyRequest? = null,
    cameraBottomPadding: Dp = 0.dp,
    visitedCodes: Set<String> = emptySet(),
    isOccluded: () -> Boolean = { false },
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
    var retry by remember { mutableIntStateOf(0) }
    var countryNames by remember { mutableStateOf<Map<String, String>?>(null) }
    var globeCountries by remember { mutableStateOf<List<GlobeCountry>?>(null) }
    var isGlobeMode by remember { mutableStateOf(camera.zoom < GLOBE_TO_MAP_ZOOM) }
    val currentIsGlobeMode by rememberUpdatedState(isGlobeMode)
    var isProgrammaticCameraMove by remember { mutableStateOf(false) }
    val currentProgrammaticMove by rememberUpdatedState(isProgrammaticCameraMove)
    val cameraAnim = remember { CameraAnimJobHolder() }
    var cancelInertiaToken by remember { mutableIntStateOf(0) }
    var lastHandledFlyId by remember { mutableLongStateOf(Long.MIN_VALUE) }
    var containerSize by remember { mutableStateOf(IntSize.Zero) }
    val locales = LocalConfiguration.current.locales
    val currentLocale = if (locales.isEmpty) Locale.getDefault() else (locales[0] ?: Locale.getDefault())
    val mapError by rememberUpdatedState(stringResource(R.string.map_error))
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

    fun makeCameraCallback(map: MapLibreMap, syncCameraOnFinish: Boolean): MapLibreMap.CancelableCallback =
        object : MapLibreMap.CancelableCallback {
            override fun onCancel() {
                isProgrammaticCameraMove = false
            }

            override fun onFinish() {
                isProgrammaticCameraMove = false
                if (syncCameraOnFinish) camera.syncFrom(map.cameraPosition)
            }
        }

    fun enterMapMode(targetZoom: Double = camera.zoom, notifyCallback: Boolean = true): Boolean {
        val map = nativeMap ?: return false
        cancelInertiaToken++
        val nextZoom = targetZoom.coerceAtLeast(GLOBE_TO_MAP_ZOOM)
        camera.zoom = nextZoom
        camera.bearing = 0.0
        isProgrammaticCameraMove = true
        val update = CameraUpdateFactory.newCameraPosition(
            CameraPosition.Builder()
                .target(LatLng(camera.latitude, camera.longitude))
                .zoom(nextZoom)
                .bearing(0.0)
                .padding(0.0, 0.0, 0.0, effectiveMapBottomPadding())
                .build(),
        )
        if (notifyCallback) map.moveCamera(update, makeCameraCallback(map, syncCameraOnFinish = false))
        else map.moveCamera(update)
        isGlobeMode = false
        return true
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
        cameraAnim.cancel()
        val startLat = camera.latitude
        val startLon = camera.longitude
        val startZoom = camera.zoom
        val deltaLon = GlobeCameraMath.shortestLongitudeDelta(startLon, targetLon)
        val clampedTargetLat = GlobeCameraMath.clampLatitude(targetLat)
        cameraAnim.job = scope.launch {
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
                require(loaded.isNotEmpty()) { "Bundled country geometry is empty" }
                val data = context.assets.open("countries.json").bufferedReader().use {
                    JSONArray(it.readText())
                }
                val localizedNames = buildMap {
                    for (index in 0 until data.length()) {
                        val country = data.getJSONObject(index)
                        val fallback = country.getString("name")
                        val localized = try {
                            Locale.Builder().setRegion(country.getString("iso2"))
                                .build().getDisplayCountry(currentLocale)
                        } catch (_: IllformedLocaleException) {
                            fallback
                        }
                        put(country.getString("code"), localized.ifBlank { fallback })
                    }
                }
                localizedNames to loaded
            }
            countryNames = names
            globeCountries = loadedGlobe
            error = null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: IOException) {
            Log.e("WorldMap", "Cannot read bundled map", failure)
            error = mapError
            loading = false
        } catch (failure: IllegalArgumentException) {
            Log.e("WorldMap", "Invalid bundled geometry", failure)
            error = mapError
            loading = false
        } catch (failure: JSONException) {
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
    val initialStyleJson = remember(retry) {
        buildMapStyleJson(oceanColor.toHexRgb(), borderColor.toHexRgb(), highlightColor.toHexRgb())
    }

    LaunchedEffect(countryNames) {
        selection?.let { code ->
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
            cameraAnim.cancel()
            lifecycle.removeObserver(observer)
            context.unregisterComponentCallbacks(memoryCallback)
            if (resumed) mapView.onPause()
            if (started) mapView.onStop()
            nativeMap = null
            mapView.onDestroy()
        }
    }

    DisposableEffect(mapView, countryNames != null) {
        if (countryNames == null || error != null) return@DisposableEffect onDispose {}
        var disposed = false
        loading = true
        rendered = false
        mapView.addOnDidFinishRenderingMapListener { fully ->
            if (!disposed && fully) rendered = true
        }
        mapView.addOnDidFailLoadingMapListener { message ->
            if (!disposed) {
                Log.e("WorldMap", "Map loading failed: $message")
                error = mapError
                loading = false
            }
        }
        mapView.getMapAsync { map ->
            if (disposed) return@getMapAsync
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

            fun handleMapCameraChange() {
                if (disposed || currentIsGlobeMode || currentProgrammaticMove) return
                camera.syncFrom(map.cameraPosition)
                if (camera.zoom <= MAP_TO_GLOBE_ZOOM) enterGlobeMode(camera.zoom)
            }
            map.addOnCameraMoveListener { handleMapCameraChange() }
            map.addOnCameraIdleListener { handleMapCameraChange() }
            map.addOnMapClickListener { point ->
                if (disposed || currentIsGlobeMode) return@addOnMapClickListener false
                val features = map.queryRenderedFeatures(map.projection.toScreenLocation(point), "visited-markers", "land")
                val code = features.firstNotNullOfOrNull { feature ->
                    mapCountryCode(
                        feature.properties()?.get(COUNTRY_CODE)?.asString,
                        feature.properties()?.get("name")?.asString,
                    )?.takeIf { countryNames?.containsKey(it) == true }
                }
                if (code != null) {
                    countryNames?.get(code)?.let { onSelected(MapCountry(code, it)) }
                    true
                } else false
            }
            map.setStyle(Style.Builder().fromJson(initialStyleJson)) {
                if (!disposed) {
                    loading = false
                    error = null
                }
            }
        }
        onDispose { disposed = true }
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

    // Separate GeoJSON data upload from paint-only theme updates.
    LaunchedEffect(nativeMap, loading, visitedCodes, globeCountries) {
        val map = nativeMap ?: return@LaunchedEffect
        if (loading) return@LaunchedEffect
        val loadedCountries = globeCountries ?: return@LaunchedEffect
        try {
            val points = withContext(Dispatchers.Default) {
                val byCode = if (visitedCodes.isEmpty()) emptyMap() else loadedCountries.associateBy { it.code }
                val features = JSONArray(
                    visitedCodes.mapNotNull { code ->
                        byCode[code]?.let { country ->
                            JSONObject().put("type", "Feature")
                                .put("properties", JSONObject().put(COUNTRY_CODE, code))
                                .put(
                                    "geometry",
                                    JSONObject().put("type", "Point")
                                        .put("coordinates", JSONArray(listOf(country.markerLon, country.markerLat))),
                                )
                        }
                    },
                )
                JSONObject().put("type", "FeatureCollection").put("features", features).toString()
            }
            map.style?.let { style ->
                val source = style.getSourceAs<GeoJsonSource>("visited-countries")
                if (source == null) style.addSource(GeoJsonSource("visited-countries", points))
                else source.setGeoJson(points)
                if (style.getLayer("visited-markers") == null) {
                    style.addLayer(CircleLayer("visited-markers", "visited-countries"))
                }
                style.getLayerAs<CircleLayer>("visited-markers")?.setProperties(
                    PropertyFactory.circleRadius(5f),
                    PropertyFactory.circleColor(highlight),
                    PropertyFactory.circleStrokeColor(border),
                    PropertyFactory.circleStrokeWidth(2f),
                )
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            AppState.get(context).reportError(R.string.map_error, failure)
        }
    }

    LaunchedEffect(nativeMap, loading, highlight, border) {
        val map = nativeMap ?: return@LaunchedEffect
        if (loading) return@LaunchedEffect
        map.style?.getLayerAs<CircleLayer>("visited-markers")?.setProperties(
            PropertyFactory.circleRadius(5f),
            PropertyFactory.circleColor(highlight),
            PropertyFactory.circleStrokeColor(border),
            PropertyFactory.circleStrokeWidth(2f),
        )
    }

    LaunchedEffect(nativeMap, flyRequest, loading, globeCountries) {
        val request = flyRequest ?: return@LaunchedEffect
        if (request.id == lastHandledFlyId) return@LaunchedEffect
        val map = nativeMap ?: return@LaunchedEffect
        if (loading) return@LaunchedEffect
        val targetCountry = globeCountries?.firstOrNull { it.code == request.code } ?: return@LaunchedEffect
        val mainland = targetCountry.mainland ?: return@LaunchedEffect
        lastHandledFlyId = request.id

        val south = mainland.south.coerceIn(-85.0, 85.0)
        val north = mainland.north.coerceIn(south, 85.0)
        val west = mainland.west.coerceIn(-180.0, 180.0)
        val east = mainland.east.coerceIn(west, 180.0)
        val bounds = runCatching { LatLngBounds.from(north, east, south, west) }.getOrNull() ?: return@LaunchedEffect

        val densityValue = density.density
        val viewportWidth = containerSize.width.takeIf { it > 0 } ?: mapView.width
        val viewportHeight = containerSize.height.takeIf { it > 0 } ?: mapView.height
        val rawPadding = (48 * densityValue).toInt()
        val horizPadding = if (viewportWidth > 0) rawPadding.coerceAtMost(((viewportWidth - 1) / 2).coerceAtLeast(0)) else rawPadding
        val topPadding = if (viewportHeight > 0) rawPadding.coerceAtMost((viewportHeight / 3).coerceAtLeast(0)) else rawPadding
        val maxBottom = if (viewportHeight > 0) (viewportHeight - topPadding - 1).coerceAtLeast(topPadding) else topPadding
        val bottom = (topPadding + (cameraBottomPadding.value * densityValue).toInt())
            .coerceIn(topPadding, maxBottom.coerceAtMost((viewportHeight * 0.65f).toInt().coerceAtLeast(topPadding)))

        val targetLat = targetCountry.markerLat
        val targetLon = targetCountry.markerLon

        if (currentIsGlobeMode) {
            animateGlobeCamera(
                targetLat = targetLat,
                targetLon = targetLon,
                targetZoom = GLOBE_TO_MAP_ZOOM,
                durationMs = 620,
            ) {
                if (!enterMapMode(GLOBE_TO_MAP_ZOOM, notifyCallback = false)) return@animateGlobeCamera
                isProgrammaticCameraMove = true
                map.animateCamera(
                    CameraUpdateFactory.newLatLngBounds(bounds, horizPadding, topPadding, horizPadding, bottom),
                    580,
                    makeCameraCallback(map, syncCameraOnFinish = true),
                )
            }
        } else {
            isProgrammaticCameraMove = true
            map.animateCamera(
                CameraUpdateFactory.newLatLngBounds(bounds, horizPadding, topPadding, horizPadding, bottom),
                1100,
                makeCameraCallback(map, syncCameraOnFinish = true),
            )
        }
    }

    val controlsReady = !loading && (rendered || (isGlobeMode && globeCountries != null)) && error == null

    val currentCountryNames by rememberUpdatedState(countryNames)
    val currentEnterMapMode by rememberUpdatedState<(Double) -> Boolean>({ enterMapMode(it) })
    val currentCancelCameraAnim by rememberUpdatedState<() -> Unit>({ cameraAnim.cancel() })
    val onGlobeCountryTap: (String) -> Unit = remember {
        { code -> currentCountryNames?.get(code)?.let { name -> onSelected(MapCountry(code, name)) } }
    }
    val onGlobeZoomCrossedToMap: () -> Boolean = remember(camera) {
        { currentEnterMapMode(camera.zoom) }
    }
    val onGlobeInteractionStart: () -> Unit = remember {
        { currentCancelCameraAnim() }
    }
    Box(
        modifier
            .onSizeChanged { containerSize = it }
            .testTag("world-map")
            .semantics {
                this[MapCameraProviderKey] = { "${camera.latitude},${camera.longitude},${camera.zoom}" }
            },
    ) {
        Box(
            Modifier.fillMaxSize().drawWithContent {
                if (!isOccluded()) drawContent()
            },
        ) {
            key(mapView) {
                val blockMapTouches = isGlobeMode || error != null
                AndroidView(
                    factory = { mapView },
                    update = { view ->
                        view.visibility = if (isGlobeMode && !loading) android.view.View.INVISIBLE else android.view.View.VISIBLE
                    },
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer { alpha = if (isGlobeMode) 0f else 1f }
                        .pointerInteropFilter { blockMapTouches },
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
                    onCountryTap = onGlobeCountryTap,
                    onZoomCrossedToMap = onGlobeZoomCrossedToMap,
                    onUserInteractionStart = onGlobeInteractionStart,
                    cancelInertiaToken = cancelInertiaToken,
                    modifier = Modifier.fillMaxSize().testTag("interactive-globe"),
                )
            }
        }
        WorldMapControls(
            visible = controlsReady,
            onZoomIn = {
                if (isGlobeMode) {
                    val nextZoom = (camera.zoom + 0.8).coerceAtMost(GLOBE_TO_MAP_ZOOM)
                    animateGlobeCamera(camera.latitude, camera.longitude, nextZoom, 260) {
                        if (nextZoom >= GLOBE_TO_MAP_ZOOM) enterMapMode(GLOBE_TO_MAP_ZOOM)
                    }
                } else {
                    nativeMap?.animateCamera(CameraUpdateFactory.zoomIn())
                }
            },
            onZoomOut = {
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
            },
            onReset = {
                if (!isGlobeMode) enterGlobeMode()
                animateGlobeCamera(DEFAULT_CAMERA_LAT, DEFAULT_CAMERA_LON, GLOBE_DEFAULT_ZOOM, 420)
            },
        )
        overlay()
        WorldMapStatusBanner(
            loading = loading,
            error = error,
            onRetry = {
                countryNames = null
                globeCountries = null
                error = null
                loading = true
                retry++
            },
        )
    }
}

private fun mapViewHeightFallback(context: Context): Float =
    context.resources.displayMetrics.heightPixels.toFloat()
