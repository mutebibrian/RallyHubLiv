package com.waltsrally.rallyhublive.ui.driver

import android.media.AudioManager
import android.media.ToneGenerator
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.waltsrally.rallyhublive.data.offline.TimeSync
import kotlinx.coroutines.delay

/**
 * Full-screen start countdown for the crew, from one minute before their start time:
 *   READY (with the seconds left) → 10 … 1 → GO!
 * Uses the server-synced clock, beeps on the last five seconds and a long tone on GO,
 * and closes itself a few seconds after GO.
 */
@Composable
fun StartCountdownOverlay(slot: DriverComViewModel.StartSlot, onClose: () -> Unit) {
    val now by produceState(TimeSync.now()) {
        while (true) { value = TimeSync.now(); delay(50) }
    }
    val leftMs = slot.startMs - now
    if (leftMs > 60_000 || leftMs < -4_000) return          // only the last minute and just after GO

    val secs = Math.ceil(leftMs / 1000.0).toInt()             // 60 … 1, then 0 / negative = GO
    val tone = remember { runCatching { ToneGenerator(AudioManager.STREAM_ALARM, 100) }.getOrNull() }
    DisposableEffect(Unit) { onDispose { tone?.release() } }
    LaunchedEffect(secs) {
        when {
            secs in 1..5 -> tone?.startTone(ToneGenerator.TONE_PROP_BEEP, 180)
            secs == 0    -> tone?.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 900)
            secs == 60 || secs == 30 || secs == 10 -> tone?.startTone(ToneGenerator.TONE_PROP_ACK, 200)
        }
    }

    val (bg, big, small) = when {
        secs <= 0  -> Triple(Color(0xFF1B8E3E), "GO!", "Go go go")
        secs <= 10 -> Triple(Color(0xFFC62828), "$secs", "Get ready to go")
        else       -> Triple(Color(0xFFE0A100), "READY", "Start in %d:%02d".format(secs / 60, secs % 60))
    }

    Dialog(
        onDismissRequest = {},
        properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnBackPress = false, dismissOnClickOutside = false)
    ) {
        Box(Modifier.fillMaxSize().background(bg)) {
            IconButton(onClick = onClose, modifier = Modifier.align(Alignment.TopEnd).systemBarsPadding()) {
                Icon(Icons.Default.Close, contentDescription = "Close", tint = Color.White)
            }
            Column(
                modifier = Modifier.align(Alignment.Center).fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    listOfNotNull(slot.stage, "START").joinToString("  ·  "),
                    color = Color.White.copy(alpha = 0.85f), fontSize = 20.sp,
                    fontWeight = FontWeight.Bold, letterSpacing = 3.sp
                )
                Text(
                    big, color = Color.White, fontWeight = FontWeight.ExtraBold, fontFamily = FontFamily.Monospace,
                    fontSize = if (big.length <= 3) 180.sp else 110.sp, textAlign = TextAlign.Center, maxLines = 1
                )
                Text(small, color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                if (secs > 10) {
                    Text(
                        TimeSync.formatServer(slot.startMs, withFraction = false).substring(11),
                        color = Color.White.copy(alpha = 0.85f), fontSize = 22.sp,
                        fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold
                    )
                }
            }
        }
    }
}
