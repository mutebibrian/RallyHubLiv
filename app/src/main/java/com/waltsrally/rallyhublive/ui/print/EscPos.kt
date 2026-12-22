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
        // Blocks of up to 96 rows (about 4.6 KB): the sender writes each block in one go
        // and waits for it to print before the next, so the printer's buffer never overflows.
        for (y in 0 until h) {
            if (y % 96 == 0) {
                val band = minOf(96, h - y)
                raw(0x1D, 0x76, 0x30, 0, bytesPerRow and 0xFF, bytesPerRow shr 8, band and 0xFF, band shr 8)
            }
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
        logo(context)?.let { image(it, widthDots = (cols * 12 * 0.7).toInt()) }
        bold(true); line(title); bold(false)
    }

    /** Two copies, drawn like the official card: the marshal's (signed by the crew)
     *  and the crew's (signed by the marshal). */
    fun slip(context: Context, s: ResultPrinter.Slip, cols: Int, dots: Int): ByteArray {
        val p = EscPos(cols, dots).center()
        SlipImage.render(context, s, marshalCopy = true, width = dots).let { p.image(it); it.recycle() }
        p.feed(2).line("- - - - - tear here - - - - -").feed(3)
        SlipImage.render(context, s, marshalCopy = false, width = dots).let { p.image(it); it.recycle() }
        return p.left().finish().bytes()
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
