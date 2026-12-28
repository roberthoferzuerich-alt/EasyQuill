package com.example.easy_quill

import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val ttsChannelName = "easy_quill/tts"
    private var ttsChannel: MethodChannel? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private val pendingReadyCallbacks = mutableListOf<(Boolean) -> Unit>()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeFinalUtteranceId: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsChannelName)
        ttsChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getVoices" -> {
                    ensureTtsReady { ok ->
                        if (!ok || tts == null) {
                            result.success(emptyList<Map<String, String>>())
                            return@ensureTtsReady
                        }
                        try {
                            val voices = tts?.voices.orEmpty().map { v ->
                                mapOf(
                                    "name" to v.name,
                                    "lang" to v.locale.toLanguageTag()
                                )
                            }
                            result.success(voices)
                        } catch (_: Exception) {
                            result.success(emptyList<Map<String, String>>())
                        }
                    }
                }

                "speak" -> {
                    val text = (call.argument<String>("text") ?: "").trim()
                    val rate = (call.argument<Double>("rate") ?: 1.0).toFloat().coerceIn(0.5f, 2.0f)
                    val pitch = (call.argument<Double>("pitch") ?: 1.0).toFloat().coerceIn(0.5f, 2.0f)
                    val lang = call.argument<String>("lang") ?: "de-CH"
                    val voiceName = call.argument<String>("voiceName")

                    if (text.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    ensureTtsReady { ok ->
                        val engine = tts
                        if (!ok || engine == null) {
                            result.success(false)
                            return@ensureTtsReady
                        }
                        try {
                            engine.stop()
                            engine.setSpeechRate(rate)
                            engine.setPitch(pitch)

                            var voiceApplied = false
                            if (!voiceName.isNullOrBlank()) {
                                val match = engine.voices?.firstOrNull { it.name == voiceName }
                                if (match != null) {
                                    engine.voice = match
                                    voiceApplied = true
                                }
                            }
                            if (!voiceApplied) {
                                val requestedLocale = Locale.forLanguageTag(lang)
                                val langStatus = engine.setLanguage(requestedLocale)
                                if (langStatus == TextToSpeech.LANG_MISSING_DATA ||
                                    langStatus == TextToSpeech.LANG_NOT_SUPPORTED
                                ) {
                                    engine.setLanguage(Locale.GERMAN)
                                }
                            }

                            val chunks = splitIntoChunks(text, 3400)
                            val finalId = "eq_tts_${UUID.randomUUID()}"
                            activeFinalUtteranceId = finalId

                            for (i in chunks.indices) {
                                val mode = if (i == 0) {
                                    TextToSpeech.QUEUE_FLUSH
                                } else {
                                    TextToSpeech.QUEUE_ADD
                                }
                                val id = if (i == chunks.lastIndex) finalId else "eq_tts_part_$i"
                                engine.speak(chunks[i], mode, null, id)
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }

                "stop" -> {
                    activeFinalUtteranceId = null
                    try {
                        tts?.stop()
                    } catch (_: Exception) {
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun ensureTtsReady(callback: (Boolean) -> Unit) {
        if (ttsReady && tts != null) {
            callback(true)
            return
        }
        pendingReadyCallbacks.add(callback)
        if (tts != null) return

        tts = TextToSpeech(applicationContext) { status ->
            val ok = status == TextToSpeech.SUCCESS
            ttsReady = ok
            if (ok) {
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}

                    override fun onDone(utteranceId: String?) {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            mainHandler.post {
                                ttsChannel?.invokeMethod("onComplete", null)
                            }
                        }
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            mainHandler.post {
                                ttsChannel?.invokeMethod("onComplete", null)
                            }
                        }
                    }

                    override fun onError(utteranceId: String?, errorCode: Int) {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            mainHandler.post {
                                ttsChannel?.invokeMethod("onComplete", null)
                            }
                        }
                    }
                })
            }
            mainHandler.post {
                val callbacks = pendingReadyCallbacks.toList()
                pendingReadyCallbacks.clear()
                callbacks.forEach { it(ok) }
            }
        }
    }

    private fun splitIntoChunks(text: String, maxLen: Int): List<String> {
        if (text.length <= maxLen) return listOf(text)
        val result = mutableListOf<String>()
        var remaining = text
        while (remaining.length > maxLen) {
            var splitAt = remaining.lastIndexOf('.', maxLen)
            if (splitAt < maxLen / 2) splitAt = remaining.lastIndexOf(' ', maxLen)
            if (splitAt <= 0) splitAt = maxLen
            result.add(remaining.substring(0, splitAt + 1).trim())
            remaining = remaining.substring(splitAt + 1).trim()
        }
        if (remaining.isNotEmpty()) {
            result.add(remaining)
        }
        return result
    }

    override fun onDestroy() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
        ttsReady = false
        super.onDestroy()
    }
}
