package com.noir.visionos

import android.Manifest
import android.app.AlertDialog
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
import android.os.SystemClock
import android.view.Gravity
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.EditText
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

    private lateinit var settings: SystemSettingsStore
    private lateinit var voiceAssistant: VoiceAssistantManager
    private lateinit var handTracker: HandTracker
    private lateinit var sensorManager: SensorManager

    private val webViews = mutableListOf<WebView>()
    private val statusViews = mutableListOf<TextView>()
    private val cursorViews = mutableListOf<View>()
    private val envOverlays = mutableListOf<View>()
    private val dockContainers = mutableListOf<LinearLayout>()
    private val hudGroups = mutableListOf<View>()
    private val showHudButtons = mutableListOf<View>()
    private val resizeHandles = mutableListOf<View>()

    private lateinit var rightEyeContainer: FrameLayout
    private var isStereo = true
    private var ipdPadding = 8
    private var baseYaw: Float? = null
    private var basePitch: Float? = null
    private var cursorX = 0.5f
    private var cursorY = 0.5f
    private val cameraExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        settings = SystemSettingsStore(this)

        // أقصى تردد للشاشة (120Hz / 144Hz) + إبقاء الشاشة شغالة
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.supportedModes?.maxByOrNull { it.refreshRate }?.let { maxMode ->
                window.attributes = window.attributes.apply { preferredDisplayModeId = maxMode.modeId }
            }
        }

        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager

        val rootLayout = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setBackgroundColor(Color.BLACK)
        }

        val leftEye = createEyeViewport()
        rightEyeContainer = createEyeViewport()

        rootLayout.addView(leftEye, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        rootLayout.addView(rightEyeContainer, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f))
        setContentView(rootLayout)

        refreshAllDocks()
        checkPermissionsAndInit()
    }

    private fun createEyeViewport(): FrameLayout {
        val container = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }

        // 1. بث الكاميرا الحقيقية
        val previewView = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.PERFORMANCE
        }
        container.addView(previewView, FrameLayout.LayoutParams(-1, -1))
        startCamera(previewView)

        // 2. طبقة البيئات الافتراضية (مطر، فضاء، شاطئ، سكون فحمي)
        val envView = View(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            visibility = View.GONE
        }
        envOverlays.add(envView)
        container.addView(envView, FrameLayout.LayoutParams(-1, -1))

        // 3. نافذة التطبيقات والألعاب العائمة (تسريع GPU كامل)
        val webView = WebView(this).apply {
            setLayerType(View.LAYER_TYPE_HARDWARE, null)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            settings.cacheMode = WebSettings.LOAD_DEFAULT
            webViewClient = WebViewClient()
            visibility = View.GONE
            background = GradientDrawable().apply {
                cornerRadius = 36f
                setColor(Color.parseColor("#EE14141A"))
            }
        }
        webViews.add(webView)
        container.addView(webView, FrameLayout.LayoutParams(settings.windowWidth, settings.windowHeight, Gravity.CENTER))

        // 4. مقبض التكبير والتصغير في الزاوية السفلية
        val resizeHandle = TextView(this).apply {
            text = "⤢"
            setTextColor(Color.WHITE)
            textSize = 14f
            gravity = Gravity.CENTER
            visibility = View.GONE
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#CC9333EA"))
            }
            var startX = 0f
            var startY = 0f
            setOnTouchListener { _, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        startX = event.rawX
                        startY = event.rawY
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        val dx = (event.rawX - startX).toInt()
                        val dy = (event.rawY - startY).toInt()
                        startX = event.rawX
                        startY = event.rawY
                        resizeWindows(dx, dy)
                        true
                    }
                    else -> false
                }
            }
        }
        resizeHandles.add(resizeHandle)
        hudGroups.add(resizeHandle)
        container.addView(resizeHandle, FrameLayout.LayoutParams(64, 64, Gravity.BOTTOM or Gravity.END).apply {
            bottomMargin = 130
            marginEnd = 50
        })

        // 5. شريط الحالة العلوي + زر إخفاء الواجهة
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val statusText = TextView(this).apply {
            text = "قل: NOIR شغل"
            setTextColor(Color.WHITE)
            textSize = 11f
            setPadding(24, 10, 24, 10)
            background = GradientDrawable().apply {
                cornerRadius = 50f
                setColor(Color.parseColor("#AA1C1C24"))
            }
        }
        statusViews.add(statusText)
        topBar.addView(statusText)

        val hideBtn = Button(this).apply {
            text = "👁"
            textSize = 12f
            minWidth = 0
            minimumWidth = 0
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { setHudVisibility(false) }
        }
        topBar.addView(hideBtn)

        hudGroups.add(topBar)
        container.addView(topBar, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply { topMargin = 20 })

        // زر صغير يظهر فقط عند إخفاء الواجهة لإرجاعها
        val showHudBtn = Button(this).apply {
            text = "👁 إظهار"
            setTextColor(Color.WHITE)
            textSize = 10f
            visibility = View.GONE
            background = GradientDrawable().apply {
                cornerRadius = 40f
                setColor(Color.parseColor("#66000000"))
            }
            setOnClickListener { setHudVisibility(true) }
        }
        showHudButtons.add(showHudBtn)
        container.addView(showHudBtn, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END).apply {
            topMargin = 20
            marginEnd = 24
        })

        // 6. الشريط السفلي المخصص (Dock)
        val dock = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(16, 10, 16, 10)
            background = GradientDrawable().apply {
                cornerRadius = 60f
                setColor(Color.parseColor("#BB1C1C24"))
            }
        }
        dockContainers.add(dock)
        hudGroups.add(dock)
        container.addView(dock, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply { bottomMargin = 20 })

        // 7. مؤشر اليد ويد السوني
        val cursor = View(this).apply {
            visibility = View.GONE
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#A855F7"))
                setStroke(4, Color.WHITE)
            }
        }
        cursorViews.add(cursor)
        container.addView(cursor, FrameLayout.LayoutParams(34, 34))

        return container
    }

    private fun refreshAllDocks() {
        val bgColor = if (settings.isDarkTheme) Color.parseColor("#BB1C1C24") else Color.parseColor("#DDF2F4F8")
        val textColor = if (settings.isDarkTheme) Color.WHITE else Color.BLACK

        dockContainers.forEach { dock ->
            dock.removeAllViews()
            dock.background = GradientDrawable().apply {
                cornerRadius = 60f
                setColor(bgColor)
            }

            // التطبيقات المخصصة للمستخدم
            for (app in settings.customApps) {
                val btn = Button(this).apply {
                    text = app.title
                    setTextColor(textColor)
                    textSize = 10f
                    setPadding(12, 0, 12, 0)
                    minWidth = 0
                    minimumWidth = 0
                    setBackgroundColor(Color.TRANSPARENT)
                    setOnClickListener { openUrlInEyes(app.url) }
                    setOnLongClickListener {
                        AlertDialog.Builder(this@MainActivity)
                            .setTitle("حذف ${app.title}؟")
                            .setPositiveButton("حذف") { _, _ ->
                                settings.removeApp(app)
                                refreshAllDocks()
                            }
                            .setNegativeButton("إلغاء", null)
                            .show()
                        true
                    }
                }
                dock.addView(btn)
            }

            // زر + لإضافة تطبيق جديد
            val addBtn = Button(this).apply {
                text = "+"
                setTextColor(Color.parseColor("#A855F7"))
                textSize = 14f
                setPadding(14, 0, 14, 0)
                minWidth = 0
                minimumWidth = 0
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener { showAddAppDialog() }
            }
            dock.addView(addBtn)

            // زر الإعدادات
            val settingsBtn = Button(this).apply {
                text = "⚙️"
                textSize = 13f
                setPadding(12, 0, 12, 0)
                minWidth = 0
                minimumWidth = 0
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener { showSystemSettingsDialog() }
            }
            dock.addView(settingsBtn)
        }
    }

    private fun showAddAppDialog() {
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(40, 20, 40, 10)
        }
        val nameInput = EditText(this).apply { hint = "اسم التطبيق أو اللعبة (مثلاً: ستريميو)" }
        val urlInput = EditText(this).apply { hint = "الرابط (مثلاً: web.stremio.com)" }
        layout.addView(nameInput)
        layout.addView(urlInput)

        AlertDialog.Builder(this)
            .setTitle("إضافة للشريط السفلي")
            .setView(layout)
            .setPositiveButton("إضافة") { _, _ ->
                val name = nameInput.text.toString()
                val url = urlInput.text.toString()
                if (name.isNotEmpty() && url.isNotEmpty()) {
                    settings.addApp(name, url)
                    refreshAllDocks()
                }
            }
            .setNegativeButton("إلغاء", null)
            .show()
    }

    private fun showSystemSettingsDialog() {
        val options = arrayOf(
            "التتبع: ${if (settings.isWorldLocked) "ثابت بالغرفة (6DoF)" else "يتبع نظرك دائماً"}",
            "المظهر: ${if (settings.isDarkTheme) "داكن فحمي (Charcoal)" else "أبيض زجاجي (Light)"}",
            "البيئة: ${settings.currentEnv.label}",
            "الصوت المحيطي: ${if (settings.isSoundMuted) "مكتوم 🔇" else "يعمل 🔊"}",
            "توسيط النوافذ أمامي",
            "تعديل المسافة بين العدستين (IPD)",
            "تبديل وضع النظارة / شاشة كاملة",
            "إغلاق النوافذ المفتوحة"
        )

        AlertDialog.Builder(this)
            .setTitle("إعدادات نظام NOIR Vision")
            .setItems(options) { _, which ->
                when (which) {
                    0 -> {
                        settings.isWorldLocked = !settings.isWorldLocked
                        baseYaw = null
                        basePitch = null
                    }
                    1 -> {
                        settings.isDarkTheme = !settings.isDarkTheme
                        refreshAllDocks()
                    }
                    2 -> showEnvironmentPicker()
                    3 -> {
                        settings.isSoundMuted = !settings.isSoundMuted
                        if (settings.isSoundMuted) settings.stopAudio() else settings.updateAmbientAudio()
                    }
                    4 -> {
                        baseYaw = null
                        basePitch = null
                    }
                    5 -> {
                        ipdPadding = if (ipdPadding > 60) 0 else ipdPadding + 16
                        rightEyeContainer.setPadding(ipdPadding, 0, 0, 0)
                    }
                    6 -> {
                        isStereo = !isStereo
                        rightEyeContainer.visibility = if (isStereo) View.VISIBLE else View.GONE
                    }
                    7 -> closeAllWindows()
                }
            }
            .show()
    }

    private fun showEnvironmentPicker() {
        val envs = VirtualEnv.values()
        val labels = envs.map { it.label }.toTypedArray()
        AlertDialog.Builder(this)
            .setTitle("اختر البيئة الخلفية والصوت")
            .setItems(labels) { _, index ->
                settings.currentEnv = envs[index]
                envOverlays.forEach {
                    if (settings.currentEnv == VirtualEnv.PASSTHROUGH) {
                        it.visibility = View.GONE
                    } else {
                        it.visibility = View.VISIBLE
                        it.setBackgroundColor(settings.currentEnv.bgColor)
                    }
                }
                settings.updateAmbientAudio()
            }
            .show()
    }

    private fun setHudVisibility(visible: Boolean) {
        settings.hideAllHUD = !visible
        hudGroups.forEach { it.visibility = if (visible) View.VISIBLE else View.GONE }
        showHudButtons.forEach { it.visibility = if (visible) View.GONE else View.VISIBLE }
        if (visible && webViews.firstOrNull()?.visibility != View.VISIBLE) {
            resizeHandles.forEach { it.visibility = View.GONE }
        }
    }

    private fun resizeWindows(dx: Int, dy: Int) {
        settings.windowWidth = (settings.windowWidth + dx).coerceIn(420, 1100)
        settings.windowHeight = (settings.windowHeight + dy).coerceIn(280, 750)
        webViews.forEach { wv ->
            val params = wv.layoutParams
            params.width = settings.windowWidth
            params.height = settings.windowHeight
            wv.layoutParams = params
        }
    }

    // دعم يد السوني DualSense وأي يد تحكم بلوتوث
    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.source and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK) {
            val lx = event.getAxisValue(MotionEvent.AXIS_X)
            val ly = event.getAxisValue(MotionEvent.AXIS_Y)
            if (Math.abs(lx) > 0.15f || Math.abs(ly) > 0.15f) {
                cursorX = (cursorX + lx * 0.025f).coerceIn(0.05f, 0.95f)
                cursorY = (cursorY + ly * 0.025f).coerceIn(0.05f, 0.95f)
                updateCursorPosition(PointF(cursorX, cursorY), false)
            }
            return true
        }
        return super.onGenericMotionEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (event.source and InputDevice.SOURCE_GAMEPAD == InputDevice.SOURCE_GAMEPAD) {
            when (keyCode) {
                KeyEvent.KEYCODE_BUTTON_A -> {
                    simulateClickAtCursor()
                    return true
                }
                KeyEvent.KEYCODE_BUTTON_B -> {
                    closeAllWindows()
                    return true
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun simulateClickAtCursor() {
        webViews.forEach { wv ->
            if (wv.visibility == View.VISIBLE) {
                val x = cursorX * wv.width
                val y = cursorY * wv.height
                val down = MotionEvent.obtain(SystemClock.uptimeMillis(), SystemClock.uptimeMillis(), MotionEvent.ACTION_DOWN, x, y, 0)
                val up = MotionEvent.obtain(SystemClock.uptimeMillis(), SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, x, y, 0)
                wv.dispatchTouchEvent(down)
                wv.dispatchTouchEvent(up)
                down.recycle()
                up.recycle()
            }
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
            if (!settings.isWorldLocked) {
                webViews.forEach {
                    it.translationX = 0f
                    it.translationY = 0f
                }
                return
            }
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
        if (!settings.hideAllHUD) {
            resizeHandles.forEach { it.visibility = View.VISIBLE }
        }
    }

    private fun closeAllWindows() {
        webViews.forEach { it.visibility = View.GONE }
        resizeHandles.forEach { it.visibility = View.GONE }
    }

    private fun updateCursorPosition(point: PointF?, pinching: Boolean) {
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

        handTracker = HandTracker(this) { point, pinching, justClicked ->
            runOnUiThread {
                if (point != null) {
                    cursorX = point.x
                    cursorY = point.y
                }
                updateCursorPosition(point, pinching)
                if (justClicked) simulateClickAtCursor()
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
                    "CLOSE_ALL" -> closeAllWindows()
                    "HIDE_HUD" -> setHudVisibility(false)
                    "ENV_RAIN" -> {
                        settings.currentEnv = VirtualEnv.RAIN_NIGHT
                        envOverlays.forEach {
                            it.visibility = View.VISIBLE
                            it.setBackgroundColor(settings.currentEnv.bgColor)
                        }
                        settings.updateAmbientAudio()
                    }
                }
            }
        )
    }

    override fun onDestroy() {
        super.onDestroy()
        sensorManager.unregisterListener(this)
        cameraExecutor.shutdown()
        settings.stopAudio()
        if (::voiceAssistant.isInitialized) voiceAssistant.destroy()
    }
}
