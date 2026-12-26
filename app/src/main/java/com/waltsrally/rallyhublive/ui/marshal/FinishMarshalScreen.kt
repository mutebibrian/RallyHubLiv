package com.waltsrally.rallyhublive.ui.marshal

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

@Composable
fun FinishMarshalScreen(vm: MarshalViewModel, marshalName: String = "") {
    val stationContext = LocalContext.current
    if (remember { PrintQueue.printStation(stationContext) }) { PrintStationScreen(vm, marshalName); return }
    val sections        by vm.sections.collectAsState()
    val selectedSection by vm.selectedSection.collectAsState()
    val startedCars     by vm.startedCars.collectAsState()
    val loading         by vm.loading.collectAsState()
    val pollCountdown   by vm.pollCountdown.collectAsState()
    val flashedCar      by vm.flashedCar.collectAsState()

    val allCars         by vm.cars.collectAsState()
    val results         by vm.results.collectAsState()

    val inTransitCars = startedCars.filter { !it.hasFinished }
    // Every car with a time on this stage: also ones finished without a recorded start, and ones
    // timed on another phone or the dashboard that only show up in the stage results.
    val finishedCars = remember(startedCars, allCars, results, selectedSection) {
        com.waltsrally.rallyhublive.viewmodel.finishedOnStage(selectedSection, startedCars + allCars, results)
    }
    var showFindCar by remember { mutableStateOf(false) }

    var showSectionPicker by remember { mutableStateOf(false) }
    var finishedExpanded  by remember { mutableStateOf(true) }
    var confirmDNF        by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current
    val scope   = rememberCoroutineScope()

    // Crews finished on this phone whose time card hasn't been printed yet (kept on the phone).
    val sid = selectedSection?.id ?: -1
    var queueVersion by remember { mutableIntStateOf(0) }
    val waiting = remember(sid, queueVersion) { PrintQueue.waiting(context, sid) }
    val printed = remember(sid, queueVersion) { PrintQueue.printed(context, sid) }
    val skipped = remember(sid, queueVersion) { PrintQueue.skipped(context, sid) }
    // Every car with a time whose card hasn't been printed on this terminal yet,
    // wherever it was timed (this terminal, another phone, the dashboard).
    val readyCars = finishedCars.filter { it.carNumber !in printed && it.carNumber !in skipped }

    fun finishedHere(car: String) { PrintQueue.finishedHere(context, sid, car); queueVersion++ }

    fun printCar(car: CarEntry) {
        PrintQueue.done(context, sid, car.carNumber); queueVersion++
        scope.launch {
            val results = vm.fetchSectionResults()
            ResultPrinter.printSlip(context, ResultPrinter.slipFor(car, selectedSection, results, marshalName))
        }
    }

    // Auto-print (Admin › Printer): print each crew's card as soon as their time is in.
    LaunchedEffect(readyCars.map { it.carNumber + it.elapsedSeconds + it.isDnf }) {
        if (!PrintQueue.autoPrint(context)) return@LaunchedEffect
        // Only crews finished on this terminal: never a burst of old cards when the app opens.
        readyCars.firstOrNull { it.carNumber in waiting && (it.isDnf || it.elapsedSeconds != null) }?.let { printCar(it) }
    }

    fun printAll() {
        scope.launch {
            val results = vm.fetchSectionResults()
            val slips = finishedCars.map { ResultPrinter.slipFor(it, selectedSection, results, marshalName) }
            ResultPrinter.printSectionSheet(context, selectedSection, slips, marshalName)
        }
    }

    val clock = rememberClock()

    // Start/stop polling when this screen is active
    LaunchedEffect(selectedSection) {
        if (selectedSection != null) {
            vm.loadAllCars()
            vm.loadResults()
            vm.startFinishPolling()
        }
    }
    DisposableEffect(Unit) {
        onDispose { vm.stopFinishPolling() }
    }

    TabletFrame {
        run {
            // One scrolling list, header included, so small screens get room for the cars.
            LazyColumn(
                contentPadding      = PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier            = Modifier.fillMaxSize()
            ) {
                item {
                    ClockPanel(
                        clock         = clock,
                        section       = selectedSection,
                        onPickSection = { showSectionPicker = true },
                        trailing      = { PollBadge(pollCountdown) }
                    )
                }
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        StatTile("In transit", "${inTransitCars.size}", Success, Modifier.weight(1f))
                        StatTile("Finished", "${finishedCars.size}", BrandBlue, Modifier.weight(1f))
                    }
                }
                item {
                    OutlinedButton(
                        onClick  = { showFindCar = true },
                        shape    = RoundedCornerShape(10.dp),
                        border   = BorderStroke(1.dp, BrandBlue),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(PrintIcon, contentDescription = null, tint = BrandBlue, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text("Print a car's time card by number", color = BrandBlue, fontWeight = FontWeight.Bold)
                    }
                }

                if (loading && startedCars.isEmpty()) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = BrandBlue)
                        }
                    }
                } else {
                    // ── READY TO PRINT (every crew finished here, until printed) ─
                    if (readyCars.isNotEmpty()) {
                        item { SectionLabel("Ready to print · ${readyCars.size}") }
                        items(readyCars, key = { "ready_${it.carNumber}" }) { car ->
                            ReadyToPrintCard(
                                car       = car,
                                onPrint   = { printCar(car) },
                                onDismiss = { PrintQueue.done(context, sid, car.carNumber, printed = false); queueVersion++ }
                            )
                        }
                    }

                    // ── IN TRANSIT ─────────────────────────────────────────────
                    if (inTransitCars.isEmpty()) {
                        item {
                            RallyCard(Modifier.fillMaxWidth()) {
                                EmptyState(
                                    icon    = Icons.Default.CheckCircle,
                                    title   = if (startedCars.isEmpty()) "No cars on stage yet" else "All cars finished",
                                    message = if (startedCars.isEmpty()) "Cars appear here as soon as the start marshal releases them."
                                              else "Every started car has a finish time or DNF."
                                )
                            }
                        }
                    } else {
                        item { SectionLabel("In transit") }
                        items(inTransitCars, key = { it.carNumber }) { car ->
                            InTransitCard(
                                car       = car,
                                isFlashed = flashedCar == car.carNumber,
                                onFinish  = { vm.recordFinishTime(car.carNumber); finishedHere(car.carNumber) },
                                onDNF     = { confirmDNF = car.carNumber }
                            )
                        }
                    }

                    // ── FINISHED ───────────────────────────────────────────────
                    if (finishedCars.isNotEmpty()) {
                        item {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(top = 6.dp)
                                    .clip(MaterialTheme.shapes.medium)
                                    .background(CardBg)
                                    .clickable { finishedExpanded = !finishedExpanded }
                                    .padding(horizontal = 16.dp, vertical = 14.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.CheckCircle, contentDescription = null, tint = BrandBlue, modifier = Modifier.size(20.dp))
                                Spacer(Modifier.width(10.dp))
                                Text(
                                    text       = "Finished · ${finishedCars.size} car${if (finishedCars.size != 1) "s" else ""}",
                                    color      = Ink,
                                    fontSize   = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier   = Modifier.weight(1f)
                                )
                                TextButton(
                                    onClick        = { printAll() },
                                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp)
                                ) {
                                    Icon(PrintIcon, contentDescription = null, tint = BrandBlue, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("Print all", color = BrandBlue, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                }
                                Icon(
                                    imageVector = if (finishedExpanded) Icons.Default.KeyboardArrowUp
                                                  else Icons.Default.KeyboardArrowDown,
                                    contentDescription = if (finishedExpanded) "Collapse" else "Expand",
                                    tint = InkMuted
                                )
                            }
                        }

                        if (finishedExpanded) {
                            items(finishedCars, key = { "fin_${it.carNumber}" }) { car ->
                                FinishedCarRow(car = car, printed = car.carNumber in printed, onPrint = { printCar(car) })
                            }
                        }
                    }
                }
            }
        }
    }

    if (showFindCar) {
        FindCarDialog(
            stage     = selectedSection?.sectionCode ?: "this stage",
            onDismiss = { showFindCar = false },
            lookup    = { number ->
                val n = number.trim().removePrefix("#").uppercase()
                val timed = finishedCars.firstOrNull { it.carNumber.uppercase() == n }
                when {
                    timed != null -> { printCar(timed); null }
                    allCars.any { it.carNumber.uppercase() == n } ->
                        "Car #$n has no finish time on ${selectedSection?.sectionCode ?: "this stage"} yet."
                    else -> "Car #$n isn't on ${selectedSection?.sectionCode ?: "this stage"}. Check the stage selected at the top."
                }
            }
        )
    }

    // ── Section picker dialog ─────────────────────────────────────────────────
    if (showSectionPicker) {
        SectionPickerDialog(
            sections   = sections,
            selectedId = selectedSection?.id,
            onSelect   = { vm.selectSection(it); showSectionPicker = false },
            onDismiss  = { showSectionPicker = false }
        )
    }

    // ── DNF confirmation dialog ───────────────────────────────────────────────
    confirmDNF?.let { carNum ->
        AlertDialog(
            onDismissRequest = { confirmDNF = null },
            containerColor   = CardBg,
            icon  = { Icon(Icons.Default.Warning, contentDescription = null, tint = BrandRed) },
            title = { Text("Mark car #$carNum as DNF?", fontWeight = FontWeight.Bold) },
            text  = {
                Text(
                    "This records the car as Did Not Finish for this stage.",
                    color = InkMuted
                )
            },
            confirmButton = {
                Button(
                    onClick = { vm.recordDNF(carNum); finishedHere(carNum); confirmDNF = null },
                    colors  = ButtonDefaults.buttonColors(containerColor = BrandRed)
                ) {
                    Text("Confirm DNF", color = Color.White, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDNF = null }) {
                    Text("Cancel", color = InkMuted)
                }
            }
        )
    }
}

