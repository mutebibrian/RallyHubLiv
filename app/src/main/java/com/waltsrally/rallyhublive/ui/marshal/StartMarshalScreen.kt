package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel
import java.time.LocalTime

@Composable
fun StartMarshalScreen(vm: MarshalViewModel) {
    val sections        by vm.sections.collectAsState()
    val selectedSection by vm.selectedSection.collectAsState()
    val cars            by vm.cars.collectAsState()
    val loading         by vm.loading.collectAsState()
    val flashedCar      by vm.flashedCar.collectAsState()

    var showSectionPicker by remember { mutableStateOf(false) }
    var alreadyStartedCar by remember { mutableStateOf<CarEntry?>(null) }
    var focusCar          by remember { mutableStateOf<CarEntry?>(null) }

    val clock = rememberClock()
    val startedCount = cars.count { it.startTime != null }

    LaunchedEffect(selectedSection) {
        if (selectedSection != null) vm.loadAllCars()
    }

    TabletFrame {
        Column(modifier = Modifier.fillMaxSize()) {
            // ── Header ─────────────────────────────────────────────────────────
            ClockPanel(
                clock         = clock,
                section       = selectedSection,
                onPickSection = { showSectionPicker = true },
                modifier      = Modifier.padding(start = 12.dp, end = 12.dp, top = 12.dp),
                trailing      = {
                    if (cars.isNotEmpty()) {
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                "$startedCount / ${cars.size}",
                                color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold
                            )
                            Text("STARTED", color = Color.White.copy(alpha = 0.65f), style = MaterialTheme.typography.labelSmall)
                        }
                    }
                }
            )

            SectionLabel(
                "Tap a car to open the start screen",
                modifier = Modifier.padding(start = 12.dp, top = 12.dp)
            )

            // ── Car grid ───────────────────────────────────────────────────────
            when {
                loading && cars.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = BrandBlue)
                }
                cars.isEmpty() -> EmptyState(
                    icon    = Icons.Default.PlayArrow,
                    title   = if (selectedSection == null) "No section selected" else "No cars loaded",
                    message = if (selectedSection == null) "Choose a section above to see the start list."
                              else "Pull the latest entry list from the server.",
                    action  = if (selectedSection != null) {
                        { OutlinedButton(onClick = { vm.loadAllCars() }) { Text("Reload cars", color = BrandBlue) } }
                    } else null
                )
                else -> LazyVerticalGrid(
                    columns               = GridCells.Adaptive(minSize = 100.dp),
                    contentPadding        = PaddingValues(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalArrangement   = Arrangement.spacedBy(10.dp),
                    modifier              = Modifier.fillMaxSize()
                ) {
                    items(cars, key = { it.carNumber }) { car ->
                        StartCarCell(
                            car       = car,
                            isFlashed = flashedCar == car.carNumber,
                            onTap     = {
                                if (car.startTime != null) alreadyStartedCar = car
                                else focusCar = car          // open focus overlay
                            }
                        )
                    }
                }
            }
        }
    }

    // ── Full-screen focus overlay ─────────────────────────────────────────────
    focusCar?.let { car ->
        StartFocusOverlay(
            car       = car,
            vm        = vm,
            onDismiss = { focusCar = null }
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

    // ── Already-started notice ────────────────────────────────────────────────
    alreadyStartedCar?.let { car ->
        AlertDialog(
            onDismissRequest = { alreadyStartedCar = null },
            containerColor   = CardBg,
            icon  = { Icon(Icons.Default.Check, contentDescription = null, tint = Success) },
            title = { Text("Car #${car.carNumber} already started", fontWeight = FontWeight.Bold) },
            text  = {
                Text(
                    "${car.driverName.ifBlank { "This car" }} started at ${clockPart(car.startTime) ?: "—"}. " +
                    "Use the Admin tab to correct a start time.",
                    color = InkMuted
                )
            },
            confirmButton = {
                TextButton(onClick = { alreadyStartedCar = null }) {
                    Text("OK", color = BrandBlue, fontWeight = FontWeight.Bold)
                }
            }
        )
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen start focus overlay
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun StartFocusOverlay(
    car:       CarEntry,
    vm:        MarshalViewModel,
    onDismiss: () -> Unit
) {
    // Live clock at 10 ms resolution
    var now by remember { mutableStateOf(LocalTime.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            now = LocalTime.now()
            kotlinx.coroutines.delay(10)
        }
    }
    val clockMain = remember(now) { "%02d:%02d:%02d".format(now.hour, now.minute, now.second) }
    val clockFraction = remember(now) { ".%06d".format(now.nano / 1_000) }

    var tapped by remember { mutableStateOf(false) }
    val isBusy by vm.loading.collectAsState()

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnBackPress      = true,
            dismissOnClickOutside   = false
        )
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(listOf(BrandBlueDark, Night)))
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .systemBarsPadding(),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                // ── Top bar ──────────────────────────────────────────────────
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 8.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = "Back",
                            tint = Color.White
                        )
                    }
                    Spacer(Modifier.weight(1f))
                    Text(
                        text          = "START LINE",
                        color         = Color.White.copy(alpha = 0.55f),
                        fontSize      = 12.sp,
                        fontWeight    = FontWeight.Bold,
                        letterSpacing = 3.sp
                    )
                    Spacer(Modifier.weight(1f))
                    Spacer(Modifier.width(48.dp))   // balance the icon button
                }

                Spacer(Modifier.weight(1f))

                // ── Live clock ───────────────────────────────────────────────
                Text(
                    text          = "LIVE CLOCK",
                    color         = Color.White.copy(alpha = 0.55f),
                    fontSize      = 11.sp,
                    fontWeight    = FontWeight.Bold,
                    letterSpacing = 3.sp
                )
                Spacer(Modifier.height(4.dp))
                // HH:MM:SS as large as the screen width allows, fraction underneath
                AutoSizeText(
                    text     = clockMain,
                    maxSize  = 110.sp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp)
                )
                Text(
                    text       = clockFraction,
                    color      = Color.White.copy(alpha = 0.8f),
                    fontSize   = 34.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace,
                    maxLines   = 1
                )

                Spacer(Modifier.height(28.dp))

                // ── Car badge ────────────────────────────────────────────────
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(BrandRed)
                        .padding(horizontal = 22.dp, vertical = 8.dp)
                ) {
                    Text(
                        text       = "CAR #${car.carNumber}",
                        color      = Color.White,
                        fontSize   = 20.sp,
                        fontWeight = FontWeight.ExtraBold,
                        fontFamily = FontFamily.Monospace
                    )
                }

                Spacer(Modifier.height(16.dp))

                // ── Driver name ──────────────────────────────────────────────
                Text(
                    text       = car.driverName.ifBlank { "Car ${car.carNumber}" },
                    color      = Color.White,
                    fontSize   = 38.sp,
                    lineHeight = 42.sp,
                    fontWeight = FontWeight.ExtraBold,
                    textAlign  = TextAlign.Center,
                    maxLines   = 2,
                    modifier   = Modifier.padding(horizontal = 24.dp)
                )

                // ── Co-driver ────────────────────────────────────────────────
                if (car.coDriverName.isNotBlank()) {
                    Spacer(Modifier.height(8.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text          = "CO-DRIVER",
                            color         = Color.White.copy(alpha = 0.45f),
                            fontSize      = 11.sp,
                            fontWeight    = FontWeight.Bold,
                            letterSpacing = 2.sp
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text       = car.coDriverName,
                            color      = Color.White.copy(alpha = 0.85f),
                            fontSize   = 20.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }

                // ── Car class ────────────────────────────────────────────────
                if (car.carClass.isNotBlank()) {
                    Spacer(Modifier.height(10.dp))
                    Box(
                        Modifier
                            .clip(RoundedCornerShape(50))
                            .border(1.dp, Color.White.copy(alpha = 0.3f), RoundedCornerShape(50))
                            .padding(horizontal = 12.dp, vertical = 4.dp)
                    ) {
                        Text(car.carClass, color = Color.White.copy(alpha = 0.8f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                }

                Spacer(Modifier.weight(1f))

                // ── START button ─────────────────────────────────────────────
                Button(
                    onClick = {
                        if (!tapped) {
                            tapped = true
                            vm.recordActualStart(car.carNumber)
                            onDismiss()
                        }
                    },
                    enabled  = !isBusy && !tapped,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 24.dp)
                        .height(96.dp),
                    shape  = RoundedCornerShape(22.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor         = Success,
                        disabledContainerColor = Success.copy(alpha = 0.4f),
                        disabledContentColor   = Color.White
                    ),
                    elevation = ButtonDefaults.buttonElevation(defaultElevation = 8.dp)
                ) {
                    Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(40.dp), tint = Color.White)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text          = "START",
                        fontSize      = 36.sp,
                        fontWeight    = FontWeight.ExtraBold,
                        letterSpacing = 2.sp,
                        color         = Color.White
                    )
                }

                Spacer(Modifier.height(14.dp))

                Text(
                    text      = "Tap START the instant the car's front wheel crosses the ramp line",
                    color     = Color.White.copy(alpha = 0.5f),
                    fontSize  = 12.sp,
                    textAlign = TextAlign.Center,
                    modifier  = Modifier.padding(horizontal = 32.dp)
                )

                Spacer(Modifier.height(28.dp))
            }
        }
    }
}

