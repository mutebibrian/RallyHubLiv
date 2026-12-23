package com.waltsrally.rallyhublive.ui.print

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.serialport.SerialPort
import android.serialport.SerialPortFinder
import android.widget.Toast
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * Sends receipts straight to a thermal printer, with no print dialog:
 *  - SERIAL: the printer built into Android POS terminals (AP02 and similar) is usually
 *    wired to a serial port such as /dev/ttyMT1 or /dev/ttyS1;
 *  - BLUETOOTH: a paired ESC/POS printer (some terminals expose their own printer this way);
 *  - SYSTEM: Android's print dialog (Wi-Fi printers, Save as PDF), the original behaviour.
 */
object ThermalPrinter {

    enum class Mode { SYSTEM, SERIAL, BLUETOOTH }

    data class Settings(
        val mode: Mode = Mode.SYSTEM,
        val serialPath: String = "/dev/ttyMT1",
        val baud: Int = 115200,
        val btAddress: String = "",
        val btName: String = "",
        val paper58: Boolean = true
    ) {
        val cols get() = if (paper58) 32 else 48
        val dots get() = if (paper58) 384 else 576
        val label get() = when (mode) {
            Mode.SYSTEM    -> "Android print dialog"
            Mode.SERIAL    -> "Built-in printer $serialPath @ $baud"
            Mode.BLUETOOTH -> "Bluetooth ${btName.ifBlank { btAddress }}"
        }
    }

    private const val PREFS = "rhl_printer"
    private val SPP: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()

    fun settings(context: Context): Settings {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return Settings(
            mode       = runCatching { Mode.valueOf(p.getString("mode", null) ?: "") }.getOrDefault(Mode.SYSTEM),
            serialPath = p.getString("serial", null) ?: "/dev/ttyMT1",
            baud       = p.getInt("baud", 115200),
            btAddress  = p.getString("bt", null).orEmpty(),
            btName     = p.getString("btName", null).orEmpty(),
            paper58    = p.getBoolean("paper58", true)
        )
    }