@Composable
private fun PollBadge(seconds: Int) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(Color.White.copy(alpha = 0.16f))
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(Icons.Default.Refresh, contentDescription = "Auto refresh", tint = Color.White, modifier = Modifier.size(14.dp))
        Spacer(Modifier.width(4.dp))
        Text(
            text       = "${seconds}s",
            color      = Color.White,
            fontSize   = 13.sp,
            fontWeight = FontWeight.Bold,
            fontFamily = FontFamily.Monospace
        )
    }
}

// ── In Transit card ───────────────────────────────────────────────────────────

@Composable
fun InTransitCard(
    car:       CarEntry,
    isFlashed: Boolean = false,
    onFinish:  () -> Unit,
    onDNF:     () -> Unit
) {
    // Pulsing dot animation
    val infiniteTransition = rememberInfiniteTransition(label = "pulse")
    val pulseScale by infiniteTransition.animateFloat(
        initialValue = 0.8f,
        targetValue  = 1.25f,
        animationSpec = infiniteRepeatable(
            animation  = tween(800, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "dotScale"
    )

    RallyCard(
        modifier = Modifier.fillMaxWidth(),
        color    = if (isFlashed) SuccessLight else CardBg,
        border   = BorderStroke(1.dp, if (isFlashed) Success else CardBorder)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(IntrinsicSize.Min),
            verticalAlignment = Alignment.CenterVertically
        ) {
            // Green accent stripe
            Box(
                Modifier
                    .width(5.dp)
                    .fillMaxHeight()
                    .background(Success)
            )
            Row(
                modifier = Modifier
                    .weight(1f)
                    .padding(12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(10.dp)
                        .scale(pulseScale)
                        .clip(CircleShape)
                        .background(Success)
                )
                Spacer(Modifier.width(12.dp))

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text       = "#${car.carNumber}",
                        color      = Ink,
                        fontSize   = 20.sp,
                        fontWeight = FontWeight.ExtraBold
                    )
                    Text(
                        text     = car.driverName,
                        color    = InkMuted,
                        fontSize = 13.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text       = "Started ${clockPart(car.startTime) ?: "—"}",
                        color      = Success,
                        fontSize   = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFamily = FontFamily.Monospace
                    )
                }

                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Button(
                        onClick        = onFinish,
                        colors         = ButtonDefaults.buttonColors(containerColor = Success),
                        contentPadding = PaddingValues(horizontal = 18.dp, vertical = 10.dp),
                        shape          = RoundedCornerShape(10.dp),
                        modifier       = Modifier.widthIn(min = 104.dp)
                    ) {
                        Text("FINISH", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    }
                    OutlinedButton(
                        onClick        = onDNF,
                        border         = BorderStroke(1.dp, BrandRed.copy(alpha = 0.6f)),
                        contentPadding = PaddingValues(horizontal = 18.dp, vertical = 4.dp),
                        shape          = RoundedCornerShape(10.dp),
                        modifier       = Modifier
                            .widthIn(min = 104.dp)
                            .height(34.dp)
                    ) {
                        Text("DNF", color = BrandRed, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    }
                }
            }
        }
    }
}

