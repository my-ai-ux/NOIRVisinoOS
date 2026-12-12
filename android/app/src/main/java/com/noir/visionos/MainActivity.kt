package com.noir.visionos

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PointF
import android.graphics.drawable.GradientDrawable
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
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
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import java.util.concurrent.Executors

class MainActivity : AppCompatActivity(), SensorEventListener {

    private lateinit var voiceAssistant: VoiceAssistantManager
    private lateinit var handTracker: HandTracker
    private lateinit var sensorManager: SensorManager

    private val webViews = mutableListOf<WebView>()
    private val statusViews = mutableListOf<TextView>()
    private val cursorViews = mutableListOf<View>()
    private val cinemaOverlays = mutableListOf<View>()

    private lateinit var rootLayout: LinearLayout
    private lateinit var rightEyeContainer: FrameLayout
    private var isStereo = true
    private var isCinema = false
    private var ipdPadding = 8
    private var baseYaw: Float? = null
    private var basePitch: Float? = null
    private val cameraExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.supportedModes?.maxByOrNull { it.refreshRate }?.let { maxMode ->
                window.attributes = window.attributes.apply { preferredDisplayModeId = maxMode.modeId }
            }
        }

        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager

        rootLayout = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setBackgroundColor(Color.BLACK)
        }

        val leftEye = createEyeViewport()
        rightEyeContainer = createEyeViewport()

        rootLayout.addView(leftEye, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        rootLayout.addView(rightEyeContainer, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        setContentView(rootLayout)

        checkPermissionsAndInit()
    }

    private fun createEyeViewport(): FrameLayout {
        val container = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }

        val previewView = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.PERFORMANCE
        }
        container.addView(previewView, FrameLayout.LayoutParams(-1, -1))
        startCamera(previewView)

        // طبقة التعتيم لوضع السينما
        val cinemaView = View(this).apply {
            setBackgroundColor(Color.parseColor("#CC000000"))
            visibility = View.GONE
        }
        cinemaOverlays.add(cinemaView)
        container.addView(cinemaView, FrameLayout.LayoutParams(-1, -1))

        // نافذة التطبيقات العائمة (تتحرك وتثبت بالفضاء مع حركة الرأس)
        val webView = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            webViewClient = WebViewClient()
            visibility = View.GONE
            background = GradientDrawable().apply {
                cornerRadius = 36f
                setColor(Color.parseColor("#DD121218"))
            }
        }
        webViews.add(webView)
        container.addView(webView, FrameLayout.LayoutParams(720, 450, Gravity.CENTER))

        // شريط الحالة العلوي
        val statusText = TextView(this).apply {
            text = "قل: NOIR شغل"
            setTextColor(Color.WHITE)
            textSize = 11f
            setPadding(24, 10, 24, 10)
            background = GradientDrawable().apply {
                cornerRadius = 50f
                setColor(Color.parseColor("#991C1C24"))
            }
        }
        statusViews.add(statusText)
        container.addView(statusText, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply { topMargin = 20 })

        // مؤشر تتبع اليد
        val cursor = View(this).apply {
            visibility = View.GONE
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#A855F7"))
                setStroke(4, Color.WHITE)
            }
        }
        cursorViews.add(cursor)
        container.addView(cursor, FrameLayout.LayoutParams(36, 36))

        // شريط التطبيقات السفلي visionOS Dock
        val dock = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(16, 10, 16, 10)
            background = GradientDrawable().apply {
                cornerRadius = 60f
                setColor(Color.parseColor("#AA1E1E28"))
            }
        }

        val buttons = listOf(
            "YouTube" to "https://m.youtube.com",
            "Google" to "https://www.google.com",
            "NOIR AI" to "https://Noir-agent.duckdns.org",
            "سينما" to "CINEMA",
            "توسيط" to "RECENTER",
            "IPD+" to "IPD",
            "VR" to "STEREO"
        )

        for ((label, action) in buttons) {
            val btn = Button(this).apply {
                text = label
                setTextColor(Color.WHITE)
                textSize = 10f
                setPadding(12, 0, 12, 0)
                minWidth = 0
                minimumWidth = 0
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener {
                    when (action) {
                        "CINEMA" -> {
                            isCinema = !isCinema
                            cinemaOverlays.forEach { it.visibility = if (isCinema) View.VISIBLE else View.GONE }
                        }
                        "RECENTER" -> {
                            baseYaw = null
                            basePitch = null
                        }
                        "IPD" -> {
                            ipdPadding = if (ipdPadding > 60) 0 else ipdPadding + 16
                            rightEyeContainer.setPadding(ipdPadding, 0, 0, 0)
                        }
                        "STEREO" -> {
                            isStereo = !isStereo
                            rightEyeContainer.visibility = if (isStereo) View.VISIBLE else View.GONE
                        }
                        else -> openUrlInEyes(action)
                    }
                }
            }
            dock.addView(btn)
        }

        container.addView(dock, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply { bottomMargin = 20 })
        return container
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
            val rotMatrix = FloatArray(9)
            val orientation = FloatArray(3)
            SensorManager.getRotationMatrixFromVector(rotMatrix, event.values)
            SensorManager.getOrientation(rotMatrix, orientation)

            val yaw = Math.toDegrees(orientation[0].toDouble()).toFloat()
            val pitch = Math.toDegrees(orientation[2].toDouble()).toFloat()

            if (baseYaw == null) baseYaw = yaw
            if (basePitch == null) basePitch = pitch

            val deltaX = (yaw - (baseYaw ?: 0f)) * -18f
            val deltaY = (pitch - (basePitch ?: 0f)) * 18f

            webViews.forEach {
                it.translationX = deltaX
                it.translationY = deltaY
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun openUrlInEyes(url: String) {
        webViews.forEach {
            it.visibility = View.VISIBLE
            it.loadUrl(url)
        }
    }

    private fun startCamera(previewView: PreviewView) {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            val provider = future.get()
            val preview = Preview.Builder().build().also { it.setSurfaceProvider(previewView.surfaceProvider) }
            val analysis = ImageAnalysis.Builder()
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .build()
                .also {
                    it.setAnalyzer(cameraExecutor) { imageProxy ->
                        val bmp = imageProxy.toBitmap()
                        if (::handTracker.isInitialized) handTracker.processBitmap(bmp)
                        imageProxy.close()
                    }
                }
            try {
                provider.unbindAll()
                provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
            } catch (_: Exception) {}
        }, ContextCompat.getMainExecutor(this))
    }

    private fun checkPermissionsAndInit() {
        val perms = arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)
        if (perms.all { ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED }) {
            initSystems()
        } else {
            ActivityCompat.requestPermissions(this, perms, 101)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        initSystems()
    }

    private fun initSystems() {
        sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)?.let {
            sensorManager.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }

        handTracker = HandTracker(this) { point: PointF?, pinching: Boolean, _ ->
            runOnUiThread {
                cursorViews.forEach { cursor ->
                    if (point == null) {
                        cursor.visibility = View.GONE
                    } else {
                        cursor.visibility = View.VISIBLE
                        val parent = cursor.parent as View
                        cursor.x = point.x * parent.width
                        cursor.y = point.y * parent.height
                        cursor.scaleX = if (pinching) 0.7f else 1.1f
                        cursor.scaleY = if (pinching) 0.7f else 1.1f
                    }
                }
            }
        }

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
                    "CLOSE_ALL" -> webViews.forEach { it.visibility = View.GONE }
                }
            }
        )
    }

    override fun onDestroy() {
        super.onDestroy()
        sensorManager.unregisterListener(this)
        cameraExecutor.shutdown()
        if (::voiceAssistant.isInitialized) voiceAssistant.destroy()
    }
}
