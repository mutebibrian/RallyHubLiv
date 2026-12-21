package com.waltsrally.rallyhublive.ui.driver

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.ActivityInfo
import android.view.WindowManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.*
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.ui.theme.*
import java.util.Locale

// ── Button definitions ────────────────────────────────────────────────────────

private enum class ComButton(
    val kind: ComSignal.Kind,
    val title: String,
    val subtitle: String,
    val light: Color,
    val dark: Color,
    val confirm: String
) {
    OVERTAKE(ComSignal.Kind.OVERTAKE, "OVERTAKE", "REQUEST TO PASS", Color(0xFF3B7BDA), Color(0xFF1F4CA3),
        "Ask the car ahead to let you pass?"),
    SOS(ComSignal.Kind.SOS, "SOS", "EMERGENCY ONLY", Color(0xFFDA463C), Color(0xFFA11B1B),
        "Send an EMERGENCY alert to race control and the cars behind you?"),
    DANGER(ComSignal.Kind.DANGER, "DANGER", "HAZARD AHEAD", Color(0xFFF39437), Color(0xFFE2661C),
        "Warn race control and the cars behind you of a hazard?"),
    OK(ComSignal.Kind.OK, "OK / QUIT", "ALL CLEAR / CANCEL", Color(0xFF4F9C4B), Color(0xFF2D6A2F),
        "Tell race control and nearby cars that all is clear?");
}

private fun kindColors(kind: ComSignal.Kind?): Pair<Color, Color> = when (kind) {
    ComSignal.Kind.OK       -> ComButton.OK.light to ComButton.OK.dark
    ComSignal.Kind.OVERTAKE -> ComButton.OVERTAKE.light to ComButton.OVERTAKE.dark
    ComSignal.Kind.DANGER   -> ComButton.DANGER.light to ComButton.DANGER.dark
    else                    -> ComButton.SOS.light to ComButton.SOS.dark
}

private fun kindIcon(kind: ComSignal.Kind?): ImageVector = when (kind) {
    ComSignal.Kind.OVERTAKE -> FastForwardIcon
    ComSignal.Kind.SOS      -> Icons.Default.Add
    ComSignal.Kind.OK       -> Icons.Default.Check
    else                    -> Icons.Default.Warning
}

/** Material "fast forward" glyph (not in material-icons-core). */
private val FastForwardIcon: ImageVector by lazy {
    ImageVector.Builder("FastForward", 24.dp, 24.dp, 24f, 24f)
        .addPath(addPathNodes("M4,18l8.5,-6L4,6v12zM13,6v12l8.5,-6L13,6z"), fill = SolidColor(Color.White))
        .build()
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity       -> this
    is ContextWrapper -> baseContext.findActivity()
    else              -> null
}

// ── COM box screen ────────────────────────────────────────────────────────────

/**
 * The driver's COM box: four big buttons that reach race control and every
 * driver within range in real time. Always shown in landscape, screen kept on.
 */
