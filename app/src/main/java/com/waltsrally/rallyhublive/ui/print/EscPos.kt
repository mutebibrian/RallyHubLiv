package com.waltsrally.rallyhublive.ui.print

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import com.waltsrally.rallyhublive.R
import com.waltsrally.rallyhublive.data.models.RhlSection
import java.io.ByteArrayOutputStream
import java.text.Normalizer
import java.util.Locale

/**
 * Builds ESC/POS byte streams for small thermal receipt printers, such as the one
 * built into AP02-style Android POS terminals (58 mm: 32 characters / 384 dots).
 */
class EscPos(val cols: Int, private val dots: Int) {
    private val out = ByteArrayOutputStream()
    private var scale = 1

    init {
        raw(0x1B, 0x40)                                       // ESC @  reset
        raw(0x1C, 0x2E)                                       // FS .   leave Chinese character mode
        raw(0x1B, 0x21, 0)                                    // ESC !  standard font
        raw(0x1D, 0x21, 0)                                    // GS !   normal size
        raw(0x1D, 0x4C, 0, 0)                                 // GS L   left margin 0
        raw(0x1D, 0x57, dots and 0xFF, dots shr 8)            // GS W   full print width
        raw(0x1B, 0x32)                                       // ESC 2  normal line spacing
    }

    fun raw(vararg b: Int) = apply { b.forEach { out.write(it) } }
    fun center() = raw(0x1B, 0x61, 1)
    fun left()   = raw(0x1B, 0x61, 0)
    fun bold(on: Boolean) = raw(0x1B, 0x45, if (on) 1 else 0)
    /** 1 = normal, 2 = double width and height. */
    fun size(n: Int) = apply {
        scale = n.coerceIn(1, 3)
        raw(0x1D, 0x21, when (scale) { 3 -> 0x22; 2 -> 0x11; else -> 0x00 })
    }
    /** A line filling the paper width, text centred (spaces included, so a reversed line is a full black bar). */
    fun bar(s: String) = apply {
        val width = cols / scale
        val t = ascii(s).take(width)
        val left = (width - t.length) / 2
        text(" ".repeat(left) + t + " ".repeat(width - left - t.length) + "\n")
    }
    fun feed(lines: Int = 1) = raw(0x1B, 0x64, lines.coerceIn(0, 255))

    fun text(s: String) = apply { out.write(ascii(s).toByteArray(Charsets.US_ASCII)) }
    /** One line of text, word-wrapped to the paper width. */
    fun line(s: String = "") = apply {
        val width = cols / scale
        var rest = ascii(s)
        while (rest.length > width) {
            val cut = rest.lastIndexOf(' ', width).takeIf { it > 0 } ?: width
            text(rest.substring(0, cut).trimEnd() + "\n")
            rest = rest.substring(cut).trimStart()
        }
        text(rest + "\n")
    }
    fun rule(ch: Char = '-') = line(ch.toString().repeat(cols))

    /** "Label ........ value" fitted to the paper width. */
    fun pair(label: String, value: String?, width: Int = cols) = apply {
        if (value.isNullOrBlank()) return@apply
        val l = ascii(label); val v = ascii(value)
        if (l.length + 1 + v.length <= width) line(l + " ".repeat(width - l.length - v.length) + v)
        else { line(l); line(" ".repeat((width - v.length).coerceAtLeast(0)) + v) }
    }

