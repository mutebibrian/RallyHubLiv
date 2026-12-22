package com.waltsrally.rallyhublive.data.offline

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Keeps the phone's idea of "now" in step with the server clock, so a time
 * captured offline lines up with times the server stamps itself.
 *
 * Every server reply carries an HTTP Date header (1 s resolution). Each reply
 * bounds the clock offset:  date - received  <=  offset  <  date + 1 s - sent.
 * Many replies narrow the window; we use its middle.
 *
 * The server writes times in its own local time zone. Its UTC offset is learned
 * from replies that echo a fresh server timestamp (record_start).
 */
object TimeSync {
    private const val PREFS = "rhl_time_sync"

    @Volatile private var lower = Long.MIN_VALUE
    @Volatile private var upper = Long.MAX_VALUE
    @Volatile var offsetMs: Long = 0L; private set
    @Volatile var hasSample = false; private set
    /** Server local time minus UTC, in minutes; null until learned (phone zone is used then). */
    @Volatile var serverZoneMinutes: Int? = null; private set

    private var prefs: android.content.SharedPreferences? = null

    fun init(context: Context) {
        if (prefs != null) return
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).also { p ->
            if (p.contains("offset")) { offsetMs = p.getLong("offset", 0L); hasSample = true }
            if (p.contains("zone")) serverZoneMinutes = p.getInt("zone", 0)
        }
    }

    /** Server-clock "now" in epoch ms. */
    fun now(): Long = System.currentTimeMillis() + offsetMs

    private val httpDate = SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss zzz", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("GMT")
    }

    @Synchronized
    fun onResponse(dateHeader: String?, sentAt: Long, receivedAt: Long) {
        val date = runCatching { httpDate.parse(dateHeader ?: return)?.time }.getOrNull() ?: return
        if (receivedAt - sentAt > 5_000) return               // too slow to be useful
        val lo = date - receivedAt
        val hi = date + 1_000 - sentAt
        if (lo > upper || hi < lower) { lower = lo; upper = hi } // clock changed: start again
        else { lower = maxOf(lower, lo); upper = minOf(upper, hi) }
        offsetMs = (lower + upper) / 2
        hasSample = true
        prefs?.edit()?.putLong("offset", offsetMs)?.apply()
    }

    /** Learn the server's zone from a server-local timestamp taken "just now". */
    fun learnZone(serverLocal: String?, atServerUtcMs: Long) {
        val asUtc = parseLocal(serverLocal, 0) ?: return
        val minutes = Math.round((asUtc - atServerUtcMs) / 60_000.0 / 15.0).toInt() * 15
        if (minutes < -14 * 60 || minutes > 14 * 60) return
        serverZoneMinutes = minutes
        prefs?.edit()?.putInt("zone", minutes)?.apply()
    }

    private fun zoneMinutesAt(epochMs: Long): Int =
        serverZoneMinutes ?: (TimeZone.getDefault().getOffset(epochMs) / 60_000)

    /** Epoch ms → server-local "yyyy-MM-dd HH:mm:ss.SS". */
    fun formatServer(epochMs: Long, withFraction: Boolean = true): String {
        val f = SimpleDateFormat(if (withFraction) "yyyy-MM-dd HH:mm:ss.SSS" else "yyyy-MM-dd HH:mm:ss", Locale.US)
        f.timeZone = TimeZone.getTimeZone("UTC")
        val s = f.format(Date(epochMs + zoneMinutesAt(epochMs) * 60_000L))
        return if (withFraction) s.dropLast(1) else s   // hundredths
    }

    /** Server-local "yyyy-MM-dd HH:mm:ss[.ff]" → epoch ms. */
    fun parseServer(s: String?): Long? {
        val asUtc = parseLocal(s, 0) ?: return null
        return asUtc - zoneMinutesAt(asUtc) * 60_000L
    }

    private fun parseLocal(s: String?, zoneMinutes: Int): Long? {
        if (s == null || s.length < 19) return null
        val f = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
        f.timeZone = TimeZone.getTimeZone("UTC")
        val base = runCatching { f.parse(s.substring(0, 19).replace('T', ' '))?.time }.getOrNull() ?: return null
        val frac = s.substringAfter('.', "").takeWhile { it.isDigit() }.take(3).padEnd(3, '0')
        return base + (frac.toLongOrNull() ?: 0L) - zoneMinutes * 60_000L
    }
}
