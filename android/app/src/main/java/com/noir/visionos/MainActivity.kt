package com.noir.visionos

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

class MainActivity : AppCompatActivity() {

    private lateinit var voiceAssistant: VoiceAssistantManager
    private val webViews = mutableListOf<WebView>()
    private val statusViews = mutableListOf<TextView>()
    private var isStereo = true
    private lateinit var rightEyeContainer: FrameLayout

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // تفعيل أقصى تردد للشاشة (120Hz / 144Hz) ومنع إطفاء الشاشة
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.supportedModes?.maxByOrNull { it.refreshRate }?.let { maxMode ->
                window.attributes = window.attributes.apply {
                    preferredDisplayModeId = maxMode.modeId
                }
            }
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setBackgroundColor(Color.BLACK)
        }

        val leftEye = createEyeViewport()
        rightEyeContainer = createEyeViewport()

        root.addView(leftEye, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        root.addView(rightEyeContainer, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        setContentView(root)

        checkPermissionsAndInit()
    }

    private fun createEyeViewport(): FrameLayout {
        val container = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
        }

        // 1. بث الكاميرا الخلفية (Pass-through)
        val previewView = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.PERFORMANCE
        }
        container.addView(previewView, FrameLayout.LayoutParams(-1, -1))
        startCamera(previewView)

        // 2. نافذة التطبيقات العائمة (WebView)
        val webView = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            webViewClient = WebViewClient()
            visibility = View.GONE
            background = GradientDrawable().apply {
                cornerRadius = 40f
                setColor(Color.parseColor("#CC121218"))
            }
        }
        webViews.add(webView)
        val webParams = FrameLayout.LayoutParams(750, 480, Gravity.CENTER)
        container.addView(webView, webParams)

        // 3. شريط حالة المساعد الصوتي في الأعلى
        val statusText = TextView(this).apply {
            text = "قل: NOIR شغل"
            setTextColor(Color.WHITE)
            textSize = 12f
            setPadding(28, 12, 28, 12)
            background = GradientDrawable().apply {
                cornerRadius = 50f
                setColor(Color.parseColor("#991C1C24"))
            }
        }
        statusViews.add(statusText)
        val topParams = FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply {
            topMargin = 24
        }
        container.addView(statusText, topParams)

        // 4. شريط تطبيقات visionOS السفلي
        val dock = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(24, 14, 24, 14)
            background = GradientDrawable().apply {
                cornerRadius = 60f
                setColor(Color.parseColor("#AA1E1E28"))
            }
        }

        val apps = listOf(
            "YouTube" to "https://m.youtube.com",
            "Google" to "https://www.google.com",
            "NOIR AI" to "https://Noir-agent.duckdns.org",
            "VR/Full" to "TOGGLE_STEREO"
        )

        for ((title, url) in apps) {
            val btn = Button(this).apply {
                text = title
                setTextColor(Color.WHITE)
                textSize = 11f
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener {
                    if (url == "TOGGLE_STEREO") {
                        isStereo = !isStereo
                        rightEyeContainer.visibility = if (isStereo) View.VISIBLE else View.GONE
                    } else {
                        openUrlInEyes(url)
                    }
                }
            }
            dock.addView(btn)
        }

        val dockParams = FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = 24
        }
        container.addView(dock, dockParams)

        return container
    }

    private fun openUrlInEyes(url: String) {
        webViews.forEach {
            it.visibility = View.VISIBLE
            it.loadUrl(url)
        }
    }

    private fun closeAllWindows() {
        webViews.forEach { it.visibility = View.GONE }
    }

    private fun startCamera(previewView: PreviewView) {
        val cameraProviderFuture = ProcessCameraProvider.getInstance(this)
        cameraProviderFuture.addListener({
            val cameraProvider = cameraProviderFuture.get()
            val preview = Preview.Builder().build().also {
                it.setSurfaceProvider(previewView.surfaceProvider)
            }
            try {
                cameraProvider.unbindAll()
                cameraProvider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, preview)
            } catch (_: Exception) {}
        }, ContextCompat.getMainExecutor(this))
    }

    private fun checkPermissionsAndInit() {
        val perms = arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)
        if (perms.all { ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED }) {
            initVoice()
        } else {
            ActivityCompat.requestPermissions(this, perms, 101)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        initVoice()
    }

    private fun initVoice() {
        voiceAssistant = VoiceAssistantManager(
            context = this,
            onStatusUpdate = { text, active ->
                statusViews.forEach {
                    it.text = text
                    it.setTextColor(if (active) Color.parseColor("#C084FC") else Color.WHITE)
                }
            },
            onCommand = { action, payload ->
                when (action) {
                    "OPEN_URL" -> payload?.let { openUrlInEyes(it) }
                    "CLOSE_ALL" -> closeAllWindows()
                }
            }
        )
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::voiceAssistant.isInitialized) voiceAssistant.destroy()
    }
}
