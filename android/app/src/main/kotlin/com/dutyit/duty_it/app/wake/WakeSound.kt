package com.dutyit.app.wake

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import java.io.IOException
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * The sound the phone has for its alarms, louder by and by, and the buzzing with it. Where that one
 * cannot be played, or is set to none, it plays a chime of its own.
 */
internal class WakeSound(private val context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    @Suppress("DEPRECATION") // The new one finds the same.
    private val vibrator = context.getSystemService(Vibrator::class.java)
    private var player: MediaPlayer? = null
    private var chime: AudioTrack? = null
    private var focus: AudioFocusRequest? = null
    private var level = 0f

    /** Whether it was started and not stopped since. */
    var isOn = false
        private set

    /** Whoever is on the phone has it at their ear. */
    private val isInCall
        get() = audio.mode == AudioManager.MODE_IN_CALL || audio.mode == AudioManager.MODE_IN_COMMUNICATION

    /** Only buzzes for [softMillis], then sounds as well. */
    fun start(softMillis: Long) {
        stop()
        isOn = true
        buzz()
        handler.postDelayed(::sound, softMillis)
    }

    /** As low as it may be while someone does what turns it off. */
    fun hush() {
        handler.removeCallbacksAndMessages(null)
        vibrator?.cancel()
        setLevel(HUSHED)
    }

    fun stop() {
        isOn = false
        handler.removeCallbacksAndMessages(null)
        vibrator?.cancel()
        player?.release()
        player = null
        chime?.release()
        chime = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus?.let(audio::abandonAudioFocusRequest)
            focus = null
        }
    }

    private fun sound() {
        level = if (isInCall) HUSHED else QUIETEST
        takeFocus()
        play(RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_ALARM))
        handler.postDelayed(::rise, STEP)
    }

    /** Has music and the like pause. */
    private fun takeFocus() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(attributes).build().also(audio::requestAudioFocus)
    }

    private fun play(tone: Uri?) {
        if (tone == null) return playChime()
        val player = MediaPlayer()
        this.player = player
        fun giveUp() {
            if (this.player !== player) return
            player.release()
            this.player = null
            playChime()
        }
        // It may lie on a card that is gone, or be out of reach until the phone is unlocked.
        val patience = Runnable { giveUp() }
        try {
            player.setAudioAttributes(attributes)
            player.setDataSource(context, tone)
            player.isLooping = true
            player.setOnPreparedListener {
                handler.removeCallbacks(patience)
                it.setVolume(level, level)
                it.start()
            }
            player.setOnErrorListener { _, _, _ ->
                handler.removeCallbacks(patience)
                giveUp()
                true
            }
            player.prepareAsync()
            handler.postDelayed(patience, PATIENCE)
        } catch (_: IOException) {
            giveUp()
        } catch (_: RuntimeException) {
            giveUp()
        }
    }

    private fun playChime() {
        val samples = WakeChime.samples
        chime = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(
                AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(WakeChime.RATE).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(samples.size * 2)
            .build().apply {
                write(samples, 0, samples.size)
                setLoopPoints(0, samples.size, -1)
                setVolume(level)
                play()
            }
    }

    private fun rise() {
        setLevel(if (isInCall) HUSHED else min(1f, level + LOUDER))
        handler.postDelayed(::rise, STEP)
    }

    private fun setLevel(next: Float) {
        level = next
        player?.setVolume(next, next)
        chime?.setVolume(next)
    }

    private fun buzz() {
        val vibrator = vibrator?.takeIf(Vibrator::hasVibrator) ?: return
        val pattern = longArrayOf(0, 700, 800)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, 0, attributes)
        } else {
            @Suppress("DEPRECATION") // As the clock of the phone does it.
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0), attributes)
        }
    }

    private companion object {
        const val QUIETEST = .2f
        const val HUSHED = .1f
        const val LOUDER = .05f
        const val STEP = 2_000L
        const val PATIENCE = 3_000L
    }
}

/** Four soft notes that go up. */
internal object WakeChime {
    const val RATE = 22_050
    private const val SECONDS = 1.9
    private val steps = intArrayOf(0, 7, 4, 12)

    val samples: ShortArray by lazy {
        val sum = DoubleArray((RATE * SECONDS).toInt())
        for ((index, step) in steps.withIndex()) {
            val pitch = 523.25 * 2.0.pow(step / 12.0)
            val from = ((.02 + index * .2) * RATE).toInt()
            for (at in 0 until minOf(RATE, sum.size - from)) {
                val time = at.toDouble() / RATE
                val swell = min(1.0, time / .015) * exp(-5 * time)
                // A triangle: rounder than a square, and still heard through a pillow.
                sum[from + at] += swell * 2 / PI * asin(sin(2 * PI * pitch * time))
            }
        }
        val loudest = sum.maxOf { abs(it) }
        ShortArray(sum.size) { (sum[it] / loudest * Short.MAX_VALUE * .95).toInt().toShort() }
    }
}
