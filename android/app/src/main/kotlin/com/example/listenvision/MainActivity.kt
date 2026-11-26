package com.example.listenvision

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voiceCommands: VoiceCommands? = null
    private var tutorialSpeech: TutorialSpeech? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Guidance must not stop because the screen timed out mid-walk.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val voiceChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "listenvision/voice_commands",
        )
        voiceCommands = VoiceCommands(this, voiceChannel)
        voiceChannel.setMethodCallHandler(voiceCommands)
        val tutorialChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "listenvision/tutorial_speech",
        )
        tutorialSpeech = TutorialSpeech(applicationContext, tutorialChannel)
        tutorialChannel.setMethodCallHandler(tutorialSpeech)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listenvision/accessibility")
            .setMethodCallHandler { call, result ->
                val history = getSharedPreferences("accessibility", MODE_PRIVATE)
                when (call.method) {
                    "consumeFirstLaunch" -> {
                        val first = !history.getBoolean("home_opened", false)
                        history.edit().putBoolean("home_opened", true).apply()
                        result.success(first)
                    }
                    "tutorialOutcome" -> result.success(history.getString("tutorial_outcome", null))
                    "finishTutorial" -> {
                        val outcome = call.arguments as? String
                        if (outcome == "completed" || outcome == "skipped") {
                            if (history.getString("tutorial_outcome", null) != "completed" ||
                                outcome == "completed"
                            ) {
                                history.edit()
                                    .putString("tutorial_outcome", outcome)
                                    .putBoolean("home_opened", true)
                                    .apply()
                            }
                            result.success(null)
                        } else {
                            result.error("invalid_tutorial_outcome", "Unknown tutorial outcome.", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listenvision/preferences")
            .setMethodCallHandler { call, result ->
                val preferences = getSharedPreferences("listenvision_settings", MODE_PRIVATE)
                when (call.method) {
                    "load" -> result.success(
                        if (!preferences.contains("speechEnabled")) null else mapOf(
                            "speechEnabled" to preferences.getBoolean("speechEnabled", true),
                            "speechRate" to preferences.getFloat("speechRate", 0.5f).toDouble(),
                            "voiceEnabled" to preferences.getBoolean("voiceEnabled", true),
                            "hapticsEnabled" to preferences.getBoolean("hapticsEnabled", false),
                            "largeText" to preferences.getBoolean("largeText", false),
                        )
                    )
                    "save" -> {
                        val rate = call.argument<Double>("speechRate")
                        if (rate == null || rate !in 0.25..0.75) {
                            result.error("invalid_rate", "Speech rate is out of range.", null)
                        } else {
                            preferences.edit()
                                .putBoolean("speechEnabled", call.argument<Boolean>("speechEnabled") ?: true)
                                .putFloat("speechRate", rate.toFloat())
                                .putBoolean("voiceEnabled", call.argument<Boolean>("voiceEnabled") ?: true)
                                .putBoolean("hapticsEnabled", call.argument<Boolean>("hapticsEnabled") ?: false)
                                .putBoolean("largeText", call.argument<Boolean>("largeText") ?: false)
                                .apply()
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onPause() {
        voiceCommands?.close()
        tutorialSpeech?.stop()
        super.onPause()
    }

    override fun onDestroy() {
        voiceCommands?.close()
        tutorialSpeech?.close()
        super.onDestroy()
    }
}