    fun save(context: Context, s: Settings) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("mode", s.mode.name).putString("serial", s.serialPath).putInt("baud", s.baud)
            .putString("bt", s.btAddress).putString("btName", s.btName).putBoolean("paper58", s.paper58)
            .apply()
    }

    /** Serial devices on this terminal that the app can open, most likely printer ports first. */
    fun serialPorts(): List<String> {
        val found = runCatching { SerialPortFinder().allDevicesPath.toList() }.getOrDefault(emptyList())
        val common = listOf("/dev/ttyMT1", "/dev/ttyMT2", "/dev/ttyMT3", "/dev/ttyMT0",
                            "/dev/ttyS1", "/dev/ttyS2", "/dev/ttyS3", "/dev/ttyS0", "/dev/ttyS4",
                            "/dev/ttyHSL1", "/dev/ttyUSB0", "/dev/ttyACM0", "/dev/printer")
        return (common + found).distinct().filter { File(it).exists() }
    }

    fun canOpen(path: String): Boolean = File(path).let { it.canRead() && it.canWrite() }

    @SuppressLint("MissingPermission")
    fun pairedBluetooth(): List<Pair<String, String>> = runCatching {
        BluetoothAdapter.getDefaultAdapter()?.bondedDevices.orEmpty()
            .map { (it.name ?: it.address) to it.address }
            .sortedByDescending { (name, _) ->
                Regex("print|inner|pos|mpt|58|80|thermal", RegexOption.IGNORE_CASE).containsMatchIn(name)
            }
    }.getOrDefault(emptyList())

    /** Writes bytes with the given settings; throws with a readable message on failure. */
    suspend fun send(context: Context, s: Settings, data: ByteArray) = withContext(Dispatchers.IO) {
        lock.withLock {
            when (s.mode) {
                Mode.SERIAL    -> sendSerial(context, s, data)
                Mode.BLUETOOTH -> sendBluetooth(s, data)
                Mode.SYSTEM    -> error("Direct printing is off")
            }
        }
    }

    private suspend fun sendSerial(context: Context, s: Settings, data: ByteArray) {
        val f = File(s.serialPath)
        if (!f.exists()) throw IOException("${s.serialPath} not found on this device")
        // Never ask for root: a port the app can't open is simply not usable.
        if (!canOpen(s.serialPath)) throw IOException("No permission to use ${s.serialPath}")
        powerCycle(context)
        val port = SerialPort.newBuilder(f, s.baud).build()
        try {
            val out = port.outputStream
            for ((bytes, pause) in serialPlan(data)) {
                out.write(bytes); out.flush()
                if (pause > 0) delay(pause)
            }
            out.flush()
            // Let the port finish sending before it is closed (10 bits per byte), plus a margin.
            delay(data.size * 10_000L / s.baud + 500)
        } finally {
            port.tryClose()
        }
    }

    /**
     * How a receipt goes to the AP02 printer, as pieces with a pause after each.
     * What the printouts showed:
     *  - a picture prints right when sent in one go, as the maker's library does
     *    (30-row strips, each followed by LF);
     *  - text sent straight after a picture is lost while the picture prints
     *    (only the last few lines survived), so the picture gets time to print first;
     *  - text sent faster than the paper moves piles up and is then lost on a full card,
     *    so it goes line by line, LINE_MS per printed line (more for big text).
     */
    private const val LINE_MS = 100L

    internal fun serialPlan(data: ByteArray): List<Pair<ByteArray, Long>> {
        fun imageAt(i: Int) = i + 8 <= data.size && data[i] == 0x1D.toByte() &&
            data[i + 1] == 0x76.toByte() && data[i + 2] == 0x30.toByte()
        val plan = mutableListOf<Pair<ByteArray, Long>>()
        var textHeight = 1
        var i = 0
        while (i < data.size) {
            if (imageAt(i)) {
                val start = i
                while (imageAt(i)) {                     // all strips of this picture, with their LFs
                    val bytesPerRow = (data[i + 4].toInt() and 0xFF) or ((data[i + 5].toInt() and 0xFF) shl 8)
                    val rows        = (data[i + 6].toInt() and 0xFF) or ((data[i + 7].toInt() and 0xFF) shl 8)
                    i = minOf(data.size, i + 8 + bytesPerRow * rows)
                    while (i < data.size && (data[i] == 0x0A.toByte() || data[i] == 0x0D.toByte())) i++
                }
                plan += data.copyOfRange(start, i) to 1500L    // let the picture print
            } else {
                // Text: one printed line at a time, with time for the paper to move before the
                // next one, so the printer never falls behind (it has no flow control and drops
                // what it can't hold). Bigger text takes longer: GS ! sets the height.
                val start = i
                var lines = 0
                while (i < data.size && !imageAt(i) && lines == 0) {
                    val b = data[i].toInt() and 0xFF
                    when {
                        b == 0x1D && i + 2 < data.size && data[i + 1] == 0x21.toByte() -> {
                            textHeight = (data[i + 2].toInt() and 0x0F) + 1; i += 3
                        }
                        b == 0x1B && i + 2 < data.size && data[i + 1] == 0x64.toByte() -> {   // ESC d n: feed n lines
                            lines = (data[i + 2].toInt() and 0xFF).coerceAtLeast(1); i += 3
                        }
                        b == 0x0A -> { lines = textHeight; i++ }
                        else -> i++
                    }
                }
                plan += data.copyOfRange(start, i) to (if (lines > 0) lines * LINE_MS else 20L)
            }
        }
        return plan
    }

    /**
     * Switches the built-in printer off and on again before each receipt, as the maker's
     * PrinterExample does on Disconnect / Connect (PrinterPowerUtil: system service
     * "sinfone_sdk", setIo(13, 1, 0 / 1)). A fresh start clears any setting the printer was
     * left in, including ones a reset command doesn't clear (print width, character mode).
     * Does nothing on terminals without that service.
     */
    private suspend fun powerCycle(context: Context) {
        runCatching {
            val sdk = context.applicationContext.getSystemService("sinfone_sdk") ?: return
            val setIo = sdk.javaClass.getMethod("setIo", Int::class.javaPrimitiveType,
                                                Int::class.javaPrimitiveType, Int::class.javaPrimitiveType)
            setIo.invoke(sdk, 13, 1, 0)
            delay(300)
            setIo.invoke(sdk, 13, 1, 1)
            delay(800)                                  // give the printer time to start
        }
    }

    @SuppressLint("MissingPermission")
    private suspend fun sendBluetooth(s: Settings, data: ByteArray) {
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: throw IOException("No Bluetooth on this device")
        if (!adapter.isEnabled) throw IOException("Bluetooth is off")
        val device = adapter.getRemoteDevice(s.btAddress)
        adapter.cancelDiscovery()
        var socket: BluetoothSocket? = null
        try {
            socket = runCatching {
                device.createRfcommSocketToServiceRecord(SPP).also { it.connect() }
            }.getOrElse {
                device.createInsecureRfcommSocketToServiceRecord(SPP).also { it.connect() }
            }
            val out = socket.outputStream
            data.toList().chunked(512).forEach { out.write(it.toByteArray()); out.flush(); delay(20) }
            delay(500)
        } finally {
            runCatching { socket?.close() }
        }
    }

    /**
     * Tries every serial port the app may open at the usual speeds, printing one short
     * labelled line each, so the paper shows which port/speed works. Returns what it tried.
     */
    suspend fun scanSerial(context: Context, onProgress: (String) -> Unit): List<String> = withContext(Dispatchers.IO) {
        val tried = mutableListOf<String>()
        for (path in serialPorts()) {
            if (!canOpen(path)) { tried += "$path: locked"; continue }
            for (baud in listOf(115200, 9600, 38400, 19200, 57600)) {
                withContext(Dispatchers.Main) { onProgress("Trying $path @ $baud…") }
                val bytes = EscPos(32, 384).line("RallyHub test: $path $baud").feed(2).bytes()
                tried += runCatching { sendSerial(context, Settings(Mode.SERIAL, path, baud), bytes); "$path @ $baud: sent" }
                    .getOrElse { "$path @ $baud: ${it.message}" }
                delay(400)
            }
        }
        tried
    }

    /** What this terminal offers for printing: serial ports and any maker printer apps/services. */
    fun deviceReport(context: Context): String {
        val sb = StringBuilder()
        sb.append("Device: ${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} (${android.os.Build.DEVICE}), Android ${android.os.Build.VERSION.RELEASE}\n")
        sb.append("\nSerial ports:\n")
        val ports = serialPorts()
        if (ports.isEmpty()) sb.append("  none found\n")
        ports.forEach { sb.append("  $it  ${if (canOpen(it)) "usable" else "LOCKED (no permission)"}\n") }
        sb.append("\nPrinter apps / services on this terminal:\n")
        val pm = context.packageManager
        val hint = Regex("print|recieptservice|receipt|woyou|sunmi|jiuiv5|nyx|ipos|senraise|ciontek|telpo|pos|serial|aidl|sdk",
                         RegexOption.IGNORE_CASE)
        val pkgs = runCatching { pm.getInstalledPackages(android.content.pm.PackageManager.GET_SERVICES) }.getOrDefault(emptyList())
        var any = false
        pkgs.forEach { pi ->
            val services = pi.services.orEmpty().map { it.name }.filter { hint.containsMatchIn(it) }
            if (hint.containsMatchIn(pi.packageName) || services.isNotEmpty()) {
                any = true
                sb.append("  ${pi.packageName}\n")
                services.take(6).forEach { sb.append("     service $it\n") }
            }
        }
        if (!any) sb.append("  none found\n")
        // Printer power switches (the maker's app may turn the printer on before printing)
        sb.append("\nPrinter power / control files:\n")
        val found = mutableListOf<File>()
        val pattern = Regex("print|prt|pos_|gpio_ctrl|power_ctrl|psam")
        fun walk(dir: File, depth: Int, maxDepth: Int) {
            if (depth > maxDepth || found.size > 25) return
            dir.listFiles()?.forEach { f ->
                val n = f.name.lowercase()
                if (n.all { it.isDigit() }) return@forEach                // /proc/<pid>
                if (pattern.containsMatchIn(n)) found += f
                val isLink = runCatching { f.canonicalPath != f.absolutePath }.getOrDefault(true)
                if (f.isDirectory && !isLink) walk(f, depth + 1, maxDepth)
            }
        }
        listOf("/sys/class" to 2, "/sys/devices/platform" to 3, "/proc" to 1, "/dev" to 1)
            .forEach { (d, max) -> runCatching { walk(File(d), 0, max) } }
        if (found.isEmpty()) sb.append("  none found\n")
        found.distinct().forEach { f ->
            sb.append("  ${f.path}  ${if (f.canWrite()) "writable" else if (f.canRead()) "read-only" else "locked"}\n")
        }
        return sb.toString()
    }

    /**
     * Shares the terminal maker's printer demo app (e.g. com.printer.example) as an .apk file,
     * so the developer can see how it switches the built-in printer on.
     * Returns a message when there is nothing to share.
     */
    fun shareMakerApp(context: Context): String? {
        val pm = context.packageManager
        val pkg = runCatching { pm.getInstalledPackages(0) }.getOrDefault(emptyList())
            .map { it.packageName }
            .sortedByDescending { it == "com.printer.example" }
            .firstOrNull { it == "com.printer.example" ||
                (Regex("print", RegexOption.IGNORE_CASE).containsMatchIn(it) && !it.startsWith("com.android")) }
            ?: return "No printer demo app found on this terminal."
        val info = pm.getApplicationInfo(pkg, 0)
        val dir = File(context.cacheDir, "shared").apply { mkdirs() }
        val out = File(dir, "$pkg.apk")
        File(info.sourceDir).inputStream().use { input -> out.outputStream().use { input.copyTo(it) } }
        val uri = androidx.core.content.FileProvider.getUriForFile(context, context.packageName + ".files", out)
        val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
            type = "application/octet-stream"
            putExtra(android.content.Intent.EXTRA_STREAM, uri)
            putExtra(android.content.Intent.EXTRA_SUBJECT, "$pkg.apk (AP02 printer demo)")
            addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(android.content.Intent.createChooser(send, "Send $pkg.apk")
            .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
        return null
    }

    /**
     * Prints in the background when a direct printer is set up; returns false when the
     * Android print dialog should be used instead.
     */
    fun printIfDirect(context: Context, build: (Settings) -> ByteArray): Boolean =
        printJobsIfDirect(context) { listOf(build(it)) }

    /** Several receipts, printed one after the other with a pause between (e.g. two copies). */
    fun printJobsIfDirect(context: Context, build: (Settings) -> List<ByteArray>): Boolean {
        val s = settings(context)
        if (s.mode == Mode.SYSTEM) return false
        val app = context.applicationContext
        scope.launch {
            val msg = runCatching {
                build(s).forEachIndexed { i, job -> if (i > 0) delay(2500); send(app, s, job) }
            }
                .fold({ "Printing…" }, { "Printer error: ${it.message ?: it.javaClass.simpleName}. Check Admin › Printer." })
            Handler(Looper.getMainLooper()).post { Toast.makeText(app, msg, Toast.LENGTH_LONG).show() }
        }
        return true
    }
}
