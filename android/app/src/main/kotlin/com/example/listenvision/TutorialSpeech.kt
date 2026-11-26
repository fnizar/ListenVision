package com.example.listenvision

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** A foreground tutorial utterance using the Android-selected voice. */
class TutorialSpeech(
    private val context: Context,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {
    private data class Turn(
        val id: Int,
        val text: String,
        val rate: Float,
        val result: MethodChannel.Result,
    )

    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var ready = false
    private var turn: Turn? = null
    private var engineGeneration = 0

    private val timeout = Runnable { stop() }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "stop" -> result.success(stop())
            "speak" -> {
                val id = call.argument<Int>("id")
                val text = call.argument<String>("text")
                val rate = call.argument<Double>("rate")
                if (id == null || text.isNullOrBlank() || rate == null) {
                    result.error("invalid_utterance", "Tutorial narration could not start.", null)
                    return
                }
                if (!stop()) {
                    result.success(false)
                    return
                }
                turn = Turn(id, text, rate.toFloat(), result)
                main.postDelayed(timeout, 35_000)
                if (engine == null) initialize() else if (ready) speakPending()
            }
            else -> result.notImplemented()
        }
    }

    private fun initialize() {
        val generation = ++engineGeneration
        engine = TextToSpeech(context) { status ->
            main.post {
                if (generation != engineGeneration) return@post
                if (status != TextToSpeech.SUCCESS) {
                    close()
                    return@post
                }
                val current = engine ?: return@post
                val listening = current.setOnUtteranceProgressListener(
                    object : UtteranceProgressListener() {
                        override fun onStart(id: String?) = onSpeechEvent(id) { active ->
                            channel.invokeMethod("started", active.id)
                        }
                        override fun onDone(id: String?) = onSpeechEvent(id) { finish(true) }
                        @Deprecated("Android can report an error without an error code.")
                        override fun onError(id: String?) = onSpeechEvent(id) { finish(false) }
                        override fun onError(id: String?, errorCode: Int) =
                            onSpeechEvent(id) { finish(false) }
                        override fun onStop(id: String?, interrupted: Boolean) =
                            onSpeechEvent(id) { finish(false) }
                    }
                )
                if (listening != TextToSpeech.SUCCESS) {
                    close()
                    return@post
                }
                ready = true
                speakPending()
            }
        }
    }

    private fun onSpeechEvent(id: String?, action: (Turn) -> Unit) {
        main.post {
            val active = turn ?: return@post
            if (id == active.id.toString()) action(active)
        }
    }

    private fun speakPending() {
        val active = turn ?: return
        val current = engine ?: return
        if (current.setSpeechRate(active.rate) != TextToSpeech.SUCCESS ||
            current.speak(active.text, TextToSpeech.QUEUE_FLUSH, null, active.id.toString()) !=
                TextToSpeech.SUCCESS
        ) {
            finish(false)
        }
    }

    private fun finish(completed: Boolean) {
        main.removeCallbacks(timeout)
        val active = turn
        turn = null
        active?.result?.success(completed)
    }

    fun stop(): Boolean {
        val stopped = !ready || engine?.stop() == TextToSpeech.SUCCESS
        finish(false)
        return stopped
    }

    fun close() {
        ++engineGeneration
        stop()
        engine?.shutdown()
        engine = null
        ready = false
    }
}