@Composable
fun ComBoxScreen(vm: DriverComViewModel) {
    val context   = LocalContext.current
    val location  by vm.location.collectAsState()
    val stageMode by vm.stageMode.collectAsState()
    val lastSent  by vm.lastSent.collectAsState()
    var confirm   by remember { mutableStateOf<ComButton?>(null) }
    var hasPermission by remember { mutableStateOf(vm.hasLocationPermission()) }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { result ->
        hasPermission = result[Manifest.permission.ACCESS_FINE_LOCATION] == true
        if (hasPermission) vm.startLocation()
    }

    // Landscape + screen on while the COM box is open; back to normal when leaving it.
    DisposableEffect(Unit) {
        val activity = context.findActivity()
        activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        onDispose {
            activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }
    LaunchedEffect(Unit) {
        if (!hasPermission) {
            permissionLauncher.launch(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
            )
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFFF1F0ED))
    ) {
        // ── Header: GPS, title, stage mode ──────────────────────────────────
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            val gpsOk = location?.let { it.hasAccuracy() && it.accuracy < 50f } == true
            val gpsColor = when { !hasPermission -> BrandRed; gpsOk -> Success; else -> Warning }
            Icon(Icons.Default.LocationOn, contentDescription = null, tint = gpsColor, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(4.dp))
            Text(
                text = when {
                    !hasPermission -> "GPS OFF"
                    gpsOk -> location?.takeIf { it.hasSpeed() }
                        ?.let { String.format(Locale.US, "GPS · %.0f km/h", it.speed * 3.6) } ?: "GPS"
                    else -> "GPS…"
                },
                color = gpsColor, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold
            )
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    "COM BOX  ·  RALLY HUB",
                    color = Color(0xFF9AA0A8), fontSize = 13.sp, fontWeight = FontWeight.ExtraBold,
                    letterSpacing = 2.5.sp
                )
                if (lastSent.isNotBlank()) {
                    Text(
                        lastSent,
                        color = if (lastSent.startsWith("Not sent")) BrandRed else Success,
                        fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            Text(
                if (stageMode) "ON STAGE" else "STAGE MODE",
                color = if (stageMode) Success else InkMuted,
                fontSize = 11.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp
            )
            Spacer(Modifier.width(6.dp))
            Switch(
                checked = stageMode,
                onCheckedChange = { vm.setStageMode(it) },
                colors = SwitchDefaults.colors(checkedTrackColor = Success),
                modifier = Modifier.scale(0.8f)
            )
        }

        // ── Buttons ─────────────────────────────────────────────────────────
        val pad = Modifier
            .fillMaxSize()
            .padding(start = 10.dp, end = 10.dp, bottom = 10.dp)
        // 2×2 grid, as on the COM box design (portrait and landscape)
        run {
            Column(pad, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                listOf(ComButton.OVERTAKE to ComButton.SOS, ComButton.DANGER to ComButton.OK).forEach { (a, b) ->
                    Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        ComBigButton(a, Modifier.weight(1f).fillMaxHeight()) { confirm = a }
                        ComBigButton(b, Modifier.weight(1f).fillMaxHeight()) { confirm = b }
                    }
                }
            }
        }
    }

    confirm?.let { b ->
        AlertDialog(
            onDismissRequest = { confirm = null },
            containerColor   = CardBg,
            tonalElevation   = 0.dp,
            title = { Text(b.title, fontWeight = FontWeight.ExtraBold) },
            text  = { Text(b.confirm, color = InkMuted) },
            confirmButton = {
                Button(
                    onClick = { vm.send(b.kind); confirm = null },
                    colors  = ButtonDefaults.buttonColors(containerColor = b.dark)
                ) { Text("SEND", color = Color.White, fontWeight = FontWeight.ExtraBold) }
            },
            dismissButton = {
                TextButton(onClick = { confirm = null }) { Text("Cancel", color = InkMuted) }
            }
        )
    }
}

@Composable
private fun ComBigButton(b: ComButton, modifier: Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    BoxWithConstraints(
        modifier = modifier
            .shadow(8.dp, shape, ambientColor = b.dark, spotColor = b.dark)
            .clip(shape)
            .background(Brush.linearGradient(listOf(b.light, b.dark)))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        val title: @Composable () -> Unit = {
            Text(
                b.title, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
                letterSpacing = 1.sp, maxLines = 1
            )
        }
        val subtitle: @Composable () -> Unit = {
            Text(
                b.subtitle, color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold, letterSpacing = 0.5.sp, maxLines = 1,
                textAlign = TextAlign.Center
            )
        }
        if (maxHeight >= 200.dp) {
            // Tall card (portrait): icon above the text
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                IconDisc(kindIcon(b.kind), size = 84)
                Spacer(Modifier.height(14.dp))
                title()
                Spacer(Modifier.height(6.dp))
                subtitle()
            }
        } else {
            // Wide, short card (landscape grid): icon beside the text
            val disc = (maxHeight.value * 0.55f).toInt().coerceIn(48, 84)
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconDisc(kindIcon(b.kind), size = disc)
                Spacer(Modifier.width(18.dp))
                Column {
                    title()
                    Spacer(Modifier.height(4.dp))
                    subtitle()
                }
            }
        }
    }
}

@Composable
private fun IconDisc(icon: ImageVector, size: Int) {
    Box(
        modifier = Modifier
            .size(size.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.22f))
            .border(BorderStroke(3.dp, Color.White.copy(alpha = 0.22f)), CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size((size * 0.42f).dp))
    }
}

// ── Alert from another car / race control ─────────────────────────────────────