// ── Ready-to-print card ───────────────────────────────────────────────────────

@Composable
private fun ReadyToPrintCard(car: CarEntry, onPrint: () -> Unit, onDismiss: () -> Unit) {
    RallyCard(
        modifier = Modifier.fillMaxWidth(),
        color    = BrandBlueLight,
        border   = BorderStroke(2.dp, BrandBlue)
    ) {
        Column(Modifier.padding(start = 14.dp, end = 4.dp, top = 10.dp, bottom = 12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("#${car.carNumber}", color = BrandBlue, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(car.driverName.ifBlank { "Car #${car.carNumber}" }, color = Ink, fontSize = 15.sp,
                         fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        text = if (car.isDnf) "DNF"
                               else car.elapsedSeconds?.toDoubleOrNull()?.let { ResultPrinter.formatElapsed(it) } ?: "Time recorded",
                        color = if (car.isDnf) BrandRed else Ink,
                        fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace
                    )
                }
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Default.Close, contentDescription = "Don't print", tint = InkMuted)
                }
            }
            Button(
                onClick  = onPrint,
                colors   = ButtonDefaults.buttonColors(containerColor = BrandBlue),
                shape    = RoundedCornerShape(10.dp),
                modifier = Modifier.fillMaxWidth().padding(end = 10.dp, top = 6.dp).height(52.dp)
            ) {
                Icon(PrintIcon, contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
                Spacer(Modifier.width(8.dp))
                Text("PRINT TIME CARD", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
            }
        }
    }
}

