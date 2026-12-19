package com.marcocheung.wherecanigo.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.round
import androidx.window.layout.FoldingFeature

/** Place the controls and map on opposite sides of a separating hinge. */
@Composable
internal fun MapPaneLayout(
    open: Boolean,
    fold: FoldingFeature?,
    modifier: Modifier,
    rail: @Composable () -> Unit,
    panel: @Composable () -> Unit,
    map: @Composable () -> Unit,
) {
    var origin by remember { mutableStateOf(IntOffset.Zero) }
    Layout(
        modifier = modifier.onGloballyPositioned { origin = it.positionInWindow().round() },
        content = { Box { rail() }; Box { if (open) panel() }; Box { map() } },
    ) { children, constraints ->
        if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
            val railPlaceable = children[0].measure(constraints)
            val panelPlaceable = children[1].measure(constraints)
            val mapPlaceable = children[2].measure(constraints)
            val w = maxOf(railPlaceable.width + panelPlaceable.width, mapPlaceable.width)
            val h = maxOf(railPlaceable.height, panelPlaceable.height, mapPlaceable.height)
            return@Layout layout(w, h) {
                railPlaceable.placeRelative(0, 0)
                panelPlaceable.placeRelative(railPlaceable.width, 0)
                mapPlaceable.placeRelative(railPlaceable.width + panelPlaceable.width, 0)
            }
        }
        val w = constraints.maxWidth
        val h = constraints.maxHeight
        val hinge = fold?.takeIf { it.isSeparating }?.bounds
        val horizontalHinge = hinge?.takeIf { fold.orientation == FoldingFeature.Orientation.HORIZONTAL }
        val controlsTop = if (open) horizontalHinge?.let { (it.bottom - origin.y).coerceIn(0, h) } ?: 0 else 0
        val railPlaceable = children[0].measure(Constraints(maxWidth = w, maxHeight = (h - controlsTop).coerceAtLeast(0)))
        val railWidth = railPlaceable.width
        val rtl = layoutDirection == LayoutDirection.Rtl
        val verticalHinge = hinge?.takeIf { horizontalHinge == null }
        val firstPaneEnd = verticalHinge?.let { if (rtl) w - (it.right - origin.x) else it.left - origin.x }
        val panelWidth = when {
            !open -> 0
            horizontalHinge != null -> w - railWidth
            firstPaneEnd != null -> firstPaneEnd - railWidth
            else -> minOf(400.dp.roundToPx(), (w * 0.48f).toInt())
        }.coerceIn(0, (w - railWidth).coerceAtLeast(0))
        val panelPlaceable = children[1].measure(Constraints.fixed(panelWidth, (h - controlsTop).coerceAtLeast(0)))
        val mapStart = when {
            horizontalHinge != null && open -> 0
            open && verticalHinge != null -> if (rtl) w - (verticalHinge.left - origin.x) else verticalHinge.right - origin.x
            else -> railWidth + panelWidth
        }.coerceIn(0, w)
        val mapHeight = if (horizontalHinge != null && open) (horizontalHinge.top - origin.y).coerceIn(0, h) else h
        val mapPlaceable = children[2].measure(Constraints.fixed((w - mapStart).coerceAtLeast(0), mapHeight))
        layout(w, h) {
            railPlaceable.placeRelative(0, controlsTop)
            panelPlaceable.placeRelative(railWidth, controlsTop)
            mapPlaceable.placeRelative(mapStart, 0)
        }
    }
}
