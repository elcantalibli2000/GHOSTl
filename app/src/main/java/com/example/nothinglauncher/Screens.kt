package com.example.nothinglauncher

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

private val CardShape = RoundedCornerShape(32.dp)

@Composable
private fun rememberNow(): LocalDateTime {
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            now = LocalDateTime.now()
            delay((60 - now.second) * 1000L)
        }
    }
    return now
}

/** Кольцо из точек: яркие — заряд, бледные — остаток. */
@Composable
fun DotRing(percent: Int, lit: Color, modifier: Modifier = Modifier) {
    val dim = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.18f)
    Canvas(modifier) {
        val dots = 40
        val dotR = 3.dp.toPx()
        val radius = size.minDimension / 2 - dotR
        val on = (dots * percent / 100f).roundToInt()
        for (i in 0 until dots) {
            val angle = Math.toRadians(i * 360.0 / dots - 90)
            drawCircle(
                color = if (i < on) lit else dim,
                radius = dotR,
                center = Offset(
                    center.x + (radius * cos(angle)).toFloat(),
                    center.y + (radius * sin(angle)).toFloat(),
                ),
            )
        }
    }
}

@Composable
private fun BatteryWidget(percent: Int, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onBackground
    Box(
        modifier = modifier.clip(CardShape).background(MaterialTheme.colorScheme.surface),
        contentAlignment = Alignment.Center,
    ) {
        // Красный только когда заряд низкий, как в Nothing OS
        DotRing(percent, if (percent <= 20) NothingRed else ink, Modifier.fillMaxSize().padding(14.dp))
        DotText(
            text = percent.toString(),
            pitch = if (percent >= 100) 3.4.dp else 4.4.dp,
            color = ink,
        )
    }
}

@Composable
private fun DateWidget(now: LocalDateTime, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onBackground
    val dim = ink.copy(alpha = 0.5f)
    val locale = Locale.getDefault()
    Column(
        modifier = modifier.clip(CardShape).background(MaterialTheme.colorScheme.surface).padding(18.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(
            now.format(DateTimeFormatter.ofPattern("EEEE", locale)),
            fontFamily = DotFont,
            fontSize = 14.sp,
            color = dim,
        )
        DotText(text = now.dayOfMonth.toString().padStart(2, '0'), pitch = 7.dp, color = ink)
        Text(
            now.format(DateTimeFormatter.ofPattern("LLLL", locale)),
            fontFamily = DotFont,
            fontSize = 14.sp,
            color = dim,
        )
    }
}

@Composable
fun HomePage(
    favApps: List<AppInfo>,
    onTogglePin: (String) -> Unit,
) {
    val now = rememberNow()
    val battery = rememberBattery()
    val ink = MaterialTheme.colorScheme.onBackground
    val dim = ink.copy(alpha = 0.5f)
    val dock = favApps.take(4)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 22.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 12.dp)) {
            val pitch = minOf(maxWidth / dotTextCols("00:00"), 14.dp)
            DotText(
                text = now.format(DateTimeFormatter.ofPattern("HH:mm")),
                pitch = pitch,
                color = ink,
                offColor = ink.copy(alpha = 0.09f),
            )
        }

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            BatteryWidget(battery, Modifier.weight(1f).aspectRatio(1f))
            DateWidget(now, Modifier.weight(1f).aspectRatio(1f))
        }

        Spacer(Modifier.weight(1f))

        if (dock.isEmpty()) {
            Text(
                "Пусто. Свайп вверх, затем долгое нажатие на значок, чтобы закрепить его здесь.",
                fontSize = 13.sp,
                color = dim,
            )
        }
        // Док: до четырёх значков без подписей
        Row(Modifier.fillMaxWidth()) {
            dock.forEach { app ->
                AppCell(
                    app = app,
                    pinned = true,
                    onTogglePin = { onTogglePin(app.packageName) },
                    showLabel = false,
                    modifier = Modifier.weight(1f),
                )
            }
            repeat(4 - dock.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
fun DrawerPage(
    apps: List<AppInfo>,
    favs: Set<String>,
    onTogglePin: (String) -> Unit,
) {
    val context = LocalContext.current
    var query by remember { mutableStateOf("") }
    val filtered = remember(apps, query) { apps.filter { it.label.contains(query, ignoreCase = true) } }
    val ink = MaterialTheme.colorScheme.onBackground

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding()
            .padding(horizontal = 16.dp),
    ) {
        LazyVerticalGrid(
            columns = GridCells.Fixed(4),
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(16.dp),
            contentPadding = PaddingValues(top = 16.dp, bottom = 8.dp),
        ) {
            items(filtered, key = { it.packageName }) { app ->
                AppCell(
                    app = app,
                    pinned = app.packageName in favs,
                    onTogglePin = { onTogglePin(app.packageName) },
                )
            }
        }

        // Поиск внизу, как в Nothing OS: достаёт большой палец
        BasicTextField(
            value = query,
            onValueChange = { query = it },
            singleLine = true,
            textStyle = TextStyle(color = ink, fontFamily = DotFont, fontSize = 18.sp),
            cursorBrush = SolidColor(NothingRed),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = {
                filtered.firstOrNull()?.let { app ->
                    context.packageManager.getLaunchIntentForPackage(app.packageName)
                        ?.let { context.startActivity(it) }
                }
            }),
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 12.dp)
                .clip(RoundedCornerShape(50))
                .background(MaterialTheme.colorScheme.surface)
                .padding(horizontal = 20.dp, vertical = 14.dp),
            decorationBox = { inner ->
                if (query.isEmpty()) {
                    Text("Поиск", fontFamily = DotFont, fontSize = 18.sp, color = ink.copy(alpha = 0.4f))
                }
                inner()
            },
        )
    }
}
