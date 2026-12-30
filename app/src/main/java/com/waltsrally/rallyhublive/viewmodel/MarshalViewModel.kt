package com.waltsrally.rallyhublive.viewmodel

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.waltsrally.rallyhublive.data.api.RetrofitClient
import com.waltsrally.rallyhublive.data.models.*
import com.waltsrally.rallyhublive.data.offline.OfflineStore
import com.waltsrally.rallyhublive.data.offline.PendingTime
import com.waltsrally.rallyhublive.data.offline.TimeSync
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import retrofit2.HttpException
import java.io.IOException
import java.util.Locale
import kotlin.math.abs
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Marshal screens' state. Works offline: every START / FINISH / DNF is captured on the
 * phone the instant it is tapped (outbox), shown straight away, and sent to the server
 * as soon as there is signal. Sections and car lists are cached for use with no signal.
 */
class MarshalViewModel(context: Context) : ViewModel() {

    private val store = OfflineStore(context.applicationContext)
    init { TimeSync.init(context.applicationContext) }

    /** Times captured on this phone that are not (correctly) on the server yet. */
    private val _outbox = MutableStateFlow(store.outbox())
    val outbox: StateFlow<List<PendingTime>> = _outbox

    /** false once a request fails for lack of signal; true again on the next success. */
    private val _online = MutableStateFlow(true)
    val online: StateFlow<Boolean> = _online

    private val _syncing = MutableStateFlow(false)
    val syncing: StateFlow<Boolean> = _syncing

    /** Cars as the server last reported them (before the outbox is laid over them). */
    private var serverCars: List<CarEntry> = emptyList()
    private val syncLock = Mutex()

    private val _sections = MutableStateFlow<List<RhlSection>>(emptyList())
    val sections: StateFlow<List<RhlSection>> = _sections

    private val _selectedSection = MutableStateFlow<RhlSection?>(null)
    val selectedSection: StateFlow<RhlSection?> = _selectedSection

    private val _cars = MutableStateFlow<List<CarEntry>>(emptyList())
    val cars: StateFlow<List<CarEntry>> = _cars

