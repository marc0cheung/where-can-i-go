package com.marcocheung.wherecanigo.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlin.math.abs

internal enum class PanelDetent { Peek, Half, Expanded }

internal val DpSaver = Saver<Dp, Float>(
    save = { it.value },
    restore = { it.dp },
)

@Stable
internal class SheetController(
    private val scope: CoroutineScope,
    initialDetent: PanelDetent,
) {
    var detent by mutableStateOf(initialDetent)
    var containerHeightPx by mutableFloatStateOf(0f)
    var expandedOffset by mutableFloatStateOf(0f)
    var halfOffset by mutableFloatStateOf(0f)
    var peekOffset by mutableFloatStateOf(0f)
    val offsetAnim = Animatable(Float.NaN)

    // Synchronous drag tracking prevents dropped deltas when multiple move events fire in one frame.
    private var dragging = false
    private var dragOffset = Float.NaN

    fun updateBounds(containerHeight: Float, expanded: Float, peekHeightPx: Float) {
        containerHeightPx = containerHeight
        expandedOffset = expanded
        peekOffset = (containerHeight - peekHeightPx).coerceAtLeast(expanded)
        halfOffset = minOf(containerHeight * 0.42f, peekOffset).coerceAtLeast(expanded)
    }

    fun offsetFor(target: PanelDetent = detent): Float = when (target) {
        PanelDetent.Peek -> peekOffset
        PanelDetent.Half -> halfOffset
        PanelDetent.Expanded -> expandedOffset
    }

    fun currentOffset(): Float =
        if (offsetAnim.value.isFinite()) offsetAnim.value else offsetFor()

    fun applyDragDelta(delta: Float): Float {
        if (containerHeightPx <= 0f || delta == 0f) return 0f
        val base = if (dragging && dragOffset.isFinite()) dragOffset else currentOffset()
        val next = (base + delta).coerceIn(expandedOffset, peekOffset)
        val consumed = next - base
        if (consumed != 0f) {
            dragging = true
            dragOffset = next
            scope.launch { offsetAnim.snapTo(next) }
        }
        return consumed
    }

    fun settleWithVelocity(velocityY: Float) {
        val current = if (dragging && dragOffset.isFinite()) dragOffset else currentOffset()
        dragging = false
        dragOffset = Float.NaN
        val next = when {
            velocityY < -600f -> if (current > halfOffset + 24f) PanelDetent.Half else PanelDetent.Expanded
            velocityY > 600f -> if (current < halfOffset - 24f) PanelDetent.Half else PanelDetent.Peek
            else -> listOf(
                PanelDetent.Peek to peekOffset,
                PanelDetent.Half to halfOffset,
                PanelDetent.Expanded to expandedOffset,
            ).minBy { abs(it.second - current) }.first
        }
        detent = next
        val destination = offsetFor(next)
        scope.launch {
            offsetAnim.animateTo(
                destination,
                spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMediumLow),
                initialVelocity = velocityY,
            )
        }
    }

    fun collapse() {
        detent = when (detent) {
            PanelDetent.Expanded -> PanelDetent.Half
            PanelDetent.Half -> PanelDetent.Peek
            PanelDetent.Peek -> PanelDetent.Peek
        }
    }

    fun cycleDetent() {
        detent = when (detent) {
            PanelDetent.Peek -> PanelDetent.Half
            PanelDetent.Half -> PanelDetent.Expanded
            PanelDetent.Expanded -> PanelDetent.Peek
        }
    }

    val nestedScrollConnection: NestedScrollConnection = object : NestedScrollConnection {
        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (available.y == 0f || containerHeightPx == 0f) return Offset.Zero
            return Offset(0f, applyDragDelta(available.y))
        }

        override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
            val activeOffset = if (dragging && dragOffset.isFinite()) dragOffset else offsetAnim.value
            if (containerHeightPx > 0f && activeOffset.isFinite() && abs(activeOffset - offsetFor()) > 1f) {
                settleWithVelocity(available.y)
            } else {
                dragging = false
                dragOffset = Float.NaN
            }
            return Velocity.Zero
        }
    }
}

@Composable
internal fun rememberSheetController(): SheetController {
    val scope = rememberCoroutineScope()
    val savedDetent = rememberSaveable { mutableStateOf(PanelDetent.Peek) }
    val controller = remember(scope) { SheetController(scope, savedDetent.value) }
    SideEffect { savedDetent.value = controller.detent }
    return controller
}
