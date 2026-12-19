package com.marcocheung.wherecanigo.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R

@Composable
internal fun BoxScope.WorldMapControls(
    visible: Boolean,
    onZoomIn: () -> Unit,
    onZoomOut: () -> Unit,
    onReset: () -> Unit,
) {
    val zoomInDescription = stringResource(R.string.zoom_in)
    val zoomOutDescription = stringResource(R.string.zoom_out)
    val colors = MaterialTheme.colorScheme
    AnimatedVisibility(
        visible = visible,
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
                IconButton(onClick = onZoomIn, modifier = Modifier.testTag("map-zoom-in")) {
                    Text("+", modifier = Modifier.semantics { contentDescription = zoomInDescription })
                }
                IconButton(onClick = onZoomOut, modifier = Modifier.testTag("map-zoom-out")) {
                    Text("−", modifier = Modifier.semantics { contentDescription = zoomOutDescription })
                }
                IconButton(onClick = onReset, modifier = Modifier.testTag("map-reset")) {
                    Icon(
                        painterResource(R.drawable.ic_globe),
                        contentDescription = stringResource(R.string.world_reset),
                    )
                }
            }
        }
    }
}

@Composable
internal fun BoxScope.WorldMapStatusBanner(
    loading: Boolean,
    error: String?,
    onRetry: () -> Unit,
) {
    AnimatedVisibility(
        visible = loading || error != null,
        enter = fadeIn(tween(200)),
        exit = fadeOut(tween(180)),
        modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 12.dp, start = 16.dp, end = 16.dp),
    ) {
        Surface(shape = RoundedCornerShape(20.dp)) {
            Column(
                Modifier.padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (error != null) {
                    Text(error, modifier = Modifier.testTag("map-error"))
                    TextButton(onClick = onRetry) { Text(stringResource(R.string.retry)) }
                } else {
                    CircularProgressIndicator(Modifier.size(24.dp))
                    Text(stringResource(R.string.map_loading))
                }
            }
        }
    }
}
