#!/usr/bin/env bash
set -e
R=~/NothingLauncher
P=$R/app/src/main/java/com/example/nothinglauncher
cd "$R"
cat > "$P/DotMatrix.kt" <<'KT_EOF'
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
KT_EOF
cat > "$P/Apps.kt" <<'KT_EOF'
package com.example.nothinglauncher

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.provider.Settings
import androidx.annotation.RequiresApi
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.toBitmap

data class AppInfo(
    val label: String,
    val packageName: String,
    val icon: ImageBitmap,
    /** Монохромный слой иконки (Android 13+), если приложение его поддерживает. */
    val mono: ImageBitmap?,
)

@RequiresApi(33)
private fun monoBitmap(icon: AdaptiveIconDrawable): ImageBitmap? =
    icon.monochrome?.toBitmap(216, 216)?.asImageBitmap()

private fun monochromeOf(icon: Drawable): ImageBitmap? =
    if (Build.VERSION.SDK_INT >= 33 && icon is AdaptiveIconDrawable) monoBitmap(icon) else null

/** Все приложения, у которых есть значок в списке запуска. */
fun loadApps(context: Context): List<AppInfo> {
    val pm = context.packageManager
    val query = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
    return pm.queryIntentActivities(query, 0)
        .filter { it.activityInfo.packageName != context.packageName }
        .map {
            val icon = it.loadIcon(pm)
            AppInfo(
                label = it.loadLabel(pm).toString(),
                packageName = it.activityInfo.packageName,
                icon = icon.toBitmap(128, 128).asImageBitmap(),
                mono = monochromeOf(icon),
            )
        }
        .distinctBy { it.packageName }
        .sortedBy { it.label.lowercase() }
}

/** Вызывает onChange, когда приложение установлено, удалено или обновлено. */
@Composable
fun PackageChangeEffect(onChange: () -> Unit) {
    val context = LocalContext.current
    val current by rememberUpdatedState(onChange)
    DisposableEffect(context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) = current()
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addDataScheme("package")
        }
        ContextCompat.registerReceiver(context, receiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
        onDispose { context.unregisterReceiver(receiver) }
    }
}

/** Заряд батареи в процентах, обновляется сам. */
@Composable
fun rememberBattery(): Int {
    val context = LocalContext.current
    val manager = remember { context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager }
    var level by remember { mutableIntStateOf(manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)) }
    DisposableEffect(context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                level = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            }
        }
        ContextCompat.registerReceiver(
            context, receiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        onDispose { context.unregisterReceiver(receiver) }
    }
    return level
}

private val Grayscale = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun AppCell(
    app: AppInfo,
    pinned: Boolean,
    onTogglePin: () -> Unit,
    modifier: Modifier = Modifier,
    showLabel: Boolean = true,
) {
    val context = LocalContext.current
    val ink = MaterialTheme.colorScheme.onBackground
    var menu by remember { mutableStateOf(false) }

    Column(
        modifier = modifier
            .combinedClickable(
                onClick = {
                    context.packageManager.getLaunchIntentForPackage(app.packageName)
                        ?.let { context.startActivity(it) }
                },
                onLongClick = { menu = true },
            )
            .padding(horizontal = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            modifier = Modifier
                .size(60.dp)
                .clip(CircleShape)
                .background(MaterialTheme.colorScheme.surface),
            contentAlignment = Alignment.Center,
        ) {
            val mono = app.mono
            if (mono != null) {
                // Монохромная иконка в цвет темы, как в Nothing OS
                Image(
                    bitmap = mono,
                    contentDescription = app.label,
                    colorFilter = ColorFilter.tint(ink),
                    modifier = Modifier.requiredSize(90.dp),
                )
            } else {
                Image(
                    bitmap = app.icon,
                    contentDescription = app.label,
                    colorFilter = Grayscale,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        if (showLabel) {
            Text(
                text = app.label,
                fontSize = 11.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.Center,
                color = ink,
            )
        }

        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(
                text = { Text(if (pinned) "Открепить с главного экрана" else "Закрепить на главном экране") },
                onClick = { menu = false; onTogglePin() },
            )
            DropdownMenuItem(
                text = { Text("О приложении") },
                onClick = {
                    menu = false
                    context.startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${app.packageName}"))
                    )
                },
            )
            DropdownMenuItem(
                text = { Text("Удалить") },
                onClick = {
                    menu = false
                    context.startActivity(Intent(Intent.ACTION_DELETE, Uri.parse("package:${app.packageName}")))
                },
            )
        }
    }
}
KT_EOF
cat > "$P/Screens.kt" <<'KT_EOF'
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
KT_EOF
cat > "$P/MainActivity.kt" <<'KT_EOF'
package com.example.nothinglauncher

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {

    // Увеличивается, когда пользователь нажимает «Домой»
    private var homeSignal by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            NothingTheme { LauncherScreen(homeSignal) }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        homeSignal++
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LauncherScreen(homeSignal: Int) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pager = rememberPagerState(pageCount = { 2 })
    val ink = MaterialTheme.colorScheme.onBackground

    var refresh by remember { mutableIntStateOf(0) }
    val apps by produceState(emptyList<AppInfo>(), refresh) {
        value = withContext(Dispatchers.IO) { loadApps(context) }
    }
    PackageChangeEffect { refresh++ }

    val prefs = remember { context.getSharedPreferences("launcher", Context.MODE_PRIVATE) }
    var favs by remember { mutableStateOf(prefs.getStringSet("favs", emptySet())!!.toSet()) }
    val togglePin: (String) -> Unit = { pkg ->
        val shown = favs.count { f -> apps.any { it.packageName == f } }
        if (pkg !in favs && shown >= 4) {
            Toast.makeText(context, "Максимум 4 приложения", Toast.LENGTH_SHORT).show()
        } else {
            favs = if (pkg in favs) favs - pkg else favs + pkg
            prefs.edit().putStringSet("favs", favs).apply()
        }
    }

    LaunchedEffect(homeSignal) { pager.scrollToPage(0) }
    BackHandler(enabled = pager.currentPage == 1) {
        scope.launch { pager.animateScrollToPage(0) }
    }

    Surface(color = MaterialTheme.colorScheme.background, modifier = Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize()) {
            VerticalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
                if (page == 0) {
                    HomePage(
                        favApps = apps.filter { it.packageName in favs },
                        onTogglePin = togglePin,
                    )
                } else {
                    DrawerPage(apps = apps, favs = favs, onTogglePin = togglePin)
                }
            }
            // Индикатор страниц справа
            Column(
                modifier = Modifier.align(Alignment.CenterEnd).padding(end = 6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                repeat(2) { i ->
                    Box(
                        Modifier
                            .size(5.dp)
                            .clip(CircleShape)
                            .background(if (pager.currentPage == i) ink else ink.copy(alpha = 0.25f))
                    )
                }
            }
        }
    }
}
KT_EOF
git add -A
git commit -m "Nothing look: dot-matrix clock, themed icons, dock"
git push
echo ГОТОВО: теперь откройте GitHub, вкладка Actions
