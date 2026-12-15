package com.dutyit.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The phone closed the app and now brings it back, with the link or push it was first
        // opened by. That has been opened; a new one comes through onNewIntent.
        if (savedInstanceState != null) intent = Intent(this, javaClass)
        super.onCreate(savedInstanceState)
    }
}
