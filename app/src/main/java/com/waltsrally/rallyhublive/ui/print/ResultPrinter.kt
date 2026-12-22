package com.waltsrally.rallyhublive.ui.print

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.print.PrintAttributes
import android.print.PrintManager
import android.util.Base64
import android.webkit.WebView
import android.webkit.WebViewClient
import com.waltsrally.rallyhublive.R
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.data.models.RhlSection
import com.waltsrally.rallyhublive.data.models.StageResult
import com.waltsrally.rallyhublive.data.models.isTruthy
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Builds printable stage time cards and hands them to Android's print framework.
 *
 * The layout is a narrow (~80 mm) column so the same page works on a portable
 * receipt printer, a normal A4 printer, or "Save as PDF" from the print dialog.
 */
object ResultPrinter {

    /** Everything printed on one crew's time card. */
    data class Slip(
        val carNumber: String,
        val driver: String,
        val coDriver: String,
        val carClass: String,
        val sectionCode: String,
        val sectionName: String,
        val distanceKm: Double?,
        val startTime: String?,
        val finishTime: String?,
        val elapsedSeconds: Double?,
        val isDnf: Boolean,
        val isJumpStart: Boolean,
        val marshalName: String
    ) {
        val avgSpeedKmh: Double?
            get() {
                val d = distanceKm ?: return null
                val e = elapsedSeconds ?: return null
                if (isDnf || d <= 0 || e <= 0) return null
                return d * 3600.0 / e
            }
    }

    /** Merges the start-list entry with the recorded time from recent_times (if found). */
    fun slipFor(
        car: CarEntry,
        section: RhlSection?,
        results: List<StageResult>,
        marshalName: String
    ): Slip {
        val r = results.firstOrNull {
            it.carNumber == car.carNumber &&
                (it.sectionCode == null || section == null || it.sectionCode == section.sectionCode)
        }
        val elapsed = (car.elapsedSeconds ?: r?.elapsedSeconds)?.toDoubleOrNull()
            ?: r?.elapsedMs?.let { it / 1000.0 }
        return Slip(
            carNumber      = car.carNumber,
            driver         = car.driverName.ifBlank { r?.driverName.orEmpty() },
            coDriver       = car.coDriverName.ifBlank { r?.coDriverName.orEmpty() },
            carClass       = car.carClass,
            sectionCode    = section?.sectionCode ?: r?.sectionCode.orEmpty(),
            sectionName    = section?.sectionName ?: r?.sectionName.orEmpty(),
            distanceKm     = section?.distanceKm ?: r?.distanceKm?.toDoubleOrNull(),
            startTime      = car.startTime ?: r?.startTime,
            finishTime     = r?.finishTime ?: r?.ffTime ?: finishFrom(car.startTime ?: r?.startTime, elapsed),
            elapsedSeconds = elapsed,
            isDnf          = car.isDnf || r?.isDnf == 1,
            isJumpStart    = r?.isJumpStart.isTruthy(),
            marshalName    = r?.marshalName?.takeIf { it.isNotBlank() } ?: marshalName
        )
    }

    /** Finish = start + stage time, for a finish recorded offline that the server hasn't returned yet. */
    private fun finishFrom(start: String?, elapsed: Double?): String? {
        val st = com.waltsrally.rallyhublive.data.offline.TimeSync.parseServer(start) ?: return null
        val e = elapsed ?: return null
        return com.waltsrally.rallyhublive.data.offline.TimeSync.formatServer(st + Math.round(e * 1000))
    }

    // ── Printing ──────────────────────────────────────────────────────────────

    // The WebView must stay referenced until the print job has been created.
    private var pendingWebView: WebView? = null

    fun printSlip(context: Context, slip: Slip) {
        // Built-in / Bluetooth receipt printer set up in Admin › Printer: print straight away.
        // Two separate receipts: the marshal's copy, then the driver's copy.
        if (ThermalPrinter.printJobsIfDirect(context) {
                listOf(ReceiptLayouts.slipCopy(context, slip, it.cols, it.dots, marshalCopy = true),
                       ReceiptLayouts.slipCopy(context, slip, it.cols, it.dots, marshalCopy = false))
            }) return
        printHtml(context, "RallyHub ${slip.sectionCode} car ${slip.carNumber}", slipHtml(context, slip))
    }

