package com.waltsrally.rallyhublive.ui.driver

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.ToneGenerator
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/**
 * Loud two-tone alarm with vibration for hazard alerts from other cars.
 * Plays on the alarm stream, so it sounds even when the ringer is silent.
 */
class AlarmPlayer(context: Context) {
    private val app = context.applicationContext
    private var track: AudioTrack? = null

    private val vibrator: Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
            (app.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        else @Suppress("DEPRECATION") (app.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)

    /** Sounds the alarm and vibrates until [stop]. */
    fun start() {
        stop()
        val pcm = alarmPcm
        val t = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(pcm.size * 2)
            .build()
        t.write(pcm, 0, pcm.size)
        t.setLoopPoints(0, pcm.size, -1)
        t.play()
        track = t

        // Buzz-pause pattern, repeating
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            vibrator?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 600, 300), 0))
        } else {
            @Suppress("DEPRECATION") vibrator?.vibrate(longArrayOf(0, 600, 300), 0)
        }
    }

    fun stop() {
        track?.let { runCatching { it.stop() }; it.release() }
        track = null
        vibrator?.cancel()
    }

    /** Short beep + buzz (non-hazard signals and countdown ticks). */
    fun chirp() {
        runCatching {
            val tg = ToneGenerator(AudioManager.STREAM_ALARM, 90)
            tg.startTone(ToneGenerator.TONE_PROP_BEEP2, 250)
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({ tg.release() }, 400)
        }
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            vibrator?.vibrate(VibrationEffect.createOneShot(250, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION") vibrator?.vibrate(250)
        }
    }

    private companion object {
        const val RATE = 22_050

        /** 1.2 s of alternating 1000 Hz / 750 Hz tones. */
        val alarmPcm: ShortArray by lazy {
            val parts = listOf(1000.0 to 0.3, 750.0 to 0.3, 1000.0 to 0.3, 750.0 to 0.3)
            val out = ArrayList<Short>()
            for ((freq, dur) in parts) {
                val n = (RATE * dur).toInt()
                for (i in 0 until n) {
                    val env = min(1.0, min(i, n - i) / 200.0)   // soften clicks
                    val v = sin(2 * PI * freq * i / RATE) * 0.9 * env
                    out.add((v * Short.MAX_VALUE).toInt().toShort())
                }
            }
            out.toShortArray()
        }
    }
}
