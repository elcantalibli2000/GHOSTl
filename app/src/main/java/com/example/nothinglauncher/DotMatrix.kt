package com.example.nothinglauncher

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp

// Точечный шрифт 5x7, нарисованный кружками (не нужен файл шрифта)
private val GLYPHS: Map<Char, List<String>> = mapOf(
    '0' to listOf("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
    '1' to listOf("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    '2' to listOf("01110", "10001", "00001", "00010", "00100", "01000", "11111"),
    '3' to listOf("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    '4' to listOf("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    '5' to listOf("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
    '6' to listOf("00110", "01000", "10000", "11110", "10001", "10001", "01110"),
    '7' to listOf("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    '8' to listOf("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    '9' to listOf("01110", "10001", "10001", "01111", "00001", "00010", "01100"),
    ':' to listOf("0", "0", "1", "0", "1", "0", "0"),
)

fun dotTextCols(text: String, spacing: Int = 1): Int {
    var cols = 0
    text.forEachIndexed { i, ch ->
        cols += GLYPHS[ch]?.get(0)?.length ?: 0
        if (i < text.lastIndex) cols += spacing
    }
    return cols
}

/** Текст из точек. offColor рисует бледную «матрицу» под цифрами. */
@Composable
fun DotText(
    text: String,
    pitch: Dp,
    color: Color,
    modifier: Modifier = Modifier,
    offColor: Color? = null,
    spacing: Int = 1,
) {
    val cols = dotTextCols(text, spacing)
    Canvas(modifier.size(pitch * cols, pitch * 7)) {
        val p = pitch.toPx()
        val r = p * 0.36f
        if (offColor != null) {
            for (row in 0 until 7) for (col in 0 until cols) {
                drawCircle(offColor, r, Offset((col + 0.5f) * p, (row + 0.5f) * p))
            }
        }
        var x = 0
        text.forEach { ch ->
            val g = GLYPHS[ch] ?: return@forEach
            val w = g[0].length
            for (row in 0 until 7) for (col in 0 until w) {
                if (g[row][col] == '1') {
                    drawCircle(color, r, Offset((x + col + 0.5f) * p, (row + 0.5f) * p))
                }
            }
            x += w + spacing
        }
    }
}
