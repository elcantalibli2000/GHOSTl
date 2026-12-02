package com.example.nothinglauncher

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily

val NothingRed = Color(0xFFD71921)

// Чтобы получить настоящий точечный шрифт: скачайте Doto с Google Fonts,
// положите doto.ttf в app/src/main/res/font/ и замените на
// FontFamily(Font(R.font.doto, FontWeight.Black))
val DotFont: FontFamily = FontFamily.Monospace

private val DarkColors = darkColorScheme(
    background = Color.Black,
    surface = Color(0xFF161616),
    onBackground = Color(0xFFF2F2F0),
    onSurface = Color(0xFFF2F2F0),
    primary = NothingRed,
)

private val LightColors = lightColorScheme(
    background = Color(0xFFF2F2F0),
    surface = Color(0xFFE4E4E1),
    onBackground = Color(0xFF101010),
    onSurface = Color(0xFF101010),
    primary = NothingRed,
)

@Composable
fun NothingTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (isSystemInDarkTheme()) DarkColors else LightColors,
        content = content,
    )
}
