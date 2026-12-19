package com.marcocheung.wherecanigo.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R

@Composable
internal fun currentWindowWidthDp(): Dp =
    with(LocalDensity.current) { LocalWindowInfo.current.containerSize.width.toDp() }

/** An M3 Expressive grouped list section: header label, tightly-gapped rows and an optional footer. */
@Composable
internal fun SettingsGroup(
    title: String?,
    footer: String? = null,
    footerTag: String? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column {
        title?.let { SectionLabel(it) }
        Column(verticalArrangement = Arrangement.spacedBy(GroupedListGap), content = content)
        footer?.let {
            FooterText(
                it,
                Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp)
                    .then(if (footerTag != null) Modifier.testTag(footerTag) else Modifier),
            )
        }
    }
}

@Composable
internal fun SettingsRow(
    @DrawableRes icon: Int,
    title: String,
    shape: Shape,
    supporting: String? = null,
    tag: String? = null,
    enabled: Boolean = true,
    chevron: Boolean = false,
    external: Boolean = false,
    destructive: Boolean = false,
    trailing: (@Composable RowScope.() -> Unit)? = null,
    onClick: (() -> Unit)? = null,
) {
    val modifier = Modifier.fillMaxWidth().then(if (tag != null) Modifier.testTag(tag) else Modifier)
    val windowWidthDp = currentWindowWidthDp()
    val stackTrailing = trailing != null && (LocalDensity.current.fontScale >= 1.3f || windowWidthDp < 360.dp)
    val body: @Composable () -> Unit = {
        Row(
            Modifier.heightIn(min = 64.dp).padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            IconBadge(icon, destructive)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    title,
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (destructive) MaterialTheme.colorScheme.error else Color.Unspecified,
                )
                supporting?.let {
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (stackTrailing) Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    content = trailing,
                )
            }
            if (!stackTrailing && trailing != null) Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                content = trailing,
            )
            if (chevron) AppIcon(R.drawable.ic_chevron_right, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            if (external) AppIcon(R.drawable.ic_open_in_new, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
    if (onClick != null) Surface(
        onClick = onClick,
        enabled = enabled,
        shape = shape,
        color = listItemColor(),
        modifier = modifier,
    ) { Box(Modifier.disabledAlpha(enabled)) { body() } }
    else Surface(shape = shape, color = listItemColor(), modifier = modifier) { body() }
}

@Composable
internal fun SwitchRow(
    @DrawableRes icon: Int,
    title: String,
    checked: Boolean,
    shape: Shape,
    enabled: Boolean = true,
    onChecked: (Boolean) -> Unit,
) {
    Surface(
        shape = shape,
        color = listItemColor(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            Modifier.fillMaxWidth()
                .toggleable(checked, enabled = enabled, role = Role.Switch, onValueChange = onChecked)
                .heightIn(min = 64.dp)
                .padding(horizontal = 16.dp, vertical = 12.dp)
                .disabledAlpha(enabled),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            IconBadge(icon)
            Text(title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
            Switch(
                checked = checked,
                onCheckedChange = null,
                enabled = enabled,
                thumbContent = if (checked) ({ AppIcon(R.drawable.ic_check, Modifier.size(SwitchDefaults.IconSize)) }) else null,
            )
        }
    }
}

@Composable
internal fun IconBadge(@DrawableRes icon: Int, destructive: Boolean = false) {
    val container = if (destructive) MaterialTheme.colorScheme.errorContainer else MaterialTheme.colorScheme.secondaryContainer
    val content = if (destructive) MaterialTheme.colorScheme.onErrorContainer else MaterialTheme.colorScheme.onSecondaryContainer
    Box(Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(container), contentAlignment = Alignment.Center) {
        AppIcon(icon, Modifier.size(22.dp), tint = content)
    }
}

@Composable
internal fun FooterText(text: String, modifier: Modifier = Modifier, center: Boolean = false) {
    Text(
        text,
        modifier,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = if (center) TextAlign.Center else null,
    )
}

@Composable
internal fun WarningText(text: String, error: Boolean) {
    Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        AppIcon(
            R.drawable.ic_warning,
            Modifier.size(16.dp),
            tint = if (error) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text,
            style = MaterialTheme.typography.bodySmall,
            color = if (error) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

private fun Modifier.disabledAlpha(enabled: Boolean) = if (enabled) this else alpha(0.38f)
