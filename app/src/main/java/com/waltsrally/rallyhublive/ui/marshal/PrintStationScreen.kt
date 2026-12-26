package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.print.PrintIcon
import com.waltsrally.rallyhublive.ui.print.PrintQueue
import com.waltsrally.rallyhublive.ui.print.ResultPrinter
import kotlinx.coroutines.launch
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

import androidx.compose.animation.core.*
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight


import com.waltsrally.rallyhublive.data.models.RhlSection

/**
 * POS print station: crews finished on EVERY stage, grouped by stage, ready to print.
 * No stage to pick, so a crew finished on SS1b shows up even while SS1a is being printed.
 */
@Composable
fun PrintStationScreen(vm: MarshalViewModel, marshalName: String) {
    val cards   by vm.stationCards.collectAsState()
    val loading by vm.stationLoading.collectAsState()
    val poll    by vm.pollCountdown.collectAsState()
    val context = LocalContext.current
    val scope   = rememberCoroutineScope()
    val clock   = rememberClock()
    var queueVersion by remember { mutableIntStateOf(0) }
    var showPrinted  by remember { mutableStateOf(false) }
    var showFind     by remember { mutableStateOf(false) }

    DisposableEffect(Unit) {
        vm.startStationPolling()
        onDispose { vm.stopStationPolling() }
    }

    fun done(c: MarshalViewModel.StationCard) =
        c.car.carNumber in PrintQueue.printed(context, c.section.id) ||
        c.car.carNumber in PrintQueue.skipped(context, c.section.id)
    val (toPrint, printedCards) = remember(cards, queueVersion) { cards.partition { !done(it) } }

    fun print(c: MarshalViewModel.StationCard) {
        PrintQueue.done(context, c.section.id, c.car.carNumber); queueVersion++
        scope.launch {
            val res = vm.stationResults(c)
            ResultPrinter.printSlip(context, ResultPrinter.slipFor(c.car, c.section, res, marshalName))
        }
    }
    fun printSheet(sec: RhlSection) {
        scope.launch {
            val stageCards = cards.filter { it.section.id == sec.id }
            val res = stageCards.firstOrNull()?.let { vm.stationResults(it) }.orEmpty()
            val slips = stageCards.map { ResultPrinter.slipFor(it.car, sec, res, marshalName) }
            ResultPrinter.printSectionSheet(context, sec, slips, marshalName)
        }
    }

    TabletFrame {
        LazyColumn(
            contentPadding      = PaddingValues(10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier            = Modifier.fillMaxSize()
        ) {
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(BrandBlue)
                        .clickable { vm.refreshStationNow() }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Finished crews · all stages", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.ExtraBold)
                        Text("$clock  ·  refresh ${poll}s", color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp,
                             fontFamily = FontFamily.Monospace)
                    }
                    Icon(Icons.Default.Refresh, contentDescription = "Refresh now", tint = Color.White)
                }
            }

            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("To print · ${toPrint.size}", color = Ink, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold,
                         modifier = Modifier.weight(1f))
                    IconButton(onClick = { showFind = true }) {
                        Icon(Icons.Default.Search, contentDescription = "Print by car number", tint = BrandBlue)
                    }
                }
            }

            if (loading && cards.isEmpty()) {
                item {
                    Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = BrandBlue)
                    }
                }
            } else if (toPrint.isEmpty()) {
                item {
                    RallyCard(Modifier.fillMaxWidth()) {
                        EmptyState(
                            icon    = Icons.Default.CheckCircle,
                            title   = "Nothing to print",
                            message = "Crews appear here as soon as they finish any stage."
                        )
                    }
                }
            } else {
                toPrint.groupBy { it.section.id }.forEach { (_, group) ->
                    val sec = group.first().section
                    item(key = "h_${sec.id}") { StageHeader(sec, group.size) }
                    items(group, key = { "p_${sec.id}_${it.car.carNumber}" }) { c ->
                        StationCard(c.car, onPrint = { print(c) },
                            onSkip = { PrintQueue.done(context, c.section.id, c.car.carNumber, printed = false); queueVersion++ })
                    }
                }
            }

            if (printedCards.isNotEmpty()) {
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 4.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(CardBg)
                            .clickable { showPrinted = !showPrinted }
                            .padding(horizontal = 12.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Success, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text("Printed · ${printedCards.size}", color = Ink, fontWeight = FontWeight.Bold,
                             fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Icon(if (showPrinted) Icons.Default.KeyboardArrowUp else Icons.Default.KeyboardArrowDown,
                             contentDescription = null, tint = InkMuted)
                    }
                }
                if (showPrinted) {
                    printedCards.groupBy { it.section.id }.forEach { (_, group) ->
                        val sec = group.first().section
                        item(key = "dh_${sec.id}") { StageHeader(sec, group.size) }
                        items(group, key = { "d_${sec.id}_${it.car.carNumber}" }) { c ->
                            FinishedCarRow(car = c.car, printed = true, onPrint = { print(c) })
                        }
                    }
                }
            }

            val stages = cards.map { it.section }.distinctBy { it.id }
            items(stages, key = { "s_${it.id}" }) { sec ->
                TextButton(onClick = { printSheet(sec) }, modifier = Modifier.fillMaxWidth()) {
                    Icon(PrintIcon, contentDescription = null, tint = BrandBlue, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Print ${sec.sectionCode} results sheet", color = BrandBlue, fontWeight = FontWeight.Bold)
                }
            }
        }
    }

    if (showFind) {
        FindCarDialog(
            stage     = "all stages",
            onDismiss = { showFind = false },
            lookup    = { number ->
                val n = number.trim().removePrefix("#").uppercase()
                // A car on several stages: its latest stage first (the one it most likely just finished).
                val match = cards.lastOrNull { it.car.carNumber.uppercase() == n }
                if (match != null) { print(match); null }
                else "Car #$n has no time on any stage yet."
            }
        )
    }
}

@Composable
private fun StageHeader(sec: RhlSection, count: Int) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(sec.sectionCode, color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp,
             modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(BrandBlue)
                 .padding(horizontal = 8.dp, vertical = 3.dp))
        Spacer(Modifier.width(8.dp))
        Text(sec.sectionName, color = InkMuted, fontSize = 13.sp, fontWeight = FontWeight.Bold,
             maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Text("$count", color = InkMuted, fontSize = 13.sp)
    }
}
