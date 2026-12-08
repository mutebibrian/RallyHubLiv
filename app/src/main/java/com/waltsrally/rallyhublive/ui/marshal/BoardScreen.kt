package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.StageResult
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

private val Gold   = Color(0xFFE0A800)
private val Silver = Color(0xFF9AA3AE)
private val Bronze = Color(0xFFB8733A)

@Composable
fun BoardScreen(vm: MarshalViewModel) {
    val results  by vm.results.collectAsState()
    val sections by vm.sections.collectAsState()
    val selected by vm.selectedSection.collectAsState()
    var showSectionPicker by remember { mutableStateOf(false) }

    LaunchedEffect(selected) { vm.loadResults() }

    TabletFrame {
        Column(modifier = Modifier.fillMaxSize()) {
            ScreenHeader(
                title    = "Results board",
                subtitle = "${results.size} time${if (results.size != 1) "s" else ""} recorded",
                trailing = {
                    IconButton(onClick = { vm.loadResults() }) {
                        Icon(Icons.Default.Refresh, contentDescription = "Refresh", tint = BrandBlue)
                    }
                }
            )
            Box(Modifier.padding(horizontal = 12.dp)) {
                SectionSelector(section = selected, onClick = { showSectionPicker = true })
            }
            Spacer(Modifier.height(10.dp))

            if (results.isEmpty()) {
                EmptyState(
                    icon    = Icons.AutoMirrored.Filled.List,
                    title   = "No results yet",
                    message = "Stage times will appear here as cars finish."
                )
            } else {
                RallyCard(
                    modifier = Modifier
                        .padding(horizontal = 12.dp)
                        .padding(bottom = 12.dp)
                        .fillMaxSize()
                ) {
                    // Column headers
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(AppBg)
                            .padding(horizontal = 14.dp, vertical = 8.dp)
                    ) {
                        Text("POS",    color = InkMuted, style = MaterialTheme.typography.labelSmall, modifier = Modifier.width(44.dp))
                        Text("CAR",    color = InkMuted, style = MaterialTheme.typography.labelSmall, modifier = Modifier.width(48.dp))
                        Text("DRIVER", color = InkMuted, style = MaterialTheme.typography.labelSmall, modifier = Modifier.weight(1f))
                        Text("TIME",   color = InkMuted, style = MaterialTheme.typography.labelSmall)
                    }
                    LazyColumn {
                        itemsIndexed(results) { idx, result ->
                            if (idx > 0) HorizontalDivider(color = CardBorder, thickness = 0.5.dp)
                            ResultRow(pos = idx + 1, result = result)
                        }
                    }
                }
            }
        }
    }

    if (showSectionPicker) {
        SectionPickerDialog(
            sections   = sections,
            selectedId = selected?.id,
            onSelect   = { vm.selectSection(it); showSectionPicker = false },
            onDismiss  = { showSectionPicker = false }
        )
    }
}

@Composable
fun ResultRow(pos: Int, result: StageResult) {
    val podium = when (pos) {
        1    -> Gold
        2    -> Silver
        3    -> Bronze
        else -> null
    }
    val isDnf = result.isDnf == 1
    val elapsed = when {
        isDnf -> "DNF"
        else  -> result.elapsedSeconds?.toDoubleOrNull()?.let { formatElapsed(it * 1000.0) }
            ?: result.elapsedMs?.let { formatElapsed(it) }
            ?: "—"
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.width(44.dp)) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(podium ?: AppBg),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text       = "$pos",
                    color      = if (podium != null) Color.White else InkMuted,
                    fontWeight = FontWeight.ExtraBold,
                    fontSize   = 13.sp
                )
            }
        }
        Text(
            text       = result.carNumber ?: "—",
            color      = BrandBlue,
            fontWeight = FontWeight.ExtraBold,
            fontSize   = 15.sp,
            modifier   = Modifier.width(48.dp)
        )
        Text(
            text     = result.driverName ?: "",
            color    = Ink,
            fontSize = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Text(
            text       = elapsed,
            color      = if (isDnf) BrandRed else Ink,
            fontWeight = FontWeight.Bold,
            fontSize   = 14.sp,
            fontFamily = FontFamily.Monospace
        )
    }
}

private fun formatElapsed(ms: Double): String {
    val totalSeconds = (ms / 1000).toLong()
    val minutes = totalSeconds / 60
    val seconds = totalSeconds % 60
    val millis  = ((ms % 1000) / 10).toInt()
    return "%d:%02d.%02d".format(minutes, seconds, millis)
}
