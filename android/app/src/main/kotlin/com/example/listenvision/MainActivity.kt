package com.example.listenvision

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voiceCommands: VoiceCommands? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Guidance must not stop because the screen timed out mid-walk.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voiceCommands = VoiceCommands(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listenvision/voice_commands")
            .setMethodCallHandler(voiceCommands)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listenvision/accessibility")
            .setMethodCallHandler { call, result ->
                if (call.method == "consumeFirstLaunch") {
                    val history = getSharedPreferences("accessibility", MODE_PRIVATE)
                    val first = !history.getBoolean("home_opened", false)
                    history.edit().putBoolean("home_opened", true).apply()
                    result.success(first)
                } else result.notImplemented()
            }
    }

    override fun onPause() {
        voiceCommands?.close()
        super.onPause()
    }

    override fun onDestroy() {
        voiceCommands?.close()
        super.onDestroy()
    }
}
