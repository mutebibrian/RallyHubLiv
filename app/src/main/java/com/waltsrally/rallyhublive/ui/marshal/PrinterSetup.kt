package com.waltsrally.rallyhublive.ui.marshal

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.waltsrally.rallyhublive.ui.components.RallyCard
import com.waltsrally.rallyhublive.ui.print.PrintIcon
import com.waltsrally.rallyhublive.ui.print.PrintQueue
import com.waltsrally.rallyhublive.ui.print.ReceiptLayouts
import com.waltsrally.rallyhublive.ui.print.ThermalPrinter
import com.waltsrally.rallyhublive.ui.print.ThermalPrinter.Mode
import com.waltsrally.rallyhublive.ui.theme.*
import kotlinx.coroutines.launch

/** Admin card showing the current printer, opening the setup dialog. */
@Composable
fun PrinterCard() {
    val context = LocalContext.current
    var settings by remember { mutableStateOf(ThermalPrinter.settings(context)) }
    var open by remember { mutableStateOf(false) }
    RallyCard(Modifier.fillMaxWidth().clickable { open = true }) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(PrintIcon, null, tint = BrandBlue, modifier = Modifier.size(28.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text("Printer", fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
                Text(settings.label + if (settings.mode != Mode.SYSTEM) " · ${if (settings.paper58) "58" else "80"} mm" else "",
                     color = InkMuted, fontSize = 13.sp)
            }
            Text("SET UP", color = BrandBlue, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
        }
    }
    if (open) PrinterSetupDialog(onClose = { open = false; settings = ThermalPrinter.settings(context) })
}

@Composable
fun PrinterSetupDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var s by remember { mutableStateOf(ThermalPrinter.settings(context)) }
    var status by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val ports = remember { ThermalPrinter.serialPorts() }
    var paired by remember { mutableStateOf(ThermalPrinter.pairedBluetooth()) }
    var autoPrint by remember { mutableStateOf(PrintQueue.autoPrint(context)) }
    var station by remember { mutableStateOf(PrintQueue.printStation(context)) }

    val btPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        paired = ThermalPrinter.pairedBluetooth()
    }
    LaunchedEffect(s.mode) {
        if (s.mode == Mode.BLUETOOTH && Build.VERSION.SDK_INT >= 31 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) btPermission.launch(Manifest.permission.BLUETOOTH_CONNECT)
    }

    fun testPrint() {
        busy = true; status = "Printing test page…"
        scope.launch {
            status = runCatching {
                ThermalPrinter.send(context, s, ReceiptLayouts.test(context, s.label, s.cols, s.dots))
            }.fold(
                { "Sent. Did paper come out? If yes, tap SAVE. If not, try another port or speed." },
                { "Failed: ${it.message ?: it.javaClass.simpleName}" }
            )
            busy = false
        }
    }

    AlertDialog(
        onDismissRequest = onClose,
        containerColor   = CardBg,
        tonalElevation   = 0.dp,
        title = { Text("Printer setup", fontWeight = FontWeight.ExtraBold) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Where should time cards print?", color = InkMuted, fontSize = 13.sp)
                Choice("Built-in POS printer (serial port)", s.mode == Mode.SERIAL) { s = s.copy(mode = Mode.SERIAL) }
                Choice("Bluetooth receipt printer", s.mode == Mode.BLUETOOTH) {
                    s = s.copy(mode = Mode.BLUETOOTH); paired = ThermalPrinter.pairedBluetooth()
                }
                Choice("Android print dialog (Wi-Fi printer, PDF)", s.mode == Mode.SYSTEM) { s = s.copy(mode = Mode.SYSTEM) }

                if (s.mode != Mode.SYSTEM) {
                    Text("Paper width", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Pill("58 mm", s.paper58) { s = s.copy(paper58 = true) }
                        Pill("80 mm", !s.paper58) { s = s.copy(paper58 = false) }
                    }
                }

                if (s.mode == Mode.SERIAL) {
                    Text("Port", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    if (ports.isEmpty()) Text("No serial ports found on this device.", color = BrandRed, fontSize = 13.sp)
                    ports.chunked(3).forEach { rowPorts ->
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            rowPorts.forEach { p ->
                                val usable = ThermalPrinter.canOpen(p)
                                Pill(p.removePrefix("/dev/") + if (usable) "" else " 🔒", s.serialPath == p) {
                                    s = s.copy(serialPath = p)
                                }
                            }
                        }
                    }
                    Text("Speed (baud)", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        listOf(115200, 9600, 19200, 38400, 57600).forEach { b ->
                            Pill(if (b == 9600) "9600" else "${b / 1000}k", s.baud == b) { s = s.copy(baud = b) }
                        }
                    }
                    OutlinedButton(
                        onClick = {
                            busy = true
                            scope.launch {
                                val tried = ThermalPrinter.scanSerial(context) { status = it }
                                status = "Tried:\n" + tried.joinToString("\n") +
                                    "\n\nIf a test line printed, select that port and speed, then SAVE. " +
                                    "If all are LOCKED or nothing printed, tap Device check and send me a photo."
                                busy = false
                            }
                        },
                        enabled = !busy,
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("Find printer (try every port)", color = BrandBlue, fontWeight = FontWeight.Bold) }
                    OutlinedButton(
                        onClick = {
                            status = "Checking…"
                            scope.launch {
                                status = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                    ThermalPrinter.deviceReport(context)
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("Device check", color = BrandBlue, fontWeight = FontWeight.Bold) }
                    OutlinedButton(
                        onClick = {
                            status = runCatching { ThermalPrinter.shareMakerApp(context) }
                                .getOrElse { "Couldn't share: ${it.message}" }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("Send printer demo app to developer", color = BrandBlue, fontWeight = FontWeight.Bold) }
                    Text("AP02 terminals: try ttyMT1 at 115k first, then the other ports and 9600. " +
                         "🔒 = the app isn't allowed to open that port.", color = InkMuted, fontSize = 12.sp)
                }

                if (s.mode == Mode.BLUETOOTH) {
                    Text("Paired printers", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    if (paired.isEmpty()) Text("Nothing paired. Pair the printer in Android Settings › Bluetooth first.",
                                               color = InkMuted, fontSize = 13.sp)
                    paired.forEach { (name, addr) ->
                        Choice("$name\n$addr", s.btAddress == addr) { s = s.copy(btAddress = addr, btName = name) }
                    }
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Print automatically", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        Text("Print each crew's time card as soon as they finish", color = InkMuted, fontSize = 12.sp)
                    }
                    Switch(checked = autoPrint, onCheckedChange = { autoPrint = it },
                           colors = SwitchDefaults.colors(checkedTrackColor = BrandBlue))
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Print station", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        Text("Finish tab shows only finished crews to print, no FINISH / DNF buttons", color = InkMuted, fontSize = 12.sp)
                    }
                    Switch(checked = station, onCheckedChange = { station = it },
                           colors = SwitchDefaults.colors(checkedTrackColor = BrandBlue))
                }

                status?.let {
                    Text(it, fontSize = 12.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace,
                         color = if (it.startsWith("Failed")) BrandRed else Ink)
                }
            }
        },
        confirmButton = {
            Button(
                onClick = { ThermalPrinter.save(context, s); PrintQueue.setAutoPrint(context, autoPrint)
                           PrintQueue.setPrintStation(context, station); onClose() },
                colors = ButtonDefaults.buttonColors(containerColor = BrandBlue)
            ) { Text("SAVE", fontWeight = FontWeight.ExtraBold) }
        },
        dismissButton = {
            Row {
                if (s.mode != Mode.SYSTEM) {
                    TextButton(onClick = { testPrint() }, enabled = !busy &&
                        (s.mode != Mode.BLUETOOTH || s.btAddress.isNotBlank())) { Text("Test print") }
                }
                TextButton(onClick = onClose) { Text("Cancel", color = InkMuted) }
            }
        }
    )
}

@Composable
private fun Choice(label: String, selected: Boolean, onClick: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(10.dp),
        color = if (selected) BrandBlueLight else AppBg,
        border = BorderStroke(if (selected) 2.dp else 1.dp, if (selected) BrandBlue else CardBorder),
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)
    ) {
        Row(Modifier.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
            RadioButton(selected = selected, onClick = onClick, colors = RadioButtonDefaults.colors(selectedColor = BrandBlue))
            Text(label, fontSize = 14.sp, fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium)
        }
    }
}

@Composable
private fun Pill(label: String, selected: Boolean, onClick: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(50),
        color = if (selected) BrandBlue else AppBg,
        border = BorderStroke(1.dp, if (selected) BrandBlue else CardBorder),
        modifier = Modifier.clickable(onClick = onClick)
    ) {
        Text(label, color = if (selected) androidx.compose.ui.graphics.Color.White else Ink,
             fontSize = 13.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace,
             modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp))
    }
}