/**
 * Single-line monospace text that starts at [maxSize] and shrinks until it fits
 * the available width, so the clock fills the screen on any phone or font.
 */
@Composable
private fun AutoSizeText(text: String, maxSize: TextUnit, modifier: Modifier = Modifier) {
    var size by remember(maxSize) { mutableStateOf(maxSize) }
    var ready by remember(maxSize) { mutableStateOf(false) }
    Text(
        text       = text,
        color      = Color.White,
        fontSize   = size,
        fontWeight = FontWeight.Bold,
        fontFamily = FontFamily.Monospace,
        textAlign  = TextAlign.Center,
        maxLines   = 1,
        softWrap   = false,
        modifier   = modifier.drawWithContent { if (ready) drawContent() },
        onTextLayout = { result ->
            if (result.didOverflowWidth && size.value > 12f) size *= 0.92f else ready = true
        }
    )
}

// ─────────────────────────────────────────────────────────────────────────────
// Car cell (grid tile)
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun StartCarCell(
    car:       CarEntry,
    isFlashed: Boolean,
    onTap:     () -> Unit
) {
    val hasStarted = car.startTime != null
    val bgColor by animateColorAsState(
        targetValue = when {
            isFlashed  -> Success
            hasStarted -> SuccessLight
            else       -> CardBg
        },
        animationSpec = tween(300),
        label = "cellBg"
    )
    val borderColor = when {
        isFlashed  -> Success
        hasStarted -> Success.copy(alpha = 0.35f)
        else       -> CardBorder
    }
    val numberColor = when {
        isFlashed  -> Color.White
        hasStarted -> Success
        else       -> Ink
    }

    Box(
        modifier = Modifier
            .aspectRatio(1f)
            .clip(MaterialTheme.shapes.medium)
            .background(bgColor)
            .border(1.dp, borderColor, MaterialTheme.shapes.medium)
            .clickable(onClick = onTap)
            .padding(6.dp),
        contentAlignment = Alignment.Center
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text       = car.carNumber,
                color      = numberColor,
                fontSize   = 26.sp,
                fontWeight = FontWeight.ExtraBold
            )
            Text(
                text      = car.driverName.split(" ").lastOrNull().orEmpty(),
                color     = if (isFlashed) Color.White else InkMuted,
                fontSize  = 11.sp,
                maxLines  = 1,
                overflow  = TextOverflow.Ellipsis,
                textAlign = TextAlign.Center
            )
            Spacer(Modifier.height(4.dp))
            if (hasStarted) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Check, contentDescription = "Started", tint = if (isFlashed) Color.White else Success, modifier = Modifier.size(12.dp))
                    Spacer(Modifier.width(2.dp))
                    Text(
                        text       = clockPart(car.startTime) ?: "",
                        color      = if (isFlashed) Color.White else Success,
                        fontSize   = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFamily = FontFamily.Monospace
                    )
                }
            } else {
                Text(
                    text       = "READY",
                    color      = BrandBlue,
                    fontSize   = 10.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = 1.sp
                )
            }
        }
    }
}
