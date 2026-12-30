package com.waltsrally.rallyhublive.ui.driver

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalConfiguration
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.api.RetrofitClient
import com.waltsrally.rallyhublive.data.models.StageResult
import com.waltsrally.rallyhublive.data.models.UserInfo
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.AuthViewModel
import kotlinx.coroutines.launch

@Composable
fun DriverRootScreen(user: UserInfo, auth: AuthViewModel) {
    var results  by remember { mutableStateOf<List<StageResult>>(emptyList()) }
    var loading  by remember { mutableStateOf(false) }
    var error    by remember { mutableStateOf<String?>(null) }
    val scope    = rememberCoroutineScope()

    // COM box: signals, alerts from other cars, stopped-car detection
    val com: DriverComViewModel = viewModel()
    val incoming      by com.incoming.collectAsState()
    val stopCountdown by com.stopCountdown.collectAsState()
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val landscape = LocalConfiguration.current.let { it.screenWidthDp > it.screenHeightDp }

    DisposableEffect(user.car) {
        com.start(user.car)
        onDispose { com.stop() }
    }

    fun load() {
        scope.launch {
            loading = true; error = null
            try {
                val resp = RetrofitClient.api.driverResults()
                val list = resp.results ?: emptyList()
                if (list.isNotEmpty()) results = list else error = "No results yet"
            } catch (e: Exception) {
                error = e.message
            } finally {
                loading = false
            }
        }
    }

    LaunchedEffect(Unit) { load() }

    Box(Modifier.fillMaxSize()) {
    Scaffold(
        containerColor = AppBg,
        bottomBar = {
            NavigationBar(containerColor = CardBg) {
                NavigationBarItem(
                    selected = tab == 0, onClick = { tab = 0 },
                    icon  = { Icon(Icons.AutoMirrored.Filled.List, contentDescription = null) },
                    label = { Text("Results") },
                    colors = NavigationBarItemDefaults.colors(selectedIconColor = BrandBlue, selectedTextColor = BrandBlue, indicatorColor = BrandBlueLight)
                )
                NavigationBarItem(
                    selected = tab == 1, onClick = { tab = 1 },
                    icon  = { Icon(Icons.Default.Notifications, contentDescription = null) },
                    label = { Text("COM Box") },
                    colors = NavigationBarItemDefaults.colors(selectedIconColor = BrandBlue, selectedTextColor = BrandBlue, indicatorColor = BrandBlueLight)
                )
            }
        },
        topBar = {
            // Hidden on the landscape COM box so the buttons get the full height
            if (!(tab == 1 && landscape)) RallyTopBar(
                roleLabel = "Driver",
                userLine  = user.name,
                onLogout  = { auth.logout() },
                actions   = {
                    IconButton(onClick = ::load) {
                        Icon(Icons.Default.Refresh, contentDescription = "Refresh", tint = BrandBlue)
                    }
                }
            )
        }
    ) { padding ->
        if (tab == 1) {
            Box(Modifier.padding(padding)) { ComBoxScreen(com) }
        } else
        TabletFrame(Modifier.padding(padding)) {
            LazyColumn(
                contentPadding      = PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier            = Modifier.fillMaxSize()
            ) {
                item { DriverHero(user = user, stagesTimed = results.count { it.isDnf != 1 }) }

                when {
                    loading -> item {
                        Box(Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = BrandBlue)
                        }
                    }
                    error != null && results.isEmpty() -> item {
                        val noResults = error == "No results yet"
                        EmptyState(
                            icon    = if (noResults) Icons.Default.Star else Icons.Default.Warning,
                            title   = if (noResults) "No results yet" else "Couldn't load results",
                            message = if (noResults) "Your stage times will appear here after your first finish."
                                      else error,
                            action  = {
                                Button(
                                    onClick = ::load,
                                    colors  = ButtonDefaults.buttonColors(containerColor = BrandBlue)
                                ) { Text("Retry", color = Color.White) }
                            }
                        )
                    }
                    else -> {
                        item { SectionLabel("Stage results") }
                        itemsIndexed(results) { idx, result ->
                            DriverResultCard(pos = idx + 1, result = result)
                        }
                    }
                }
            }
        }
    }

    // Our car stopped on stage: countdown before warning the cars behind
    val nextStart by com.nextStart.collectAsState()
    val dismissedStart by com.dismissedStart.collectAsState()
    nextStart?.let { slot ->
        if (slot.startMs != dismissedStart) StartCountdownOverlay(slot, onClose = { com.dismissCountdown() })
    }
    stopCountdown?.let { left ->
        StopCountdownOverlay(left, onOK = { com.cancelStopCountdown() }, onSendNow = { com.sendStoppedNow() })
    }
    // Warning from another car or race control (shown on every tab)
    incoming?.let { a -> IncomingAlertOverlay(a, onAcknowledge = { com.acknowledge() }) }
    }
}

@Composable
private fun DriverHero(user: UserInfo, stagesTimed: Int) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.large)
            .background(BrandGradient)
            .padding(18.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text       = "#${user.car ?: "—"}",
                color      = BrandBlue,
                fontSize   = 24.sp,
                fontWeight = FontWeight.ExtraBold
            )
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(
                user.name, color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold,
                maxLines = 1, overflow = TextOverflow.Ellipsis
            )
            if (!user.co.isNullOrBlank()) {
                Text("Co-driver: ${user.co}", color = Color.White.copy(alpha = 0.75f), fontSize = 13.sp)
            }
        }
        Column(horizontalAlignment = Alignment.End) {
            Text("$stagesTimed", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold)
            Text("STAGES", color = Color.White.copy(alpha = 0.65f), style = MaterialTheme.typography.labelSmall)
        }
    }
}

@Composable
fun DriverResultCard(pos: Int, result: StageResult) {
    // server sends elapsed_seconds as a string; fall back to elapsed_ms if present
    val elapsed = result.elapsedSeconds?.toDoubleOrNull()?.let { formatElapsedSeconds(it) }
        ?: result.elapsedMs?.let { formatElapsedSeconds(it / 1000.0) }
        ?: "—"
    val isDnf = result.isDnf == 1

    RallyCard(Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(34.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(BrandBlueLight),
                contentAlignment = Alignment.Center
            ) {
                Text("$pos", color = BrandBlue, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
            }
            Spacer(Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                if (!result.sectionCode.isNullOrEmpty()) {
                    Text(result.sectionCode, color = BrandBlue, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                }
                Text(
                    result.sectionName ?: "Stage", color = Ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                clockPart(result.startTime)?.let {
                    Text("Start $it", color = InkMuted, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                }
                if (result.marshalName != null) {
                    Text("Marshal: ${result.marshalName}", color = InkSubtle, fontSize = 11.sp)
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(
                    text       = elapsed,
                    color      = Ink,
                    fontWeight = FontWeight.ExtraBold,
                    fontSize   = 18.sp,
                    fontFamily = FontFamily.Monospace
                )
                if (isDnf) {
                    Spacer(Modifier.height(4.dp))
                    StatusPill("DNF", BrandRed, BrandRedLight)
                }
            }
        }
    }
}

private fun formatElapsedSeconds(totalSec: Double): String {
    val minutes = (totalSec / 60).toLong()
    val seconds = (totalSec % 60).toLong()
    val hundredths = ((totalSec % 1) * 100).toInt()
    return "%d:%02d.%02d".format(minutes, seconds, hundredths)
}
