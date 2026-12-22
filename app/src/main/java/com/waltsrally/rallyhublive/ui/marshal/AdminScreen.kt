package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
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
                items(cars, key = { it.carNumber }) { car ->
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

@Composable
fun SetStartTimeDialog(car: CarEntry, onSet: (String) -> Unit, onDismiss: () -> Unit) {
    var timeText by remember { mutableStateOf(clockPart(car.startTime) ?: "") }
    val valid = Regex("""^\d{1,2}:\d{2}(:\d{2}(\.\d+)?)?$""").matches(timeText.trim())

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor   = CardBg,
        title = { Text("Start time · Car #${car.carNumber}", fontWeight = FontWeight.Bold) },
        text  = {
            Column {
                Text(car.driverName, color = InkMuted, fontSize = 14.sp)
                Spacer(Modifier.height(16.dp))
                OutlinedTextField(
                    value         = timeText,
                    onValueChange = { timeText = it },
                    label         = { Text("Start time (HH:MM:SS)") },
                    placeholder   = { Text("08:30:00") },
                    singleLine    = true,
                    isError       = timeText.isNotBlank() && !valid,
                    supportingText = {
                        if (timeText.isNotBlank() && !valid) Text("Use 24-hour time, e.g. 08:30:00")
                    },
                    textStyle     = LocalTextStyle.current.copy(fontFamily = FontFamily.Monospace, fontSize = 18.sp),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor   = BrandBlue,
                        unfocusedBorderColor = CardBorder,
                        focusedLabelColor    = BrandBlue,
                        cursorColor          = BrandBlue
                    ),
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            Button(
                onClick = { onSet(timeText.trim()) },
                enabled = valid,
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
