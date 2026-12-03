#!/usr/bin/env bash
set -e
R=~/NothingLauncher
P=$R/app/src/main/java/com/example/nothinglauncher
M=$R/app/src/main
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
    modifier: Modifier = Modifier,
    showLabel: Boolean = true,
    enabled: Boolean = true,
    extraMenu: List<Pair<String, () -> Unit>> = emptyList(),
) {
    val context = LocalContext.current
    val ink = MaterialTheme.colorScheme.onBackground
    var menu by remember { mutableStateOf(false) }

    Column(
        modifier = modifier
            .combinedClickable(
                enabled = enabled,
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
            extraMenu.forEach { (label, action) ->
                DropdownMenuItem(
                    text = { Text(label) },
                    onClick = { menu = false; action() },
                )
            }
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

internal val CardShape = RoundedCornerShape(32.dp)

@Composable
internal fun rememberNow(): LocalDateTime {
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
internal fun BatteryWidget(percent: Int, modifier: Modifier = Modifier) {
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
internal fun DateWidget(now: LocalDateTime, modifier: Modifier = Modifier) {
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
fun DrawerPage(
    apps: List<AppInfo>,
    docked: Set<String>,
    onToggleDock: (String) -> Unit,
    onAddToHome: (String) -> Unit,
) {
    val context = LocalContext.current
    var query by remember { mutableStateOf("") }
    val filtered = remember(apps, query) { apps.filter { it.label.contains(query, ignoreCase = true) } }
    val ink = MaterialTheme.colorScheme.onBackground

    Column(
        modifier = Modifier
            .fillMaxSize()
            // Полупрозрачный фон: обои чуть просвечивают, как в Nothing OS
            .background(MaterialTheme.colorScheme.background.copy(alpha = 0.9f))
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
                    extraMenu = listOf(
                        (if (app.packageName in docked) "Убрать из дока" else "Закрепить в доке") to
                            { onToggleDock(app.packageName) },
                        "Добавить на главный экран" to { onAddToHome(app.packageName) },
                    ),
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
cat > "$P/Home.kt" <<'KT_EOF'
package com.example.nothinglauncher

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.format.DateTimeFormatter

private val BadgeGray = Color(0xFF3A3A3A)

@Composable
private fun EditBadge(label: String, color: Color, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(
        modifier
            .size(24.dp)
            .clip(CircleShape)
            .background(color)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, color = Color.White, fontSize = 13.sp)
    }
}

@Composable
private fun EditRow(
    onLeft: () -> Unit,
    onRight: () -> Unit,
    onRemove: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        EditBadge("←", BadgeGray, onClick = onLeft)
        EditBadge("−", NothingRed, onClick = onRemove)
        EditBadge("→", BadgeGray, onClick = onRight)
    }
}

@Composable
private fun DialogAction(label: String, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Text(label, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Start)
    }
}

@Composable
private fun PickerRow(title: String, subtitle: String?, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp)
    ) {
        Text(title, fontSize = 16.sp)
        if (subtitle != null) {
            Text(subtitle, fontSize = 12.sp, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.5f))
        }
    }
}

/** Подряд идущие приложения собираются в одну сетку, виджеты идут по одному. */
private fun groupItems(items: List<String>): List<List<String>> {
    val out = mutableListOf<MutableList<String>>()
    items.forEach { item ->
        if (item.startsWith("app:") && out.isNotEmpty() && out.last().first().startsWith("app:")) {
            out.last().add(item)
        } else {
            out.add(mutableListOf(item))
        }
    }
    return out
}

@Composable
private fun ClockHeader() {
    val now = rememberNow()
    val battery = rememberBattery()
    val ink = MaterialTheme.colorScheme.onBackground

    Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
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
    }
}

@Composable
private fun PageBody(
    page: Int,
    apps: List<AppInfo>,
    layout: HomeLayout,
    bridge: LauncherBridge,
    editing: Boolean,
    onLongPress: () -> Unit,
) {
    val items = layout.pages.getOrElse(page) { emptyList() }
    val groups = remember(items) { groupItems(items) }
    val remove: (String) -> Unit = { item ->
        layout.removeItem(page, item)
        releaseItem(item, bridge)
    }

    Box(
        Modifier
            .fillMaxSize()
            .clipToBounds()
            .pointerInput(page) { detectTapGestures(onLongPress = { onLongPress() }) }
            .padding(horizontal = 22.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (page == 0) ClockHeader()
            groups.forEach { group ->
                key(group.first()) {
                    if (group.first().startsWith("app:")) {
                        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            group.chunked(4).forEach { row ->
                                Row(Modifier.fillMaxWidth()) {
                                    row.forEach { item ->
                                        val pkg = item.removePrefix("app:")
                                        val app = apps.find { it.packageName == pkg }
                                        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                                            if (app != null) {
                                                AppCell(
                                                    app = app,
                                                    enabled = !editing,
                                                    extraMenu = listOf("Убрать с экрана" to { remove(item) }),
                                                )
                                                if (editing) {
                                                    EditRow(
                                                        onLeft = { layout.moveItem(page, item, -1) },
                                                        onRight = { layout.moveItem(page, item, 1) },
                                                        onRemove = { remove(item) },
                                                        modifier = Modifier.align(Alignment.TopCenter),
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
                                }
                            }
                        }
                    } else {
                        val item = group.first()
                        Box {
                            WidgetItem(item, bridge)
                            if (editing) {
                                Row(
                                    Modifier.align(Alignment.TopEnd).padding(8.dp),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    EditBadge("↑", BadgeGray) { layout.moveItem(page, item, -1) }
                                    EditBadge("↓", BadgeGray) { layout.moveItem(page, item, 1) }
                                    EditBadge("−", NothingRed) { remove(item) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomePage(
    apps: List<AppInfo>,
    layout: HomeLayout,
    pagerState: PagerState,
    bridge: LauncherBridge,
) {
    val scope = rememberCoroutineScope()
    val ink = MaterialTheme.colorScheme.onBackground
    var editing by remember { mutableStateOf(false) }
    var menuFor by remember { mutableStateOf<Int?>(null) }
    var pickerFor by remember { mutableStateOf<Int?>(null) }
    var appPickerFor by remember { mutableStateOf<Int?>(null) }
    val dockApps = layout.dock.mapNotNull { pkg -> apps.find { it.packageName == pkg } }.take(4)

    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(vertical = 20.dp)
    ) {
        HorizontalPager(state = pagerState, modifier = Modifier.weight(1f)) { page ->
            PageBody(
                page = page,
                apps = apps,
                layout = layout,
                bridge = bridge,
                editing = editing,
                onLongPress = { menuFor = page },
            )
        }

        if (layout.pages.size > 1) {
            Row(
                Modifier.fillMaxWidth().padding(vertical = 8.dp),
                horizontalArrangement = Arrangement.Center,
            ) {
                repeat(layout.pages.size) { i ->
                    Box(
                        Modifier
                            .padding(3.dp)
                            .size(6.dp)
                            .clip(CircleShape)
                            .background(if (pagerState.currentPage == i) ink else ink.copy(alpha = 0.25f))
                    )
                }
            }
        }

        if (editing) {
            Box(Modifier.fillMaxWidth().padding(bottom = 10.dp), contentAlignment = Alignment.Center) {
                Box(
                    Modifier
                        .clip(RoundedCornerShape(50))
                        .background(NothingRed)
                        .clickable { editing = false }
                        .padding(horizontal = 26.dp, vertical = 10.dp)
                ) {
                    Text("Готово", color = Color.White, fontFamily = DotFont, fontSize = 15.sp)
                }
            }
        } else if (dockApps.isEmpty()) {
            Text(
                "Док пуст. Зажмите пустое место, чтобы добавить приложения и виджеты.",
                fontSize = 13.sp,
                color = ink.copy(alpha = 0.5f),
                modifier = Modifier.padding(horizontal = 22.dp, vertical = 4.dp),
            )
        }

        // Док: до четырёх значков без подписей
        Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp, vertical = 4.dp)) {
            dockApps.forEach { app ->
                Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    AppCell(
                        app = app,
                        showLabel = false,
                        enabled = !editing,
                        extraMenu = listOf("Убрать из дока" to { layout.dockRemove(app.packageName) }),
                    )
                    if (editing) {
                        EditRow(
                            onLeft = { layout.dockMove(app.packageName, -1) },
                            onRight = { layout.dockMove(app.packageName, 1) },
                            onRemove = { layout.dockRemove(app.packageName) },
                            modifier = Modifier.align(Alignment.TopCenter),
                        )
                    }
                }
            }
            repeat(4 - dockApps.size) { Spacer(Modifier.weight(1f)) }
        }
    }

    // Меню страницы (долгое нажатие на пустое место)
    menuFor?.let { page ->
        AlertDialog(
            onDismissRequest = { menuFor = null },
            confirmButton = {},
            containerColor = MaterialTheme.colorScheme.surface,
            textContentColor = ink,
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    DialogAction("Добавить виджет") { menuFor = null; pickerFor = page }
                    DialogAction("Добавить приложение") { menuFor = null; appPickerFor = page }
                    DialogAction("Двигать и удалять") { menuFor = null; editing = true }
                    DialogAction("Добавить страницу") {
                        menuFor = null
                        layout.addPage()
                        scope.launch {
                            delay(150)
                            pagerState.animateScrollToPage(layout.pages.lastIndex)
                        }
                    }
                    if (page > 0) {
                        DialogAction("Удалить страницу") {
                            menuFor = null
                            layout.removePage(page).forEach { releaseItem(it, bridge) }
                            scope.launch { pagerState.scrollToPage(page - 1) }
                        }
                    }
                    DialogAction("Обои из галереи") { menuFor = null; bridge.pickWallpaper() }
                    DialogAction("Системные обои") { menuFor = null; bridge.openSystemWallpapers() }
                }
            },
        )
    }

    // Выбор виджета
    pickerFor?.let { page ->
        val pm = LocalContext.current.packageManager
        val providers = remember {
            bridge.providers().map { p ->
                Triple(
                    p,
                    p.loadLabel(pm).toString(),
                    runCatching {
                        pm.getApplicationLabel(pm.getApplicationInfo(p.provider.packageName, 0)).toString()
                    }.getOrNull(),
                )
            }.sortedBy { it.second.lowercase() }
        }
        AlertDialog(
            onDismissRequest = { pickerFor = null },
            confirmButton = {},
            containerColor = MaterialTheme.colorScheme.surface,
            textContentColor = ink,
            title = { Text("Виджеты") },
            text = {
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    item { Text("Nothing", color = NothingRed, fontFamily = DotFont) }
                    items(NothingWidgetKinds) { (kind, title) ->
                        PickerRow(title, null) {
                            pickerFor = null
                            layout.addItem(page, "nw:$kind:${layout.nextId()}")
                        }
                    }
                    item { Text("Android", color = NothingRed, fontFamily = DotFont, modifier = Modifier.padding(top = 12.dp)) }
                    items(providers) { (info, label, appName) ->
                        PickerRow(label, appName) {
                            pickerFor = null
                            bridge.startAdd(info) { id -> layout.addItem(page, "aw:$id") }
                        }
                    }
                }
            },
        )
    }

    // Выбор приложения для главного экрана
    appPickerFor?.let { page ->
        AlertDialog(
            onDismissRequest = { appPickerFor = null },
            confirmButton = {},
            containerColor = MaterialTheme.colorScheme.surface,
            textContentColor = ink,
            title = { Text("Приложение") },
            text = {
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    items(apps, key = { it.packageName }) { app ->
                        PickerRow(app.label, null) {
                            appPickerFor = null
                            layout.addItem(page, "app:${app.packageName}")
                        }
                    }
                }
            },
        )
    }
}
KT_EOF
cat > "$P/Widgets.kt" <<'KT_EOF'
package com.example.nothinglauncher

import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.Context
import android.content.SharedPreferences
import android.os.SystemClock
import android.view.View
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.delay
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Collections
import java.util.Locale

/** Мост между экраном и Activity: виджеты Android и обои. */
interface LauncherBridge {
    fun providers(): List<AppWidgetProviderInfo>
    fun startAdd(info: AppWidgetProviderInfo, done: (Int) -> Unit)
    fun release(id: Int)
    fun createView(context: Context, id: Int): AppWidgetHostView?
    fun pickWallpaper()
    fun openSystemWallpapers()
}

/** Свои виджеты в стиле Nothing: (тип, название). */
val NothingWidgetKinds = listOf(
    "stopwatch" to "Секундомер",
    "note" to "Заметка",
    "calendar" to "Календарь",
)

/**
 * Раскладка главного экрана: страницы и док.
 * Элементы страницы: "app:пакет", "aw:id" (виджет Android), "nw:тип:id" (виджет Nothing).
 */
class HomeLayout(private val prefs: SharedPreferences) {

    var pages by mutableStateOf<List<List<String>>>(listOf(emptyList()))
        private set
    var dock by mutableStateOf<List<String>>(emptyList())
        private set

    init { load() }

    private fun load() {
        val raw = prefs.getString("layout_json", null)
        if (raw == null) {
            // Переносим закрепления из прошлой версии
            dock = (prefs.getStringSet("favs", emptySet()) ?: emptySet()).toList().take(4)
            return
        }
        try {
            val obj = JSONObject(raw)
            val arr = obj.getJSONArray("pages")
            val loaded = (0 until arr.length()).map { i ->
                val p = arr.getJSONArray(i)
                (0 until p.length()).map { p.getString(it) }
            }
            val d = obj.getJSONArray("dock")
            pages = if (loaded.isEmpty()) listOf(emptyList()) else loaded
            dock = (0 until d.length()).map { d.getString(it) }
        } catch (e: Exception) {
            // повреждённые данные: начинаем с чистого листа
        }
    }

    private fun save() {
        val obj = JSONObject()
        obj.put("pages", JSONArray(pages.map { JSONArray(it) }))
        obj.put("dock", JSONArray(dock))
        prefs.edit().putString("layout_json", obj.toString()).apply()
    }

    fun nextId(): Int {
        val n = prefs.getInt("next_id", 1)
        prefs.edit().putInt("next_id", n + 1).apply()
        return n
    }

    fun addItem(page: Int, item: String) {
        pages = pages.mapIndexed { i, l -> if (i == page && item !in l) l + item else l }
        save()
    }

    fun removeItem(page: Int, item: String) {
        pages = pages.mapIndexed { i, l -> if (i == page) l - item else l }
        save()
    }

    fun moveItem(page: Int, item: String, delta: Int) {
        pages = pages.mapIndexed { i, l ->
            if (i != page) {
                l
            } else {
                val from = l.indexOf(item)
                val to = from + delta
                if (from < 0 || to < 0 || to >= l.size) l
                else l.toMutableList().also { Collections.swap(it, from, to) }
            }
        }
        save()
    }

    fun addPage() {
        pages = pages + listOf(emptyList<String>())
        save()
    }

    fun removePage(page: Int): List<String> {
        if (page <= 0 || page >= pages.size) return emptyList()
        val removed = pages[page]
        pages = pages.filterIndexed { i, _ -> i != page }
        save()
        return removed
    }

    fun dockAdd(pkg: String, installed: Set<String>): Boolean {
        val cleaned = if (installed.isEmpty()) dock else dock.filter { it in installed }
        if (pkg in cleaned) {
            dock = cleaned
            save()
            return true
        }
        if (cleaned.size >= 4) return false
        dock = cleaned + pkg
        save()
        return true
    }

    fun dockRemove(pkg: String) {
        dock = dock - pkg
        save()
    }

    fun dockMove(pkg: String, delta: Int) {
        val from = dock.indexOf(pkg)
        val to = from + delta
        if (from < 0 || to < 0 || to >= dock.size) return
        dock = dock.toMutableList().also { Collections.swap(it, from, to) }
        save()
    }
}

fun releaseItem(item: String, bridge: LauncherBridge) {
    if (item.startsWith("aw:")) {
        item.removePrefix("aw:").toIntOrNull()?.let { bridge.release(it) }
    }
}

@Composable
fun WidgetItem(item: String, bridge: LauncherBridge) {
    val parts = item.split(":")
    when (parts[0]) {
        "aw" -> AndroidWidgetItem(parts.getOrNull(1)?.toIntOrNull() ?: -1, bridge)
        "nw" -> when (parts.getOrNull(1)) {
            "stopwatch" -> StopwatchWidget()
            "note" -> NoteWidget(parts.getOrNull(2)?.toIntOrNull() ?: 0)
            "calendar" -> CalendarWidget()
        }
    }
}

/** Настоящий виджет Android внутри главного экрана. */
@Composable
private fun AndroidWidgetItem(id: Int, bridge: LauncherBridge) {
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val dim = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.5f)
    val info = remember(id) { AppWidgetManager.getInstance(context).getAppWidgetInfo(id) }

    if (info == null) {
        Text("Виджет недоступен. Удалите его в режиме перемещения.", color = dim, fontSize = 13.sp)
    } else {
        val heightDp = remember(id) { (info.minHeight / density).toInt().coerceIn(80, 360) }
        BoxWithConstraints(
            Modifier
                .fillMaxWidth()
                .height(heightDp.dp)
                .clip(CardShape)
        ) {
            val w = maxWidth.value.toInt()
            AndroidView(
                factory = { ctx -> bridge.createView(ctx, id) ?: View(ctx) },
                modifier = Modifier.fillMaxSize(),
                update = { v ->
                    (v as? AppWidgetHostView)?.updateAppWidgetSize(null, w, heightDp, w, heightDp)
                },
            )
        }
    }
}

@Composable
private fun PillButton(label: String, filled: Boolean, onClick: () -> Unit) {
    val ink = MaterialTheme.colorScheme.onBackground
    Box(
        Modifier
            .clip(RoundedCornerShape(50))
            .background(if (filled) NothingRed else ink.copy(alpha = 0.12f))
            .clickable(onClick = onClick)
            .padding(horizontal = 22.dp, vertical = 10.dp)
    ) {
        Text(label, fontFamily = DotFont, fontSize = 15.sp, color = if (filled) Color.White else ink)
    }
}

@Composable
private fun StopwatchWidget() {
    val ink = MaterialTheme.colorScheme.onBackground
    var running by rememberSaveable { mutableStateOf(false) }
    var acc by rememberSaveable { mutableStateOf(0L) }
    var startedAt by rememberSaveable { mutableStateOf(0L) }
    var now by remember { mutableStateOf(SystemClock.elapsedRealtime()) }

    LaunchedEffect(running) {
        while (running) {
            now = SystemClock.elapsedRealtime()
            delay(100)
        }
    }

    val elapsed = acc + (if (running) (now - startedAt).coerceAtLeast(0L) else 0L)
    val total = (elapsed / 1000).toInt()
    val text = String.format(Locale.ROOT, "%02d:%02d", (total / 60) % 100, total % 60)

    Column(
        Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("Секундомер", fontFamily = DotFont, fontSize = 14.sp, color = ink.copy(alpha = 0.5f))
        DotText(text = text, pitch = 8.dp, color = ink)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PillButton(if (running) "Стоп" else "Старт", filled = true) {
                if (running) {
                    acc += SystemClock.elapsedRealtime() - startedAt
                    running = false
                } else {
                    startedAt = SystemClock.elapsedRealtime()
                    now = startedAt
                    running = true
                }
            }
            PillButton("Сброс", filled = false) {
                running = false
                acc = 0L
            }
        }
    }
}

@Composable
private fun NoteWidget(id: Int) {
    val context = LocalContext.current
    val ink = MaterialTheme.colorScheme.onBackground
    val prefs = remember { context.getSharedPreferences("launcher", Context.MODE_PRIVATE) }
    var text by remember(id) { mutableStateOf(prefs.getString("note_$id", "") ?: "") }

    Column(
        Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("Заметка", fontFamily = DotFont, fontSize = 14.sp, color = ink.copy(alpha = 0.5f))
        BasicTextField(
            value = text,
            onValueChange = {
                text = it
                prefs.edit().putString("note_$id", it).apply()
            },
            textStyle = TextStyle(color = ink, fontFamily = DotFont, fontSize = 16.sp),
            cursorBrush = SolidColor(NothingRed),
            modifier = Modifier.fillMaxWidth().heightIn(min = 70.dp),
            decorationBox = { inner ->
                if (text.isEmpty()) {
                    Text("Напишите что-нибудь", fontFamily = DotFont, fontSize = 16.sp, color = ink.copy(alpha = 0.35f))
                }
                inner()
            },
        )
    }
}

/** Календарь месяца из точек: прошедшие тусклые, сегодня красная. */
@Composable
private fun CalendarWidget() {
    val ink = MaterialTheme.colorScheme.onBackground
    val today = remember { LocalDate.now() }
    val offset = today.withDayOfMonth(1).dayOfWeek.value - 1
    val days = today.lengthOfMonth()
    val rows = (offset + days + 6) / 7
    val title = today.format(DateTimeFormatter.ofPattern("LLLL yyyy", Locale.getDefault()))

    Column(
        Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(title, fontFamily = DotFont, fontSize = 14.sp, color = ink.copy(alpha = 0.5f))
        Canvas(Modifier.fillMaxWidth().height((rows * 28).dp)) {
            val cellW = size.width / 7
            val cellH = size.height / rows
            for (d in 1..days) {
                val idx = offset + d - 1
                val c = Offset(cellW * (idx % 7 + 0.5f), cellH * (idx / 7 + 0.5f))
                when {
                    d == today.dayOfMonth -> drawCircle(NothingRed, 7.dp.toPx(), c)
                    d < today.dayOfMonth -> drawCircle(ink.copy(alpha = 0.25f), 3.dp.toPx(), c)
                    else -> drawCircle(ink, 3.dp.toPx(), c)
                }
            }
        }
    }
}
KT_EOF
cat > "$P/MainActivity.kt" <<'KT_EOF'
package com.example.nothinglauncher

import android.app.WallpaperManager
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException

class MainActivity : ComponentActivity(), LauncherBridge {

    private companion object {
        const val REQ_BIND = 7001
        const val REQ_CONFIG = 7002
        const val HOST_ID = 1024
    }

    // Увеличивается, когда пользователь нажимает «Домой»
    private var homeSignal by mutableIntStateOf(0)

    private lateinit var host: AppWidgetHost
    private lateinit var awm: AppWidgetManager
    private var pendingId = -1
    private var pendingInfo: AppWidgetProviderInfo? = null
    private var pendingDone: ((Int) -> Unit)? = null

    private val wallpaperPicker =
        registerForActivityResult(ActivityResultContracts.GetContent()) { uri: Uri? ->
            if (uri != null) applyWallpaper(uri)
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        host = AppWidgetHost(applicationContext, HOST_ID)
        awm = AppWidgetManager.getInstance(this)
        enableEdgeToEdge()
        setContent {
            NothingTheme { LauncherScreen(homeSignal, this@MainActivity) }
        }
    }

    override fun onStart() {
        super.onStart()
        host.startListening()
    }

    override fun onStop() {
        super.onStop()
        host.stopListening()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        homeSignal++
    }

    // ---- Виджеты Android ----

    override fun providers(): List<AppWidgetProviderInfo> = awm.installedProviders

    override fun createView(context: Context, id: Int): AppWidgetHostView? {
        val info = awm.getAppWidgetInfo(id) ?: return null
        return host.createView(context, id, info)
    }

    override fun release(id: Int) {
        host.deleteAppWidgetId(id)
    }

    @Suppress("DEPRECATION")
    override fun startAdd(info: AppWidgetProviderInfo, done: (Int) -> Unit) {
        val id = host.allocateAppWidgetId()
        pendingId = id
        pendingInfo = info
        pendingDone = done
        if (awm.bindAppWidgetIdIfAllowed(id, info.provider)) {
            proceed(id, info)
        } else {
            // Система спросит разрешение на добавление виджета
            val intent = Intent(AppWidgetManager.ACTION_APPWIDGET_BIND)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER, info.provider)
            startActivityForResult(intent, REQ_BIND)
        }
    }

    private fun proceed(id: Int, info: AppWidgetProviderInfo) {
        if (info.configure != null) {
            try {
                host.startAppWidgetConfigureActivityForResult(this, id, 0, REQ_CONFIG, null)
            } catch (e: Exception) {
                finishPending()
            }
        } else {
            finishPending()
        }
    }

    private fun finishPending() {
        val id = pendingId
        val done = pendingDone
        pendingId = -1
        pendingInfo = null
        pendingDone = null
        done?.invoke(id)
    }

    private fun cancelPending() {
        if (pendingId != -1) host.deleteAppWidgetId(pendingId)
        pendingId = -1
        pendingInfo = null
        pendingDone = null
    }

    @Suppress("DEPRECATION")
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val info = pendingInfo ?: return
        when (requestCode) {
            REQ_BIND ->
                if (resultCode == RESULT_OK) proceed(pendingId, info) else cancelPending()
            REQ_CONFIG ->
                if (resultCode == RESULT_OK) finishPending() else cancelPending()
        }
    }

    // ---- Обои ----

    override fun pickWallpaper() {
        wallpaperPicker.launch("image/*")
    }

    override fun openSystemWallpapers() {
        try {
            startActivity(Intent.createChooser(Intent(Intent.ACTION_SET_WALLPAPER), "Обои"))
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(this, "На этом телефоне нет системного выбора обоев", Toast.LENGTH_SHORT).show()
        }
    }

    private fun applyWallpaper(uri: Uri) {
        Thread {
            val ok = try {
                val stream = contentResolver.openInputStream(uri) ?: throw IOException("no stream")
                stream.use { WallpaperManager.getInstance(this).setStream(it) }
                true
            } catch (e: Exception) {
                false
            }
            runOnUiThread {
                Toast.makeText(
                    this,
                    if (ok) "Обои установлены" else "Не удалось поставить обои",
                    Toast.LENGTH_SHORT,
                ).show()
            }
        }.start()
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LauncherScreen(homeSignal: Int, bridge: LauncherBridge) {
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
    val layout = remember { HomeLayout(prefs) }
    val homePager = rememberPagerState(pageCount = { layout.pages.size })
    val installed = remember(apps) { apps.map { it.packageName }.toSet() }

    val toggleDock: (String) -> Unit = { pkg ->
        if (pkg in layout.dock) {
            layout.dockRemove(pkg)
        } else if (!layout.dockAdd(pkg, installed)) {
            Toast.makeText(context, "В доке максимум 4 приложения", Toast.LENGTH_SHORT).show()
        }
    }
    val addToHome: (String) -> Unit = { pkg ->
        layout.addItem(homePager.currentPage, "app:$pkg")
        Toast.makeText(context, "Добавлено на главный экран", Toast.LENGTH_SHORT).show()
        scope.launch { pager.animateScrollToPage(0) }
    }

    LaunchedEffect(homeSignal) {
        pager.scrollToPage(0)
        homePager.scrollToPage(0)
    }
    BackHandler(enabled = pager.currentPage == 1) {
        scope.launch { pager.animateScrollToPage(0) }
    }

    // Лёгкое затемнение (или осветление) поверх обоев для читаемости
    val scrim = if (isSystemInDarkTheme()) Color.Black.copy(alpha = 0.3f) else Color.White.copy(alpha = 0.3f)

    Surface(color = Color.Transparent, contentColor = ink, modifier = Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().background(scrim)) {
            VerticalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
                if (page == 0) {
                    HomePage(apps = apps, layout = layout, pagerState = homePager, bridge = bridge)
                } else {
                    DrawerPage(
                        apps = apps,
                        docked = layout.dock.toSet(),
                        onToggleDock = toggleDock,
                        onAddToHome = addToHome,
                    )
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
cat > "$M/AndroidManifest.xml" <<'KT_EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- Нужно, чтобы менять обои -->
    <uses-permission android:name="android.permission.SET_WALLPAPER" />

    <!-- Нужно, чтобы видеть список установленных приложений -->
    <queries>
        <intent>
            <action android:name="android.intent.action.MAIN" />
            <category android:name="android.intent.category.LAUNCHER" />
        </intent>
    </queries>

    <application
        android:allowBackup="true"
        android:label="Nothing Launcher"
        android:supportsRtl="true"
        android:theme="@style/Theme.NothingLauncher">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTask"
            android:stateNotNeeded="true"
            android:windowSoftInputMode="adjustResize">

            <!-- Это превращает приложение в лаунчер -->
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.HOME" />
                <category android:name="android.intent.category.DEFAULT" />
            </intent-filter>

            <!-- Чтобы Android Studio могла его запустить -->
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
KT_EOF
cat > "$M/res/values/themes.xml" <<'KT_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.NothingLauncher" parent="android:Theme.Material.Wallpaper.NoTitleBar">
        <item name="android:windowShowWallpaper">true</item>
        <item name="android:windowBackground">@android:color/transparent</item>
        <item name="android:statusBarColor">@android:color/transparent</item>
        <item name="android:navigationBarColor">@android:color/transparent</item>
    </style>
</resources>
KT_EOF
git add -A
git commit -m "Pages, widgets, reorder, wallpapers"
git push
echo ГОТОВО: откройте GitHub, вкладка Actions
