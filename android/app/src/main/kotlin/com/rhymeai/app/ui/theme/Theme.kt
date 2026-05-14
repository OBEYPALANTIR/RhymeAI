package com.rhymeai.app.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext

private val DarkColorScheme = darkColorScheme(
    primary = Indigo600,
    onPrimary = OnBrand,
    primaryContainer = Indigo500,
    onPrimaryContainer = OnBrand,
    secondary = Purple400,
    onSecondary = OnBrand,
    tertiary = SyllableEmerald,
    onTertiary = DarkTertiaryOn,
    tertiaryContainer = DarkTertiaryContainer,
    onTertiaryContainer = DarkTertiaryContainerOn,
    background = DarkBackground,
    surface = DarkBackground,
    surfaceVariant = DarkSurface,
    surfaceContainerLow = DarkSurface,
    surfaceContainer = DarkSurfaceVariant,
    surfaceContainerHigh = DarkSurfaceContainerHigh,
    onBackground = OnBrand,
    onSurface = OnBrand,
    onSurfaceVariant = WhiteMedium,
    outline = WhiteVeryLow,
    outlineVariant = DarkOutlineVariant,
    inverseSurface = OnBrand,
    inverseOnSurface = DarkBackground
)

private val LightColorScheme = lightColorScheme(
    primary = Indigo600,
    onPrimary = OnBrand,
    primaryContainer = LightPrimaryContainer,
    onPrimaryContainer = Indigo600,
    secondary = Purple400,
    onSecondary = OnBrand,
    tertiary = LightTertiary,
    onTertiary = OnBrand,
    tertiaryContainer = LightTertiaryContainer,
    onTertiaryContainer = LightTertiaryContainerOn,
    background = LightBackground,
    surface = LightBackground,
    surfaceVariant = LightSurfaceVariant,
    onBackground = LightOnBackground,
    onSurface = LightOnBackground,
    onSurfaceVariant = LightOnSurfaceVariant,
    outline = LightOutline,
    outlineVariant = LightOutlineVariant
)

@Composable
fun RhymeAiTheme(
    useDynamicColor: Boolean = true,
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    val colorScheme = when {
        useDynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            val context = LocalContext.current
            if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        }
        darkTheme -> DarkColorScheme
        else -> LightColorScheme
    }

    MaterialTheme(
        colorScheme = colorScheme,
        typography = RhymeTypography,
        shapes = RhymeShapes,
        content = content
    )
}