    fun printSectionSheet(context: Context, section: RhlSection?, slips: List<Slip>, marshalName: String) {
        if (ThermalPrinter.printIfDirect(context) {
                ReceiptLayouts.sheet(context, section, slips, marshalName, it.cols, it.dots)
            }) return
        val code = section?.sectionCode ?: "Stage"
        printHtml(context, "RallyHub $code results", sectionSheetHtml(context, section, slips, marshalName))
    }

    private fun printHtml(context: Context, jobName: String, html: String) {
        val activity = context.findActivity() ?: return
        val webView = WebView(activity)
        var sent = false
        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String?) {
                if (sent) return
                sent = true
                val printManager = activity.getSystemService(Context.PRINT_SERVICE) as PrintManager
                printManager.print(
                    jobName,
                    view.createPrintDocumentAdapter(jobName),
                    PrintAttributes.Builder().build()
                )
                pendingWebView = null
            }
        }
        webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
        pendingWebView = webView
    }

    private tailrec fun Context.findActivity(): Activity? = when (this) {
        is Activity       -> this
        is ContextWrapper -> baseContext.findActivity()
        else              -> null
    }

    // ── HTML ──────────────────────────────────────────────────────────────────

    private var logoDataUri: String? = null

    private fun logo(context: Context): String {
        logoDataUri?.let { return it }
        val bytes = context.resources.openRawResource(R.drawable.rally_hub_logo).use { it.readBytes() }
        return ("data:image/png;base64," + Base64.encodeToString(bytes, Base64.NO_WRAP)).also { logoDataUri = it }
    }

    private const val CSS = """
        @page { margin: 8mm; }
        * { box-sizing: border-box; }
        body { margin: 0; font-family: -apple-system, Roboto, Helvetica, Arial, sans-serif; color: #111418; }
        .card { max-width: 300px; margin: 0 auto; }
        .logo { display: block; width: 180px; margin: 0 auto 6px; }
        .title { text-align: center; font-size: 13px; font-weight: 800; letter-spacing: 3px; margin: 0; }
        .stage { text-align: center; font-size: 13px; color: #333; margin: 4px 0 0; }
        hr { border: none; border-top: 1px dashed #111418; margin: 10px 0; }
        .label { font-size: 10px; font-weight: 700; letter-spacing: 1.5px; color: #555; text-transform: uppercase; }
        .car { text-align: center; }
        .car .num { font-size: 54px; font-weight: 900; line-height: 1; margin: 2px 0 6px; }
        .row { display: flex; justify-content: space-between; font-size: 13px; padding: 2px 0; }
        .row b { font-weight: 700; }
        .mono { font-family: "Roboto Mono", Menlo, Courier, monospace; }
        .time { text-align: center; }
        .time .big { font-size: 40px; font-weight: 900; line-height: 1.1; }
        .status { text-align: center; font-size: 14px; font-weight: 800; letter-spacing: 2px;
                  border: 2px solid #111418; padding: 4px; margin-top: 8px; }
        .sign { margin-top: 22px; font-size: 11px; }
        .sign div { border-top: 1px solid #111418; padding-top: 3px; margin-top: 26px; }
        .copy { text-align: center; font-size: 12px; font-weight: 900; letter-spacing: 2px;
                background: #111418; color: #fff; padding: 5px; margin-bottom: 10px;
                -webkit-print-color-adjust: exact; print-color-adjust: exact; }
        .copy small { display: block; font-size: 9px; font-weight: 600; letter-spacing: 1px; }
        .accept { font-size: 11px; font-style: italic; margin-top: 12px; }
        .page-break { break-before: page; page-break-before: always; }
        .cut { text-align: center; font-size: 10px; color: #555; letter-spacing: 2px; margin: 18px 0; }
        .foot { text-align: center; font-size: 10px; color: #555; margin-top: 12px; }
        table { width: 100%; border-collapse: collapse; font-size: 12px; }
        th { text-align: left; font-size: 10px; letter-spacing: 1px; border-bottom: 1px solid #111418; padding: 4px 2px; }
        td { padding: 5px 2px; border-bottom: 1px dotted #999; vertical-align: top; }
        td.r, th.r { text-align: right; }
        .sheet { max-width: 680px; margin: 0 auto; }
    """

    fun slipHtml(context: Context, s: Slip): String {
        val status = when {
            s.isDnf       -> "DID NOT FINISH"
            s.isJumpStart -> "JUMP START — PENALTY MAY APPLY"
            else          -> "PROVISIONAL TIME"
        }
        val time = if (s.isDnf) "DNF" else s.elapsedSeconds?.let { formatElapsed(it) } ?: "—"
        val speed = s.avgSpeedKmh?.let { "%.1f km/h".format(Locale.US, it) }
        val dist = s.distanceKm?.let { " · %.2f km".format(Locale.US, it) } ?: ""

        val printed = printedAt()

        // One copy of the card; the two copies differ only in their banner and signature block.
        fun card(copyBanner: String, signBlock: String, extraClass: String = "") = """
<div class="card$extraClass">
  <div class="copy">$copyBanner</div>
  <img class="logo" src="${logo(context)}" alt="RallyHub">
  <p class="title">STAGE TIME CARD</p>
  <p class="stage"><b>${esc(s.sectionCode)}</b> · ${esc(s.sectionName)}$dist</p>
  <hr>
  <div class="car">
    <div class="label">Car</div>
    <div class="num">#${esc(s.carNumber)}</div>
  </div>
  ${row("Driver", s.driver)}
  ${row("Co-driver", s.coDriver)}
  ${row("Class", s.carClass)}
  <hr>
  ${row("Start", timePart(s.startTime), mono = true)}
  ${row("Finish", if (s.isDnf) "—" else timePart(s.finishTime), mono = true)}
  <div class="time" style="margin-top:8px">
    <div class="label">Stage time</div>
    <div class="big mono">${esc(time)}</div>
  </div>
  ${if (speed != null) row("Average speed", speed) else ""}
  <div class="status">${esc(status)}</div>
  <hr>
  ${row("Marshal", s.marshalName)}
  ${row("Printed", printed, mono = true)}
  $signBlock
  <p class="foot">Results are provisional until confirmed by the Clerk of the Course.<br>RallyHub Live</p>
</div>
"""

        // Marshal keeps this one, signed by the crew, and hands it to the Clerk of the Course.
        val marshalCopy = card(
            "MARSHAL COPY<small>RETAIN — HAND TO CLERK OF THE COURSE</small>",
            """<p class="accept">We accept the stage time shown above.</p>
  <div class="sign"><div>Driver signature</div><div>Co-driver signature</div></div>"""
        )
        // Crew keeps this one, signed by the marshal, as proof of their time.
        val crewCopy = card(
            "DRIVER COPY<small>KEEP AS PROOF OF YOUR STAGE TIME</small>",
            """<div class="sign"><div>Marshal signature</div></div>""",
            " page-break"
        )

        return """
<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>$CSS</style></head><body>
$marshalCopy
<div class="cut">✂ — — — — tear here — — — —</div>
$crewCopy
</body></html>
"""
    }

    fun sectionSheetHtml(context: Context, section: RhlSection?, slips: List<Slip>, marshalName: String): String {
        val timed = slips.filter { !it.isDnf && it.elapsedSeconds != null }.sortedBy { it.elapsedSeconds }
        val others = slips.filter { it !in timed }
        val best = timed.firstOrNull()?.elapsedSeconds

        val rows = StringBuilder()
        timed.forEachIndexed { i, s ->
            val gap = if (i == 0 || best == null) "" else "+" + formatElapsed(s.elapsedSeconds!! - best)
            rows.append(
                "<tr><td>${i + 1}</td><td><b>#${esc(s.carNumber)}</b></td>" +
                    "<td>${esc(s.driver)}${if (s.coDriver.isNotBlank()) "<br><small>${esc(s.coDriver)}</small>" else ""}</td>" +
                    "<td class=\"r mono\"><b>${formatElapsed(s.elapsedSeconds!!)}</b></td>" +
                    "<td class=\"r mono\">$gap</td>" +
                    "<td class=\"r\">${if (s.isJumpStart) "JUMP" else "OK"}</td></tr>"
            )
        }
        others.forEach { s ->
            rows.append(
                "<tr><td>—</td><td><b>#${esc(s.carNumber)}</b></td><td>${esc(s.driver)}</td>" +
                    "<td class=\"r mono\">—</td><td></td><td class=\"r\">${if (s.isDnf) "DNF" else "—"}</td></tr>"
            )
        }
        val dist = section?.distanceKm?.let { " · %.2f km".format(Locale.US, it) } ?: ""

        return """
<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>$CSS</style></head><body>
<div class="sheet">
  <img class="logo" src="${logo(context)}" alt="RallyHub">
  <p class="title">STAGE RESULTS</p>
  <p class="stage"><b>${esc(section?.sectionCode.orEmpty())}</b> · ${esc(section?.sectionName.orEmpty())}$dist</p>
  <hr>
  <table>
    <tr><th>POS</th><th>CAR</th><th>CREW</th><th class="r">TIME</th><th class="r">GAP</th><th class="r">STATUS</th></tr>
    $rows
  </table>
  <hr>
  ${row("Marshal", marshalName)}
  ${row("Printed", printedAt(), mono = true)}
  <p class="foot">Provisional results — subject to confirmation by the Clerk of the Course.<br>RallyHub Live</p>
</div>
</body></html>
"""
    }

    private fun row(label: String, value: String?, mono: Boolean = false): String {
        if (value.isNullOrBlank()) return ""
        val cls = if (mono) " class=\"mono\"" else ""
        return "<div class=\"row\"><span>${esc(label)}</span><b$cls>${esc(value)}</b></div>"
    }

    /** "2026-12-21 10:02:15.123456" → "10:02:15.123" */
    internal fun timePart(ts: String?): String? {
        if (ts.isNullOrBlank()) return null
        val t = if (ts.length >= 19 && (ts[10] == ' ' || ts[10] == 'T')) ts.substring(11) else ts
        return t.take(12)
    }

    fun formatElapsed(totalSec: Double): String {
        val cs = Math.round(totalSec * 100)
        val hours = cs / 360_000
        val minutes = (cs / 6_000) % 60
        val seconds = (cs / 100) % 60
        val hundredths = cs % 100
        return if (hours > 0) "%d:%02d:%02d.%02d".format(hours, minutes, seconds, hundredths)
               else "%d:%02d.%02d".format(minutes, seconds, hundredths)
    }

    internal fun printedAt(): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())

    private fun esc(s: String?): String = s.orEmpty()
        .replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")
}

/** Material "print" glyph (not part of material-icons-core). */
val PrintIcon: androidx.compose.ui.graphics.vector.ImageVector by lazy {
    androidx.compose.ui.graphics.vector.ImageVector.Builder(
        name = "Print",
        defaultWidth = 24f.let { androidx.compose.ui.unit.Dp(it) },
        defaultHeight = 24f.let { androidx.compose.ui.unit.Dp(it) },
        viewportWidth = 24f,
        viewportHeight = 24f
    ).addPath(
        pathData = androidx.compose.ui.graphics.vector.addPathNodes(
            "M19,8H5c-1.66,0 -3,1.34 -3,3v6h4v4h12v-4h4v-6c0,-1.66 -1.34,-3 -3,-3zM16,19H8v-5h8v5z" +
                "M19,12c-0.55,0 -1,-0.45 -1,-1s0.45,-1 1,-1 1,0.45 1,1 -0.45,1 -1,1zM18,3H6v4h12V3z"
        ),
        fill = androidx.compose.ui.graphics.SolidColor(androidx.compose.ui.graphics.Color.Black)
    ).build()
}
