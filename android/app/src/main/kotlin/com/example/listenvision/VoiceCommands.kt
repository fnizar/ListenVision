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
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Explicit, short sessions. Prefer local recognition; standard services may use a network. */
class VoiceCommands(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {
    private val handler = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var pending: MethodChannel.Result? = null
    private var generation = 0
    private var progressRequest: Int? = null
    private var onDevice = false
    private var onDeviceFailed = false
    private var standardAvailable = false
    private var fallbackUsed = false
    private val unavailable = "Voice commands are unavailable on this device. Please use manual controls."
    private val timeout = Runnable {
        if (onDevice) fallback() else finish(null, "timeout", "No command heard. Try again or use manual controls.", true)
    }

    private fun debug(message: String) {
        if ((activity.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            Log.d("ListenVisionVoice", message)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // SpeechRecognizer creation, commands and destruction must all run on main.
        if (Looper.myLooper() != Looper.getMainLooper()) {
            handler.post { onMethodCall(call, result) }
            return
        }
        when (call.method) {
            "cancel" -> { finish(null, reset = true); result.success(null) }
            "listen" -> listen(call.argument<Int>("request"), result)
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

    private fun listen(request: Int?, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Voice listening is already active.", null)
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            result.error("microphone_denied", "Microphone permission is needed. Use manual controls or enable it in Android settings.", null)
            return
        }
        try {
            standardAvailable = SpeechRecognizer.isRecognitionAvailable(activity)
            val localAvailable = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
            debug("availability: standard=$standardAvailable onDevice=$localAvailable")
            if (!standardAvailable && !localAvailable) {
                result.error("unavailable", unavailable, null)
                return
            }
            pending = result
            progressRequest = request
            fallbackUsed = false
            start(localAvailable && !onDeviceFailed)
        } catch (error: Exception) {
            debug("availability failed: ${error.javaClass.simpleName}")
            if (pending != null) finish(null, "unavailable", unavailable, true)
            else result.error("unavailable", unavailable, null)
        }
    }

    private fun start(useOnDevice: Boolean) {
        if (pending == null) return
        if (!useOnDevice && !standardAvailable) {
            finish(null, "unavailable", unavailable, true)
            return
        }
        val session = ++generation
        if (recognizer != null && onDevice != useOnDevice) destroyRecognizer()
        onDevice = useOnDevice
        try {
            // Reuse the recognizer after terminal results. Failed/cancelled instances
            // are destroyed before any subsequent start, never retried in a loop.
            if (recognizer == null) {
                recognizer = if (useOnDevice && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
                } else SpeechRecognizer.createSpeechRecognizer(activity)
            }
            debug("recognizer: ${if (onDevice) "on-device" else "standard"}")
            recognizer!!.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {
                    if (session != generation || pending == null) return
                    debug("onReadyForSpeech")
                    reportProgress("listening")
                }
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {
                    if (session == generation && pending != null) reportProgress("processing")
                }
                override fun onPartialResults(partialResults: Bundle?) {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onError(error: Int) {
                    if (session != generation || pending == null) return
                    debug("onError: $error (${if (onDevice) "on-device" else "standard"})")
                    when (error) {
                        SpeechRecognizer.ERROR_NO_MATCH -> finish(null, "no_match", "No command recognised. Try again or use manual controls.", true)
                        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> finish(null, "timeout", "No command heard. Try again or use manual controls.", true)
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> finish(null, "microphone_denied", "Microphone permission is needed. Please use manual controls.", true)
                        else -> if (onDevice) fallback() else {
                            val code = when (error) {
                                SpeechRecognizer.ERROR_CLIENT -> "client_error"
                                SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
                                SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network_error"
                                SpeechRecognizer.ERROR_SERVER, SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "server_error"
                                else -> "unavailable"
                            }
                            val message = when (code) {
                                "busy" -> "Voice recognition is busy. Try again or use manual controls."
                                "network_error" -> "Voice recognition could not connect. Check your connection or use manual controls."
                                else -> unavailable
                            }
                            finish(null, code, message, true)
                        }
                    }
                }
                override fun onResults(results: Bundle?) {
                    if (session != generation || pending == null) return
                    debug("onResults") // Do not log microphone transcripts.
                    finish(results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull())
                }
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-US")
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                // Standard fallback must be free to use its supported recognition mode.
                if (useOnDevice) putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            }
            handler.removeCallbacks(timeout)
            handler.postDelayed(timeout, 15000)
            debug("startListening")
            recognizer!!.startListening(intent)
        } catch (error: Exception) {
            debug("recognizer start failed: ${error.javaClass.simpleName}")
            if (useOnDevice) fallback() else finish(null, "unavailable", unavailable, true)
        }
    }

    private fun fallback() {
        if (pending == null) return
        onDeviceFailed = true // Avoid rebinding the failed local service on every tap.
        if (fallbackUsed || !standardAvailable) {
            finish(null, "unavailable", unavailable, true)
            return
        }
        fallbackUsed = true
        ++generation
        reportProgress("preparing")
        handler.removeCallbacks(timeout)
        destroyRecognizer()
        debug("fallback: standard (one attempt)")
        // Let queued callbacks from the old recognizer drain before replacing it.
        val session = generation
        handler.post { if (pending != null && session == generation) start(false) }
    }

    private fun reportProgress(phase: String) {
        val request = progressRequest ?: return
        // UI feedback is best effort and cannot affect the recognition turn.
        runCatching {
            channel.invokeMethod("recognitionProgress", mapOf("request" to request, "phase" to phase))
        }
    }

    private fun destroyRecognizer() {
        val old = recognizer
        recognizer = null
        try { old?.cancel() } catch (_: Exception) { /* Best effort cleanup. */ }
        try { old?.destroy() } catch (_: Exception) { /* Still complete the reply. */ }
    }

    private fun finish(words: String?, code: String? = null, message: String? = null, reset: Boolean = false) {
        ++generation
        handler.removeCallbacks(timeout)
        val result = pending
        pending = null
        progressRequest = null
        if (reset) destroyRecognizer()
        if (code == null) result?.success(words) else result?.error(code, message, null)
    }

    fun close() {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            handler.post { close() }
            return
        }
        finish(null, reset = true)
    }
}
