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

    init { raw(0x1B, 0x40) }                                  // ESC @  reset

    fun raw(vararg b: Int) = apply { b.forEach { out.write(it) } }
    fun center() = raw(0x1B, 0x61, 1)
    fun left()   = raw(0x1B, 0x61, 0)
    fun bold(on: Boolean) = raw(0x1B, 0x45, if (on) 1 else 0)
    /** 1 = normal, 2 = double width and height. */
    fun size(n: Int) = apply { scale = if (n >= 2) 2 else 1; raw(0x1D, 0x21, if (n >= 2) 0x11 else 0x00) }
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
        bold(true); line(title); bold(false)
    }

    /** Two copies: the marshal's (signed by the crew) and the crew's (signed by the marshal). */
    fun slip(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int): ByteArray =
        slipCopy(context, s, cols, dots, marshalCopy = true) + slipCopy(context, s, cols, dots, marshalCopy = false)

    /** One copy: the marshal's (signed by the crew) or the driver's (signed by the marshal). */
    fun slipCopy(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int, marshalCopy: Boolean): ByteArray {
        // The official card design, drawn as a picture.
        val card = SlipImage.render(context, s, marshalCopy, dots)
        return EscPos(cols, dots).center().image(card).also { card.recycle() }.left().finish().bytes()
    }

    /** The same copy in plain text (kept as a fallback). */
    fun slipCopyText(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int, marshalCopy: Boolean): ByteArray {
        val p = EscPos(cols, dots)
        val status = when {
            s.isDnf       -> "DID NOT FINISH"
            s.isJumpStart -> "JUMP START - PENALTY MAY APPLY"
            else          -> "PROVISIONAL TIME"
        }
        val time = if (s.isDnf) "DNF" else s.elapsedSeconds?.let { ResultPrinter.formatElapsed(it) } ?: "-"
        val printed = ResultPrinter.printedAt()

        fun copy(banner: String, sub: String, sign: List<String>, accept: Boolean) {
            p.center().bold(true).size(2).line(banner).size(1).bold(false).line(sub)
            p.header(context, "STAGE TIME CARD")
            p.line(listOfNotNull(s.sectionCode, s.sectionName.ifBlank { null }).joinToString(" "))
            s.distanceKm?.let { p.line("%.2f km".format(Locale.US, it)) }
            p.left().rule()
            p.center().line("CAR").bold(true).size(2).line("#${s.carNumber}").size(1).bold(false)
            p.left()
            p.pair("Driver", s.driver)
            p.pair("Co-driver", s.coDriver)
            p.pair("Class", s.carClass)
            p.rule()
            p.pair("Start", ResultPrinter.timePart(s.startTime))
            p.pair("Finish", if (s.isDnf) "-" else ResultPrinter.timePart(s.finishTime))
            p.center().line("STAGE TIME").bold(true).size(2).line(time).size(1).bold(false).left()
            s.avgSpeedKmh?.let { p.pair("Average speed", "%.1f km/h".format(Locale.US, it)) }
            p.center().bold(true).line(status).bold(false).left()
            p.rule()
            p.pair("Marshal", s.marshalName)
            p.pair("Printed", printed)
            if (accept) { p.feed(1); p.line("We accept the stage time shown above.") }
            sign.forEach { who -> p.feed(2); p.line("_".repeat(cols)); p.line(who) }
            p.feed(1).center().line("Provisional until confirmed by").line("the Clerk of the Course").left()
        }

        if (marshalCopy) copy("MARSHAL COPY", "Retain - hand to Clerk of the Course",
                              listOf("Driver signature", "Co-driver signature"), accept = true)
        else copy("DRIVER COPY", "Keep as proof of your stage time", listOf("Marshal signature"), accept = false)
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
