package com.waltsrally.rallyhublive.ui.driver

import java.util.Locale
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

/**
 * A COM box signal sent between cars and race control.
 *
 * It travels through the existing COM message API as readable text, so the
 * control-centre dashboard shows it as is, and the apps parse it back:
 *     "SOS — EMERGENCY · CAR #27 · GPS 0.347612,32.582511"
 * Same format as the iOS app.
 */
data class ComSignal(val kind: Kind, val car: String?, val lat: Double?, val lon: Double?) {

    enum class Kind(val headline: String, val priority: String) {
        SOS("SOS — EMERGENCY", "urgent"),
        DANGER("DANGER — HAZARD AHEAD", "urgent"),
        STOPPED("CAR STOPPED ON STAGE", "urgent"),
        OVERTAKE("OVERTAKE REQUEST", "normal"),
        OK("OK / QUIT — ALL CLEAR", "normal");

        /** Warnings that put following cars at risk: these sound the alarm. */
        val isHazard: Boolean get() = this == SOS || this == DANGER || this == STOPPED
    }

    val messageText: String
        get() = buildList {
            add(kind.headline)
            car?.let { add("CAR #$it") }
            if (lat != null && lon != null) add(String.format(Locale.US, "GPS %.6f,%.6f", lat, lon))
        }.joinToString(" · ")

    companion object {
        private val CAR = Regex("""CAR #([A-Z0-9-]+)""")
        private val GPS = Regex("""GPS (-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)""")

        /** Reads a COM message back into a signal; null for ordinary messages. */
        fun parse(text: String): ComSignal? {
            val upper = text.uppercase(Locale.ROOT)
            val kind = Kind.entries.firstOrNull { upper.startsWith(it.headline) } ?: return null
            val car = CAR.find(upper)?.groupValues?.get(1)
            val gps = GPS.find(upper)
            return ComSignal(
                kind = kind,
                car  = car,
                lat  = gps?.groupValues?.get(1)?.toDoubleOrNull(),
                lon  = gps?.groupValues?.get(2)?.toDoubleOrNull()
            )
        }
    }
}

/** Bearing in degrees (0 = north) from one point to another. */
fun bearingDegrees(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
    val p1 = Math.toRadians(lat1); val p2 = Math.toRadians(lat2)
    val dl = Math.toRadians(lon2 - lon1)
    val y = sin(dl) * cos(p2)
    val x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
    return (Math.toDegrees(atan2(y, x)) + 360) % 360
}

/** Smallest difference between two headings, 0…180 degrees. */
fun headingDifference(a: Double, b: Double): Double {
    val d = abs(a - b) % 360
    return if (d > 180) 360 - d else d
}
