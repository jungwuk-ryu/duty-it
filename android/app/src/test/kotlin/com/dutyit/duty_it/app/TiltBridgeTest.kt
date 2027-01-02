package com.dutyit.app

import android.view.Surface
import org.junit.Assert.assertArrayEquals
import org.junit.Test

class TiltBridgeTest {
    private val earth = 9.80665f

    /** Held so that [right] and [up] of the phone are away from the ground. */
    private fun check(right: Float, up: Float, rotation: Int, x: Double, y: Double) =
        assertArrayEquals(
            doubleArrayOf(x, y),
            pullOnScreen(right * earth, up * earth, rotation),
            1e-5,
        )

    @Test
    fun pullsDownTheScreenHoweverThePhoneStands() {
        check(0f, 1f, Surface.ROTATION_0, 0.0, 1.0)
        check(1f, 0f, Surface.ROTATION_90, 0.0, 1.0)
        check(0f, -1f, Surface.ROTATION_180, 0.0, 1.0)
        check(-1f, 0f, Surface.ROTATION_270, 0.0, 1.0)
    }

    @Test
    fun pullsToTheSideThatIsHeldDown() {
        // The right of what is on the screen is the lower one each time.
        check(-1f, 0f, Surface.ROTATION_0, 1.0, 0.0)
        check(0f, 1f, Surface.ROTATION_90, 1.0, 0.0)
        check(1f, 0f, Surface.ROTATION_180, 1.0, 0.0)
        check(0f, -1f, Surface.ROTATION_270, 1.0, 0.0)
    }

    @Test
    fun pullsNowhereOnATable() = check(0f, 0f, Surface.ROTATION_0, 0.0, 0.0)
}
