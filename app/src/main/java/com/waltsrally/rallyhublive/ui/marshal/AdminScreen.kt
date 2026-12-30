package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

@Composable
fun AdminScreen(vm: MarshalViewModel) {
    val cars     by vm.cars.collectAsState()
    val selected by vm.selectedSection.collectAsState()
    val sections by vm.sections.collectAsState()
    val loading  by vm.loading.collectAsState()
    var showSectionPicker by remember { mutableStateOf(false) }
    var editCar by remember { mutableStateOf<CarEntry?>(null) }

    // Confirmation messages (vm.toastMessage) are shown by MarshalRootScreen's snackbar.
    LaunchedEffect(selected) { vm.loadAllCars() }

    TabletFrame {
        LazyColumn(
            contentPadding      = PaddingValues(start = 12.dp, end = 12.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier            = Modifier.fillMaxSize()
        ) {
            item {
                val ctx = androidx.compose.ui.platform.LocalContext.current
                val version = remember {
                    runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "?"
                }
                ScreenHeader(title = "Admin", subtitle = "Set or override start times · app v$version")
            }
            item { PrinterCard() }
            item {
                SectionSelector(section = selected, onClick = { showSectionPicker = true })
                Spacer(Modifier.height(4.dp))
            }
            if (cars.isEmpty()) {
                item {
                    if (loading) {
                        Box(Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = BrandBlue)
                        }
                    } else {
                        EmptyState(
                            icon    = Icons.Default.Settings,
                            title   = "No cars loaded",
                            message = "Pick a section to manage its start times."
                        )
                    }
                }
            } else {
                item { SectionLabel("${cars.size} cars · tap to edit") }
                items(cars) { car ->
                    AdminCarRow(car = car, onEdit = { editCar = car })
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

    editCar?.let { car ->
        SetStartTimeDialog(
            car       = car,
            others    = cars,
            onSet     = { time -> vm.setAdminStartTime(car.carNumber, time); editCar = null },
            onDismiss = { editCar = null }
        )
    }
}

@Composable
fun AdminCarRow(car: CarEntry, onEdit: () -> Unit) {
    RallyCard(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onEdit)
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text       = car.carNumber,
                color      = BrandBlue,
                fontWeight = FontWeight.ExtraBold,
                fontSize   = 20.sp,
                modifier   = Modifier.width(52.dp)
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    car.driverName, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                if (car.carClass.isNotBlank()) Text(car.carClass, color = InkMuted, fontSize = 12.sp)
            }
            val start = clockPart(car.startTime)
            if (start != null) {
                StatusPill(start, Success, SuccessLight)
            } else {
                StatusPill("Not started", InkMuted, AppBg)
            }
            Spacer(Modifier.width(6.dp))
            Icon(Icons.Default.Edit, contentDescription = "Edit start time", tint = InkSubtle, modifier = Modifier.size(18.dp))
        }
    }
}

/**
 * Start time for one car, set with + and − buttons (no typing). Opens on the car's start
 * time, or else one minute after the latest start time on this stage, or the next free minute.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SetStartTimeDialog(car: CarEntry, others: List<CarEntry> = emptyList(), onSet: (String) -> Unit, onDismiss: () -> Unit) {
    fun parse(ts: String?) = clockPart(ts)?.let { runCatching { java.time.LocalTime.parse(it) }.getOrNull() }
    var time by remember {
        mutableStateOf(
            parse(car.startTime)
                ?: others.filter { it.carNumber != car.carNumber }.mapNotNull { parse(it.startTime) }.maxOrNull()
                    ?.truncatedTo(java.time.temporal.ChronoUnit.MINUTES)?.plusMinutes(1)
                ?: nextStartMinute()
        )
    }
    val hms = java.time.format.DateTimeFormatter.ofPattern("HH:mm:ss")

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor   = CardBg,
        title = { Text("Start time · Car #${car.carNumber}", fontWeight = FontWeight.Bold) },
        text  = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(car.driverName, color = InkMuted, fontSize = 14.sp)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(BrandBlueLight)
                        .padding(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    StepButton("−1 min") { time = time.minusMinutes(1) }
                    Text(
                        text       = time.format(hms),
                        color      = BrandBlue,
                        fontSize   = 28.sp,
                        fontWeight = FontWeight.ExtraBold,
                        fontFamily = FontFamily.Monospace,
                        textAlign  = androidx.compose.ui.text.style.TextAlign.Center,
                        modifier   = Modifier.weight(1f)
                    )
                    StepButton("+1 min") { time = time.plusMinutes(1) }
                }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    StepButton("−1 h")  { time = time.minusHours(1) }
                    StepButton("+1 h")  { time = time.plusHours(1) }
                    StepButton("−10 s") { time = time.minusSeconds(10) }
                    StepButton("+10 s") { time = time.plusSeconds(10) }
                    StepButton("Next minute") { time = nextStartMinute() }
                }
            }
        },
        confirmButton = {
            Button(
                onClick = { onSet(time.format(hms)) },
                colors  = ButtonDefaults.buttonColors(containerColor = BrandBlue)
            ) {
                Text("Save", fontWeight = FontWeight.Bold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("Cancel", color = InkMuted)
            }
        }
    )
}