    // Cars that have started (startTime != null) — drives FinishMarshalScreen
    // Offline, the finish marshal can't know about new starts, so every car is listed (started ones first).
    val startedCars: StateFlow<List<CarEntry>> = combine(_cars, _online) { list, online ->
        if (online) list.filter { it.startTime != null }
        else list.sortedBy { if (it.startTime != null) 0 else 1 }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Countdown for the finish-screen auto-poll (counts 10 → 0)
    private val _pollCountdown = MutableStateFlow(10)
    val pollCountdown: StateFlow<Int> = _pollCountdown

    private var pollJob: Job? = null

    private val _results = MutableStateFlow<List<StageResult>>(emptyList())
    val results: StateFlow<List<StageResult>> = _results

    private val _board = MutableStateFlow<List<BoardEntry>>(emptyList())
    val board: StateFlow<List<BoardEntry>> = _board

    private val _loading = MutableStateFlow(false)
    val loading: StateFlow<Boolean> = _loading

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error

    private val _flashedCar = MutableStateFlow<String?>(null)
    val flashedCar: StateFlow<String?> = _flashedCar

    private val _toastMessage = MutableStateFlow<String?>(null)
    val toastMessage: StateFlow<String?> = _toastMessage

    fun init() {
        loadSections()
        startSyncLoop()
    }

    fun loadSections() {
        viewModelScope.launch {
            _loading.value = true
            try {
                val resp = RetrofitClient.api.getSections()
                markOnline()
                val secs = resp.sections ?: emptyList()
                if (secs.isNotEmpty()) {
                    _sections.value = secs
                    withContext(Dispatchers.IO) { store.saveSections(secs) }
                    if (_selectedSection.value == null) {
                        _selectedSection.value = secs.firstOrNull()
                    }
                } else if (resp.ok == false) {
                    _error.value = "Failed to load sections"
                }
            } catch (e: Exception) {
                if (isOffline(e)) {
                    markOffline()
                    val cached = withContext(Dispatchers.IO) { store.sections() }
                    if (cached.isNotEmpty()) {
                        _sections.value = cached
                        if (_selectedSection.value == null) _selectedSection.value = cached.first()
                    } else _error.value = "No signal, and no saved stages on this phone yet"
                } else _error.value = e.message
            } finally {
                _loading.value = false
            }
        }
    }

    fun selectSection(section: RhlSection) {
        _selectedSection.value = section
        _results.value = emptyList()
        loadAllCars()
    }

    fun loadAllCars() {
        val sid = _selectedSection.value?.id ?: return
        viewModelScope.launch {
            _loading.value = true
            try {
                refreshCars(sid)
            } catch (e: Exception) {
                if (isOffline(e)) {
                    markOffline()
                    if (serverCars.isEmpty() || _cars.value.isEmpty()) {
                        serverCars = withContext(Dispatchers.IO) { store.cars(sid) }.orEmpty()
                    }
                    publishCars()
                } else _error.value = e.message
            } finally {
                _loading.value = false
            }
        }
    }

    private suspend fun refreshCars(sid: Int) {
        val resp = RetrofitClient.api.getAllCars(sectionId = sid)
        markOnline()
        if (_selectedSection.value?.id != sid) return
        serverCars = resp.cars ?: emptyList()
        withContext(Dispatchers.IO) { store.saveCars(sid, serverCars) }
        publishCars()
    }

    /** Server cars with this phone's not-yet-synced times laid on top. */
    private fun publishCars() {
        val sid = _selectedSection.value?.id
        val pending = _outbox.value.filter { it.sectionId == sid && it.isWaiting }
        _cars.value = serverCars.map { car ->
            var c = car
            pending.filter { it.car == car.carNumber }.sortedBy { it.capturedAt }.forEach { p ->
                c = when (p.kind) {
                    "start"  -> if (c.startTime == null) c.copy(startTime = TimeSync.formatServer(p.capturedAt)) else c
                    "finish" -> if (c.ffId == null) c.copy(
                        ffId = "offline",
                        elapsedSeconds = TimeSync.parseServer(c.startTime)?.let { st ->
                            "%.2f".format(Locale.US, (p.capturedAt - st) / 1000.0)
                        }
                    ) else c
                    else     -> if (c.ffId == null) c.copy(ffId = "offline", isDnfRaw = "1") else c
                }
            }
            c
        }
    }

    // ── Outbox: capture now, send when there is signal ──────────────────────────

    private fun capture(kind: String, carNumber: String) {
        val section = _selectedSection.value ?: return
        val item = PendingTime(
            kind = kind, sectionId = section.id, sectionCode = section.sectionCode,
            car = carNumber, capturedAt = TimeSync.now()
        )
        updateOutbox { it + item }
        publishCars()
        viewModelScope.launch {
            _flashedCar.value = carNumber
            delay(600)
            _flashedCar.value = null
        }
        viewModelScope.launch {
            syncNow()
            if (_outbox.value.any { it.id == item.id && it.state == PendingTime.STATE_PENDING }) {
                _toastMessage.value = "No signal · car #$carNumber ${kindLabel(kind)} " +
                    "${TimeSync.formatServer(item.capturedAt).substring(11)} saved on phone, will sync"
            }
        }
    }

    private fun kindLabel(kind: String) = when (kind) { "start" -> "start"; "finish" -> "finish"; else -> "DNF" }

    private fun updateOutbox(change: (List<PendingTime>) -> List<PendingTime>) {
        val next = change(_outbox.value)
        _outbox.value = next
        store.saveOutbox(next)
    }

    private fun replace(item: PendingTime, with: PendingTime?) =
        updateOutbox { list -> list.mapNotNull { if (it.id == item.id) with else it } }

    /** Marshal removes an entry from the outbox (e.g. a refused or already-fixed time). */
    fun discardPending(id: String) {
        updateOutbox { list -> list.filterNot { it.id == id } }
        publishCars()
    }

    fun retrySyncNow() { viewModelScope.launch { syncNow(force = true) } }

    private fun startSyncLoop() {
        viewModelScope.launch {
            var tick = 0
            while (true) {
                delay(5_000)
                tick++
                val waiting = _outbox.value.any { it.state != PendingTime.STATE_CHECK }
                // Offline with nothing to send: still probe every 15 s so the banner clears.
                if (waiting) syncNow(force = tick % 3 == 0)
                else if (!_online.value && tick % 3 == 0) loadAllCars()
            }
        }
    }

    /**
     * Sends waiting times, oldest first. Stops at the first lack of signal.
     * Refused items are kept (state "error") and retried every few rounds:
     * e.g. a finish may arrive before the start marshal's own offline start has synced.
     */
    private suspend fun syncNow(force: Boolean = false) = syncLock.withLock {
        val queue = _outbox.value.filter {
            it.state == PendingTime.STATE_PENDING || (force && it.state == PendingTime.STATE_ERROR)
        }.sortedBy { it.capturedAt }
        if (queue.isEmpty()) return@withLock
        _syncing.value = true
        var sent = false
        try {
            for (item in queue) {
                try {
                    sendOne(item)
                    sent = true
                } catch (e: Exception) {
                    if (isOffline(e)) { markOffline(); break }
                    replace(item, item.copy(state = PendingTime.STATE_ERROR,
                        note = e.message ?: "Server error", attempts = item.attempts + 1))
                }
            }
        } finally {
            _syncing.value = false
        }
        _selectedSection.value?.id?.let { sid -> if (sent) runCatching { refreshCars(sid) } }
        publishCars()
    }

    private suspend fun sendOne(item: PendingTime) {
        val api = RetrofitClient.api
        val delayed = TimeSync.now() - item.capturedAt > 1_500
        val at = TimeSync.formatServer(item.capturedAt)
        val offlineFlag = if (delayed) 1 else null
        when (item.kind) {
            "start" -> {
                val resp = api.recordStart(body = RecordStartRequest(
                    sectionId = item.sectionId, carNumber = item.car,
                    startTime = at, clientTimeMs = item.capturedAt, recordedOffline = offlineFlag
                ))
                markOnline()
                if (resp.ok != true) { refused(item, resp.error); return }
                if (!delayed) TimeSync.learnZone(resp.startTime, TimeSync.now())
                val serverAt = TimeSync.parseServer(resp.startTime)
                if (serverAt != null && abs(serverAt - item.capturedAt) > 1_000) {
                    // Server stamped the sync time: put the real start back (to the second).
                    val fixed = runCatching {
                        api.setAdminStartTime(body = SetAdminStartRequest(
                            item.sectionId, item.car, TimeSync.formatServer(item.capturedAt, false).substring(11)
                        )).ok == true
                    }.getOrDefault(false)
                    if (!fixed) {
                        replace(item, item.copy(state = PendingTime.STATE_CHECK,
                            note = "Server has start ${resp.startTime?.take(19)?.drop(11)}, " +
                                   "tapped at ${at.substring(11)}. Correct it in Admin."))
                        return
                    }
                }
                replace(item, null)
            }
            else -> {
                val dnf = item.kind == "dnf"
                val (ok, err) = if (dnf) api.recordDnf(body = RecordDNFRequest(
                    sectionId = item.sectionId, carNumber = item.car,
                    finishTime = at, clientTimeMs = item.capturedAt, recordedOffline = offlineFlag
                )).let { it.ok to it.error } else api.recordTime(body = RecordTimeRequest(
                    sectionId = item.sectionId, carNumber = item.car,
                    finishTime = at, clientTimeMs = item.capturedAt, recordedOffline = offlineFlag
                )).let { it.ok to it.error }
                markOnline()
                if (ok != true) { refused(item, err); return }
                if (!dnf && delayed) {
                    // The server may have used the moment it received this instead of the tap.
                    val car = runCatching { api.getAllCars(sectionId = item.sectionId).cars }
                        .getOrNull()?.firstOrNull { it.carNumber == item.car }
                    val start = TimeSync.parseServer(car?.startTime)
                    val serverElapsed = car?.elapsedSeconds?.toDoubleOrNull()
                    if (start != null && serverElapsed != null) {
                        val expected = (item.capturedAt - start) / 1000.0
                        if (abs(serverElapsed - expected) > 1.0) {
                            replace(item, item.copy(state = PendingTime.STATE_CHECK,
                                note = "Server stage time ${"%.2f".format(Locale.US, serverElapsed)} s, but finish was " +
                                       "tapped at ${at.substring(11)} (${"%.2f".format(Locale.US, expected)} s). Correct it in Admin."))
                            return
                        }
                    }
                }
                replace(item, null)
            }
        }
    }

    private fun refused(item: PendingTime, error: String?) {
        replace(item, item.copy(state = PendingTime.STATE_ERROR,
            note = error ?: "Refused by server", attempts = item.attempts + 1))
    }

    private fun isOffline(e: Throwable): Boolean =
        e is IOException || (e is HttpException && e.code() >= 500)

    private fun markOnline() { _online.value = true }
    private fun markOffline() { _online.value = false }

    fun recordActualStart(carNumber: String) = capture("start", carNumber)

    fun setAdminStartTime(carNumber: String, timeString: String) {
        val sid = _selectedSection.value?.id ?: return
        viewModelScope.launch {
            try {
                val resp = RetrofitClient.api.setAdminStartTime(
                    body  = SetAdminStartRequest(sectionId = sid, carNumber = carNumber, startTime = timeString)
                )
                if (resp.ok == true) {
                    val set = resp.startTime?.takeIf { it.length >= 19 }?.substring(11, 19) ?: timeString
                    // Tell the crew: their app shows READY, the countdown and GO in the last minute.
                    val code = _selectedSection.value?.sectionCode.orEmpty()
                    val sent = runCatching {
                        RetrofitClient.api.sendComm(body = mapOf(
                            "message"    to "$code START TIME $set · Car #$carNumber".trim(),
                            "target"     to "specific",
                            "target_car" to carNumber,
                            "priority"   to "normal"
                        ))
                    }.getOrNull()?.let { it.ok != false && it.error == null } ?: false
                    _toastMessage.value = "✅ Car #$carNumber set to $set" + if (sent) " · sent to driver" else ""
                    loadAllCars()
                } else {
                    _error.value = resp.error ?: "Failed"
                }
            } catch (e: Exception) {
                _error.value = e.message
            }
        }
    }

    /**
     * Cancels a car's recorded start and gives it a new start time (HH:mm:ss).
     * Optionally sends the crew a COM message with the new time.
     */
    fun restartCar(carNumber: String, newTime: String, reason: String?, notifyDriver: Boolean) {
        val section = _selectedSection.value ?: return
        viewModelScope.launch {
            try {
                val resp = RetrofitClient.api.setAdminStartTime(
                    body = SetAdminStartRequest(sectionId = section.id, carNumber = carNumber, startTime = newTime)
                )
                if (resp.ok == true) {
                    var msg = "Start cancelled · car #$carNumber new start $newTime"
                    if (notifyDriver) {
                        val why = reason?.let { " ($it)" } ?: ""
                        val sent = runCatching {
                            RetrofitClient.api.sendComm(
                                body = mapOf(
                                    "message"    to "${section.sectionCode} start cancelled$why. Your NEW start time is $newTime. Car #$carNumber",
                                    "target"     to "specific",
                                    "target_car" to carNumber,
                                    "priority"   to "urgent"
                                )
                            ).ok == true
                        }.getOrDefault(false)
                        msg += if (sent) " · driver notified" else " · driver NOT notified"
                    }
                    _toastMessage.value = msg
                    loadAllCars()
                } else {
                    _error.value = resp.error ?: "Could not set the new start time"
                }
            } catch (e: Exception) {
                _error.value = e.message
            }
        }
    }

    // ── Auto-poll for finish screen ────────────────────────────────────────────

    fun startFinishPolling() {
        if (pollJob?.isActive == true) return
        pollJob = viewModelScope.launch {
            while (true) {
                for (i in 10 downTo 1) {
                    _pollCountdown.value = i
                    delay(1000)
                }
                _pollCountdown.value = 0
                loadAllCars()
                loadResults()   // times recorded elsewhere (other phone, dashboard) become printable here
                delay(100) // brief pause before resetting
                _pollCountdown.value = 10
            }
        }
    }

    fun stopFinishPolling() {
        pollJob?.cancel()
        pollJob = null
        _pollCountdown.value = 10
    }

    fun recordFinishTime(carNumber: String) = capture("finish", carNumber)

    fun recordDNF(carNumber: String) = capture("dnf", carNumber)

    fun loadResults() {
        val sid = _selectedSection.value?.id ?: return
        viewModelScope.launch {
            try {
                val resp = RetrofitClient.api.getResults(sectionId = sid)
                // server returns {times:[...]} for recent_times endpoint
                if (_selectedSection.value?.id == sid) _results.value = (resp.times ?: resp.results).orEmpty()
            } catch (e: Exception) {
                // Background refresh: keep the last results (no signal is shown by the banner)
            }
        }
    }

    /** Fetches this section's recorded times (finish timestamp, jump-start flag) for printing. */
    suspend fun fetchSectionResults(): List<StageResult> {
        val sid = _selectedSection.value?.id ?: return emptyList()
        return try {
            val resp = RetrofitClient.api.getResults(sectionId = sid)
            (resp.times ?: resp.results).orEmpty().also { _results.value = it }
        } catch (e: Exception) {
            _results.value
        }
    }

    // ── Print station (POS): finished crews on every stage ──────────────────────

    data class StationCard(val section: RhlSection, val car: CarEntry, val results: List<StageResult>)

    private val _stationCards = MutableStateFlow<List<StationCard>>(emptyList())
    val stationCards: StateFlow<List<StationCard>> = _stationCards
    private val _stationLoading = MutableStateFlow(true)
    val stationLoading: StateFlow<Boolean> = _stationLoading
    private val stationCache = mutableMapOf<Int, List<StationCard>>()
    private var stationJob: Job? = null

    /** Every 15 s, fetches each stage's cars and times, so a crew finished on any stage can be printed. */
    fun startStationPolling() {
        if (stationJob?.isActive == true) return
        stationJob = viewModelScope.launch {
            while (true) {
                refreshStation()
                for (i in 15 downTo 1) { _pollCountdown.value = i; delay(1000) }
            }
        }
    }

    fun stopStationPolling() {
        stationJob?.cancel()
        stationJob = null
    }

    fun refreshStationNow() = viewModelScope.launch { refreshStation() }

    private suspend fun refreshStation() {
        if (_sections.value.isEmpty()) {
            runCatching { RetrofitClient.api.getSections().sections }.getOrNull()
                ?.takeIf { it.isNotEmpty() }?.let { _sections.value = it }
        }
        for (sec in _sections.value) {
            try {
                val cars = RetrofitClient.api.getAllCars(sectionId = sec.id).cars.orEmpty()
                val res = RetrofitClient.api.getResults(sectionId = sec.id).let { (it.times ?: it.results).orEmpty() }
                markOnline()
                stationCache[sec.id] = finishedOnStage(sec, cars, res).map { StationCard(sec, it, res) }
            } catch (e: Exception) {
                if (isOffline(e)) { markOffline(); break }   // keep what was fetched before
            }
        }
        _stationCards.value = _sections.value.flatMap { stationCache[it.id].orEmpty() }
        _stationLoading.value = false
    }

    /** Fresh times for one stage at print time (falls back to the last ones fetched). */
    suspend fun stationResults(card: StationCard): List<StageResult> = try {
        RetrofitClient.api.getResults(sectionId = card.section.id).let { (it.times ?: it.results).orEmpty() }
    } catch (e: Exception) { card.results }

    fun loadBoard() {
        // get_board endpoint not implemented on server — use recent_times as board data
        loadResults()
    }

    fun clearToast() { _toastMessage.value = null }
    fun clearError() { _error.value = null }
}


/**
 * Every car with a time on a stage: also ones finished without a recorded start, and ones
 * timed on another phone or the dashboard that only show up in the stage results.
 */
fun finishedOnStage(section: RhlSection?, cars: List<CarEntry>, results: List<StageResult>): List<CarEntry> {
    val fromCars = cars.filter { it.hasFinished }.distinctBy { it.carNumber }
    val known = fromCars.map { it.carNumber }.toSet()
    val fromResults = results
        .filter { r ->
            val car = r.carNumber
            car != null && car !in known &&
                (r.sectionCode == null || r.sectionCode == section?.sectionCode) &&
                (r.isDnf == 1 || r.elapsedSeconds != null || r.elapsedMs != null || r.finishTime != null || r.ffTime != null)
        }
        .distinctBy { it.carNumber }
        .map { r ->
            val listed = cars.firstOrNull { it.carNumber == r.carNumber }
            CarEntry(
                carNumber      = r.carNumber!!,
                driverName     = listed?.driverName ?: r.driverName.orEmpty(),
                coDriverName   = listed?.coDriverName ?: r.coDriverName.orEmpty(),
                carClass       = listed?.carClass.orEmpty(),
                startTime      = r.startTime ?: listed?.startTime,
                ffId           = "result",
                elapsedSeconds = r.elapsedSeconds ?: r.elapsedMs?.let { (it / 1000.0).toString() },
                isDnfRaw       = if (r.isDnf == 1) "1" else null
            )
        }
    return fromCars + fromResults
}
