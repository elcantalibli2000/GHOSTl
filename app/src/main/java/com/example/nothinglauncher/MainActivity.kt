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
