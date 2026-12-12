package com.noir.visionos

import android.Manifest
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PointF
import android.graphics.drawable.GradientDrawable
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.input.InputManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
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
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.sqrt

class MainActivity : AppCompatActivity(), SensorEventListener {

    private lateinit var settings: SystemSettingsStore
    private lateinit var voiceAssistant: VoiceAssistantManager
    private lateinit var handTracker: HandTracker
    private lateinit var sensorManager: SensorManager

    private val webViews = mutableListOf<WebView>()
    private val statusViews = mutableListOf<TextView>()
    private val hwBarViews = mutableListOf<TextView>()
    private val cursorViews = mutableListOf<View>()
    private val envOverlays = mutableListOf<View>()
    private val dockContainers = mutableListOf<LinearLayout>()
    private val keyboardContainers = mutableListOf<LinearLayout>()
    private val hudGroups = mutableListOf<View>()
    private val showHudButtons = mutableListOf<View>()
    private val resizeHandles = mutableListOf<View>()

    private lateinit var rightEyeContainer: FrameLayout
    private var isStereo = true
    private var ipdPadding = 8
    private var baseYaw: Float? = null
    private var basePitch: Float? = null
    private var manualOffsetX = 0f
    private var manualOffsetY = 0f
    private var cursorX = 0.5f
    private var cursorY = 0.5f
    private var lastPinchX: Float? = null
    private var lastPinchY: Float? = null
    private var pinchHoldFrames = 0
    private var frameSkipCounter = 0
    private var isKeyboardVisible = false
    private var isArabicKb = true
    private val cameraExecutor = Executors.newSingleThreadExecutor()
    private val uiHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        settings = SystemSettingsStore(this)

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
        refreshAllKeyboards()
        startHardwareStatusLoop()
        checkPermissionsAndInit()
    }

    private fun createEyeViewport(): FrameLayout {
        val container = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }

        val previewView = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.PERFORMANCE
        }
        container.addView(previewView, FrameLayout.LayoutParams(-1, -1))
        startCamera(previewView)

        val envView = View(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            visibility = View.GONE
        }
        envOverlays.add(envView)
        container.addView(envView, FrameLayout.LayoutParams(-1, -1))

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
                    MotionEvent.ACTION_DOWN -> { startX = event.rawX; startY = event.rawY; true }
                    MotionEvent.ACTION_MOVE -> {
                        val dx = (event.rawX - startX).toInt()
                        val dy = (event.rawY - startY).toInt()
                        startX = event.rawX; startY = event.rawY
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

        // لوحة المفاتيح العائمة
        val kbBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(16, 12, 16, 12)
            visibility = View.GONE
            background = GradientDrawable().apply {
                cornerRadius = 36f
                setColor(Color.parseColor("#EE181822"))
            }
        }
        keyboardContainers.add(kbBox)
        container.addView(kbBox, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = 125
        })

        val topStack = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val hwBar = TextView(this).apply {
            text = "12:00 • 📶 • 🔋100%"
            setTextColor(Color.WHITE)
            textSize = 10f
            setPadding(22, 8, 22, 8)
            background = GradientDrawable().apply {
                cornerRadius = 50f
                setColor(Color.parseColor("#BB14141C"))
            }
        }
        hwBarViews.add(hwBar)
        topStack.addView(hwBar)

        val voiceRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val statusText = TextView(this).apply {
            text = "قل: NOIR شغل"
            setTextColor(Color.WHITE)
            textSize = 10.5f
            setPadding(22, 8, 22, 8)
            background = GradientDrawable().apply {
                cornerRadius = 50f
                setColor(Color.parseColor("#AA1C1C24"))
            }
        }
        statusViews.add(statusText)
        voiceRow.addView(statusText)

        val hideBtn = Button(this).apply {
            text = "👁"
            textSize = 11f
            minWidth = 0
            minimumWidth = 0
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { setHudVisibility(false) }
        }
        voiceRow.addView(hideBtn)
        topStack.addView(voiceRow)

        hudGroups.add(topStack)
        container.addView(topStack, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply { topMargin = 14 })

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

    private fun refreshAllKeyboards() {
        val rows = if (isArabicKb) {
            listOf(
                listOf("ض", "ص", "ث", "ق", "ف", "غ", "ع", "ه", "خ", "ح"),
                listOf("ش", "س", "ي", "ب", "ل", "ا", "ت", "ن", "م", "ك"),
                listOf("ر", "لا", "ى", "ة", "و", "ز", "ظ")
            )
        } else {
            listOf(
                listOf("Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"),
                listOf("A", "S", "D", "F", "G", "H", "J", "K", "L"),
                listOf("Z", "X", "C", "V", "B", "N", "M")
            )
        }

        keyboardContainers.forEach { box ->
            box.removeAllViews()
            box.visibility = if (isKeyboardVisible) View.VISIBLE else View.GONE

            for (row in rows) {
                val rowLayout = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
                for (key in row) {
                    val btn = Button(this).apply {
                        text = key
                        setTextColor(Color.WHITE)
                        textSize = 11f
                        setPadding(8, 2, 8, 2)
                        minWidth = 44
                        minimumWidth = 44
                        minHeight = 52
                        minimumHeight = 52
                        setBackgroundColor(Color.parseColor("#33FFFFFF"))
                        setOnClickListener { injectTextToWeb(key) }
                    }
                    rowLayout.addView(btn)
                }
                box.addView(rowLayout)
            }

            val bottomRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            val langBtn = Button(this).apply {
                text = if (isArabicKb) "EN" else "عربي"
                setTextColor(Color.WHITE)
                textSize = 10f
                setOnClickListener { isArabicKb = !isArabicKb; refreshAllKeyboards() }
            }
            val spaceBtn = Button(this).apply {
                text = "مسافة"
                setTextColor(Color.WHITE)
                textSize = 10f
                setOnClickListener { injectTextToWeb(" ") }
            }
            val backBtn = Button(this).apply {
                text = "⌫"
                setTextColor(Color.parseColor("#FF6B6B"))
                textSize = 12f
                setOnClickListener { injectTextToWeb("BACKSPACE") }
            }
            val enterBtn = Button(this).apply {
                text = "↵"
                setTextColor(Color.parseColor("#C084FC"))
                textSize = 12f
                setOnClickListener { injectTextToWeb("ENTER") }
            }
            bottomRow.addView(langBtn)
            bottomRow.addView(spaceBtn)
            bottomRow.addView(backBtn)
            bottomRow.addView(enterBtn)
            box.addView(bottomRow)
        }
    }

    private fun injectTextToWeb(key: String) {
        val js = when (key) {
            "BACKSPACE" -> "var el=document.activeElement; if(el && el.value!==undefined){ el.value=el.value.slice(0,-1); el.dispatchEvent(new Event('input',{bubbles:true})); }"
            "ENTER" -> "var el=document.activeElement; if(el){ el.form ? el.form.submit() : el.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',keyCode:13,bubbles:true})); }"
            else -> "var el=document.activeElement; if(el && el.value!==undefined){ el.value+='$key'; el.dispatchEvent(new Event('input',{bubbles:true})); }"
        }
        webViews.forEach { if (it.visibility == View.VISIBLE) it.evaluateJavascript(js, null) }
    }

    private fun startHardwareStatusLoop() {
        val runnable = object : Runnable {
            override fun run() {
                updateHardwareStatusBar()
                uiHandler.postDelayed(this, 3000)
            }
        }
        uiHandler.post(runnable)
    }

    private fun updateHardwareStatusBar() {
        val time = SimpleDateFormat("h:mm a", Locale.US).format(Date())
        val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val batLevel = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val batIntent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val status = batIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL
        val batStr = if (isCharging) "⚡$batLevel%" else "🔋$batLevel%"

        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val caps = cm.getNetworkCapabilities(cm.activeNetwork)
        val netStr = when {
            caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true -> "WiFi 📶"
            caps?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true -> "5G 📶"
            else -> "Offline"
        }

        val im = getSystemService(Context.INPUT_SERVICE) as InputManager
        var gamepadInfo = ""
        var mouseConnected = false
        var kbConnected = false

        for (id in im.inputDeviceIds) {
            val dev = im.getInputDevice(id) ?: continue
            val src = dev.sources
            if (src and InputDevice.SOURCE_GAMEPAD == InputDevice.SOURCE_GAMEPAD) {
                val glyphs = getActiveGlyphs(dev.name)
                val devBat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && dev.batteryState.isPresent) {
                    " ${(dev.batteryState.capacity * 100).toInt()}%"
                } else ""
                gamepadInfo = " | 🎮 $glyphs$devBat"
            }
            if (src and InputDevice.SOURCE_MOUSE == InputDevice.SOURCE_MOUSE) mouseConnected = true
            if (src and InputDevice.SOURCE_KEYBOARD == InputDevice.SOURCE_KEYBOARD && !dev.isVirtual) kbConnected = true
        }

        val peripherals = (if (mouseConnected) " 🖱️" else "") + (if (kbConnected) " ⌨️" else "")
        val fullText = "$time • $netStr • $batStr$gamepadInfo$peripherals"

        hwBarViews.forEach { tv ->
            tv.text = fullText
            tv.setTextColor(if (batLevel <= 20 && !isCharging) Color.parseColor("#FF5252") else Color.WHITE)
        }
    }

    private fun getActiveGlyphs(deviceName: String): String {
        val mode = if (settings.glyphMode == "AUTO") {
            val n = deviceName.lowercase()
            if (n.contains("sony") || n.contains("dualsense") || n.contains("dualshock") || n.contains("wireless controller")) "SONY" else "XBOX"
        } else settings.glyphMode
        return if (mode == "SONY") "✕ ○ □ △" else "A B X Y"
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

            for (app in settings.customApps) {
                val btn = Button(this).apply {
                    text = app.title
                    setTextColor(textColor)
                    textSize = 10f
                    setPadding(10, 0, 10, 0)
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

            val kbBtn = Button(this).apply {
                text = "⌨️"
                textSize = 13f
                setPadding(10, 0, 10, 0)
                minWidth = 0
                minimumWidth = 0
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener {
                    isKeyboardVisible = !isKeyboardVisible
                    refreshAllKeyboards()
                }
            }
            dock.addView(kbBtn)

            val addBtn = Button(this).apply {
                text = "+"
                setTextColor(Color.parseColor("#A855F7"))
                textSize = 14f
                setPadding(12, 0, 12, 0)
                minWidth = 0
                minimumWidth = 0
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener { showAddAppDialog() }
            }
            dock.addView(addBtn)

            val settingsBtn = Button(this).apply {
                text = "⚙️"
                textSize = 13f
                setPadding(10, 0, 10, 0)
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
        val nameInput = EditText(this).apply { hint = "اسم التطبيق أو اللعبة" }
        val urlInput = EditText(this).apply { hint = "الرابط (مثلاً: play.geforcenow.com)" }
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
            "⚡ القوة الكاملة: ${if (settings.isMaxPerformance) "مفعّلة (يُنصح بالشاحن ⚠️)" else "متوازنة"}",
            "🚶 حماية المشي (فتح الكاميرا تلقائياً): ${if (settings.safetyBoundaryEnabled) "مفعّلة ✅" else "معطّلة"}",
            "🎮 الألعاب والتحكم (أزرار سوني/إكسبوكس + وضع PC)",
            "📍 التتبع: ${if (settings.isWorldLocked) "ثابت بالغرفة (6DoF)" else "يتبع نظرك دائماً"}",
            "🎨 المظهر: ${if (settings.isDarkTheme) "داكن فحمي (Charcoal)" else "أبيض زجاجي (Light)"}",
            "🌌 البيئة: ${settings.currentEnv.label}",
            "🔊 الصوت المحيطي: ${if (settings.isSoundMuted) "مكتوم 🔇" else "يعمل 🔊"}",
            "🎯 توسيط النوافذ أمامي",
            "👓 تعديل المسافة بين العدستين (IPD)",
            "📱 تبديل وضع النظارة / شاشة كاملة",
            "❌ إغلاق النوافذ المفتوحة"
        )

        AlertDialog.Builder(this)
            .setTitle("إعدادات نظام NOIR Vision")
            .setItems(options) { _, which ->
                when (which) {
                    0 -> {
                        settings.isMaxPerformance = !settings.isMaxPerformance
                        if (settings.isMaxPerformance) {
                            AlertDialog.Builder(this)
                                .setTitle("تم تفعيل وضع القوة الكاملة ⚡")
                                .setMessage("تنبيه: هذا الوضع يستهلك البطارية بسرعة ويرفع حرارة الجهاز، يُنصح بتوصيل الجوال بالشاحن أثناء اللعب.")
                                .setPositiveButton("حسناً", null)
                                .show()
                        }
                    }
                    1 -> settings.safetyBoundaryEnabled = !settings.safetyBoundaryEnabled
                    2 -> showGamingAndControlsDialog()
                    3 -> {
                        settings.isWorldLocked = !settings.isWorldLocked
                        baseYaw = null; basePitch = null; manualOffsetX = 0f; manualOffsetY = 0f
                    }
                    4 -> {
                        settings.isDarkTheme = !settings.isDarkTheme
                        refreshAllDocks()
                    }
                    5 -> showEnvironmentPicker()
                    6 -> {
                        settings.isSoundMuted = !settings.isSoundMuted
                        if (settings.isSoundMuted) settings.stopAudio() else settings.updateAmbientAudio()
                    }
                    7 -> { baseYaw = null; basePitch = null; manualOffsetX = 0f; manualOffsetY = 0f }
                    8 -> {
                        ipdPadding = if (ipdPadding > 60) 0 else ipdPadding + 16
                        rightEyeContainer.setPadding(ipdPadding, 0, 0, 0)
                    }
                    9 -> {
                        isStereo = !isStereo
                        rightEyeContainer.visibility = if (isStereo) View.VISIBLE else View.GONE
                    }
                    10 -> closeAllWindows()
                }
            }
            .show()
    }

    private fun showGamingAndControlsDialog() {
        val gamingOptions = arrayOf(
            "شكل أزرار اليد: ${settings.glyphMode} (اضغط للتبديل: تلقائي / سوني / إكسبوكس)",
            "وضع PC (ماوس وكيبورد لجميع الألعاب): ${if (settings.isPCMode) "مفعّل ✅" else "معطّل"}"
        )
        AlertDialog.Builder(this)
            .setTitle("صفحة الألعاب والتحكم 🎮")
            .setItems(gamingOptions) { _, idx ->
                if (idx == 0) {
                    settings.glyphMode = when (settings.glyphMode) {
                        "AUTO" -> "SONY"
                        "SONY" -> "XBOX"
                        else -> "AUTO"
                    }
                    updateHardwareStatusBar()
                } else {
                    settings.isPCMode = !settings.isPCMode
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
        if (!visible) {
            isKeyboardVisible = false
            refreshAllKeyboards()
        }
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

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (settings.isPCMode && event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_DPAD_UP -> { cursorY = (cursorY - 0.04f).coerceIn(0.05f, 0.95f); simulateClickAtCursor(); return true }
                KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_DPAD_DOWN -> { cursorY = (cursorY + 0.04f).coerceIn(0.05f, 0.95f); simulateClickAtCursor(); return true }
                KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_DPAD_LEFT -> { cursorX = (cursorX - 0.04f).coerceIn(0.05f, 0.95f); simulateClickAtCursor(); return true }
                KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_DPAD_RIGHT -> { cursorX = (cursorX + 0.04f).coerceIn(0.05f, 0.95f); simulateClickAtCursor(); return true }
                KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_ENTER -> { simulateClickAtCursor(); return true }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (event.source and InputDevice.SOURCE_GAMEPAD == InputDevice.SOURCE_GAMEPAD) {
            when (keyCode) {
                KeyEvent.KEYCODE_BUTTON_A -> { simulateClickAtCursor(); return true }
                KeyEvent.KEYCODE_BUTTON_B -> { closeAllWindows(); return true }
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
                webViews.forEach { it.translationX = manualOffsetX; it.translationY = manualOffsetY }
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
                it.translationX = deltaX + manualOffsetX
                it.translationY = deltaY + manualOffsetY
            }
        } else if (event.sensor.type == Sensor.TYPE_LINEAR_ACCELERATION) {
            // حماية المشي: كشف الحركة الجسدية القوية وإظهار الكاميرا الحقيقية
            if (settings.safetyBoundaryEnabled && settings.currentEnv != VirtualEnv.PASSTHROUGH) {
                val acc = sqrt(event.values[0] * event.values[0] + event.values[1] * event.values[1] + event.values[2] * event.values[2])
                if (acc > 2.4f) {
                    envOverlays.forEach { it.visibility = View.GONE }
                } else if (acc < 0.6f) {
                    envOverlays.forEach {
                        it.visibility = View.VISIBLE
                        it.setBackgroundColor(settings.currentEnv.bgColor)
                    }
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun openUrlInEyes(url: String) {
        webViews.forEach {
            it.settings.userAgentString = if (settings.isPCMode) {
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
            } else null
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
                        frameSkipCounter++
                        if (settings.isMaxPerformance || frameSkipCounter % 2 == 0) {
                            val bmp = imageProxy.toBitmap()
                            if (::handTracker.isInitialized) handTracker.processBitmap(bmp)
                        }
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
        sensorManager.getDefaultSensor(Sensor.TYPE_LINEAR_ACCELERATION)?.let {
            sensorManager.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }

        handTracker = HandTracker(this) { point, pinching, justClicked ->
            runOnUiThread {
                if (point != null) {
                    cursorX = point.x; cursorY = point.y
                    if (pinching) {
                        pinchHoldFrames++
                        if (pinchHoldFrames > 6 && lastPinchX != null && lastPinchY != null) {
                            manualOffsetX += (point.x - lastPinchX!!) * 900f
                            manualOffsetY += (point.y - lastPinchY!!) * 600f
                        }
                        lastPinchX = point.x
                        lastPinchY = point.y
                    } else {
                        pinchHoldFrames = 0
                        lastPinchX = null
                        lastPinchY = null
                    }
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