// ── Finished car row ──────────────────────────────────────────────────────────

@Composable
fun FinishedCarRow(car: CarEntry, printed: Boolean = false, onPrint: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.small)
            .background(CardBg)
            .padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text       = "#${car.carNumber}",
            color      = BrandBlue,
            fontSize   = 15.sp,
            fontWeight = FontWeight.ExtraBold,
            modifier   = Modifier.width(52.dp)
        )
        Text(
            text     = car.driverName,
            color    = Ink,
            fontSize = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        if (car.isDnf) {
            StatusPill("DNF", BrandRed, BrandRedLight)
        } else {
            val t = car.elapsedSeconds?.toDoubleOrNull()
            if (t != null) {
                Text(
                    text       = ResultPrinter.formatElapsed(t),
                    color      = Ink,
                    fontSize   = 13.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace
                )
            } else {
                StatusPill("Timed", BrandBlue, BrandBlueLight)
            }
        }
        IconButton(onClick = onPrint) {
            Icon(
                if (printed) Icons.Default.CheckCircle else PrintIcon,
                contentDescription = (if (printed) "Printed. Reprint" else "Print") + " time card for car ${car.carNumber}",
                tint = if (printed) Success else BrandBlue
            )
        }
    }
}

/** Type a car number; prints its time card, or says why it can't. */
@Composable
internal fun FindCarDialog(stage: String, onDismiss: () -> Unit, lookup: (String) -> String?) {
    var number by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<String?>(null) }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor   = CardBg,
        tonalElevation   = 0.dp,
        title = { Text("Print time card · $stage", fontWeight = FontWeight.ExtraBold) },
        text = {
            Column {
                OutlinedTextField(
                    value = number,
                    onValueChange = { number = it.take(6); message = null },
                    label = { Text("Car number") },
                    singleLine = true,
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                        keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                    textStyle = LocalTextStyle.current.copy(fontSize = 24.sp, fontWeight = FontWeight.Bold),
                    modifier = Modifier.fillMaxWidth()
                )
                message?.let { Text(it, color = BrandRed, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp)) }
            }
        },
        confirmButton = {
            Button(
                onClick = { val m = lookup(number); if (m == null) onDismiss() else message = m },
                enabled = number.isNotBlank(),
                colors  = ButtonDefaults.buttonColors(containerColor = BrandBlue)
            ) { Text("PRINT", fontWeight = FontWeight.ExtraBold) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel", color = InkMuted) } }
    )
}

/** One finished crew: tap anywhere on the card to print its time card. */
@Composable
internal fun StationCard(car: CarEntry, onPrint: () -> Unit, onSkip: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(BrandBlueLight)
            .border(2.dp, BrandBlue, RoundedCornerShape(14.dp))
            .clickable { onPrint() }
            .padding(start = 12.dp, top = 10.dp, bottom = 10.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("#${car.carNumber}", color = BrandBlue, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold,
             modifier = Modifier.widthIn(min = 56.dp))
        Column(Modifier.weight(1f)) {
            Text(car.driverName.ifBlank { "Car #${car.carNumber}" }, color = Ink, fontSize = 14.sp,
                 fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                text = if (car.isDnf) "DNF"
                       else car.elapsedSeconds?.toDoubleOrNull()?.let { ResultPrinter.formatElapsed(it) } ?: "Time recorded",
                color = if (car.isDnf) BrandRed else Ink,
                fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace
            )
        }
        Box(
            modifier = Modifier.size(48.dp).clip(CircleShape).background(BrandBlue),
            contentAlignment = Alignment.Center
        ) { Icon(PrintIcon, contentDescription = "Print", tint = Color.White, modifier = Modifier.size(24.dp)) }
        IconButton(onClick = onSkip) {
            Icon(Icons.Default.Close, contentDescription = "Don't print", tint = InkMuted)
        }
    }
}
