package com.waltsrally.rallyhublive.data.offline

import android.content.Context
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import com.waltsrally.rallyhublive.data.models.CarEntry
import com.waltsrally.rallyhublive.data.models.RhlSection
import java.io.File
import java.util.UUID

/** A time the marshal captured on the phone, waiting to reach the server. */
data class PendingTime(
    val id: String = UUID.randomUUID().toString(),
    val kind: String,            // "start", "finish" or "dnf"
    val sectionId: Int,
    val sectionCode: String,
    val car: String,
    val capturedAt: Long,        // server-clock epoch ms at the moment of the tap
    val state: String = STATE_PENDING,
    val note: String? = null,
    val attempts: Int = 0
) {
    companion object {
        const val STATE_PENDING = "pending"   // not on the server yet
        const val STATE_ERROR   = "error"     // server refused it; retried, marshal can discard
        const val STATE_CHECK   = "check"     // on the server, but the time there needs checking
    }
    val isWaiting get() = state != STATE_CHECK
}

/**
 * Everything the marshal app keeps on the phone so it works with no signal:
 * the outbox of captured times, and the last known sections and car lists.
 * Written to app storage as JSON, so it survives the app being closed.
 */
class OfflineStore(context: Context) {
    private val dir = File(context.filesDir, "offline").apply { mkdirs() }
    private val gson = Gson()

    private inline fun <reified T> read(name: String): T? = runCatching {
        val f = File(dir, name)
        if (!f.exists()) null else gson.fromJson<T>(f.readText(), object : TypeToken<T>() {}.type)
    }.getOrNull()

    private fun write(name: String, value: Any) {
        val tmp = File(dir, "$name.tmp")
        tmp.writeText(gson.toJson(value))
        tmp.renameTo(File(dir, name))
    }

    @Synchronized fun outbox(): List<PendingTime> = read<List<PendingTime>>("outbox.json").orEmpty()
    @Synchronized fun saveOutbox(items: List<PendingTime>) = write("outbox.json", items)

    @Synchronized fun sections(): List<RhlSection> =
        read<List<com.waltsrally.rallyhublive.data.models.RhlSectionRaw?>>("sections.json").orEmpty().mapNotNull { it?.toSection() }
    @Synchronized fun saveSections(list: List<RhlSection>) = write("sections.json", list)

    @Synchronized fun cars(sectionId: Int): List<CarEntry>? =
        read<List<com.waltsrally.rallyhublive.data.models.CarEntryRaw?>>("cars_$sectionId.json")?.mapNotNull { it?.toEntry() }
    @Synchronized fun saveCars(sectionId: Int, list: List<CarEntry>) = write("cars_$sectionId.json", list)
}
