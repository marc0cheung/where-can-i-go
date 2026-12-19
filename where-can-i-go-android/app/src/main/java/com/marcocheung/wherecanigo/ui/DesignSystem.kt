package com.marcocheung.wherecanigo.ui

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.selected as semanticsSelected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R

/** Material 3 Emphasized Decelerate easing curve for crisp, native-feeling transitions. */
val EmphasizedDecelerateEasing = CubicBezierEasing(0.05f, 0.7f, 0.1f, 1.0f)

/** Space the floating navigation bar occupies over the bottom of the phone panel. */
val LocalSheetBottomPadding = compositionLocalOf { 0.dp }

/**
 * Lets the active tab report how much of its top content must stay visible in the
 * collapsed (peek) panel, e.g. the first row of Overview stat cards.
 */
val LocalPeekContentReporter = staticCompositionLocalOf<(Dp) -> Unit> { {} }

/** Gap between items of a Material 3 Expressive grouped list. */
val GroupedListGap = 2.dp

val FormContentWidth = 640.dp

/** A rounded, inset popup surface shared by all app menus. */
@Composable
fun AppDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    DropdownMenu(
        expanded = expanded,
        onDismissRequest = onDismissRequest,
        modifier = modifier.widthIn(min = 200.dp, max = 320.dp),
        offset = DpOffset(0.dp, 8.dp),
        shape = RoundedCornerShape(20.dp),
        content = content,
    )
}

/**
 * Material 3 Expressive selectable menu item: replaces boxy Checkbox / RadioButton
 * rows with a soft tonal pill highlight and an animated trailing checkmark.
 */
@Composable
fun SelectableMenuItem(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val selectedBg = MaterialTheme.colorScheme.secondaryContainer
    val contentColor = if (selected) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurface
    val progress = animateFloatAsState(
        if (selected) 1f else 0f,
        animationSpec = tween(150, easing = FastOutSlowInEasing),
        label = "menu-item-selected",
    )
    val showCheck by remember(selected) {
        derivedStateOf { selected || progress.value > 0.01f }
    }
    DropdownMenuItem(
        text = {
            Text(
                text,
                color = contentColor,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            )
        },
        trailingIcon = {
            Box(Modifier.size(20.dp), contentAlignment = Alignment.Center) {
                if (showCheck) {
                    AppIcon(
                        R.drawable.ic_check,
                        Modifier.size(18.dp).graphicsLayer {
                            val p = progress.value
                            alpha = p
                            val s = 0.65f + 0.35f * p
                            scaleX = s
                            scaleY = s
                        },
                        tint = contentColor,
                    )
                }
            }
        },
        onClick = onClick,
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 2.dp),
        modifier = modifier
            .semantics { semanticsSelected = selected }
            .padding(horizontal = 6.dp, vertical = 1.dp)
            .clip(RoundedCornerShape(12.dp))
            .drawBehind {
                val p = progress.value
                if (p > 0.005f) drawRect(selectedBg.copy(alpha = selectedBg.alpha * p))
            },
    )
}

private val GroupOuterCorner = 16.dp
private val GroupInnerCorner = 4.dp

/** Shape of item [index] in a grouped list of [count] items: large outer corners, small inner ones. */
fun groupedShape(index: Int, count: Int): Shape {
    val top = if (index == 0) GroupOuterCorner else GroupInnerCorner
    val bottom = if (index == count - 1) GroupOuterCorner else GroupInnerCorner
    return RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom)
}

/** Container colour for list items / cards placed on the panel's surfaceContainer. */
@Composable
fun listItemColor() = MaterialTheme.colorScheme.run {
    if (LocalIsDarkTheme.current) surfaceContainerHighest else surfaceContainerLowest
}

@Composable
fun EmptyState(icon: Int, title: String, modifier: Modifier = Modifier, body: String? = null) {
    Column(
        modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
            Box(Modifier.size(64.dp), contentAlignment = Alignment.Center) {
                AppIcon(icon, Modifier.size(28.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        if (body != null) {
            Text(
                body,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )
        }
    }
}
