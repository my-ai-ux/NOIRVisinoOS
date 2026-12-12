package com.noir.visionos

import android.Manifest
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
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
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

data class InstalledPhoneApp(val label: String, val packageName: String)

class MainActivity : AppCompatActivity(), SensorEventListener {

    private lateinit var settings: SystemSettingsStore
    private lateinit var voiceAssistant: VoiceAssistantManager
    private lateinit var handTracker: HandTracker
    private lateinit var sensorManager: SensorManager

    private val eyeContainers = mutableListOf<FrameLayout>()
    private val webViews = mutableListOf<WebView>()
    private val settingsPanels = mutableListOf<LinearLayout>()
    private val appsDrawerPanels = mutableListOf<LinearLayout>()
    private val statusViews = mutableListOf<TextView>()
    private val hwBarViews = mutableListOf<TextView>()
    private val cursorViews = mutableListOf<View>()
    private val envOverlays = mutableListOf<View>()
    private val dockContainers = mutableListOf<LinearLayout>()
    private val keyboardContainers = mutableListOf<LinearLayout>()
    private val hudGroups = mutableListOf<View>()
    private val showHudButtons = mutableListOf<View>()

    private lateinit var rightEyeContainer: FrameLayout
    private var installedAppsList: List<InstalledPhoneApp> = emptyList()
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
    private var isSettingsPageOpen = false
    private var isAppsDrawerOpen = false
    private var isArabicKb = true
    private val cameraExecutor = Executors.newSingleThreadExecutor()
    private val uiHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        settings = SystemSettingsStore(this)
        installedAppsList = loadInstalledPhoneApps()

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
        refreshAllSettingsPages()
        refreshAllAppsDrawers()
        refreshAllKeyboards()
        startHardwareStatusLoop()
        checkPermissionsAndInit()
    }

    private fun loadInstalledPhoneApps(): List<InstalledPhoneApp> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN, null).apply { addCategory(Intent.CATEGORY_LAUNCHER) }
        return pm.queryIntentActivities(intent, 0)
            .filter { it.activityInfo.packageName != packageName }
            .map { InstalledPhoneApp(it.loadLabel(pm).toString(), it.activityInfo.packageName) }
            .sortedBy { it.label }
    }

    private fun createGlassDrawable(corner: Float = 44f, alphaHex: String = "CC"): GradientDrawable {
        return GradientDrawable(
            GradientDrawable.Orientation.TL_BR,
            intArrayOf(Color.parseColor("#${alphaHex}1C1C26"), Color.parseColor("#${alphaHex}0E0E14"))
        ).apply {
            cornerRadius = corner
            setStroke(2, Color.parseColor("#55FFFFFF"))
        }
    }

    private fun createEyeViewport(): FrameLayout {
        val container = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }
        eyeContainers.add(container)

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

        // نافذة العرض الرئيسية 3D
        val webView = WebView(this).apply {
            setLayerType(View.LAYER_TYPE_HARDWARE, null)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            settings.cacheMode = WebSettings.LOAD_DEFAULT
            webViewClient = WebViewClient()
            visibility = View.GONE
            background = createGlassDrawable(42f, "EE")
        }
        webViews.add(webView)
        container.addView(webView, FrameLayout.LayoutParams(settings.windowWidth, settings.windowHeight, Gravity.CENTER))

        // صفحة الإعدادات الزجاجية العائمة iOS 27 Glass (بدل القائمة المنبثقة!)
        val settingsPage = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(28, 22, 28, 22)
            visibility = View.GONE
            background = createGlassDrawable(48f, "E8")
        }
        settingsPanels.add(settingsPage)
        container.addView(settingsPage, FrameLayout.LayoutParams(720, 460, Gravity.CENTER))

        // درج تطبيقات الجوال المثبتة (بدون روابط)
        val appsDrawer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24, 18, 24, 18)
            visibility = View.GONE
            background = createGlassDrawable(44f, "E6")
        }
        appsDrawerPanels.add(appsDrawer)
        container.addView(appsDrawer, FrameLayout.LayoutParams(680, 420, Gravity.CENTER))

        // لوحة المفاتيح العائمة
        val kbBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(16, 12, 16, 12)
            visibility = View.GONE
            background = createGlassDrawable(38f, "EE")
        }
        keyboardContainers.add(kbBox)
        container.addView(kbBox, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = 128
        })

        // الشريط العلوي
        val topStack = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val hwBar = TextView(this).apply {
            text = "12:00 • 📶 • 🔋100%"
            setTextColor(Color.WHITE)
            textSize = 10f
            setPadding(24, 8, 24, 8)
            background = createGlassDrawable(50f, "BB")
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
            background = createGlassDrawable(50f, "AA")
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
            background = createGlassDrawable(40f, "88")
            setOnClickListener { setHudVisibility(true) }
        }
        showHudButtons.add(showHudBtn)
        container.addView(showHudBtn, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END).apply {
            topMargin = 20
            marginEnd = 24
        })

        // القائمة السفلية الزجاجية بنمط iOS 27
        val dock = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(20, 10, 20, 10)
            background = createGlassDrawable(56f, "CC")
        }
        dockContainers.add(dock)
        hudGroups.add(dock)
        container.addView(dock, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply { bottomMargin = 18 })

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

        return container
    }

    private fun refreshAllDocks() {
        dockContainers.forEach { dock ->
            dock.removeAllViews()

            // أول 4 تطبيقات مثبتة على جوالك مباشرة
            installedAppsList.take(4).forEach { phoneApp ->
                val btn = Button(this).apply {
                    text = phoneApp.label.take(9)
                    setTextColor(Color.WHITE)
                    textSize = 10f
                    setPadding(14, 6, 14, 6)
                    minWidth = 0
                    minimumWidth = 0
                    background = createGlassDrawable(30f, "66")
                    setOnClickListener { launchInstalledApp(phoneApp.packageName) }
                }
                dock.addView(btn)
            }

            // زر عرض كل تطبيقات الجوال المثبتة (بدون روابط)
            val allAppsBtn = Button(this).apply {
                text = "📱 التطبيقات"
                setTextColor(Color.WHITE)
                textSize = 10.5f
                setPadding(16, 6, 16, 6)
                background = createGlassDrawable(30f, "99")
                setOnClickListener {
                    isAppsDrawerOpen = !isAppsDrawerOpen
                    isSettingsPageOpen = false
                    refreshAllAppsDrawers()
                    refreshAllSettingsPages()
                }
            }
            dock.addView(allAppsBtn)

            // زر الكيبورد العائم
            val kbBtn = Button(this).apply {
                text = "⌨️"
                textSize = 13f
                setPadding(12, 6, 12, 6)
                minWidth = 0
                minimumWidth = 0
                background = createGlassDrawable(30f, "66")
                setOnClickListener {
                    isKeyboardVisible = !isKeyboardVisible
                    refreshAllKeyboards()
                }
            }
            dock.addView(kbBtn)

            // زر الإعدادات (يفتح صفحة زجاجية طافية في الغرفة!)
            val settingsBtn = Button(this).apply {
                text = "⚙️ الإعدادات"
                setTextColor(Color.WHITE)
                textSize = 10.5f
                setPadding(16, 6, 16, 6)
                background = createGlassDrawable(30f, "99")
                setOnClickListener {
                    isSettingsPageOpen = !isSettingsPageOpen
                    isAppsDrawerOpen = false
                    refreshAllSettingsPages()
                    refreshAllAppsDrawers()
                }
            }
            dock.addView(settingsBtn)
        }
    }

    private fun refreshAllAppsDrawers() {
        appsDrawerPanels.forEach { panel ->
            panel.removeAllViews()
            panel.visibility = if (isAppsDrawerOpen) View.VISIBLE else View.GONE

            val header = TextView(this).apply {
                text = "📱 تطبيقات الجوال المثبتة (اضغط بيدك في الهواء للفتح)"
                setTextColor(Color.WHITE)
                textSize = 13f
                setPadding(0, 0, 0, 12)
            }
            panel.addView(header)

            val scroll = ScrollView(this)
            val listBox = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

            installedAppsList.forEach { app ->
                val rowBtn = Button(this).apply {
                    text = "▶  ${app.label}"
                    gravity = Gravity.START or Gravity.CENTER_VERTICAL
                    setTextColor(Color.WHITE)
                    textSize = 12f
                    setPadding(20, 12, 20, 12)
                    background = createGlassDrawable(24f, "55")
                    setOnClickListener {
                        isAppsDrawerOpen = false
                        refreshAllAppsDrawers()
                        launchInstalledApp(app.packageName)
                    }
                }
                listBox.addView(rowBtn)
            }
            scroll.addView(listBox)
            panel.addView(scroll)
        }
    }

    private fun refreshAllSettingsPages() {
        settingsPanels.forEach { panel ->
            panel.removeAllViews()
            panel.visibility = if (isSettingsPageOpen) View.VISIBLE else View.GONE

            val title = TextView(this).apply {
                text = "⚙️ إعدادات NOIR Vision (iOS 27 Glass)"
                setTextColor(Color.WHITE)
                textSize = 15f
                setPadding(0, 0, 0, 14)
            }
            panel.addView(title)

            val scroll = ScrollView(this)
            val itemsBox = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

            fun addGlassSettingButton(label: String, onClick: () -> Unit) {
                val btn = Button(this).apply {
                    text = label
                    gravity = Gravity.START or Gravity.CENTER_VERTICAL
                    setTextColor(Color.WHITE)
                    textSize = 12f
                    setPadding(20, 14, 20, 14)
                    background = createGlassDrawable(26f, "66")
                    setOnClickListener {
                        onClick()
                        refreshAllSettingsPages()
                    }
                }
                itemsBox.addView(btn)
            }

            addGlassSettingButton("⚡ القوة الكاملة: ${if (settings.isMaxPerformance) "مفعّلة (يُنصح بالشاحن ⚠️)" else "متوازنة"}") {
                settings.isMaxPerformance = !settings.isMaxPerformance
            }
            addGlassSettingButton("🎮 أزرار اليد: ${settings.glyphMode} (تلقائي / سوني / إكسبوكس)") {
                settings.glyphMode = when (settings.glyphMode) { "AUTO" -> "SONY"; "SONY" -> "XBOX"; else -> "AUTO" }
                updateHardwareStatusBar()
            }
            addGlassSettingButton("🖥️ وضع PC (ماوس وكيبورد لجميع الألعاب): ${if (settings.isPCMode) "مفعّل ✅" else "معطّل"}") {
                settings.isPCMode = !settings.isPCMode
            }
            addGlassSettingButton("🚶 حماية المشي (فتح الكاميرا تلقائياً): ${if (settings.safetyBoundaryEnabled) "مفعّلة ✅" else "معطّلة"}") {
                settings.safetyBoundaryEnabled = !settings.safetyBoundaryEnabled
            }
            addGlassSettingButton("📍 التتبع: ${if (settings.isWorldLocked) "ثابت بالغرفة (6DoF)" else "يتبع نظرك"}") {
                settings.isWorldLocked = !settings.isWorldLocked
                baseYaw = null; basePitch = null; manualOffsetX = 0f; manualOffsetY = 0f
            }
            addGlassSettingButton("👓 تعديل المسافة بين العدستين (IPD)") {
                ipdPadding = if (ipdPadding > 60) 0 else ipdPadding + 16
                rightEyeContainer.setPadding(ipdPadding, 0, 0, 0)
            }
            addGlassSettingButton("❌ إغلاق صفحة الإعدادات") {
                isSettingsPageOpen = false
            }

            scroll.addView(itemsBox)
            panel.addView(scroll)
        }
    }

    private fun launchInstalledApp(pkgName: String) {
        val launchIntent = packageManager.getLaunchIntentForPackage(pkgName)
        if (launchIntent != null) {
            startActivity(launchIntent)
        }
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
                        minWidth = 44; minimumWidth = 44
                        minHeight = 52; minimumHeight = 52
                        setBackgroundColor(Color.parseColor("#33FFFFFF"))
                        setOnClickListener { injectTextToWeb(key) }
                    }
                    rowLayout.addView(btn)
                }
                box.addView(rowLayout)
            }

            val bottomRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            bottomRow.addView(Button(this).apply {
                text = if (isArabicKb) "EN" else "عربي"
                setTextColor(Color.WHITE); textSize = 10f
                setOnClickListener { isArabicKb = !isArabicKb; refreshAllKeyboards() }
            })
            bottomRow.addView(Button(this).apply {
                text = "مسافة"
                setTextColor(Color.WHITE); textSize = 10f
                setOnClickListener { injectTextToWeb(" ") }
            })
            bottomRow.addView(Button(this).apply {
                text = "⌫"
                setTextColor(Color.parseColor("#FF6B6B")); textSize = 12f
                setOnClickListener { injectTextToWeb("BACKSPACE") }
            })
            bottomRow.addView(Button(this).apply {
                text = "↵"
                setTextColor(Color.parseColor("#C084FC")); textSize = 12f
                setOnClickListener { injectTextToWeb("ENTER") }
            })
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

    private fun setHudVisibility(visible: Boolean) {
        settings.hideAllHUD = !visible
        hudGroups.forEach { it.visibility = if (visible) View.VISIBLE else View.GONE }
        showHudButtons.forEach { it.visibility = if (visible) View.GONE else View.VISIBLE }
        if (!visible) {
            isKeyboardVisible = false
            isSettingsPageOpen = false
            isAppsDrawerOpen = false
            refreshAllKeyboards()
            refreshAllSettingsPages()
            refreshAllAppsDrawers()
        }
    }

    /// إرسال لمسة هوائية حقيقية للنظام تضغط على القائمة السفلية والإعدادات وأي زر قدامك!
    private fun simulateGlobalAirTouch() {
        eyeContainers.forEach { container ->
            val x = cursorX * container.width
            val y = cursorY * container.height
            val now = SystemClock.uptimeMillis()
            val down = MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, x, y, 0)
            val up = MotionEvent.obtain(now, now + 30, MotionEvent.ACTION_UP, x, y, 0)
            container.dispatchTouchEvent(down)
            container.dispatchTouchEvent(up)
            down.recycle()
            up.recycle()
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
            if (!settings.isWorldLocked) {
                webViews.forEach { it.translationX = manualOffsetX; it.translationY = manualOffsetY }
                settingsPanels.forEach { it.translationX = manualOffsetX; it.translationY = manualOffsetY }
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

            webViews.forEach { it.translationX = deltaX + manualOffsetX; it.translationY = deltaY + manualOffsetY }
            settingsPanels.forEach { it.translationX = deltaX + manualOffsetX; it.translationY = deltaY + manualOffsetY }
        } else if (event.sensor.type == Sensor.TYPE_LINEAR_ACCELERATION) {
            if (settings.safetyBoundaryEnabled && settings.currentEnv != VirtualEnv.PASSTHROUGH) {
                val acc = sqrt(event.values[0] * event.values[0] + event.values[1] * event.values[1] + event.values[2] * event.values[2])
                if (acc > 2.4f) envOverlays.forEach { it.visibility = View.GONE }
                else if (acc < 0.6f) envOverlays.forEach { it.visibility = View.VISIBLE; it.setBackgroundColor(settings.currentEnv.bgColor) }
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
    }

    private fun closeAllWindows() {
        webViews.forEach { it.visibility = View.GONE }
        isSettingsPageOpen = false
        isAppsDrawerOpen = false
        refreshAllSettingsPages()
        refreshAllAppsDrawers()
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
                if (justClicked) simulateGlobalAirTouch()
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
