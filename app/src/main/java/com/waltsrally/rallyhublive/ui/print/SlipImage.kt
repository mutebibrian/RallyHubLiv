package com.waltsrally.rallyhublive.ui.print

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import com.waltsrally.rallyhublive.R
import java.util.Locale

/**
 * Draws one copy of the stage time card as a black-and-white picture, laid out like the
 * official card (the PDF from the print dialog), for printing on a thermal receipt printer.
 */
object SlipImage {

    private val SANS      = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
    private val SANS_BOLD = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
    private val ITALIC    = Typeface.create(Typeface.SANS_SERIF, Typeface.ITALIC)
    private val MONO_BOLD = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)

    /** [marshalCopy]: the copy the crew signs; otherwise the crew's copy, signed by the marshal. */
    fun render(context: Context, s: ResultPrinter.Slip, marshalCopy: Boolean, width: Int): Bitmap {
        val bmp = Bitmap.createBitmap(width, 2400, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp).apply { drawColor(Color.WHITE) }
        val m = 6f                                  // side margin
        val right = width - m
        var y = 0f

        fun paint(size: Float, tf: Typeface, spacing: Float = 0f, color: Int = Color.BLACK) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = size; typeface = tf; letterSpacing = spacing; this.color = color
            isFakeBoldText = tf === MONO_BOLD          // most phones have no bold monospace font
        }
        /** Shrinks [p] until [text] fits in [maxW]. */
        fun fit(p: Paint, text: String, maxW: Float, minSize: Float = 12f): Paint {
            while (p.measureText(text) > maxW && p.textSize > minSize) p.textSize -= 1f
            return p
        }
        fun center(text: String, p: Paint, gapAfter: Float = 0.25f) {
            fit(p, text, width - 2 * m)
            val fm = p.fontMetrics
            y += -fm.ascent
            c.drawText(text, (width - p.measureText(text)) / 2f, y, p)
            y += fm.descent + p.textSize * gapAfter
        }
        fun dashed(gap: Float = 10f) {
            y += gap
            val p = paint(1f, SANS).apply { strokeWidth = 2f }
            var x = m
            while (x < right) { c.drawLine(x, y, minOf(x + 6f, right), y, p); x += 10f }
            y += gap + 2f
        }
        fun row(label: String, value: String?, mono: Boolean = false) {
            if (value.isNullOrBlank()) return
            val lp = paint(20f, SANS)
            val vp = paint(20f, if (mono) MONO_BOLD else SANS_BOLD)
            val lw = lp.measureText(label)
            fit(vp, value, right - m - lw - 12f, 15f)
            val fm = lp.fontMetrics
            y += -fm.ascent
            c.drawText(label, m, y, lp)
            if (vp.measureText(value) <= right - m - lw - 12f) {
                c.drawText(value, right - vp.measureText(value), y, vp)
            } else {                                   // still too long: value on its own line
                y += fm.descent + 4f - vp.fontMetrics.ascent
                c.drawText(value, right - vp.measureText(value), y, fit(vp, value, right - m))
            }
            y += fm.descent + 8f
        }
        fun wrapped(text: String, p: Paint) {
            val words = text.split(' ')
            var line = ""
            for (w in words) {
                val t = if (line.isEmpty()) w else "$line $w"
                if (p.measureText(t) > width - 2 * m && line.isNotEmpty()) { center(line, p, 0.15f); line = w } else line = t
            }
            if (line.isNotEmpty()) center(line, p, 0.15f)
        }

        // ── Black banner ─────────────────────────────────────────────────────────
        val bannerTitle = if (marshalCopy) "MARSHAL COPY" else "DRIVER COPY"
        val bannerSub   = if (marshalCopy) "RETAIN — HAND TO CLERK OF THE COURSE" else "KEEP AS PROOF OF YOUR STAGE TIME"
        c.drawRect(m, 0f, right, 62f, paint(1f, SANS))
        y = 4f
        center(bannerTitle, paint(24f, SANS_BOLD, 0.15f, Color.WHITE), 0.1f)
        center(bannerSub, paint(14f, SANS_BOLD, 0.08f, Color.WHITE))
        y = 74f

        // ── Logo ─────────────────────────────────────────────────────────────────
        runCatching { BitmapFactory.decodeResource(context.resources, R.drawable.rally_hub_logo) }.getOrNull()?.let { logo ->
            val lw = width * 0.62f
            val lh = logo.height * lw / logo.width
            val left = (width - lw) / 2f
            c.drawBitmap(logo, null, Rect(left.toInt(), y.toInt(), (left + lw).toInt(), (y + lh).toInt()),
                         Paint(Paint.FILTER_BITMAP_FLAG))
            y += lh + 10f
        }

        center("STAGE TIME CARD", paint(22f, SANS_BOLD, 0.25f), 0.2f)
        // "SS1 · Lane A · 1.68 km" with the stage code in bold
        run {
            val code = s.sectionCode
            val rest = listOfNotNull(s.sectionName.ifBlank { null },
                                     s.distanceKm?.let { "%.2f km".format(Locale.US, it) })
                .joinToString(" · ").let { if (it.isEmpty()) "" else " · $it" }
            val bp = paint(20f, SANS_BOLD); val rp = paint(20f, SANS)
            while (bp.measureText(code) + rp.measureText(rest) > width - 2 * m && bp.textSize > 13f) {
                bp.textSize -= 1f; rp.textSize -= 1f
            }
            val total = bp.measureText(code) + rp.measureText(rest)
            y += -rp.fontMetrics.ascent
            val x0 = (width - total) / 2f
            c.drawText(code, x0, y, bp)
            c.drawText(rest, x0 + bp.measureText(code), y, rp)
            y += rp.fontMetrics.descent
        }
        dashed()

        // ── Car ──────────────────────────────────────────────────────────────────
        center("CAR", paint(15f, SANS_BOLD, 0.2f), 0.05f)
        center("#${s.carNumber}", paint(76f, SANS_BOLD), 0.1f)
        row("Driver", s.driver)
        row("Co-driver", s.coDriver)
        row("Class", s.carClass)
        dashed()

        // ── Times ────────────────────────────────────────────────────────────────
        row("Start", ResultPrinter.timePart(s.startTime)?.takeIf { it != "—" && it != "-" }, mono = true)
        if (!s.isDnf) row("Finish", ResultPrinter.timePart(s.finishTime)?.takeIf { it != "—" && it != "-" }, mono = true)
        y += 4f
        center("STAGE TIME", paint(15f, SANS_BOLD, 0.2f), 0.05f)
        val time = if (s.isDnf) "DNF" else s.elapsedSeconds?.let { ResultPrinter.formatElapsed(it) } ?: "—"
        center(time, paint(64f, MONO_BOLD), 0.1f)
        row("Average speed", s.avgSpeedKmh?.let { "%.1f km/h".format(Locale.US, it) })

        // ── Status box ───────────────────────────────────────────────────────────
        val status = when {
            s.isDnf       -> "DID NOT FINISH"
            s.isJumpStart -> "JUMP START — PENALTY MAY APPLY"
            else          -> "PROVISIONAL TIME"
        }
        y += 6f
        val boxTop = y
        y += 10f
        center(status, paint(20f, SANS_BOLD, 0.15f), 0f)
        y += 8f
        c.drawRect(m + 1.5f, boxTop, right - 1.5f, y, paint(1f, SANS).apply { style = Paint.Style.STROKE; strokeWidth = 3f })
        dashed()

        // ── Marshal and signatures ───────────────────────────────────────────────
        row("Marshal", s.marshalName)
        row("Printed", ResultPrinter.printedAt(), mono = true)
        val signers = if (marshalCopy) listOf("Driver signature", "Co-driver signature") else listOf("Marshal signature")
        if (marshalCopy) {
            y += 8f
            val ip = paint(18f, ITALIC)
            y += -ip.fontMetrics.ascent
            c.drawText("We accept the stage time shown above.", m, y, fit(ip, "We accept the stage time shown above.", width - 2 * m))
            y += ip.fontMetrics.descent
        }
        signers.forEach { who ->
            y += 46f
            c.drawRect(m, y, right, y + 2.5f, paint(1f, SANS))
            y += 4f
            val sp = paint(17f, SANS)
            y += -sp.fontMetrics.ascent
            c.drawText(who, m, y, sp)
            y += sp.fontMetrics.descent
        }

        // ── Footer ───────────────────────────────────────────────────────────────
        y += 14f
        wrapped("Results are provisional until confirmed by the Clerk of the Course.", paint(15f, SANS))
        center("RallyHub Live", paint(15f, SANS), 0f)
        y += 6f

        val out = Bitmap.createBitmap(bmp, 0, 0, width, minOf(bmp.height, y.toInt() + 1))
        if (out !== bmp) bmp.recycle()
        return out
    }
}