    /** Monochrome raster image (GS v 0), scaled to [widthDots]. */
    fun image(bmp: Bitmap, widthDots: Int = dots) = apply {
        val w = (widthDots.coerceAtMost(dots) / 8) * 8
        val h = (bmp.height * w.toFloat() / bmp.width).toInt().coerceAtLeast(1)
        val scaled = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        Canvas(scaled).apply {
            drawColor(Color.WHITE)
            drawBitmap(Bitmap.createScaledBitmap(bmp, w, h, true), 0f, 0f, null)
        }
        val bytesPerRow = w / 8
        val row = IntArray(w)
        // Exactly as the AP02 maker's printer library does it (PrinterExample, EscCmd):
        // strips of 30 rows, each "GS v 0" strip followed by a line feed, then LF CR at the end.
        // Without the line feed this printer leaves the picture unfinished and prints the next
        // line of text on top of the one after it.
        var y0 = 0
        while (y0 < h) {
            val band = minOf(30, h - y0)
            raw(0x1D, 0x76, 0x30, 0, bytesPerRow and 0xFF, bytesPerRow shr 8, band, 0)
            for (y in y0 until y0 + band) {
                scaled.getPixels(row, 0, w, 0, y, w, 1)
                for (bx in 0 until bytesPerRow) {
                    var byte = 0
                    for (bit in 0 until 8) {
                        val c = row[bx * 8 + bit]
                        val lum = (Color.red(c) * 299 + Color.green(c) * 587 + Color.blue(c) * 114) / 1000
                        if (Color.alpha(c) > 128 && lum < 140) byte = byte or (0x80 shr bit)
                    }
                    out.write(byte)
                }
            }
            raw(0x0A)
            y0 += band
        }
        raw(0x0A, 0x0D)
        scaled.recycle()
    }

    /** Feeds the paper past the tear bar (and cuts, on printers that have a cutter). */
    fun finish() = apply { feed(4); raw(0x1D, 0x56, 0x42, 0) }

    fun bytes(): ByteArray = out.toByteArray()

    companion object {
        /** Thermal printers only know plain ASCII: drop accents, swap typographic symbols. */
        fun ascii(s: String): String {
            val swapped = s.replace('—', '-').replace('–', '-').replace('·', '-').replace('’', '\'')
                .replace('“', '"').replace('”', '"').replace("✂", "x").replace("…", "...")
            return Normalizer.normalize(swapped, Normalizer.Form.NFD)
                .replace(Regex("\\p{M}+"), "")
                .map { if (it.code in 32..126 || it == '\n') it else '?' }
                .joinToString("")
        }
    }
}

/** Receipt layouts for the time card, the stage sheet and a test page. */
object ReceiptLayouts {

