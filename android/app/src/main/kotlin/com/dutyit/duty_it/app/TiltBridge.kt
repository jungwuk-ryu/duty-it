package com.dutyit.app

import android.app.Activity
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.hypot

/**
 * Tells how the phone is held, over `com.dutyit.app/tilt`, for as long as something on the screen
 * rolls with it.
 */
internal class TiltBridge(private val activity: Activity) :
    EventChannel.StreamHandler, SensorEventListener {
    private val sensors = activity.getSystemService(SensorManager::class.java)
    private var tell: EventChannel.EventSink? = null
    private var last = FAR

    fun attach(messenger: BinaryMessenger) =
        EventChannel(messenger, "com.dutyit.app/tilt").setStreamHandler(this)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        tell = events
        last = FAR
        sensors.registerListener(this, sensor, OFTEN)
    }

    override fun onCancel(arguments: Any?) {
        sensors.unregisterListener(this)
        tell = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        val now = pullOnScreen(event.values[0], event.values[1], rotation)
        // Less than this no one would see, and the app need not wake up for it.
        if (hypot(now[0] - last[0], now[1] - last[1]) < .02) return
        last = now
        tell?.success(now)
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

    @Suppress("DEPRECATION")
    private val rotation: Int
        get() = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            activity.windowManager.defaultDisplay.rotation
        } else {
            activity.display?.rotation ?: Surface.ROTATION_0
        }

    private companion object {
        val FAR = doubleArrayOf(9.0, 9.0)

        /** Thirty times a second, in microseconds. */
        const val OFTEN = 33_000
    }
}

/**
 * To the right and down what is on the screen, in the pull of the earth. The sensor tells what
 * holds the phone up, to the right and up the phone, however that is turned.
 */
internal fun pullOnScreen(right: Float, up: Float, rotation: Int): DoubleArray {
    val x = right.toDouble() / SensorManager.GRAVITY_EARTH
    val y = up.toDouble() / SensorManager.GRAVITY_EARTH
    return when (rotation) {
        Surface.ROTATION_90 -> doubleArrayOf(y, x)
        Surface.ROTATION_180 -> doubleArrayOf(x, -y)
        Surface.ROTATION_270 -> doubleArrayOf(-y, -x)
        else -> doubleArrayOf(-x, y)
    }
}