/** Full-screen warning shown over every driver tab, with alarm and vibration for hazards. */
@Composable
fun IncomingAlertOverlay(alert: IncomingAlert, onAcknowledge: () -> Unit) {
    val (light, dark) = kindColors(alert.kind)
    val advice = when (alert.kind) {
        ComSignal.Kind.SOS      -> "Emergency ahead — slow down and be ready to stop"
        ComSignal.Kind.STOPPED  -> "Stopped car ahead — slow down"
        ComSignal.Kind.DANGER   -> "Hazard ahead — slow down"
        ComSignal.Kind.OVERTAKE -> "Car behind wants to pass — let it through when safe"
        ComSignal.Kind.OK       -> "All clear"
        null                    -> alert.text
    }
    val pulse = rememberInfiniteTransition(label = "pulse")
    val ring by pulse.animateFloat(1f, 1.18f, infiniteRepeatable(tween(900), RepeatMode.Reverse), label = "ring")

    FullScreenLayer(Brush.linearGradient(listOf(light, dark))) {
        AdaptiveRowColumn {
            Box(Modifier.scale(ring)) { IconDisc(kindIcon(alert.kind), size = 130) }
            Spacer(Modifier.size(24.dp))
            Column {
                Text(alert.title, color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.ExtraBold, maxLines = 2)
                alert.distanceMeters?.let { d ->
                    Text(
                        if (d < 1000) "${d.toInt()} m away" else String.format(Locale.US, "%.1f km away", d / 1000),
                        color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.ExtraBold,
                        fontFamily = FontFamily.Monospace
                    )
                }
                Text(advice, color = Color.White.copy(alpha = 0.9f), fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(12.dp))
                Button(
                    onClick = onAcknowledge,
                    colors  = ButtonDefaults.buttonColors(containerColor = Color.White),
                    contentPadding = PaddingValues(horizontal = 28.dp, vertical = 14.dp)
                ) { Text("OK — UNDERSTOOD", color = dark, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold) }
            }
        }
    }
}

// ── Stopped-car countdown ─────────────────────────────────────────────────────

/** Our car stopped on stage: warn the cars behind unless the driver taps "I'm OK". */
@Composable
fun StopCountdownOverlay(secondsLeft: Int, onOK: () -> Unit, onSendNow: () -> Unit) {
    FullScreenLayer(SolidColor(Color.Black.copy(alpha = 0.88f))) {
        AdaptiveRowColumn {
            Text(
                "$secondsLeft", color = ComButton.DANGER.light, fontSize = 110.sp,
                fontWeight = FontWeight.ExtraBold, fontFamily = FontFamily.Monospace
            )
            Spacer(Modifier.size(24.dp))
            Column {
                Text("CAR STOPPED ON STAGE", color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.ExtraBold)
                Text(
                    "Warning the cars behind you and race control in $secondsLeft s",
                    color = Color.White.copy(alpha = 0.8f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold
                )
                Spacer(Modifier.height(12.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(
                        onClick = onOK,
                        colors  = ButtonDefaults.buttonColors(containerColor = ComButton.OK.dark),
                        contentPadding = PaddingValues(horizontal = 22.dp, vertical = 14.dp)
                    ) { Text("I'M OK — DON'T SEND", fontWeight = FontWeight.ExtraBold, color = Color.White) }
                    Button(
                        onClick = onSendNow,
                        colors  = ButtonDefaults.buttonColors(containerColor = ComButton.SOS.dark),
                        contentPadding = PaddingValues(horizontal = 22.dp, vertical = 14.dp)
                    ) { Text("SEND NOW", fontWeight = FontWeight.ExtraBold, color = Color.White) }
                }
            }
        }
    }
}

// ── Layout helpers ────────────────────────────────────────────────────────────

/** Covers the whole screen and swallows touches so nothing underneath is tapped. */
@Composable
private fun FullScreenLayer(background: Brush, content: @Composable BoxScope.() -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(background)
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
            .padding(24.dp),
        contentAlignment = Alignment.Center,
        content = content
    )
}

/** Side by side in landscape, stacked in portrait. */
@Composable
private fun AdaptiveRowColumn(content: @Composable () -> Unit) {
    val cfg = LocalConfiguration.current
    if (cfg.screenWidthDp > cfg.screenHeightDp) {
        Row(verticalAlignment = Alignment.CenterVertically) { content() }
    } else {
        Column(horizontalAlignment = Alignment.Start) { content() }
    }
}