    private fun logo(context: Context): Bitmap? =
        runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.rally_hub_logo) }.getOrNull()

    private fun EscPos.header(context: Context, title: String) {
        center()
        // Text, not the logo picture: the AP02's printer garbles the lines after an image.
        logo(context)?.let { image(it, widthDots = (cols * 12 * 0.7).toInt()) }
        if (title.isNotEmpty()) { bold(true); line(title); bold(false) }
    }

    /** Two copies: the marshal's (signed by the crew) and the crew's (signed by the marshal). */
    fun slip(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int): ByteArray =
        slipCopy(context, s, cols, dots, marshalCopy = true) + slipCopy(context, s, cols, dots, marshalCopy = false)

    /** One copy: the marshal's (signed by the crew) or the driver's (signed by the marshal). */
    /**
     * One copy of the time card, laid out like the official card. Only the logo is a picture
     * (the printer has no flow control and loses large pictures); everything else uses the
     * printer's own font, which prints reliably.
     */
    fun slipCopy(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int, marshalCopy: Boolean): ByteArray {
        val p = EscPos(cols, dots)
        val status = when {
            s.isDnf       -> "DID NOT FINISH"
            s.isJumpStart -> "JUMP START - PENALTY MAY APPLY"
            else          -> "PROVISIONAL TIME"
        }
        val time = if (s.isDnf) "DNF" else s.elapsedSeconds?.let { ResultPrinter.formatElapsed(it) } ?: "-"
        val dashed = "- ".repeat(cols / 2).trimEnd()

        // Logo first, straight after the reset, exactly as on the test page that prints cleanly.
        p.header(context, "")
        // Copy banner between double lines. (White-on-black printing is not used: it is so dark
        // that the AP02 printer slows down, its buffer overflows and the rest of the card is lost.)
        p.line("=".repeat(cols))
        p.bold(true).size(2).line(if (marshalCopy) "MARSHAL COPY" else "DRIVER COPY").size(1)
        p.line(if (marshalCopy) "RETAIN - HAND TO CLERK OF COURSE" else "KEEP AS PROOF OF YOUR STAGE TIME")
        p.bold(false).line("=".repeat(cols))
        p.bold(true).line("S T A G E   T I M E   C A R D").bold(false)
        p.line(listOfNotNull(s.sectionCode, s.sectionName.ifBlank { null },
                             s.distanceKm?.let { "%.2f km".format(Locale.US, it) }).joinToString(" - "))
        p.line(dashed)
        // Car
        p.line("C A R")
        p.bold(true).size(3).line("#${s.carNumber}").size(1).bold(false)
        p.left()
        p.pair("Driver", s.driver)
        p.pair("Co-driver", s.coDriver)
        p.pair("Class", s.carClass)
        p.center().line(dashed).left()
        // Times
        p.pair("Start", ResultPrinter.timePart(s.startTime))
        if (!s.isDnf) p.pair("Finish", ResultPrinter.timePart(s.finishTime))
        p.center().line("S T A G E   T I M E")
        p.bold(true).size(if (time.length <= cols / 3) 3 else 2).line(time).size(1).bold(false)
        p.left()
        s.avgSpeedKmh?.let { p.pair("Average speed", "%.1f km/h".format(Locale.US, it)) }
        // Status in a frame
        p.line("=".repeat(cols))
        p.center().bold(true).line(status).bold(false).left()
        p.line("=".repeat(cols))
        // Marshal and signatures
        p.pair("Marshal", s.marshalName)
        p.pair("Printed", ResultPrinter.printedAt())
        if (marshalCopy) { p.feed(1); p.line("We accept the stage time shown above.") }
        val signers = if (marshalCopy) listOf("Driver signature", "Co-driver signature") else listOf("Marshal signature")
        signers.forEach { who -> p.feed(2); p.line("_".repeat(cols)); p.line(who) }
        p.feed(1).center().line("Results are provisional until confirmed by the Clerk of the Course.")
        p.line("RallyHub Live").left()
        return p.finish().bytes()
    }

    fun sheet(context: Context, section: RhlSection?, slips: List<ResultPrinter.Slip>,
              marshalName: String, cols: Int, dots: Int): ByteArray {
        val p = EscPos(cols, dots)
        val timed = slips.filter { !it.isDnf && it.elapsedSeconds != null }.sortedBy { it.elapsedSeconds }
        val others = slips.filter { it !in timed }
        val best = timed.firstOrNull()?.elapsedSeconds
        p.header(context, "STAGE RESULTS")
        section?.let { p.line("${it.sectionCode} ${it.sectionName}") }
        p.line("PROVISIONAL").left().rule()
        // Pos  Car    Time       Gap
        val wide = cols >= 42
        fun row(pos: String, car: String, t: String, gap: String) {
            val left = pos.padEnd(4) + car.padEnd(6)
            val right = if (wide) t.padStart(11) + gap.padStart(10) else t.padStart(9) + gap.padStart(10)
            p.line(left + " ".repeat((cols - left.length - right.length).coerceAtLeast(1)) + right)
        }
        p.bold(true); row("Pos", "Car", "Time", "Gap"); p.bold(false)
        timed.forEachIndexed { i, s ->
            val gap = if (i == 0 || best == null) "" else "+" + ResultPrinter.formatElapsed(s.elapsedSeconds!! - best)
            row("${i + 1}", "#${s.carNumber}", ResultPrinter.formatElapsed(s.elapsedSeconds!!) +
                (if (s.isJumpStart) "J" else ""), gap)
            if (s.driver.isNotBlank()) p.line("    " + s.driver.take(cols - 4))
        }
        others.forEach { s ->
            row("-", "#${s.carNumber}", if (s.isDnf) "DNF" else "-", "")
            if (s.driver.isNotBlank()) p.line("    " + s.driver.take(cols - 4))
        }
        p.rule()
        if (timed.any { it.isJumpStart }) p.line("J = jump start")
        p.pair("Marshal", marshalName)
        p.pair("Printed", ResultPrinter.printedAt())
        p.feed(2); p.line("_".repeat(cols)); p.line("Marshal signature")
        return p.finish().bytes()
    }

    fun test(context: Context, transport: String, cols: Int, dots: Int): ByteArray {
        val p = EscPos(cols, dots)
        p.header(context, "PRINTER TEST")
        p.line(transport).left().rule()
        p.line("0123456789".repeat(cols / 10 + 1).take(cols))
        p.center().bold(true).size(2).line("9:28.40").size(1).bold(false)
        p.line("If this prints, use this setting.").left()
        return p.finish().bytes()
    }
}
