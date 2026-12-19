package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.util.Log
import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.abs

@Immutable
internal data class MainlandBounds(val north: Double, val east: Double, val south: Double, val west: Double)
internal data class MapOutline(
    val code: String,
    val path: Path,
    val marker: Pair<Double, Double>?,
    val mainland: MainlandBounds?,
)

internal object MiniMapOutlines {
    @Volatile
    private var cached: List<MapOutline>? = null

    /**
     * Builds equirectangular outline paths directly from the unified [GlobeGeometryLoader] cache,
     * eliminating duplicate GeoJSON parsing and keeping marker coordinates identical between
     * the 3D globe, 2D MapLibre map, and mini-map.
     */
    @Synchronized
    fun load(context: Context): List<MapOutline> {
        cached?.let { return it }
        val outlines = GlobeGeometryLoader.load(context).map { country ->
            val path = Path()
            for (ring in country.rings) {
                val coords = ring.lonLat
                val count = coords.size / 2
                if (count < 3) continue
                var started = false
                var prevLon = 0f
                for (i in 0 until count) {
                    val lon = GlobeCameraMath.normalizeLongitude(coords[i * 2].toDouble()).toFloat()
                    val lat = coords[i * 2 + 1]
                    if (!started || abs(lon - prevLon) > 180f) {
                        if (started) path.close()
                        path.moveTo(lon + 180f, 90f - lat)
                        started = true
                    } else {
                        path.lineTo(lon + 180f, 90f - lat)
                    }
                    prevLon = lon
                }
                if (started) path.close()
            }
            MapOutline(country.code, path, country.markerLon to country.markerLat, country.mainland)
        }
        cached = outlines
        return outlines
    }
}

@Composable
internal fun MiniMapCanvas(
    outlines: List<MapOutline>,
    modifier: Modifier = Modifier,
    colorForCode: (String) -> Color,
) {
    Canvas(modifier) {
        if (size.width <= 0f || size.height <= 0f) return@Canvas
        scale(size.width / 360f, size.height / 180f, pivot = Offset.Zero) {
            outlines.forEach { drawPath(it.path, colorForCode(it.code)) }
        }
    }
}

@Composable
fun TravelMiniMap(visited: Set<String>, modifier: Modifier, onReady: () -> Unit = {}) {
    val context = LocalContext.current
    var failed by remember { mutableStateOf(false) }
    val outlines by produceState<List<MapOutline>?>(null) {
        val loaded = withContext(Dispatchers.IO) {
            runCatching { MiniMapOutlines.load(context) }
                .onFailure { Log.e("TravelMap", "Cannot load travel summary map", it) }
                .getOrNull()
        }
        failed = loaded.isNullOrEmpty()
        value = loaded.orEmpty()
    }
    val land = MaterialTheme.colorScheme.onPrimaryContainer.copy(alpha = 0.22f)
    val highlight = MaterialTheme.colorScheme.onPrimaryContainer
    val ready by rememberUpdatedState(onReady)
    LaunchedEffect(outlines) {
        val loaded = outlines ?: return@LaunchedEffect
        if (loaded.isNotEmpty()) {
            withFrameNanos { }
            withFrameNanos { }
        }
        ready()
    }
    if (failed) Text(stringResource(R.string.map_error))
    else MiniMapCanvas(outlines.orEmpty(), modifier) { code -> if (code in visited) highlight else land }
}
