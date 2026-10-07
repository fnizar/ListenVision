package com.example.listenvision

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voiceCommands: VoiceCommands? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voiceCommands = VoiceCommands(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listenvision/voice_commands")
            .setMethodCallHandler(voiceCommands)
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
