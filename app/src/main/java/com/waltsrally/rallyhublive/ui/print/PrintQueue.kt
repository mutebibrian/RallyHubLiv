package com.waltsrally.rallyhublive.ui.print

import android.content.Context

/**
 * Which crews finished on this phone and still need their time card printed.
 * Kept on the phone (per stage), so the list survives the app being closed.
 */
object PrintQueue {
    private const val PREFS = "rhl_print_queue"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun get(c: Context, key: String) = prefs(c).getStringSet(key, emptySet())!!.toSet()
    private fun put(c: Context, key: String, v: Set<String>) = prefs(c).edit().putStringSet(key, v).apply()

    /** Car finished (or DNF) here: its time card is now waiting to be printed. */
    fun finishedHere(c: Context, sectionId: Int, car: String) {
        put(c, "waiting_$sectionId", get(c, "waiting_$sectionId") + car)
    }

    fun waiting(c: Context, sectionId: Int): Set<String> = get(c, "waiting_$sectionId")
    fun printed(c: Context, sectionId: Int): Set<String> = get(c, "printed_$sectionId")
    /** Cards the marshal chose not to print (✕). */
    fun skipped(c: Context, sectionId: Int): Set<String> = get(c, "skipped_$sectionId")

    /** Printed (or skipped): off the waiting list, marked as printed. */
    fun done(c: Context, sectionId: Int, car: String, printed: Boolean = true) {
        put(c, "waiting_$sectionId", get(c, "waiting_$sectionId") - car)
        if (printed) put(c, "printed_$sectionId", get(c, "printed_$sectionId") + car)
        else put(c, "skipped_$sectionId", get(c, "skipped_$sectionId") + car)
    }

    /** Print station: the Finish tab only lists finished crews to print (no FINISH/DNF buttons).
     *  On by default on a terminal set to its built-in printer. */
    fun printStation(c: Context): Boolean = prefs(c).getBoolean("station",
        ThermalPrinter.settings(c).mode == ThermalPrinter.Mode.SERIAL)
    fun setPrintStation(c: Context, on: Boolean) = prefs(c).edit().putBoolean("station", on).apply()

    fun autoPrint(c: Context): Boolean = prefs(c).getBoolean("auto", false)
    fun setAutoPrint(c: Context, on: Boolean) = prefs(c).edit().putBoolean("auto", on).apply()
}
