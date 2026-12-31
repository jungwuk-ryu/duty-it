package com.dutyit.app

import android.app.Activity
import android.app.KeyguardManager
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Makes sure that the phone's owner is there before the diary opens, over `com.dutyit.app/lock`. */
internal class LockBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val keyguard get() = activity.getSystemService(KeyguardManager::class.java)
    private var answer: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/lock").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "way" -> result.success(way)
            "unlock" -> unlock(call.arguments() ?: "", result)
            "stayOutOfRecents" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activity.setRecentsScreenshotEnabled(call.arguments<Boolean>() != true)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /**
     * What owners are asked for first. A pattern or a number does as well at any time. Null on a
     * phone without a lock.
     */
    private val way: String?
        get() {
            if (!keyguard.isDeviceSecure) return null
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || !knowsOwner()) return "screen"
            val phone = activity.packageManager
            val onlyFinger =
                phone.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT) &&
                    !phone.hasSystemFeature(PackageManager.FEATURE_FACE) &&
                    !phone.hasSystemFeature(PackageManager.FEATURE_IRIS)
            return if (onlyFinger) "finger" else "biometric"
        }

    /** Whether the owner has enrolled a finger or a face that apps may ask for. */
    @Suppress("DEPRECATION")
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun knowsOwner(): Boolean {
        val biometrics = activity.getSystemService(BiometricManager::class.java) ?: return false
        val answer =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                biometrics.canAuthenticate(Authenticators.BIOMETRIC_WEAK)
            } else {
                biometrics.canAuthenticate()
            }
        return answer == BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun unlock(title: String, result: MethodChannel.Result) {
        if (answer != null) return result.success(false)
        answer = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) ask(title) else askOnPage(title)
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun ask(title: String) = BiometricPrompt.Builder(activity)
        .setTitle(title)
        .setAllowedAuthenticators(Authenticators.BIOMETRIC_WEAK or Authenticators.DEVICE_CREDENTIAL)
        // Whoever wanted the diary open needs not say so again once their face is known.
        .setConfirmationRequired(false)
        .build()
        .authenticate(
            CancellationSignal(),
            activity.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) =
                    finish(true)

                override fun onAuthenticationError(code: Int, message: CharSequence) = finish(false)
            },
        )

    /** Before Android 11 only a page of the phone's own takes a finger and a number alike. */
    @Suppress("DEPRECATION")
    private fun askOnPage(title: String) {
        val page = keyguard.createConfirmDeviceCredentialIntent(title, null) ?: return finish(false)
        activity.startActivityForResult(page, UNLOCK)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != UNLOCK) return false
        finish(resultCode == Activity.RESULT_OK)
        return true
    }

    private fun finish(isOwner: Boolean) {
        answer?.success(isOwner)
        answer = null
    }

    private companion object {
        const val UNLOCK = 0x10CC
    }
}
