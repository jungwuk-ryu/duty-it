package com.dutyit.app.wake

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import kotlin.math.sqrt

/** Notices the light in the room and how the phone is moved, while a mission is on. */
internal class WakeSenses(
    context: Context,
    private val tell: (kind: String, value: Double) -> Unit,
) : SensorEventListener {
    private val sensors = context.getSystemService(SensorManager::class.java)

    private fun find(kind: String?): Sensor? = when (kind) {
        LIGHT -> sensors.getDefaultSensor(Sensor.TYPE_LIGHT)
        MOTION -> sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        else -> null
    }

    /** What this phone has. */
    val known: List<String> get() = listOf(LIGHT, MOTION).filter { find(it) != null }

    /** False where the phone cannot. Null stops it. */
    fun start(kind: String?): Boolean {
        stop()
        val sensor = find(kind) ?: return false
        return sensors.registerListener(this, sensor, OFTEN)
    }

    fun stop() = sensors.unregisterListener(this)

    override fun onSensorChanged(event: SensorEvent) = when (event.sensor.type) {
        Sensor.TYPE_LIGHT -> tell(LIGHT, event.values[0].toDouble())
        else -> {
            val (x, y, z) = event.values
            tell(MOTION, sqrt(x * x + y * y + z * z).toDouble() / SensorManager.GRAVITY_EARTH)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

    private companion object {
        /** In lux. */
        const val LIGHT = "light"

        /** How hard it is moved, against what holds it to the ground. */
        const val MOTION = "motion"

        /** Twenty-five times a second, in microseconds. */
        const val OFTEN = 40_000
    }
}
