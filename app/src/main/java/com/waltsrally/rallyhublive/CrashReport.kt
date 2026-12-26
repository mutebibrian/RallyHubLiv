package com.waltsrally.rallyhublive

import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Records why the app closed, so it can be sent to the developer:
 *  - a Java/Kotlin crash: its stack trace (last_crash.txt);
 *  - closed while printing with no stack trace (a crash inside the printer port code):
 *    the "printing.marker" file that ThermalPrinter leaves while it prints.
 */
object CrashReport {
    private fun file(c: Context) = File(c.filesDir, "last_crash.txt")
    private fun marker(c: Context) = File(c.filesDir, "printing.marker")

    fun install(context: Context) {
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            runCatching {
                file(app).writeText(header(app) + "Thread: ${t.name}\n\n" + Log.getStackTraceString(e))
                marker(app).delete()
            }
            previous?.uncaughtException(t, e)
        }
    }

    private fun header(c: Context): String {
        val v = runCatching { c.packageManager.getPackageInfo(c.packageName, 0).versionName }.getOrNull()
        val now = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
        return "RallyHub Live v$v · ${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE}\n$now\n"
    }

    /** What to show on this start, if the app closed unexpectedly last time. */
    fun pending(c: Context): String? {
        file(c).takeIf { it.exists() }?.let { return it.readText() }
        marker(c).takeIf { it.exists() }?.let {
            return header(c) + "The app closed while printing, without an error message " +
                "(a crash inside the printer connection)."
        }
        return null
    }

    fun clear(c: Context) { file(c).delete(); marker(c).delete() }
}

@Composable
fun CrashReportDialog() {
    val context = LocalContext.current
    var report by remember { mutableStateOf(CrashReport.pending(context)) }
    val text = report ?: return
    AlertDialog(
        onDismissRequest = {},
        title = { Text("The app closed last time") },
        text = {
            Text(text, fontFamily = FontFamily.Monospace, fontSize = 11.sp,
                 modifier = Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState()))
        },
        confirmButton = {
            TextButton(onClick = {
                context.startActivity(Intent.createChooser(
                    Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_SUBJECT, "RallyHub Live crash report")
                        .putExtra(Intent.EXTRA_TEXT, text),
                    "Send crash report"
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                CrashReport.clear(context); report = null
            }) { Text("SEND TO DEVELOPER") }
        },
        dismissButton = {
            TextButton(onClick = { CrashReport.clear(context); report = null }) { Text("Close") }
        }
    )
}
