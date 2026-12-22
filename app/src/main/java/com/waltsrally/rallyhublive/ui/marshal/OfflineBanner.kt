package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.offline.PendingTime
import com.waltsrally.rallyhublive.data.offline.TimeSync
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

/**
 * Strip under the top bar: no signal / times waiting to sync / times to check.
 * Hidden when online with nothing waiting. Tap to see the times kept on the phone.
 */
@Composable
fun OfflineBanner(vm: MarshalViewModel) {
    val online  by vm.online.collectAsState()
    val outbox  by vm.outbox.collectAsState()
    val syncing by vm.syncing.collectAsState()
    var open by remember { mutableStateOf(false) }

    val waiting = outbox.count { it.state == PendingTime.STATE_PENDING }
    val refused = outbox.count { it.state == PendingTime.STATE_ERROR }
    val check   = outbox.count { it.state == PendingTime.STATE_CHECK }
    if (online && outbox.isEmpty()) return

    val (bg, fg, text) = when {
        !online -> Triple(Ink, Color.White,
            if (waiting > 0) "NO SIGNAL · $waiting time${if (waiting == 1) "" else "s"} saved on phone · keep recording"
            else "NO SIGNAL · times are saved on this phone and sent when signal returns")
        syncing || waiting > 0 -> Triple(BrandBlue, Color.White, "Sending $waiting saved time${if (waiting == 1) "" else "s"} to the server…")
        refused > 0 -> Triple(BrandRed, Color.White, "$refused time${if (refused == 1) "" else "s"} refused by the server · tap to see")
        else -> Triple(Warning, Color.White, "$check synced time${if (check == 1) "" else "s"} to check · tap to see")
    }

    Row(
        Modifier
            .fillMaxWidth()
            .background(bg)
            .clickable { open = true }
            .padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (syncing) {
            CircularProgressIndicator(Modifier.size(14.dp), color = fg, strokeWidth = 2.dp)
            Spacer(Modifier.width(8.dp))
        }
        Text(text, color = fg, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        if (outbox.isNotEmpty()) Text("VIEW", color = fg, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
    }

    if (open) OutboxDialog(vm, outbox, online) { open = false }
}

@Composable
private fun OutboxDialog(vm: MarshalViewModel, outbox: List<PendingTime>, online: Boolean, onClose: () -> Unit) {
    var confirmDiscard by remember { mutableStateOf<String?>(null) }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor   = CardBg,
        tonalElevation   = 0.dp,
        title = { Text("Times saved on this phone", fontWeight = FontWeight.ExtraBold) },
        text = {
            Column {
                Text(
                    if (online) "Sent automatically. Anything marked below needs a look."
                    else "No signal. These are kept on the phone, even if the app is closed, and sent when signal returns.",
                    color = InkMuted, fontSize = 13.sp
                )
                Spacer(Modifier.height(10.dp))
                if (outbox.isEmpty()) Text("Nothing waiting.", color = InkMuted)
                LazyColumn(Modifier.heightIn(max = 380.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(outbox.sortedBy { it.capturedAt }, key = { it.id }) { p ->
                        val (tag, color) = when (p.state) {
                            PendingTime.STATE_PENDING -> "WAITING" to BrandBlue
                            PendingTime.STATE_ERROR   -> "REFUSED" to BrandRed
                            else                      -> "CHECK"   to Warning
                        }
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = AppBg,
                            border = BorderStroke(1.dp, CardBorder)
                        ) {
                            Column(Modifier.fillMaxWidth().padding(10.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("#${p.car}", fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
                                    Spacer(Modifier.width(8.dp))
                                    Text(
                                        "${p.sectionCode} ${when (p.kind) { "start" -> "START"; "finish" -> "FINISH"; else -> "DNF" }}",
                                        fontWeight = FontWeight.Bold, fontSize = 13.sp, color = InkMuted
                                    )
                                    Spacer(Modifier.weight(1f))
                                    Text(tag, color = color, fontWeight = FontWeight.ExtraBold, fontSize = 11.sp)
                                }
                                Text(
                                    TimeSync.formatServer(p.capturedAt).substring(11),
                                    fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = 18.sp
                                )
                                p.note?.let { Text(it, color = InkMuted, fontSize = 12.sp) }
                                if (p.state != PendingTime.STATE_PENDING) {
                                    TextButton(
                                        onClick = {
                                            if (confirmDiscard == p.id) { vm.discardPending(p.id); confirmDiscard = null }
                                            else confirmDiscard = p.id
                                        },
                                        contentPadding = PaddingValues(0.dp)
                                    ) {
                                        Text(
                                            if (confirmDiscard == p.id) "Tap again to remove" else
                                                if (p.state == PendingTime.STATE_CHECK) "Done, remove" else "Remove",
                                            color = BrandRed, fontSize = 12.sp, fontWeight = FontWeight.Bold
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onClose) { Text("Close", fontWeight = FontWeight.Bold) }
        },
        dismissButton = {
            if (outbox.any { it.state != PendingTime.STATE_CHECK }) {
                TextButton(onClick = { vm.retrySyncNow() }) { Text("Send now", color = BrandBlue) }
            }
        }
    )
}
