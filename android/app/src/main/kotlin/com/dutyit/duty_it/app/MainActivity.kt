package com.dutyit.app

import android.content.Intent
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.view.View
import com.dutyit.app.wake.WakeActivity
import com.dutyit.app.wake.WakeBridge
import com.dutyit.app.wake.WakePhase
import com.dutyit.app.wake.WakeService
import com.dutyit.app.widgets.WidgetBridge
import com.dutyit.app.widgets.Widgets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val pictures by lazy { PictureBridge(this) }
    private val lock by lazy { LockBridge(this) }
    private val contacts by lazy { ContactBridge(this) }
    private var wake: WakeBridge? = null
    private val showRinging = {
        if (WakeService.ringing?.phase == WakePhase.SOUNDING) WakeActivity.show(this)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // The phone closed the app and now brings it back, with the link or push it was first
        // opened by. That has been opened; a new one comes through onNewIntent.
        if (savedInstanceState != null) intent = Intent(this, javaClass)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        WidgetBridge(applicationContext).attach(messenger)
        DeviceBridge(applicationContext).attach(messenger)
        CalendarBridge(applicationContext).attach(messenger)
        SafeBridge(applicationContext).attach(messenger)
        FileBridge(applicationContext).attach(messenger)
        TiltBridge(this).attach(messenger)
        pictures.attach(messenger)
        lock.attach(messenger)
        contacts.attach(messenger)
        wake = WakeBridge(this, isApp = true).also { it.attach(messenger) }
        MethodChannel(messenger, "com.dutyit.app/pip").setMethodCallHandler { call, result ->
            when (call.method) {
                "keepClear" -> {
                    keepClear(call.arguments())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        wake?.detach()
        wake = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        // Whoever opens the app while an alarm rings is looking for the way to turn it off.
        WakeActivity.show(this)
        // Over what is being done on the phone the system shows no more than a notification.
        WakeService.watchers += showRinging
        WakeService.onShown(this)
    }

    /**
     * Asks the system to keep videos that other apps play in picture in picture off [bar], which
     * Flutter draws at the bottom. Android takes such requests from 13 on, but since 16 QPR2 its
     * rewritten picture in picture heeds them only on TVs.
     */
    private fun keepClear(bar: Map<String, Double>?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val view = findViewById<View>(FLUTTER_VIEW_ID) ?: return
        view.preferKeepClearRects = if (bar == null) emptyList() else {
            val density = resources.displayMetrics.density
            val (x, y, width, height) = listOf("x", "y", "width", "height")
                .map { (bar.getValue(it) * density).roundToInt() }
            listOf(Rect(x, y, x + width, y + height))
        }
    }

    @Deprecated("FlutterActivity has no other way to be told")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (pictures.onActivityResult(requestCode, resultCode, data)) return
        if (lock.onActivityResult(requestCode, resultCode)) return
        if (contacts.onActivityResult(requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onStop() {
        WakeService.watchers -= showRinging
        super.onStop()
        WakeService.onHidden(this)
        // On the way to the home screen. The phone may have held back an update to save power, and
        // says nothing to a closed app about a new text size.
        Widgets.later(this) { refresh() }
    }
}
