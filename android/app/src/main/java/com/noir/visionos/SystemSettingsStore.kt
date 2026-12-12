package com.noir.visionos

import android.content.Context
import android.graphics.Color
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

data class SpatialApp(
    val id: String,
    val title: String,
    val url: String
)

enum class VirtualEnv(val label: String, val bgColor: Int, val hasAudio: Boolean, val damping: Float) {
    PASSTHROUGH("الغرفة الحقيقية (AR)", Color.TRANSPARENT, false, 0f),
    RAIN_NIGHT("مطر ليلي 🌧️", Color.parseColor("#FF0D121E"), true, 0.18f),
    SPACE_NEBULA("فضاء نوير 🌌", Color.parseColor("#FF140829"), false, 0f),
    OCEAN_BREEZE("شاطئ هادئ 🌊", Color.parseColor("#FF0A2938"), true, 0.05f),
    PURE_VOID("سكون فحمي 🌑", Color.parseColor("#FF17171C"), false, 0f)
}

class SystemSettingsStore(context: Context) {
    private val prefs = context.getSharedPreferences("noir_vision_prefs_v3", Context.MODE_PRIVATE)

    var customApps: MutableList<SpatialApp> = loadApps()
    var isDarkTheme: Boolean = true
    var currentEnv: VirtualEnv = VirtualEnv.PASSTHROUGH
    var isSoundMuted: Boolean = false
    var isWorldLocked: Boolean = true
    var hideAllHUD: Boolean = false
    var windowWidth: Int = 720
    var windowHeight: Int = 450

    var glyphMode: String = "AUTO"
    var isMaxPerformance: Boolean = false
    var isPCMode: Boolean = true
    var safetyBoundaryEnabled: Boolean = true

    private var audioTrack: AudioTrack? = null
    @Volatile private var isAudioRunning = false

    private fun loadApps(): MutableList<SpatialApp> {
        val raw = prefs.getString("apps_json", null)
        if (raw != null) {
            try {
                val arr = JSONArray(raw)
                val list = mutableListOf<SpatialApp>()
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    list.add(SpatialApp(obj.getString("id"), obj.getString("title"), obj.getString("url")))
                }
                return list
            } catch (_: Exception) {}
        }
        return mutableListOf(
            SpatialApp("1", "Safari", "https://www.google.com"),
            SpatialApp("2", "YouTube", "https://m.youtube.com"),
            SpatialApp("3", "NOIR AI", "https://Noir-agent.duckdns.org"),
            SpatialApp("4", "Games", "https://www.xbox.com/play"),
            SpatialApp("5", "PC Stream", "https://moonlight-stream.org")
        )
    }

    fun addApp(title: String, url: String) {
        var cleanUrl = url.trim()
        if (!cleanUrl.startsWith("http")) cleanUrl = "https://$cleanUrl"
        customApps.add(SpatialApp(System.currentTimeMillis().toString(), title, cleanUrl))
        saveApps()
    }

    fun removeApp(app: SpatialApp) {
        customApps.removeAll { it.id == app.id }
        saveApps()
    }

    private fun saveApps() {
        val arr = JSONArray()
        customApps.forEach {
            val obj = JSONObject()
            obj.put("id", it.id)
            obj.put("title", it.title)
            obj.put("url", it.url)
            arr.put(obj)
        }
        prefs.edit().putString("apps_json", arr.toString()).apply()
    }

    fun updateAmbientAudio() {
        stopAudio()
        if (!currentEnv.hasAudio || isSoundMuted) return

        val sampleRate = 22050
        val bufferSize = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )

        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_AMBIENT)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(bufferSize)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

        isAudioRunning = true
        val damping = currentEnv.damping
        audioTrack?.play()

        Thread {
            val buffer = ShortArray(bufferSize / 2)
            var lastOut = 0f
            while (isAudioRunning) {
                for (i in buffer.indices) {
                    val white = Random.nextFloat() * 2f - 1f
                    lastOut = (lastOut + damping * white) / (1f + damping)
                    buffer[i] = (lastOut * 4500f).toInt().coerceIn(-32767, 32767).toShort()
                }
                try {
                    audioTrack?.write(buffer, 0, buffer.size)
                } catch (_: Exception) {
                    break
                }
            }
        }.start()
    }

    fun stopAudio() {
        isAudioRunning = false
        try {
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null
    }
}
