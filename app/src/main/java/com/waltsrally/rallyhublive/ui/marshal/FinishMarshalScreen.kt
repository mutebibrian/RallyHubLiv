package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.animation.core.*
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

@Composable
fun FinishMarshalScreen(vm: MarshalViewModel) {
    val sections        by vm.sections.collectAsState()
    val selectedSection by vm.selectedSection.collectAsState()
    val startedCars     by vm.startedCars.collectAsState()
    val loading         by vm.loading.collectAsState()
    val pollCountdown   by vm.pollCountdown.collectAsState()
    val flashedCar      by vm.flashedCar.collectAsState()

    val inTransitCars = startedCars.filter { !it.hasFinished }
    val finishedCars  = startedCars.filter { it.hasFinished }

    var showSectionPicker by remember { mutableStateOf(false) }
    var finishedExpanded  by remember { mutableStateOf(false) }
    var confirmDNF        by remember { mutableStateOf<String?>(null) }

    val clock = rememberClock()

    // Start/stop polling when this screen is active
    LaunchedEffect(selectedSection) {
        if (selectedSection != null) {
            vm.loadAllCars()
            vm.startFinishPolling()
        }
    }
    DisposableEffect(Unit) {
        onDispose { vm.stopFinishPolling() }
    }

    TabletFrame {
        Column(modifier = Modifier.fillMaxSize()) {
            // ── Header ─────────────────────────────────────────────────────────
            ClockPanel(
                clock         = clock,
                section       = selectedSection,
                onPickSection = { showSectionPicker = true },
                modifier      = Modifier.padding(start = 12.dp, end = 12.dp, top = 12.dp),
                trailing      = { PollBadge(pollCountdown) }
            )

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 12.dp, end = 12.dp, top = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                StatTile("In transit", "${inTransitCars.size}", Success, Modifier.weight(1f))
                StatTile("Finished", "${finishedCars.size}", BrandBlue, Modifier.weight(1f))
            }

            // ── Body ───────────────────────────────────────────────────────────
            if (loading && startedCars.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = BrandBlue)
                }
            } else {
                LazyColumn(
                    contentPadding      = PaddingValues(12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    modifier            = Modifier.fillMaxSize()
                ) {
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
                                onFinish  = { vm.recordFinishTime(car.carNumber) },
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
                                FinishedCarRow(car = car)
                            }
                        }
                    }
                }
            }
        }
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
                    onClick = { vm.recordDNF(carNum); confirmDNF = null },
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

// ── Finished car row ──────────────────────────────────────────────────────────

@Composable
fun FinishedCarRow(car: CarEntry) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.small)
            .background(CardBg)
            .padding(horizontal = 16.dp, vertical = 12.dp),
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
        StatusPill("Timed", BrandBlue, BrandBlueLight)
    }
}
