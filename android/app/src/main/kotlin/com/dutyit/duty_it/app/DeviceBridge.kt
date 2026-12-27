package com.dutyit.app

import android.content.Context
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * Tells the Flutter app which phone it runs on, for the account's list of signed-in devices, over
 * `com.dutyit.app/device`.
 */
internal class DeviceBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/device").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "describe") return result.notImplemented()
        val key = try {
            key()
        } catch (_: IOException) {
            return result.success(null)
        }
        result.success(mapOf("key" to key, "name" to name, "isTablet" to isTablet))
    }

    /**
     * Made once and kept where backups do not look: put onto another phone, it would let the two
     * pass for one.
     */
    private fun key(): String {
        val file = File(context.noBackupFilesDir, "device-key")
        if (file.exists()) file.readText().takeIf(String::isNotBlank)?.let { return it }
        return UUID.randomUUID().toString().also(file::writeText)
    }

    /** What the phone's settings call it, such as Galaxy S24. */
    private val name: String
        get() = (
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) null
            else Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
        )?.takeIf(String::isNotBlank) ?: Build.MODEL

    /** One that folds is as wide as a tablet when open, and still a phone. */
    private val isTablet: Boolean
        get() = context.resources.configuration.smallestScreenWidthDp >= 600 &&
            !context.packageManager.hasSystemFeature("android.hardware.sensor.hinge_angle")
}
