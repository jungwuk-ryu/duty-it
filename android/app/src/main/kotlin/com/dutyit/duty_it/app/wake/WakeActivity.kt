package com.dutyit.app.wake

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import com.dutyit.app.MainActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.util.GeneratedPluginRegister
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener

/**
 * The page of an alarm that rings. Flutter draws it in an engine of its own, so that nothing else of
 * the app is to be seen on a phone nobody unlocked.
 */
class WakeActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var bridge: WakeBridge? = null
    private var isDrawn = false
    private val drawn = object : FlutterUiDisplayListener {
        override fun onFlutterUiDisplayed() {
            isDrawn = true
        }

        override fun onFlutterUiNoLongerDisplayed() = Unit
    }

    private val watcher = ::keepDisplayOn

    override fun getDartEntrypointFunctionName(): String = "wakeMain"

    override fun onCreate(savedInstanceState: Bundle?) {
        showOverLock()
        WakeService.watchers += watcher
        if (savedInstanceState == null) begin(intent)
        super.onCreate(savedInstanceState)
        // Brought back from the recent apps, long after it rang.
        if (WakeService.ringing == null) return finishAndRemoveTask()
        // Someone has to be able to turn it off, whatever became of Flutter.
        handler.postDelayed({ if (!isDrawn) leave() }, PATIENCE)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        begin(intent)
    }

    /** The button of the notice says what it takes to turn it off, and leads right there. */
    private fun begin(intent: Intent) {
        if (intent.getBooleanExtra(BEGINS, false)) WakeService.hush()
    }

    /** Flutter has nothing to show. That is fine, unless something does ring. */
    private fun leave() {
        if (WakeService.ringing != null) startActivity(Intent(this, WakePlainActivity::class.java))
        finishAndRemoveTask()
    }

    /** Whoever leaves the page while it is quiet wants to do something else until it rings again. */
    override fun onPause() {
        super.onPause()
        if (isFinishing) left = WakeService.ringing
    }

    /** Without the plugins: the page needs none of them to be there, and has to be there soon. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        flutterEngine.renderer.addIsDisplayingFlutterUiListener(drawn)
        bridge = WakeBridge(
            this,
            onPlugins = { GeneratedPluginRegister.registerGeneratedPlugins(flutterEngine) },
            onOpen = ::openApp,
            onDone = ::leave,
        ).also { it.attach(flutterEngine.dartExecutor.binaryMessenger) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.detach()
        bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** The rest of the app lies behind the lock. */
    private fun openApp(link: String?) {
        val page = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (link != null) page.setAction(Intent.ACTION_VIEW).data = Uri.parse(link)
        fun go() {
            startActivity(page)
            finishAndRemoveTask()
        }
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !keyguard.isKeyguardLocked) return go()
        keyguard.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
            },
        )
    }

    override fun onStart() {
        super.onStart()
        WakeService.onShown(this)
    }

    /** Once it is off, nobody wants to find it over the lock screen again. */
    override fun onStop() {
        super.onStop()
        WakeService.onHidden(this)
        if (WakeService.ringing == null) finishAndRemoveTask()
    }

    override fun onDestroy() {
        WakeService.watchers -= watcher
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    companion object {
        const val BEGINS = "begins"
        private const val PATIENCE = 8_000L

        private var left: Ringing? = null

        /** Shows the page of what rings, if there is one that nobody has left yet. */
        internal fun show(context: Context) {
            val ringing = WakeService.ringing ?: return
            if (ringing != left) context.startActivity(Intent(context, WakeActivity::class.java))
        }
    }
}

/** Over the lock screen, and with the display on. */
internal fun Activity.showOverLock() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
        setShowWhenLocked(true)
        setTurnScreenOn(true)
    } else {
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
        )
    }
    keepDisplayOn()
}

/** For as long as there is something to do. Its light is not for those who sleep on for five minutes. */
internal fun Activity.keepDisplayOn() {
    if (WakeService.ringing?.phase?.isQuiet == false) {
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    } else {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
