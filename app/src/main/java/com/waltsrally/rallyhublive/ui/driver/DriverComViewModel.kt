package com.waltsrally.rallyhublive.ui.driver

import android.Manifest
import android.annotation.SuppressLint
import android.app.Application
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.waltsrally.rallyhublive.data.api.RetrofitClient
import com.waltsrally.rallyhublive.data.models.CommItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** A COM signal from another car (or urgent message from control) shown full-screen. */
data class IncomingAlert(
    val id: Int,
    val kind: ComSignal.Kind?,      // null = message from race control
    val car: String?,
    val distanceMeters: Double?,
    val text: String
) {
    val isHazard: Boolean get() = kind?.isHazard ?: true
    val title: String
        get() {
            val c = car?.let { "CAR #$it " } ?: ""
            return when (kind) {
                ComSignal.Kind.SOS      -> "${c}SOS"
                ComSignal.Kind.DANGER   -> "${c}DANGER AHEAD"
                ComSignal.Kind.STOPPED  -> "${c}STOPPED AHEAD"
                ComSignal.Kind.OVERTAKE -> "${c}WANTS TO OVERTAKE"
                ComSignal.Kind.OK       -> "${c}ALL CLEAR"
                null                    -> "RACE CONTROL"
            }
        }
}

/**
 * Driver COM box: sends signals with GPS, listens for signals from other cars,
 * sounds the alarm for hazards ahead, and detects when our own car stops on stage.
 * Same behaviour as the iOS app.
 */
class DriverComViewModel(app: Application) : AndroidViewModel(app) {

    companion object {
        const val ALERT_RADIUS_M = 500.0
        private const val POLL_MS = 2_000L
    }

    private val alarm = AlarmPlayer(app)
    private val locationManager = app.getSystemService(LocationManager::class.java)

    private val _location = MutableStateFlow<Location?>(null)
    val location: StateFlow<Location?> = _location

    private val _incoming = MutableStateFlow<IncomingAlert?>(null)
    val incoming: StateFlow<IncomingAlert?> = _incoming

    private val _stageMode = MutableStateFlow(false)
    val stageMode: StateFlow<Boolean> = _stageMode

    /** Seconds left before an automatic CAR STOPPED alert is sent (null = no countdown). */
    private val _stopCountdown = MutableStateFlow<Int?>(null)
    val stopCountdown: StateFlow<Int?> = _stopCountdown

    private val _lastSent = MutableStateFlow("")
    val lastSent: StateFlow<String> = _lastSent

    private var myCar: String? = null
    private var pollJob: Job? = null
    private var lastCommId = 0
    private var commsPrimed = false

    private var wasMovingFast = false
    private var stillSince: Long? = null
    private var stoppedSent = false
    private var countdownJob: Job? = null

    private val listener = LocationListener { onLocation(it) }
    private var listening = false

    fun start(car: String?) {
        myCar = car
        if (pollJob?.isActive != true) {
            pollJob = viewModelScope.launch {
                while (isActive) {
                    pollComms()
                    delay(POLL_MS)
                }
            }
        }
        startLocation()
    }

    fun stop() {
        pollJob?.cancel(); pollJob = null
        stopLocation()
        setStageMode(false)
        alarm.stop()
    }

    override fun onCleared() {
        stop()
        super.onCleared()
    }

    // ── Location ──────────────────────────────────────────────────────────────

    fun hasLocationPermission(): Boolean =
        ContextCompat.checkSelfPermission(getApplication(), Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    @SuppressLint("MissingPermission")
    fun startLocation() {
        if (listening || !hasLocationPermission() || locationManager == null) return
        runCatching {
            locationManager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1_000L, 0f, listener, Looper.getMainLooper())
            listening = true
            locationManager.getLastKnownLocation(LocationManager.GPS_PROVIDER)?.let { _location.value = it }
        }
    }

    private fun stopLocation() {
        if (listening) runCatching { locationManager?.removeUpdates(listener) }
        listening = false
    }

    private fun onLocation(l: Location) {
        _location.value = l
        detectStop(l)
    }

    // ── Sending ───────────────────────────────────────────────────────────────

    fun send(kind: ComSignal.Kind) {
        viewModelScope.launch { sendSignal(kind) }
    }

    private suspend fun sendSignal(kind: ComSignal.Kind): Boolean {
        val loc = _location.value
        val signal = ComSignal(kind, myCar, loc?.latitude, loc?.longitude)
        return try {
            val r = RetrofitClient.api.sendComm(
                body = mapOf(
                    "message"  to signal.messageText,
                    "target"   to "all",
                    "priority" to kind.priority
                )
            )
            val ok = r.ok != false && r.error == null
            _lastSent.value = if (ok) "${kind.headline} sent" else "Not sent: ${r.error ?: "server error"}"
            ok
        } catch (e: Exception) {
            _lastSent.value = "Not sent: ${e.message}"
            false
        }
    }

