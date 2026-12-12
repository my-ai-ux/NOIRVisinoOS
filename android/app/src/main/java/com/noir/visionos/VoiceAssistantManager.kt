package com.noir.visionos

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import org.json.JSONObject

class VoiceAssistantManager(
    private val context: Context,
    private val onStatusUpdate: (String, Boolean) -> Unit,
    private val onCommand: (String, String?) -> Unit
) {
    private var speechRecognizer: SpeechRecognizer? = null
    private var tts: TextToSpeech? = null
    private var isWakeActive = false
    private val handler = Handler(Looper.getMainLooper())

    init {
        tts = TextToSpeech(context) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.language = Locale("ar", "SA")
            }
        }
        startListening()
    }

    fun startListening() {
        handler.post {
            speechRecognizer?.destroy()
            speechRecognizer = SpeechRecognizer.createSpeechRecognizer(context).apply {
                setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {
                        onStatusUpdate(if (isWakeActive) "NOIR مفعل - أمرك؟" else "قل: NOIR شغل", isWakeActive)
                    }
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {}
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onError(error: Int) { restartListening() }
                    override fun onPartialResults(partialResults: Bundle?) {
                        val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        matches?.firstOrNull()?.lowercase()?.let { handleSpeech(it, false) }
                    }
                    override fun onResults(results: Bundle?) {
                        val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        matches?.firstOrNull()?.lowercase()?.let { handleSpeech(it, true) }
                        restartListening()
                    }
                    override fun onEvent(eventType: Int, params: Bundle?) {}
                })
            }

            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA")
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            }
            speechRecognizer?.startListening(intent)
        }
    }

    private fun handleSpeech(text: String, isFinal: Boolean) {
        if (!isWakeActive && (text.contains("noir شغل") || text.contains("نوير شغل"))) {
            isWakeActive = true
            speak("هلا، معك نوير")
            onStatusUpdate("NOIR مفعل - أمرك؟", true)
            return
        }
        if (isWakeActive && (text.contains("noir طف") || text.contains("نوير طف") || text.contains("نوير طفي"))) {
            isWakeActive = false
            speak("تم الإيقاف")
            onStatusUpdate("قل: NOIR شغل", false)
            return
        }
        if (!isWakeActive) return

        when {
            text.contains("يوتيوب") || text.contains("youtube") -> {
                speak("تم فتح يوتيوب")
                onCommand("OPEN_URL", "https://m.youtube.com")
            }
            text.contains("متصفح") || text.contains("قوقل") -> {
                speak("تم فتح المتصفح")
                onCommand("OPEN_URL", "https://www.google.com")
            }
            text.contains("العاب") || text.contains("ألعاب") -> {
                speak("تم فتح الألعاب")
                onCommand("OPEN_URL", "https://www.xbox.com/play")
            }
            text.contains("مطر") || text.contains("سينما") -> {
                speak("تم تفعيل وضع المطر")
                onCommand("ENV_RAIN", null)
            }
            text.contains("اخف") -> {
                onCommand("HIDE_HUD", null)
            }
            text.contains("سكر") || text.contains("اغلق") -> {
                speak("تم إغلاق النوافذ")
                onCommand("CLOSE_ALL", null)
            }
            text.contains("ابحث عن ") -> {
                val q = text.substringAfter("ابحث عن ").trim()
                if (q.length > 2) {
                    speak("جاري البحث عن $q")
                    onCommand("OPEN_URL", "https://www.google.com/search?q=$q")
                }
            }
            isFinal && text.length > 4 -> askNoirServer(text)
        }
    }

    private fun askNoirServer(prompt: String) {
        onStatusUpdate("جاري التفكير...", true)
        Thread {
            try {
                val url = URL("https://Noir-agent.duckdns.org/chat")
                val conn = url.openConnection() as HttpURLConnection
                conn.requestMethod = "POST"
                conn.setRequestProperty("Content-Type", "application/json")
                conn.doOutput = true
                val body = JSONObject().put("message", prompt).toString()
                conn.outputStream.use { it.write(body.toByteArray()) }

                val response = conn.inputStream.bufferedReader().readText()
                val json = JSONObject(response)
                val reply = json.optString("reply", json.optString("response", ""))
                if (reply.isNotEmpty()) {
                    handler.post {
                        onStatusUpdate(reply.take(30), true)
                        speak(reply)
                    }
                }
            } catch (_: Exception) {}
        }.start()
    }

    private fun restartListening() {
        handler.postDelayed({ startListening() }, 350)
    }

    private fun speak(message: String) {
        tts?.speak(message, TextToSpeech.QUEUE_FLUSH, null, null)
    }

    fun destroy() {
        speechRecognizer?.destroy()
        tts?.shutdown()
    }
}
