package com.example.listenvision

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Short, explicitly activated sessions. Never creates a network recognizer. */
class VoiceCommands(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val handler = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var pending: MethodChannel.Result? = null
    private var generation = 0
    private val timeout = Runnable { finish(null, "timeout", "No command heard. Try again or use manual controls.") }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "cancel" -> { finish(null); result.success(null) }
            "listen" -> listen(result)
            "openVoiceSettings" -> {
                try {
                    activity.startActivity(Intent("com.android.settings.TTS_SETTINGS"))
                    result.success(null)
                } catch (_: Exception) {
                    result.error("voice_settings_unavailable", "Open Android text-to-speech settings to choose a voice.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun listen(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Voice listening is already active.", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) {
            result.error("unavailable", "Offline voice commands are unavailable. Android 12 or later and an installed on-device speech service are required. Use manual controls.", null)
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            result.error("microphone_denied", "Microphone permission is needed. Use manual controls or enable it in Android settings.", null)
            return
        }
        pending = result
        val session = ++generation
        try {
            recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            recognizer!!.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onPartialResults(partialResults: Bundle?) {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onError(error: Int) {
                    if (session != generation) return
                    finish(null, "recognition_error", "No offline command recognised. Check the installed English speech model or use manual controls.")
                }
                override fun onResults(results: Bundle?) {
                    if (session != generation) return
                    finish(results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull())
                }
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-US")
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            }
            handler.postDelayed(timeout, 15000)
            recognizer!!.startListening(intent)
        } catch (_: Exception) {
            finish(null, "unavailable", "Offline voice commands could not start. Use manual controls.")
        }
    }

    private fun finish(words: String?, code: String? = null, message: String? = null) {
        ++generation // Invalidate callbacks before cancel/destroy.
        handler.removeCallbacks(timeout)
        val result = pending
        pending = null
        val old = recognizer
        recognizer = null
        try { old?.cancel() } catch (_: Exception) { /* Best effort cleanup. */ }
        try { old?.destroy() } catch (_: Exception) { /* Still complete the reply. */ }
        if (code == null) result?.success(words) else result?.error(code, message, null)
    }

    fun close() { finish(null) }
}
