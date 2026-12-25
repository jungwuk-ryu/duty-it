package com.dutyit.app

import android.content.Intent
import android.os.Bundle
import com.dutyit.app.widgets.WidgetBridge
import com.dutyit.app.widgets.Widgets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The phone closed the app and now brings it back, with the link or push it was first
        // opened by. That has been opened; a new one comes through onNewIntent.
        if (savedInstanceState != null) intent = Intent(this, javaClass)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        WidgetBridge(applicationContext).attach(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onStop() {
        super.onStop()
        // On the way to the home screen. The phone may have held back an update to save power, and
        // says nothing to a closed app about a new text size.
        Widgets(applicationContext).refresh()
    }
}
