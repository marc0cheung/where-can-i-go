package com.marcocheung.wherecanigo.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

val LocalIsDarkTheme = staticCompositionLocalOf { false }

private val LightColors = lightColorScheme(
    primary = Color(0xFF1F5F63),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFD7E7E7),
    onPrimaryContainer = Color(0xFF10393C),
    secondary = Color(0xFF4E5A5C),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFE4E7E6),
    onSecondaryContainer = Color(0xFF1D2526),
    background = Color(0xFFF6F4EF),
    onBackground = Color(0xFF1C1E1F),
    surface = Color(0xFFF6F4EF),
    onSurface = Color(0xFF1C1E1F),
    surfaceContainer = Color(0xFFF2EFE9),
    surfaceContainerLow = Color(0xFFF8F6F2),
    surfaceContainerHigh = Color(0xFFE9E5DD),
    surfaceContainerHighest = Color(0xFFDFDAD0),
    surfaceContainerLowest = Color.White,
    surfaceVariant = Color(0xFFE5E1D8),
    onSurfaceVariant = Color(0xFF55595C),
    outline = Color(0xFF767A7C),
    outlineVariant = Color(0xFFD5D1C8),
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFF6FB9BE),
    onPrimary = Color(0xFF0B2B2E),
    primaryContainer = Color(0xFF224346),
    onPrimaryContainer = Color(0xFFCFEAEA),
    secondary = Color(0xFFA8B2B4),
    onSecondary = Color(0xFF1C2324),
    secondaryContainer = Color(0xFF2F3638),
    onSecondaryContainer = Color(0xFFE1E6E7),
    background = Color(0xFF141617),
    onBackground = Color(0xFFECECE8),
    surface = Color(0xFF141617),
    onSurface = Color(0xFFECECE8),
    surfaceContainer = Color(0xFF1E2022),
    surfaceContainerLow = Color(0xFF191B1C),
    surfaceContainerHigh = Color(0xFF272A2C),
    surfaceContainerHighest = Color(0xFF2E3235),
    surfaceContainerLowest = Color(0xFF0F1112),
    surfaceVariant = Color(0xFF34383B),
    onSurfaceVariant = Color(0xFFB0B4B6),
    outline = Color(0xFF84898C),
    outlineVariant = Color(0xFF3A3E41),
)

@Composable
fun WhereCanIGoTheme(darkTheme: Boolean, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalIsDarkTheme provides darkTheme) {
        MaterialTheme(
            colorScheme = if (darkTheme) DarkColors else LightColors,
            content = content,
        )
    }
}
