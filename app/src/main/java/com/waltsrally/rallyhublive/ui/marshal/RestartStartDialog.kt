package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.ui.components.clockPart
import com.waltsrally.rallyhublive.ui.theme.*
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

private val RESTART_REASONS = listOf("False start", "Timing fault", "Wrong car", "Other")
private val HMS = DateTimeFormatter.ofPattern("HH:mm:ss")

/** First full minute that leaves the crew at least 30 seconds to get ready. */
internal fun nextStartMinute(now: LocalTime = LocalTime.now()): LocalTime {
    var t = now.truncatedTo(ChronoUnit.MINUTES).plusMinutes(1)
    if (ChronoUnit.SECONDS.between(now, t) < 30) t = t.plusMinutes(1)
    return t
}

/**
 * Shown when the start marshal taps a car that has already started.
 * Lets them cancel that start and give the crew a new start time.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun RestartStartDialog(
    car: CarEntry,
    onConfirm: (newTime: String, reason: String?, notifyDriver: Boolean) -> Unit,
    onDismiss: () -> Unit
) {
    // A car that already has a finish time can't be restarted from the start line.
    if (car.hasFinished) {
        AlertDialog(
            onDismissRequest = onDismiss,
            containerColor   = CardBg,
            icon  = { Icon(Icons.Default.Check, contentDescription = null, tint = Success) },
            title = { Text("Car #${car.carNumber} has finished", fontWeight = FontWeight.Bold) },
            text  = {
                Text(
                    "${car.driverName.ifBlank { "This car" }} started at ${clockPart(car.startTime) ?: "—"} " +
                        "and already has a finish time, so its start can't be cancelled here. " +
                        "Use the Admin tab to correct times.",
                    color = InkMuted
                )
            },
            confirmButton = {
                TextButton(onClick = onDismiss) { Text("OK", color = BrandBlue, fontWeight = FontWeight.Bold) }
            }
        )
        return
    }

    var newTime by remember { mutableStateOf(nextStartMinute()) }
    var reason  by remember { mutableStateOf<String?>(null) }
    var notify  by remember { mutableStateOf(true) }
    var confirm by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor   = CardBg,
        tonalElevation   = 0.dp,
        icon  = { Icon(Icons.Default.Warning, contentDescription = null, tint = BrandRed) },
        title = { Text("Car #${car.carNumber} already started", fontWeight = FontWeight.Bold) },
        text  = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    "${car.driverName.ifBlank { "This car" }} started at " +
                        "${clockPart(car.startTime) ?: "—"}. To cancel this start, give the crew a new start time.",
                    color = InkMuted, fontSize = 14.sp
                )

                // ── Reason ────────────────────────────────────────────────
                Text("REASON", color = InkMuted, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    RESTART_REASONS.forEach { r ->
                        FilterChip(
                            selected = reason == r,
                            onClick  = { reason = if (reason == r) null else r },
                            label    = { Text(r) },
                            colors   = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = BrandBlueLight,
                                selectedLabelColor     = BrandBlue
                            )
                        )
                    }
                }

                // ── New start time ────────────────────────────────────────
                Text("NEW START TIME", color = InkMuted, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(BrandBlueLight)
                        .padding(horizontal = 6.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    StepButton("−1 min") { newTime = newTime.minusMinutes(1) }
                    Text(
                        text       = newTime.format(HMS),
                        color      = BrandBlue,
                        fontSize   = 28.sp,
                        fontWeight = FontWeight.ExtraBold,
                        fontFamily = FontFamily.Monospace,
                        modifier   = Modifier.weight(1f),
                        textAlign  = androidx.compose.ui.text.style.TextAlign.Center
                    )
                    StepButton("+1 min") { newTime = newTime.plusMinutes(1) }
                }
                TextButton(
                    onClick        = { newTime = nextStartMinute() },
                    contentPadding = PaddingValues(0.dp)
                ) { Text("Reset to next free minute", color = BrandBlue, fontSize = 13.sp) }

                // ── Notify driver ─────────────────────────────────────────
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(
                        checked = notify,
                        onCheckedChange = { notify = it },
                        colors = CheckboxDefaults.colors(checkedColor = BrandBlue)
                    )
                    Text("Send the new time to the driver's app", color = Ink, fontSize = 14.sp)
                }

                if (confirm) {
                    Text(
                        "Tap again to confirm: the start at ${clockPart(car.startTime) ?: "—"} will be replaced by ${newTime.format(HMS)}.",
                        color = BrandRed, fontSize = 13.sp, fontWeight = FontWeight.SemiBold
                    )
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    if (!confirm) confirm = true
                    else onConfirm(newTime.format(HMS), reason, notify)
                },
                colors = ButtonDefaults.buttonColors(containerColor = BrandRed)
            ) {
                Text(
                    if (confirm) "Confirm new start" else "Cancel start & set new time",
                    color = Color.White, fontWeight = FontWeight.Bold
                )
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Keep start", color = InkMuted) }
        }
    )
}

@Composable
internal fun StepButton(label: String, onClick: () -> Unit) {
    FilledTonalButton(
        onClick        = onClick,
        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp),
        shape          = RoundedCornerShape(10.dp),
        colors         = ButtonDefaults.filledTonalButtonColors(containerColor = Color.White, contentColor = BrandBlue)
    ) {
        Text(label, fontWeight = FontWeight.Bold, fontSize = 13.sp)
    }
}
