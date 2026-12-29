package com.dutyit.app.wake

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.UserManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint

/**
 * Runs the app without any page, for as long as it takes to tell the account that they are up, or
 * to hear that they turned it off elsewhere. The people who wait for that would otherwise call
 * someone who is on the way to work.
 */
internal object WakeCourier {
    private const val LONGEST = 30_000L
    private val handler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var onBack: (() -> Unit)? = null

    val isOnItsWay: Boolean get() = engine != null

    /** False where there is nothing to wait for. */
    fun send(context: Context, onBack: () -> Unit): Boolean {
        if (WakeBridge.isAppThere || isOnItsWay || !context.getSystemService(UserManager::class.java).isUserUnlocked) return false
        val engine = FlutterEngine(context)
        this.engine = engine
        this.onBack = onBack
        WakeBridge(context, onDone = ::comeBack).attach(engine.dartExecutor.binaryMessenger)
        engine.dartExecutor.executeDartEntrypoint(
            DartEntrypoint(FlutterInjector.instance().flutterLoader().findAppBundlePath(), "wakeCourier"),
        )
        handler.postDelayed(::comeBack, LONGEST)
        return true
    }

    /** An answer of theirs may have got lost on its way. */
    fun tell(context: Context) {
        if (WakeBridge.isAppThere) WakeService.tell() else send(context.applicationContext) {}
    }

    /** The account says that they got up on another of their devices, maybe for what rings here. */
    fun hear(context: Context) {
        if (WakeService.ringing == null) return
        if (WakeBridge.isAppThere) WakeBridge.askApp() else send(context.applicationContext) {}
    }

    private fun comeBack() {
        handler.removeCallbacksAndMessages(null)
        // It cannot go from inside its own call.
        handler.post {
            engine?.destroy()
            engine = null
            onBack?.invoke()
            onBack = null
        }
    }
}