    // ── Receiving ─────────────────────────────────────────────────────────────

    private suspend fun pollComms() {
        try {
            val new = RetrofitClient.api.getComms(since = lastCommId).comms.orEmpty()
            // The first load is history: remember where it ends but don't alarm for it.
            val fresh = if (commsPrimed) new.filter { it.id > lastCommId } else emptyList()
            new.maxOfOrNull { it.id }?.let { if (it > lastCommId) lastCommId = it }
            commsPrimed = true
            fresh.sortedBy { it.id }.forEach { handleIncoming(it) }
        } catch (_: Exception) { }
    }

    private fun handleIncoming(c: CommItem) {
        val sig = ComSignal.parse(c.message)
        if (sig == null) {
            if (c.priority == "urgent") present(IncomingAlert(c.id, null, null, null, c.message))
            return
        }
        if (sig.car != null && sig.car == myCar) return   // our own signal

        var distance: Double? = null
        var relevant = true
        val me = _location.value
        if (me != null && sig.lat != null && sig.lon != null) {
            val out = FloatArray(1)
            Location.distanceBetween(me.latitude, me.longitude, sig.lat, sig.lon, out)
            val d = out[0].toDouble()
            distance = d
            val ahead = isAhead(me, sig.lat, sig.lon)
            relevant = when (sig.kind) {
                ComSignal.Kind.SOS, ComSignal.Kind.DANGER, ComSignal.Kind.STOPPED ->
                    d <= ALERT_RADIUS_M && ahead          // hazard in front of us
                ComSignal.Kind.OVERTAKE -> d <= ALERT_RADIUS_M && !ahead   // car behind wants to pass
                ComSignal.Kind.OK -> d <= ALERT_RADIUS_M || _incoming.value?.car == sig.car
            }
        }
        if (relevant) present(IncomingAlert(c.id, sig.kind, sig.car, distance, c.message))
    }

    /** True when the target is roughly in front of us (±90° of travel). Stationary: can't tell, so yes. */
    private fun isAhead(me: Location, lat: Double, lon: Double): Boolean {
        if (!me.hasBearing() || !me.hasSpeed() || me.speed <= 2f) return true
        return headingDifference(me.bearing.toDouble(), bearingDegrees(me.latitude, me.longitude, lat, lon)) <= 90
    }

    private fun present(a: IncomingAlert) {
        _incoming.value = a
        when {
            a.kind == ComSignal.Kind.OK -> { alarm.stop(); alarm.chirp() }
            a.isHazard                  -> alarm.start()
            else                        -> alarm.chirp()
        }
    }

    fun acknowledge() {
        alarm.stop()
        _incoming.value = null
    }

    // ── Stopped-car detection (stage mode only) ───────────────────────────────

    fun setStageMode(on: Boolean) {
        _stageMode.value = on
        if (!on) {
            countdownJob?.cancel(); countdownJob = null
            _stopCountdown.value = null
            stillSince = null; wasMovingFast = false; stoppedSent = false
        }
    }

    private fun detectStop(l: Location) {
        if (!_stageMode.value || !l.hasSpeed()) return
        val kmh = l.speed * 3.6

        if (kmh > 25) {
            wasMovingFast = true
            stillSince = null
            if (_stopCountdown.value != null) cancelStopCountdown()
            if (stoppedSent) {
                // Moving again after a stop alert: tell the cars behind it's clear.
                stoppedSent = false
                send(ComSignal.Kind.OK)
            }
            return
        }
        if (!wasMovingFast || stoppedSent || _stopCountdown.value != null) return
        if (kmh < 3) {
            val since = stillSince
            if (since == null) stillSince = l.time
            else if (l.time - since >= 15_000) beginStopCountdown()
        } else {
            stillSince = null
        }
    }

    private fun beginStopCountdown() {
        _stopCountdown.value = 10
        alarm.chirp()
        countdownJob = viewModelScope.launch {
            while (true) {
                val left = _stopCountdown.value ?: return@launch
                if (left <= 0) break
                delay(1_000)
                _stopCountdown.value = left - 1
                alarm.chirp()
            }
            _stopCountdown.value = null
            stoppedSent = true
            sendSignal(ComSignal.Kind.STOPPED)
        }
    }

    /** Driver tapped "I'm OK": no alert. Detection re-arms once the car is moving again. */
    fun cancelStopCountdown() {
        countdownJob?.cancel(); countdownJob = null
        _stopCountdown.value = null
        stillSince = null
        wasMovingFast = false
    }

    /** Driver tapped "Send now" during the countdown. */
    fun sendStoppedNow() {
        countdownJob?.cancel(); countdownJob = null
        _stopCountdown.value = null
        stoppedSent = true
        send(ComSignal.Kind.STOPPED)
    }
}
