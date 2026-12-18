package de.dien8schicht.n8_client

// N8 Client – Android-Anbindung:
//  • Bluetooth-Audio: verbundene Headsets/Lautsprecher mit Name, Profil und Akkustand, Audio-Route (Mikrofon/Ton über BT)
//  • PoC-Funkgeräte: PTT-Taste über Broadcast-Intents der Hersteller (auch im Hintergrund) und über Tastencodes
//    (z. B. Hytera 634, im Vordergrund); Geräteerkennung über Hersteller, Eingabegeräte und PoC-Apps
//  • Hintergrund: „Zurück“ schickt die App in den Hintergrund statt sie zu beenden
//  • Mini-Ansicht (1.39.0, z. B. ELINK YM-258 mit 160×128): Tasten (Steuerkreuz, OK, Softkeys, Ziffern) gehen als
//    Ereignis „navkey“ an die Oberfläche; Home-App (Startbildschirm) über den abschaltbaren Alias „HomeAlias“
//  • Gerät programmieren (1.40.0, N8 CPS): Tastenbelegung kurz/lang („navkey“ mit Feld „fn“), Drehknopf (Keycodes oder
//    Scroll-Ereignisse → fn „enc:+1“/„enc:-1“), Tasten lernen („rawkey“), Bestätigungsdialog, Taschenlampe
//  • WLAN einrichten (1.43.0): wifiState/wifiScan/wifiConnect/wifiForget/wifiSelect/wifiEnable → WifiSetup.kt

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var events: EventChannel.EventSink? = null
    private var pttReceiver: BroadcastReceiver? = null
    private var btReceiver: BroadcastReceiver? = null
    private var audioCallback: AudioDeviceCallback? = null
    private val main = Handler(Looper.getMainLooper())
    private val spp = SppPtt { emit(it) }
    private val wifi by lazy { WifiSetup(this) }
    private var commListener: Any? = null
    /** Bluetooth-Profile (Freisprechen, Medien, LE-Audio) – nur Geräte mit verbundenem Audio-Profil zählen als aktiv */
    private val profiles = mutableMapOf<Int, android.bluetooth.BluetoothProfile>()

    // PTT-Nachrichten, -Tasten und Lern-Modus liegen seit 1.46.0 in PttHub (auch für Dienst/Empfänger im Hintergrund)
    private var pocKeys: Set<Int>
        get() = PttHub.pocKeys
        set(v) { PttHub.saveKeys(this, v, PttHub.pttKeys) }
    private var pocLearn: Boolean
        get() = PttHub.pocLearn
        set(v) { PttHub.pocLearn = v; MediaPtt.refresh(this) } // 1.81.0: Medientasten (Bluetooth) mit anlernen
    /** Mini-Ansicht aktiv: Navigationstasten an die Oberfläche geben (ohne Touch bedienbar). */
    @Volatile private var miniKeys = false
    /** Tastenbelegung aus der CPS: Keycode → (kurz, lang). */
    @Volatile private var keyMap: Map<Int, Pair<String, String>> = emptyMap()
    @Volatile private var encCw = 0
    @Volatile private var encCcw = 0
    @Volatile private var encScroll = false
    private var cpsLearn: Boolean
        get() = PttHub.cpsLearn
        set(v) { PttHub.cpsLearn = v; MediaPtt.refresh(this) }
    private var mapDown = -1
    private var longFired = false
    private var longTask: Runnable? = null
    private var mapPtt = -1
    private val navKeys = mapOf(
        19 to "up", 20 to "down", 21 to "left", 22 to "right", 23 to "ok", 66 to "ok", 160 to "ok",
        1 to "softLeft", 2 to "softRight", 82 to "menu", 4 to "back", 111 to "back", 5 to "call", 6 to "end",
        7 to "d0", 8 to "d1", 9 to "d2", 10 to "d3", 11 to "d4", 12 to "d5", 13 to "d6", 14 to "d7", 15 to "d8", 16 to "d9",
        17 to "star", 18 to "pound"
    )
    private val homeAlias = "de.dien8schicht.n8_client.HomeAlias"
    private var pocDown = -1

    /** Kandidaten für die Erkennung einer PTT-Taste an den Eingabegeräten. */
    private val pttKeyCandidates = intArrayOf(634, 228, 230, 301, 381, 520, 521, 522)
    private val pocPackages = listOf(
        "com.hytera.ocean", "com.hytalkpro.ocean", "com.hytera.hytalk", "com.hytera.poc", "com.inrico.poc", "com.corget", "com.caltta.ptt"
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val msg = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(msg, "de.dien8schicht.n8/system").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "moveToBack" -> result.success(moveTaskToBack(true))
                    "quitApp" -> result.success(quitApp(call.argument<Boolean>("home") ?: false))
                    "installApk" -> result.success(installApk(call.argument<String>("path") ?: ""))
                    "btLink" -> btLink(call.argument<Boolean>("on") ?: false, call.argument<String>("address") ?: "") { result.success(it) }
                    "bondedDevices" -> result.success(bondedDevices())
                    "permState" -> result.success(permState())
                    "openSettings" -> result.success(openSettings(call.argument<String>("kind") ?: "app"))
                    "selectMedia" -> result.success(selectMedia(call.argument<String>("address") ?: ""))
                    "sppStart" -> {
                        spp.start(call.argument<String>("address") ?: "")
                        result.success(true)
                    }
                    "sppStop" -> {
                        spp.stop()
                        result.success(true)
                    }
                    "apkInfo" -> result.success(apkInfo(call.argument<String>("path") ?: ""))
                    "installSource" -> result.success(installSource())
                    "saveApkToDownloads" -> result.success(saveApkToDownloads(call.argument<String>("path") ?: ""))
                    "uninstallSelf" -> {
                        startActivity(Intent(Intent.ACTION_DELETE, android.net.Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "audioRoute" -> result.success(audioRoute())
                    "setBluetoothRoute" -> result.success(setBluetoothRoute(call.argument<Boolean>("on") ?: false, call.argument<Boolean>("media") ?: false, call.argument<String>("address") ?: ""))
                    "hwInfo" -> result.success(hwInfo())
                    "cm108List" -> result.success(cm108List())
                    "cm108Open" -> cm108Open(call.argument<String>("id") ?: "") { result.success(it) }
                    "cm108Gpio" -> result.success(cm108Gpio(call.argument<Int>("data") ?: 0, call.argument<Int>("dir") ?: 0))
                    "cm108Input" -> result.success(cm108Last)
                    "cm108Close" -> { cm108Close(); result.success(true) }
                    "pocInfo" -> result.success(pocInfo())
                    "displayInfo" -> result.success(displayInfo())
                    "setPocKeys" -> {
                        pocKeys = (call.argument<List<Int>>("keys") ?: emptyList()).toSet()
                        result.success(true)
                    }
                    "pocLearn" -> {
                        pocLearn = call.argument<Boolean>("on") ?: false
                        result.success(true)
                    }
                    "setMiniKeys" -> {
                        miniKeys = call.argument<Boolean>("on") ?: false
                        result.success(true)
                    }
                    "setKeyMap" -> {
                        val m = mutableMapOf<Int, Pair<String, String>>()
                        for (e in call.argument<List<Map<String, Any?>>>("keys") ?: emptyList()) {
                            val code = (e["code"] as? Number)?.toInt() ?: continue
                            m[code] = Pair(e["short"] as? String ?: "none", e["long"] as? String ?: "none")
                        }
                        keyMap = m
                        PttHub.saveKeys(this, PttHub.pocKeys, m.filterValues { it.first == "ptt" || it.second == "ptt" }.keys)
                        encCw = call.argument<Int>("cw") ?: 0
                        encCcw = call.argument<Int>("ccw") ?: 0
                        encScroll = call.argument<Boolean>("scroll") ?: false
                        result.success(true)
                    }
                    "cpsLearn" -> {
                        cpsLearn = call.argument<Boolean>("on") ?: false
                        result.success(true)
                    }
                    "cpsPin" -> { cpsPin(call.argument<String>("pin") ?: "", call.argument<Boolean>("dialog") ?: true); result.success(true) }
                    "cpsConfirm" -> cpsConfirm(call.argument<String>("title") ?: "", call.argument<String>("text") ?: "") { result.success(it) }
                    "torch" -> result.success(torch(call.argument<Boolean>("on") ?: false))
                    "cpsMulticast" -> result.success(cpsMulticast(call.argument<Boolean>("on") ?: false))
                    // 1.67.0: Beleuchtung nur für dieses Fenster (Bildschirmschoner 10 %); -1 = wieder wie im System
                    "brightness" -> result.success(setBrightness(call.argument<Double>("level") ?: -1.0))
                    // 1.71.0: Systemhelligkeit (0…255, gilt auch außerhalb des Clients) und Tastenbeleuchtung
                    "sysBrightness" -> result.success(sysBrightness(call.argument<Int>("value") ?: -1))
                    // 1.76.0: Zeit bis Display aus (ms; 0 = Wert vor dem Client wiederherstellen, -1 = nie)
                    "screenOff" -> result.success(screenOff(call.argument<Int>("ms") ?: 0))
                    "keyLight" -> {
                        @Suppress("UNCHECKED_CAST")
                        val m = (call.arguments as? Map<String, Any?>) ?: emptyMap()
                        if (m.isNotEmpty()) KeyLight.configure(this, m) else KeyLight.start(this)
                        if (m["dim"] is Boolean) KeyLight.screenDim(m["dim"] as Boolean)
                        result.success(KeyLight.state())
                    }
                    "ledProbe" -> result.success(ledProbe(call.argument<List<String>>("actions") ?: emptyList()))
                    "ledSet" -> {
                        @Suppress("UNCHECKED_CAST")
                        result.success(ledSet((call.arguments as? Map<String, Any?>) ?: emptyMap()))
                    }
                    "battery" -> result.success(battery())
                    "signal" -> result.success(signal())
                    "netInfo" -> result.success(netInfo())
                    // 1.43.0: WLAN einrichten (Provisioning)
                    "wifiState" -> result.success(wifi.state())
                    "wifiScan" -> wifi.scan { result.success(it) }
                    "wifiConnect" -> result.success(wifi.connect(
                        call.argument<String>("ssid") ?: "", call.argument<String>("password") ?: "",
                        call.argument<String>("security") ?: "wpa", call.argument<Boolean>("hidden") ?: false
                    ))
                    "wifiForget" -> result.success(wifi.forget(call.argument<String>("ssid") ?: ""))
                    "wifiSelect" -> result.success(wifi.select(call.argument<String>("ssid") ?: ""))
                    "wifiEnable" -> result.success(wifi.setEnabled(call.argument<Boolean>("on") ?: true))
                    "homeState" -> result.success(homeState())
                    "setHomeApp" -> result.success(setHomeApp(call.argument<Boolean>("on") ?: false))
                    "openHomeSettings" -> result.success(openHomeSettings())
                    "launcherApps" -> result.success(launcherApps())
                    "launchApp" -> result.success(launchApp(call.argument<String>("package") ?: ""))
                    "setPttActions" -> {
                        val d = call.argument<List<String>>("down") ?: emptyList()
                        val u = call.argument<List<String>>("up") ?: emptyList()
                        PttHub.saveActions(this, d, u)
                        registerPtt()
                        result.success(true)
                    }
                    // 1.46.0: PoC ohne Zello – PTT im Hintergrund, Bedienungshilfe, Autostart
                    "takePendingPtt" -> result.success(PttHub.takePending())
                    // 1.83.0: Android Auto
                    "carConfig" -> { CarHub.setConfig(this, call.arguments as? Map<*, *> ?: emptyMap<String, Any>()); result.success(true) }
                    "carState" -> { CarHub.setState(this, call.arguments as? Map<*, *> ?: emptyMap<String, Any>()); result.success(true) }
                    "carStatus" -> result.success(CarHub.status())
                    "pttBehaviour" -> {
                        PttHub.saveBehaviour(this, call.argument<Boolean>("front") ?: true, call.argument<Boolean>("wake") ?: true, call.argument<Boolean>("boot") ?: false)
                        result.success(pttState())
                    }
                    "pttState" -> result.success(pttState())
                    "openAccessibility" -> result.success(runCatching {
                        startActivity(Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
                    }.getOrDefault(false))
                    "openOverlay" -> result.success(runCatching {
                        startActivity(Intent(android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION, android.net.Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
                    }.getOrDefault(false))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("n8", e.message, null)
            }
        }
        EventChannel(msg, "de.dien8schicht.n8/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                events = sink
            }

            override fun onCancel(arguments: Any?) {
                events = null
            }
        })
        PttHub.load(this)
        PttHub.sink = { m -> emit(m) }
        CarHub.load(this)
        registerPtt()
        registerBt()
        registerScreen()
        firmwareHome()
    }

    // ------------------------------------------------------------ 1.50.0: Sperrbildschirm und N8-Firmware
    private var screenReceiver: BroadcastReceiver? = null

    /** Display aus/an an die Oberfläche melden – die Sperre greift beim Ausschalten (wie am Telefon). */
    private fun registerScreen() {
        screenReceiver?.let { runCatching { unregisterReceiver(it) } }
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                when (i?.action) {
                    Intent.ACTION_SCREEN_OFF -> emit(mapOf("type" to "screen", "on" to false))
                    Intent.ACTION_SCREEN_ON -> emit(mapOf("type" to "screen", "on" to true))
                    // 1.70.0 (Daniel: Akku nicht live): jede Änderung von Ladestand/Ladekabel sofort melden
                    Intent.ACTION_BATTERY_CHANGED -> emit(batteryFrom(i) + mapOf("type" to "battery"))
                }
            }
        }
        val f = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_BATTERY_CHANGED)
        }
        // Systemnachrichten (nur dynamisch empfangbar) kommen auch bei „nicht exportiert“ an
        androidx.core.content.ContextCompat.registerReceiver(this, r, f, androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
        screenReceiver = r
    }

    /** Systemeigenschaft lesen (ohne Rechte; versteckte API per Reflexion). */
    private fun sysProp(key: String): String = runCatching {
        Class.forName("android.os.SystemProperties").getMethod("get", String::class.java).invoke(null, key) as String
    }.getOrDefault("")

    /** N8-Firmware (Mini-Android, ro.n8.firmware=1) und als System-App eingebaut: Startbildschirm immer anbieten. */
    private fun isN8Firmware(): Boolean =
        sysProp("ro.n8.firmware") == "1" && (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0

    private fun firmwareHome() {
        if (!isN8Firmware()) return
        runCatching {
            if (packageManager.getComponentEnabledSetting(homeComponent()) != android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                packageManager.setComponentEnabledSetting(
                    homeComponent(), android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.content.pm.PackageManager.DONT_KILL_APP
                )
            }
        }
    }

    override fun onResume() {
        super.onResume()
        PttHub.resumed = true
        noFocusHighlight(window.decorView)
    }

    /// 1.67.0 (Daniel): Android ab 8.0 malt um die fokussierte FlutterView (Bedienung mit Tasten, ohne Touch) einen
    /// 1 px breiten Rahmen in der Akzentfarbe (gelbgrün am YM-258). Für alle Views ausschalten – der Client zeigt den
    /// Fokus selbst.
    private fun noFocusHighlight(v: android.view.View?) {
        if (v == null || Build.VERSION.SDK_INT < 26) return
        v.setDefaultFocusHighlightEnabled(false)
        if (v is android.view.ViewGroup) for (i in 0 until v.childCount) noFocusHighlight(v.getChildAt(i))
    }

    /// Fensterhelligkeit 0…1 (nur solange der Client vorn ist), < 0 = Systemeinstellung.
    private fun setBrightness(level: Double): Boolean = runCatching {
        val lp = window.attributes
        lp.screenBrightness = if (level < 0) android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            else level.toFloat().coerceIn(0.01f, 1f)
        window.attributes = lp
        true
    }.getOrDefault(false)

    /** 1.71.0: Systemhelligkeit lesen (value < 0) oder setzen. Braucht WRITE_SETTINGS (System-App/appops), sonst nur lesen. */
    private fun sysBrightness(value: Int): Map<String, Any?> {
        val cr = contentResolver
        val can = Build.VERSION.SDK_INT < 23 || android.provider.Settings.System.canWrite(this)
        var ok = false
        if (value >= 0 && can) ok = runCatching {
            android.provider.Settings.System.putInt(cr, android.provider.Settings.System.SCREEN_BRIGHTNESS_MODE,
                android.provider.Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL)
            android.provider.Settings.System.putInt(cr, android.provider.Settings.System.SCREEN_BRIGHTNESS, value.coerceIn(1, 255))
        }.getOrDefault(false)
        val cur = runCatching { android.provider.Settings.System.getInt(cr, android.provider.Settings.System.SCREEN_BRIGHTNESS) }.getOrDefault(-1)
        return mapOf("value" to cur, "canWrite" to can, "ok" to ok)
    }

    /**
     * 1.76.0 (Daniel): Zeit bis das Display ausgeht = Systemeinstellung SCREEN_OFF_TIMEOUT. Braucht WRITE_SETTINGS.
     * ms > 0 setzen, -1 = nie (Int.MAX_VALUE), 0 = den Wert von vor der ersten Änderung wiederherstellen.
     * Der Originalwert liegt in den SharedPreferences „n8_display“, damit „System“ ihn auch nach Neustarts findet.
     */
    private fun screenOff(ms: Int): Map<String, Any?> {
        val cr = contentResolver
        val key = android.provider.Settings.System.SCREEN_OFF_TIMEOUT
        val can = Build.VERSION.SDK_INT < 23 || android.provider.Settings.System.canWrite(this)
        val prefs = getSharedPreferences("n8_display", Context.MODE_PRIVATE)
        val cur0 = runCatching { android.provider.Settings.System.getInt(cr, key) }.getOrDefault(-1)
        var ok = false
        if (can) ok = runCatching {
            if (ms == 0) {
                val orig = prefs.getInt("orig", -1)
                if (orig > 0) android.provider.Settings.System.putInt(cr, key, orig)
                prefs.edit().remove("orig").apply()
                true
            } else {
                if (!prefs.contains("orig") && cur0 > 0) prefs.edit().putInt("orig", cur0).apply()
                android.provider.Settings.System.putInt(cr, key, if (ms < 0) Int.MAX_VALUE else ms)
            }
        }.getOrDefault(false)
        val cur = runCatching { android.provider.Settings.System.getInt(cr, key) }.getOrDefault(-1)
        return mapOf("value" to cur, "canWrite" to can, "ok" to ok)
    }

    private fun emit(m: Map<String, Any?>) {
        main.post { events?.success(m) }
    }

    // ------------------------------------------------------------ PoC-PTT
    private fun registerPtt() {
        pttReceiver?.let { runCatching { unregisterReceiver(it) } }
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                if (i != null) PttHub.onBroadcast(this@MainActivity, i)
            }
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(r, PttHub.filter(), Context.RECEIVER_EXPORTED) else registerReceiver(r, PttHub.filter())
        pttReceiver = r
    }

    /** Zustand für die Einstellungen: Bedienungshilfe an?, darf nach vorne kommen?, Verhalten. */
    private fun pttState(): Map<String, Any?> {
        val enabled = runCatching {
            (android.provider.Settings.Secure.getString(contentResolver, android.provider.Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: "")
                .split(':').any { it.startsWith("$packageName/") && it.endsWith("PttAccessibilityService") }
        }.getOrDefault(false)
        return mapOf(
            "service" to (PttHub.serviceOn || enabled),
            "serviceRunning" to PttHub.serviceOn,
            "overlay" to (Build.VERSION.SDK_INT < 23 || android.provider.Settings.canDrawOverlays(this)),
            "canFront" to PttHub.canStartFromBackground(this),
            "front" to PttHub.front(this),
            "wake" to PttHub.wake(this),
            "boot" to PttHub.boot(this),
            "keys" to PttHub.allKeys().sorted(),
        )
    }

    // ------------------------------------------------------------ Bluetooth-Audio
    private fun registerBt() {
        val f = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
            addAction("android.bluetooth.device.action.BATTERY_LEVEL_CHANGED")
            addAction(AudioManager.ACTION_SCO_AUDIO_STATE_UPDATED)
            addAction("android.bluetooth.headset.profile.action.CONNECTION_STATE_CHANGED")
            addAction("android.bluetooth.a2dp.profile.action.CONNECTION_STATE_CHANGED")
            addAction("android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED")
            addAction("android.bluetooth.a2dp.profile.action.ACTIVE_DEVICE_CHANGED")
            addAction("android.bluetooth.headset.profile.action.ACTIVE_DEVICE_CHANGED")
            addAction("android.bluetooth.action.LE_AUDIO_ACTIVE_DEVICE_CHANGED")
        }
        openProfiles()
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                main.postDelayed({ emit(mapOf("type" to "audio")) }, 400)
            }
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(r, f, Context.RECEIVER_EXPORTED) else registerReceiver(r, f)
        btReceiver = r
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val cb = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>?) {
                emit(mapOf("type" to "audio"))
            }
            override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>?) {
                emit(mapOf("type" to "audio"))
            }
        }
        am.registerAudioDeviceCallback(cb, main)
        audioCallback = cb
        // Android 12+: Wechsel des Sprachgeräts (Headset-Mikrofon an/aus) sofort melden
        if (Build.VERSION.SDK_INT >= 31) {
            val l = AudioManager.OnCommunicationDeviceChangedListener { emit(mapOf("type" to "audio")) }
            am.addOnCommunicationDeviceChangedListener(mainExecutor, l)
            commListener = l
        }
    }

    private fun typeName(t: Int): String = when (t) {
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "Bluetooth (A2DP)"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth (Headset)"
        26 -> "Bluetooth LE Audio"   // TYPE_BLE_HEADSET
        27 -> "Bluetooth LE Lautsprecher" // TYPE_BLE_SPEAKER
        30 -> "Bluetooth LE Broadcast"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "Lautsprecher"
        AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "Hörmuschel"
        AudioDeviceInfo.TYPE_BUILTIN_MIC -> "Mikrofon (intern)"
        AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Kabel-Headset"
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "Kopfhörer"
        AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE -> "USB-Audio"
        else -> "Audio ($t)"
    }

    private fun isBt(t: Int) = t == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP || t == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || t == 26 || t == 27 || t == 30

    /** Profil-Proxys einmal öffnen (asynchron); danach liefern sie die wirklich verbundenen Audio-Geräte. */
    private fun openProfiles() {
        runCatching {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            val ad = bm.adapter ?: return
            val wanted = mutableListOf(android.bluetooth.BluetoothProfile.HEADSET, android.bluetooth.BluetoothProfile.A2DP)
            if (Build.VERSION.SDK_INT >= 33) wanted.add(22) // LE_AUDIO
            for (p in wanted) {
                if (profiles.containsKey(p)) continue
                ad.getProfileProxy(this, object : android.bluetooth.BluetoothProfile.ServiceListener {
                    override fun onServiceConnected(profile: Int, proxy: android.bluetooth.BluetoothProfile) {
                        profiles[profile] = proxy
                        emit(mapOf("type" to "audio"))
                    }
                    override fun onServiceDisconnected(profile: Int) {
                        profiles.remove(profile)
                    }
                }, p)
            }
        }
    }

    /**
     * Nur verbundene, aktive Bluetooth-Audio-Geräte – je Gerät (Adresse) einmal, mit Profilen (Medien/A2DP,
     * Freisprechen/HFP, LE-Audio), Akku und ob gerade der Ton bzw. das Mikrofon darüber läuft. Uhren, Tastaturen, Autos
     * ohne Audio-Verbindung oder nur gekoppelte Geräte erscheinen nicht.
     */
    @SuppressLint("MissingPermission", "DiscouragedPrivateApi")
    private fun btDevices(): List<Map<String, Any?>> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val byAddr = linkedMapOf<String, MutableMap<String, Any?>>()
        fun entry(d: BluetoothDevice): MutableMap<String, Any?> = byAddr.getOrPut(d.address.uppercase()) {
            val alias = if (Build.VERSION.SDK_INT >= 30) runCatching { d.alias }.getOrNull() else null
            val battery = runCatching { d.javaClass.getMethod("getBatteryLevel").invoke(d) as Int }.getOrDefault(-1)
            mutableMapOf("name" to (alias ?: d.name ?: d.address), "address" to d.address.uppercase(), "battery" to battery,
                "profiles" to mutableListOf<String>(), "media" to false, "voice" to false)
        }
        try {
            for ((p, proxy) in profiles) {
                val tag = when (p) { android.bluetooth.BluetoothProfile.HEADSET -> "hfp"; android.bluetooth.BluetoothProfile.A2DP -> "a2dp"; else -> "le" }
                for (d in proxy.connectedDevices) {
                    @Suppress("UNCHECKED_CAST")
                    (entry(d)["profiles"] as MutableList<String>).add(tag)
                }
            }
            if (profiles.isEmpty()) {
                // Proxys noch nicht bereit: verbundene gekoppelte Audio-Geräte (Geräteklasse Audio/Video)
                val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
                for (d in bm.adapter?.bondedDevices ?: emptySet()) {
                    val connected = runCatching { d.javaClass.getMethod("isConnected").invoke(d) as Boolean }.getOrDefault(false)
                    if (connected && d.bluetoothClass?.majorDeviceClass == android.bluetooth.BluetoothClass.Device.Major.AUDIO_VIDEO) entry(d)
                }
            }
        } catch (_: SecurityException) {
        }
        // aktiv: Ton (Ausgang der Medienwiedergabe) bzw. Sprechgerät (Kommunikationsgerät)
        val outs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).filter { isBt(it.type) }
        for (o in outs) {
            val e = byAddr[o.address.uppercase()]
            if (e != null && (o.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP || o.type == 26 || o.type == 27)) e["media"] = true
        }
        val comm = if (Build.VERSION.SDK_INT >= 31) am.communicationDevice else null
        if (comm != null && isVoice(comm.type)) byAddr[comm.address.uppercase()]?.set("voice", true)
        return byAddr.values.toList()
    }

    /**
     * Medien-Ton (A2DP) auf ein bestimmtes Gerät: Android spielt Medien immer über das „aktive“ A2DP-Gerät, das nur
     * das System umschalten darf. Ist es schon aktiv → fertig; sonst das Ausgabe-Fenster von Android öffnen, in dem
     * man das Gerät antippt.
     */
    private fun selectMedia(address: String): Map<String, Any?> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val active = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP && it.address.equals(address, true) }
        if (active || address.isEmpty()) return mapOf("active" to true)
        val tries = mutableListOf<() -> Unit>()
        if (Build.VERSION.SDK_INT >= 34) tries.add {
            sendBroadcast(Intent("com.android.systemui.action.LAUNCH_MEDIA_OUTPUT_DIALOG").setPackage("com.android.systemui")
                .putExtra("package_name", packageName))
        }
        if (Build.VERSION.SDK_INT >= 30) tries.add {
            startActivity(Intent("com.android.settings.panel.action.MEDIA_OUTPUT")
                .putExtra("com.android.settings.panel.extra.PACKAGE_NAME", packageName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        tries.add { startActivity(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        for ((i, t) in tries.withIndex()) {
            if (runCatching { t() }.isSuccess) return mapOf("active" to false, "opened" to (if (i == tries.size - 1) "bluetooth" else "output"))
        }
        return mapOf("active" to false, "opened" to "")
    }

    private fun audioRoute(): Map<String, Any?> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        fun list(flag: Int) = am.getDevices(flag).map {
            mapOf("id" to it.id, "name" to (it.productName?.toString() ?: ""), "type" to typeName(it.type), "bt" to isBt(it.type))
        }
        val comm = if (Build.VERSION.SDK_INT >= 31) am.communicationDevice else null
        return mapOf(
            "outputs" to list(AudioManager.GET_DEVICES_OUTPUTS),
            "inputs" to list(AudioManager.GET_DEVICES_INPUTS),
            "bt" to btDevices(),
            "communication" to comm?.let { "${it.productName} · ${typeName(it.type)}" },
            "commAddress" to (if (comm != null && isVoice(comm.type)) comm.address.uppercase() else ""),
            "voice" to voiceDevices(),
            "commBt" to (comm?.let { isBt(it.type) } ?: (am.isBluetoothScoOn)),
            "mode" to am.mode
        )
    }

    /**
     * Bluetooth-Route:
     *  • Headset-Modus (on): Telefonie-Modus, Kommunikationsgerät = Bluetooth-Headset (SCO bzw. LE-Audio). Die App spielt
     *    dann als Sprachanruf ab und nimmt mit dem Sprach-Preset auf – nur so laufen Ton UND Mikrofon über das Headset.
     *  • sonst: normaler Modus ohne erzwungenes Gerät – Android gibt Medien-Ton von selbst an ein A2DP-Headset.
     *    Ein evtl. eingeschalteter Lautsprecher-Zwang wird aufgehoben.
     */
    private fun isVoice(t: Int) = t == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || t == 26 // TYPE_BLE_HEADSET

    /**
     * Bluetooth-Geräte, die als Sprechgerät (Mikrofon + Ton über Freisprechprofil bzw. LE-Audio) taugen – auch wenn
     * die Sprachverbindung gerade nicht steht. Android 12+: verfügbare Kommunikationsgeräte; älter: verbundene,
     * gekoppelte Audio-Geräte (Auswahl dort nur des aktiven Headsets möglich).
     */
    @SuppressLint("MissingPermission")
    private fun voiceDevices(): List<Map<String, Any?>> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= 31) {
            // je Gerät einmal (LE-Audio vor klassischem Freisprechen), Adresse einheitlich in Großbuchstaben
            return am.availableCommunicationDevices.filter { isVoice(it.type) }.sortedBy { if (it.type == 26) 0 else 1 }
                .distinctBy { it.address.uppercase() }.map {
                    mapOf("name" to (it.productName?.toString() ?: ""), "address" to it.address.uppercase(), "type" to typeName(it.type))
                }
        }
        return btDevices().filter { (it["class"] as Int) == android.bluetooth.BluetoothClass.Device.Major.AUDIO_VIDEO }
            .map { mapOf("name" to it["name"], "address" to it["address"], "type" to "Bluetooth (Headset)") }
    }

    /** Sprechgerät wählen: das mit [address], sonst LE-Audio vor klassischem Headset. */
    private fun pickVoice(am: AudioManager, address: String): AudioDeviceInfo? {
        if (Build.VERSION.SDK_INT < 31) return null
        val devs = am.availableCommunicationDevices.filter { isVoice(it.type) }
        return devs.firstOrNull { address.isNotEmpty() && it.address.equals(address, true) && it.type == 26 }
            ?: devs.firstOrNull { address.isNotEmpty() && it.address.equals(address, true) }
            ?: devs.firstOrNull { it.type == 26 }
            ?: devs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }
    }

    /**
     * Bluetooth-Route:
     *  • Headset-Modus (on): Telefonie-Modus, Kommunikationsgerät = gewähltes Bluetooth-Headset (SCO bzw. LE-Audio).
     *    Die App spielt dann als Sprachanruf ab und nimmt mit dem Sprach-Preset auf – nur so laufen Ton UND Mikrofon
     *    über das Headset.
     *  • sonst: normaler Modus ohne erzwungenes Gerät – Android gibt Medien-Ton von selbst an ein A2DP-Headset.
     */
    @Suppress("DEPRECATION")
    private fun setBluetoothRoute(on: Boolean, @Suppress("UNUSED_PARAMETER") media: Boolean, address: String): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (!on) {
            if (Build.VERSION.SDK_INT >= 31) am.clearCommunicationDevice()
            runCatching { am.stopBluetoothSco(); am.isBluetoothScoOn = false }
            am.isSpeakerphoneOn = false
            am.mode = AudioManager.MODE_NORMAL
            return true
        }
        am.mode = AudioManager.MODE_IN_COMMUNICATION
        am.isSpeakerphoneOn = false
        if (Build.VERSION.SDK_INT >= 31) {
            val dev = pickVoice(am, address) ?: return false
            return am.setCommunicationDevice(dev)
        }
        // Android 7–11: SCO-Verbindung aufbauen
        am.startBluetoothSco()
        am.isBluetoothScoOn = true
        return am.isBluetoothScoAvailableOffCall
    }

    /**
     * Nur die Sprachverbindung (SCO bzw. LE-Audio) zum Headset an/aus – der Telefonie-Modus bleibt. Antwortet erst, wenn
     * das Headset-Mikrofon wirklich aktiv ist (höchstens 3 s), damit die App danach die Aufnahme an der neuen Route
     * öffnet. Ergebnis: {ok, name}.
     */
    @Suppress("DEPRECATION")
    private fun btLink(on: Boolean, address: String, done: (Map<String, Any?>) -> Unit) {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (!on) {
            if (Build.VERSION.SDK_INT >= 31) am.clearCommunicationDevice()
            else runCatching { am.stopBluetoothSco(); am.isBluetoothScoOn = false }
            done(mapOf("ok" to true, "name" to ""))
            return
        }
        if (am.mode != AudioManager.MODE_IN_COMMUNICATION) am.mode = AudioManager.MODE_IN_COMMUNICATION
        var target = ""
        if (Build.VERSION.SDK_INT >= 31) {
            val dev = pickVoice(am, address)
            if (dev == null || !am.setCommunicationDevice(dev)) {
                done(mapOf("ok" to false, "name" to "kein Bluetooth-Sprechgerät verfügbar"))
                return
            }
            target = dev.productName?.toString() ?: ""
        } else {
            am.startBluetoothSco(); am.isBluetoothScoOn = true
        }
        val t0 = System.currentTimeMillis()
        fun check() {
            val up = if (Build.VERSION.SDK_INT >= 31) am.communicationDevice?.let { isVoice(it.type) } == true
            else am.isBluetoothScoOn && am.getDevices(AudioManager.GET_DEVICES_INPUTS).any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }
            val waited = System.currentTimeMillis() - t0
            // SCO meldet „aktiv“ oft etwas vor dem ersten Ton: kleiner Nachlauf
            if (up && waited >= 150) done(mapOf("ok" to true, "name" to target, "ms" to waited))
            else if (waited > 3000) done(mapOf("ok" to up, "name" to target, "ms" to waited))
            else main.postDelayed({ check() }, 50)
        }
        main.postDelayed({ check() }, 50)
    }

    /**
     * Gekoppelte Bluetooth-Geräte mit Art (classic, le, dual) und Verbindung – für die Suche nach PTT-Tasten
     * (gekoppelte BLE-Tasten werben oft nicht mehr) und für SPP-Mikrofone.
     */
    @SuppressLint("MissingPermission")
    private fun bondedDevices(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        try {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            val ad = bm.adapter ?: return out
            for (d in ad.bondedDevices ?: emptySet()) {
                val connected = runCatching { d.javaClass.getMethod("isConnected").invoke(d) as Boolean }.getOrDefault(false)
                val type = when (d.type) {
                    BluetoothDevice.DEVICE_TYPE_CLASSIC -> "classic"
                    BluetoothDevice.DEVICE_TYPE_LE -> "le"
                    BluetoothDevice.DEVICE_TYPE_DUAL -> "dual"
                    else -> "unknown"
                }
                val spp = d.uuids?.any { it.uuid.toString().startsWith("00001101", true) } == true
                val alias = if (Build.VERSION.SDK_INT >= 30) runCatching { d.alias }.getOrNull() else null
                out.add(mapOf("name" to (alias ?: d.name ?: d.address), "address" to d.address, "type" to type,
                    "connected" to connected, "spp" to spp, "class" to (d.bluetoothClass?.majorDeviceClass ?: 0)))
            }
        } catch (_: SecurityException) {
        }
        return out
    }

    // ------------------------------------------------------------ Berechtigungen
    /**
     * Zustände, die permission_handler nicht liefert: Bluetooth an, Standortdienst an (BLE-Suche bis Android 11),
     * Hintergrund-Beschränkung, Datensparmodus, „Apps aus dieser Quelle“ (Updates), Benachrichtigungen, Mikrofon-
     * und Kamera-Schalter (Android 12+ Schnelleinstellungen) – soweit abfragbar.
     */
    @SuppressLint("MissingPermission")
    private fun permState(): Map<String, Any?> {
        val out = mutableMapOf<String, Any?>("sdk" to Build.VERSION.SDK_INT)
        runCatching {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            out["btPresent"] = bm.adapter != null
            out["btOn"] = bm.adapter?.isEnabled == true
        }
        runCatching {
            val lm = getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
            out["locationOn"] = if (Build.VERSION.SDK_INT >= 28) lm.isLocationEnabled
            else lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER) || lm.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER)
        }
        runCatching {
            val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
            out["bgRestricted"] = if (Build.VERSION.SDK_INT >= 28) am.isBackgroundRestricted else false
        }
        runCatching {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
            // 1 = aus, 2 = Ausnahme für diese App, 3 = aktiv (Hintergrunddaten gesperrt)
            out["dataSaver"] = cm.restrictBackgroundStatus
        }
        runCatching {
            out["canInstall"] = if (Build.VERSION.SDK_INT >= 26) packageManager.canRequestPackageInstalls() else true
        }
        runCatching {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            out["notifyOn"] = nm.areNotificationsEnabled()
        }
        runCatching {
            val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            out["batteryExempt"] = pm.isIgnoringBatteryOptimizations(packageName)
            out["powerSave"] = pm.isPowerSaveMode
        }
        runCatching {
            // App-Standby-Gruppe: 45 = selten, 50 = eingeschränkt (Android 9+)
            if (Build.VERSION.SDK_INT >= 28) {
                val us = getSystemService(Context.USAGE_STATS_SERVICE) as android.app.usage.UsageStatsManager
                out["standbyBucket"] = us.appStandbyBucket
            }
        }
        runCatching {
            // Globale Mikrofon-Stummschaltung (setMicrophoneMute); PoC-Funkgeräte setzen sie außerhalb des Sendens –
            // darum wertet der Client sie nur als Hinweis aus
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            out["micMuted"] = am.isMicrophoneMute
        }
        return out
    }

    private fun openSettings(kind: String): Boolean {
        val pkg = android.net.Uri.parse("package:$packageName")
        val i = when (kind) {
            "bluetooth" -> Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
            "bluetoothSettings" -> Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS)
            "location" -> Intent(android.provider.Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            "install" -> if (Build.VERSION.SDK_INT >= 26) Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, pkg)
                         else Intent(android.provider.Settings.ACTION_SECURITY_SETTINGS)
            "notifications" -> if (Build.VERSION.SDK_INT >= 26) Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                else Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)
            "datasaver" -> if (Build.VERSION.SDK_INT >= 24) Intent(android.provider.Settings.ACTION_IGNORE_BACKGROUND_DATA_RESTRICTIONS_SETTINGS, pkg)
                           else Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)
            "battery" -> Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            "notifyAccess" -> Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS") // 1.71.0
            else -> Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)
        }
        return try {
            if (kind == "bluetooth") startActivity(i) else startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            runCatching { startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            false
        }
    }

    // ------------------------------------------------------------ Selbst-Update
    /** SHA-256 der Signierzertifikate einer APK bzw. der installierten App. */
    @Suppress("DEPRECATION")
    private fun certs(info: android.content.pm.PackageInfo?): List<String> {
        if (info == null) return emptyList()
        val sigs = if (Build.VERSION.SDK_INT >= 28) {
            val si = info.signingInfo ?: return emptyList()
            if (si.hasMultipleSigners()) si.apkContentsSigners else si.signingCertificateHistory
        } else info.signatures
        val md = java.security.MessageDigest.getInstance("SHA-256")
        return sigs?.map { sig -> md.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) } } ?: emptyList()
    }

    private fun subjectOf(info: android.content.pm.PackageInfo?): String {
        @Suppress("DEPRECATION")
        val sig = (if (Build.VERSION.SDK_INT >= 28) info?.signingInfo?.let {
            if (it.hasMultipleSigners()) it.apkContentsSigners else it.signingCertificateHistory
        } else info?.signatures)?.firstOrNull() ?: return ""
        return runCatching {
            val cf = java.security.cert.CertificateFactory.getInstance("X.509")
            (cf.generateCertificate(sig.toByteArray().inputStream()) as java.security.cert.X509Certificate).subjectX500Principal.name
        }.getOrDefault("")
    }

    /** Prüft vor dem Update: Versionscode und ob die APK mit demselben Schlüssel signiert ist wie die installierte App. */
    @Suppress("DEPRECATION")
    /** App, die den Client installiert hat (Google Play, F-Droid, Galaxy Store …) – null bei APK von Hand oder adb. */
    private fun installSource(): String? = try {
        if (Build.VERSION.SDK_INT >= 30) packageManager.getInstallSourceInfo(packageName).installingPackageName
        else @Suppress("DEPRECATION") packageManager.getInstallerPackageName(packageName)
    } catch (_: Exception) {
        null
    }

    private fun apkInfo(path: String): Map<String, Any?> {
        val flags = if (Build.VERSION.SDK_INT >= 28) android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES else android.content.pm.PackageManager.GET_SIGNATURES
        val own = packageManager.getPackageInfo(packageName, flags)
        val apk = if (path.isEmpty()) null else packageManager.getPackageArchiveInfo(path, flags)
        val ownCerts = certs(own)
        val apkCerts = certs(apk)
        val ownCode = if (Build.VERSION.SDK_INT >= 28) own.longVersionCode else own.versionCode.toLong()
        val apkCode = apk?.let { if (Build.VERSION.SDK_INT >= 28) it.longVersionCode else it.versionCode.toLong() } ?: -1L
        return mapOf(
            "ok" to (apk != null),
            "package" to apk?.packageName,
            "versionCode" to apkCode,
            "versionName" to apk?.versionName,
            "ownVersionCode" to ownCode,
            "ownSubject" to subjectOf(own),
            "apkSubject" to subjectOf(apk),
            "ownCert" to ownCerts.firstOrNull(),
            "apkCert" to apkCerts.firstOrNull(),
            "sameKey" to (apk != null && apkCerts.isNotEmpty() && apkCerts.any { it in ownCerts }),
            "canInstall" to (Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()),
        )
    }

    /** Legt die APK zusätzlich unter „Downloads“ ab – dort bleibt sie auch nach dem Deinstallieren der App. */
    private fun saveApkToDownloads(path: String): String {
        val f = java.io.File(path)
        if (!f.exists()) return ""
        if (Build.VERSION.SDK_INT >= 29) {
            val values = android.content.ContentValues().apply {
                put(android.provider.MediaStore.Downloads.DISPLAY_NAME, f.name)
                put(android.provider.MediaStore.Downloads.MIME_TYPE, "application/vnd.android.package-archive")
                put(android.provider.MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return ""
            contentResolver.openOutputStream(uri)?.use { out -> f.inputStream().use { it.copyTo(out) } }
            values.clear(); values.put(android.provider.MediaStore.Downloads.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "Downloads/${f.name}"
        }
        @Suppress("DEPRECATION")
        val dir = android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_DOWNLOADS)
        return runCatching { f.copyTo(java.io.File(dir, f.name), overwrite = true); "Downloads/${f.name}" }.getOrDefault("")
    }

    private var installReceiver: BroadcastReceiver? = null

    /** 1.73.0: laufende (übergebene) Installer-Sitzung und wann sie übergeben wurde. */
    @Volatile private var installSession = -1
    @Volatile private var installSessionAt = 0L

    /**
     * Update über die PackageInstaller-Schnittstelle: liefert im Gegensatz zum einfachen Installer-Intent einen Status
     * zurück (Erfolg, abgebrochen, Signatur passt nicht, zu wenig Speicher …), den die App anzeigen kann.
     */
    /** 1.51.0: darf ohne Bestätigungsdialog installieren (INSTALL_PACKAGES, nur priv-app mit Freigabe). */
    private fun silentInstall(): Boolean =
        checkSelfPermission("android.permission.INSTALL_PACKAGES") == android.content.pm.PackageManager.PERMISSION_GRANTED

    /**
     * 1.55.0: Ist der Client eine (aktualisierte) System-App, bekommt die Version in /data nur die privilegierten Rechte,
     * die auch die Kopie in /system/priv-app anfordert (Android 8/9). Liegt dort eine Version vor 1.51.0, fehlt
     * INSTALL_PACKAGES – jedes Update fragt dann nach. „Programmieren › Fernwartung › Rechte“ frischt die Kopie auf.
     */
    private fun systemCopyState(): String = try {
        val ai = packageManager.getApplicationInfo(packageName, 0)
        val sys = (ai.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0
        val upd = (ai.flags and android.content.pm.ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
        when {
            silentInstall() -> "ok"
            sys && upd -> "outdated" // System-Kopie zu alt (fordert INSTALL_PACKAGES nicht an)
            sys -> "nogrant" // in /system, aber ohne privapp-Freigabe
            else -> "user" // normale App – Android fragt bei jedem Update nach
        }
    } catch (_: Throwable) { "unknown" }

    private fun installApk(path: String): Boolean {
        val f = java.io.File(path)
        if (!f.exists()) return false
        // 1.51.0: als privilegierte System-App mit INSTALL_PACKAGES installiert Android ohne Rückfrage
        if (Build.VERSION.SDK_INT >= 26 && !silentInstall() && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, android.net.Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            return false
        }
        val action = "$packageName.INSTALL_STATUS"
        if (installReceiver == null) {
            val r = object : BroadcastReceiver() {
                override fun onReceive(c: Context?, i: Intent?) {
                    val status = i?.getIntExtra(android.content.pm.PackageInstaller.EXTRA_STATUS, -999) ?: -999
                    val msg = i?.getStringExtra(android.content.pm.PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""
                    if (status != android.content.pm.PackageInstaller.STATUS_PENDING_USER_ACTION) installSession = -1
                    if (status == android.content.pm.PackageInstaller.STATUS_PENDING_USER_ACTION) {
                        @Suppress("DEPRECATION")
                        val confirm = if (Build.VERSION.SDK_INT >= 33) i?.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                        else i?.getParcelableExtra(Intent.EXTRA_INTENT)
                        confirm?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                        emit(mapOf("type" to "install", "status" to "confirm", "message" to msg))
                        return
                    }
                    val name = when (status) {
                        android.content.pm.PackageInstaller.STATUS_SUCCESS -> "success"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_ABORTED -> "aborted"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_INVALID -> "invalid"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
                        android.content.pm.PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
                        else -> "failure"
                    }
                    emit(mapOf("type" to "install", "status" to name, "message" to msg))
                }
            }
            androidx.core.content.ContextCompat.registerReceiver(this, r, IntentFilter(action), androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
            installReceiver = r
        }
        val pi = packageManager.packageInstaller
        // 1.73.0: Läuft schon eine übergebene Sitzung (Dialog „Diese App aktualisieren?“ offen oder Installation nach
        // „Aktualisieren“ im Gange), keine zweite anlegen und die laufende auf keinen Fall verwerfen – das brach die
        // gerade bestätigte Installation ab und Android fragte endlos neu.
        if (installSession >= 0 && System.currentTimeMillis() - installSessionAt < 180_000 &&
            pi.getSessionInfo(installSession) != null) return true
        // 1.55.0: Reste abgebrochener Installationen (vmdl*.tmp) aufräumen – sie belegen Speicher auf kleinen Geräten.
        // 1.73.0: nur nicht übergebene Sitzungen; übergebene beendet Android selbst.
        for (old in pi.mySessions) {
            if (Build.VERSION.SDK_INT >= 29 && old.isCommitted) continue
            if (old.sessionId == installSession) continue
            runCatching { pi.abandonSession(old.sessionId) }
        }
        val params = android.content.pm.PackageInstaller.SessionParams(android.content.pm.PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(packageName)
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(android.content.pm.PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            if (Build.VERSION.SDK_INT >= 34) setRequestUpdateOwnership(true)
        }
        val id = pi.createSession(params)
        // 1.55.0: APK nicht im Hauptthread kopieren – auf langsamen PoC-Geräten (YM-258) führte das zu „App reagiert
        // nicht“ (ANR), abgebrochenen Installationen und zusätzlicher Last direkt vor dem Paketwechsel.
        Thread {
            try {
                pi.openSession(id).use { session ->
                    session.openWrite("n8-client.apk", 0, f.length()).use { out ->
                        f.inputStream().use { it.copyTo(out, 256 * 1024) }
                        session.fsync(out)
                    }
                    val intent = Intent(action).setPackage(packageName)
                    val flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= 31) android.app.PendingIntent.FLAG_MUTABLE else 0)
                    val sender = android.app.PendingIntent.getBroadcast(this, id, intent, flags)
                    installSession = id
                    installSessionAt = System.currentTimeMillis()
                    session.commit(sender.intentSender)
                }
            } catch (e: Throwable) {
                runCatching { pi.abandonSession(id) }
                main.post { emit(mapOf("type" to "install", "status" to "failure", "message" to (e.message ?: e.javaClass.simpleName))) }
            }
        }.apply { name = "n8-install"; start() }
        return true
    }

    // ------------------------------------------------------------ PoC-Tasten im Vordergrund
    override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
        val code = event.keyCode
        if (event.action == android.view.KeyEvent.ACTION_DOWN) KeyLight.key() // 1.71.0: Tastenbeleuchtung
        // 1.77.0: Tasten ohne Keycode (Motorola LEX L11: KEYCODE_UNKNOWN) über den Scancode anlernen
        val id = PttHub.keyId(event)
        if (pocLearn && event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0 && id > 0 &&
            code != android.view.KeyEvent.KEYCODE_BACK && code != android.view.KeyEvent.KEYCODE_HOME) {
            emit(mapOf("type" to "pockey", "code" to id, "action" to PttHub.describe(event)))
            return true
        }
        // 1.40.0: Tasten lernen (CPS) – jede Taste melden und verbrauchen (außer Home)
        if (cpsLearn && code != android.view.KeyEvent.KEYCODE_HOME) {
            if (event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0 && id > 0) {
                emit(mapOf("type" to "rawkey", "code" to id, "source" to "key"))
            }
            return true
        }
        // 1.40.0: Drehknopf mit eigenen Keycodes
        if ((code == encCw || code == encCcw) && code > 0) {
            if (event.action == android.view.KeyEvent.ACTION_DOWN) {
                emit(mapOf("type" to "navkey", "key" to "enc", "fn" to if (code == encCw) "enc:+1" else "enc:-1", "repeat" to 0))
            }
            return true
        }
        // 1.40.0: belegte Taste – PTT direkt, sonst kurz/lang (≥ 0,8 s) unterscheiden
        val pocId = PttHub.match(pocKeys, event)
        val mapId = PttHub.match(keyMap.keys, event) ?: code
        val mapped = keyMap[mapId]
        if (mapped != null && pocId == null) {
            val (short, long) = mapped
            if (short == "ptt" || long == "ptt") {
                if (event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0 && mapPtt != mapId) {
                    mapPtt = mapId
                    emit(mapOf("type" to "ptt", "down" to true, "action" to "Taste ${PttHub.label(mapId)}"))
                } else if (event.action == android.view.KeyEvent.ACTION_UP && mapPtt == mapId) {
                    mapPtt = -1
                    emit(mapOf("type" to "ptt", "down" to false, "action" to "Taste ${PttHub.label(mapId)}"))
                }
                return true
            }
            if (event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                mapDown = mapId
                longFired = false
                longTask?.let { main.removeCallbacks(it) }
                if (long == "none") {
                    emit(mapOf("type" to "navkey", "key" to "map", "fn" to short, "repeat" to 0))
                    longFired = true // nichts mehr beim Loslassen
                } else {
                    val t = Runnable {
                        longFired = true
                        emit(mapOf("type" to "navkey", "key" to "map", "fn" to long, "repeat" to 1))
                    }
                    longTask = t
                    main.postDelayed(t, 800)
                }
            } else if (event.action == android.view.KeyEvent.ACTION_UP && mapDown == mapId) {
                longTask?.let { main.removeCallbacks(it) }
                longTask = null
                mapDown = -1
                if (!longFired && short != "none") emit(mapOf("type" to "navkey", "key" to "map", "fn" to short, "repeat" to 0))
            }
            return true
        }
        if (pocId != null) {
            if (event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0 && pocDown != pocId) {
                pocDown = pocId
                emit(mapOf("type" to "ptt", "down" to true, "action" to "Taste ${PttHub.label(pocId)}"))
            } else if (event.action == android.view.KeyEvent.ACTION_UP) {
                pocDown = -1
                emit(mapOf("type" to "ptt", "down" to false, "action" to "Taste ${PttHub.label(pocId)}"))
            }
            return true // nicht an Flutter weiterreichen (sonst doppelt als Tastatur-PTT)
        }
        // 1.81.0: Taste eines Bluetooth-/USB-Geräts, die nicht belegt ist – im „Zuletzt empfangen“ zeigen, damit man
        // sieht, ob (und als was) eine Bluetooth-PTT überhaupt ankommt (Hytera P50, Tester Torsten DGN)
        if (event.action == android.view.KeyEvent.ACTION_DOWN && event.repeatCount == 0 && id > 0 && isExternal(event)) {
            emit(mapOf("type" to "extkey", "code" to id, "device" to (event.device?.name ?: ""), "action" to PttHub.describe(event)))
        }
        if (miniKeys) {
            val name = navKeys[code]
            if (name != null) {
                if (event.action == android.view.KeyEvent.ACTION_DOWN) {
                    emit(mapOf("type" to "navkey", "key" to name, "repeat" to event.repeatCount))
                }
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    /** Kommt die Taste von einem externen Gerät (Bluetooth, USB)? Eingebaute Tasten zählen nicht. */
    private fun isExternal(e: android.view.KeyEvent): Boolean {
        val d = e.device ?: return false
        if (d.isVirtual) return false
        return if (Build.VERSION.SDK_INT >= 29) d.isExternal
        else runCatching { d.javaClass.getMethod("isExternal").invoke(d) as Boolean }.getOrDefault(false)
    }

    // 1.40.0: Drehknopf als Scroll-Rad (manche Geräte melden ihn so statt mit Keycodes)
    override fun dispatchGenericMotionEvent(event: android.view.MotionEvent): Boolean {
        if (event.action == android.view.MotionEvent.ACTION_SCROLL && (encScroll || cpsLearn)) {
            val v = event.getAxisValue(android.view.MotionEvent.AXIS_VSCROLL).let { if (it != 0f) it else event.getAxisValue(android.view.MotionEvent.AXIS_SCROLL) }
            if (v != 0f) {
                if (cpsLearn) emit(mapOf("type" to "rawkey", "code" to if (v < 0) 1 else -1, "source" to "scroll"))
                else emit(mapOf("type" to "navkey", "key" to "enc", "fn" to if (v < 0) "enc:+1" else "enc:-1", "repeat" to 0))
                return true
            }
        }
        return super.dispatchGenericMotionEvent(event)
    }

    // ------------------------------------------------------------ Gerät programmieren (CPS)
    private var cpsDialog: android.app.AlertDialog? = null
    private var pinDialog: android.app.AlertDialog? = null

    /** 1.47.1: PIN für die WLAN-Verbindung groß anzeigen, bis der Rechner sie eingegeben hat (leer = schließen). */
    private fun cpsPin(pin: String, dialog: Boolean = true) {
        main.post {
            pinDialog?.dismiss()
            pinDialog = null
            if (pin.isEmpty()) return@post
            wakeForCps()
            // 1.72.0: Mini-Ansicht zeigt die PIN selbst (Dialog passt auf 160×128 nicht) – nur nach vorn holen
            if (!dialog) {
                runCatching {
                    startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK))
                }
                return@post
            }
            val tv = android.widget.TextView(this).apply {
                text = pin.chunked(3).joinToString(" ")
                textSize = 34f
                typeface = android.graphics.Typeface.MONOSPACE
                setTypeface(typeface, android.graphics.Typeface.BOLD)
                gravity = android.view.Gravity.CENTER
                setPadding(8, 16, 8, 16)
            }
            val d = android.app.AlertDialog.Builder(this)
                .setTitle("PIN für den Rechner")
                .setView(tv)
                .setNegativeButton("Schließen") { _, _ -> }
                .create()
            pinDialog = d
            runCatching { d.show() }
            main.postDelayed({ if (d.isShowing) d.dismiss() }, 180000)
        }
    }

    /** Bestätigung am Gerät: „Ablehnen“ hat den Fokus, „Erlauben“ muss bewusst gewählt werden. */
    private fun cpsConfirm(title: String, text: String, done: (Boolean) -> Unit) {
        main.post {
            cpsDialog?.dismiss()
            var answered = false
            fun answer(ok: Boolean) {
                if (answered) return
                answered = true
                done(ok)
            }
            // 1.45.0: Anfrage soll auch bei ausgeschaltetem/gesperrtem Display oder App im Hintergrund ankommen
            wakeForCps()
            runCatching {
                startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            val d = android.app.AlertDialog.Builder(this)
                .setTitle(title)
                .setMessage("$text\n\nOK/linke Softtaste = Erlauben · Zurück/rechte Softtaste = Ablehnen")
                .setPositiveButton("Erlauben") { _, _ -> answer(true) }
                .setNegativeButton("Ablehnen") { _, _ -> answer(false) }
                .setOnDismissListener { answer(false) }
                .setOnKeyListener { dlg, code, ev ->
                    if (ev.action != android.view.KeyEvent.ACTION_UP) return@setOnKeyListener code == android.view.KeyEvent.KEYCODE_SOFT_LEFT || code == android.view.KeyEvent.KEYCODE_SOFT_RIGHT
                    when (code) {
                        android.view.KeyEvent.KEYCODE_SOFT_LEFT -> { answer(true); dlg.dismiss(); true }
                        android.view.KeyEvent.KEYCODE_SOFT_RIGHT -> { answer(false); dlg.dismiss(); true }
                        else -> false
                    }
                }
                .create()
            cpsDialog = d
            runCatching { d.show() }.onFailure { answer(false); return@post }
            d.getButton(android.app.AlertDialog.BUTTON_NEGATIVE)?.requestFocus()
            main.postDelayed({ if (d.isShowing) d.dismiss() }, 60000)
        }
    }

    /** Display einschalten und über dem Sperrbildschirm zeigen, solange eine Programmier-Anfrage wartet. */
    private fun wakeForCps() {
        runCatching {
            if (Build.VERSION.SDK_INT >= 27) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                @Suppress("DEPRECATION")
                window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            }
            val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            if (!pm.isInteractive) {
                @Suppress("DEPRECATION")
                pm.newWakeLock(android.os.PowerManager.SCREEN_BRIGHT_WAKE_LOCK or android.os.PowerManager.ACQUIRE_CAUSES_WAKEUP, "n8:cps").acquire(15000)
            }
        }
        main.postDelayed({
            runCatching {
                if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(false); setTurnScreenOn(false) }
                else {
                    @Suppress("DEPRECATION")
                    window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
                }
            }
        }, 65000)
    }

    // ------------------------------------------------------------ Status-LED (PoC, 1.44.0)
    // Wege: sysfs (/sys/class/leds, wenn für Apps beschreibbar), Eingabe-LEDs (Android 12+), Benachrichtigungs-LED,
    // Systemnachrichten an die Hersteller-Firmware. Blinken für sysfs/Eingabe-LED macht ein Handler-Takt.
    private var ledBlink: Runnable? = null
    private val ledSessions = mutableListOf<Pair<Any, List<Any>>>() // LightsSession + Lights (API 31)
    private var ledLastSysfs: List<String> = emptyList()
    private val ledNotifyId = 47801

    private fun ledProbe(actions: List<String>): Map<String, Any?> {
        val nodes = mutableListOf<Map<String, Any?>>()
        java.io.File("/sys/class/leds").listFiles()?.sortedBy { it.name }?.forEach { d ->
            val b = java.io.File(d, "brightness")
            val max = runCatching { java.io.File(d, "max_brightness").readText().trim().toInt() }.getOrDefault(255)
            // Schreibbar? canWrite prüft nur die Dateirechte – SELinux merkt man erst beim Schreiben (gleicher Wert zurück).
            val write = b.canWrite() && runCatching {
                b.writeText(runCatching { b.readText().trim() }.getOrDefault("").ifEmpty { "0" })
                true
            }.getOrDefault(false)
            val value = runCatching { b.readText().trim().toInt() }.getOrDefault(0)
            // 1.69.0: Kernel-Trigger (z. B. „battery-charging“) – solange einer aktiv ist, schaltet der Kernel die LED selbst.
            val t = java.io.File(d, "trigger")
            val trigger = ledTriggerOf(t)
            nodes.add(mapOf(
                "name" to d.name, "path" to d.absolutePath, "max" to max, "value" to value, "read" to b.canRead(), "write" to write,
                "trigger" to trigger, "trigWrite" to t.canWrite(),
            ))
        }
        val input = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 31) input.addAll(ledInputNames())
        val sys = android.content.res.Resources.getSystem()
        val res = sys.getIdentifier("config_intrusiveNotificationLed", "bool", "android")
        val notifyLed: Boolean? = if (res != 0) runCatching { sys.getBoolean(res) }.getOrNull() else null
        val found = actions.filter { a ->
            runCatching { packageManager.queryBroadcastReceivers(Intent(a), 0).isNotEmpty() }.getOrDefault(false)
        }
        val bm = getSystemService(Context.BATTERY_SERVICE) as? android.os.BatteryManager
        val charging = if (Build.VERSION.SDK_INT >= 23) bm?.isCharging else null
        return mapOf(
            "sdk" to Build.VERSION.SDK_INT, "sysfs" to nodes, "input" to input, "notifyLed" to notifyLed, "actions" to found,
            "charging" to charging,
            "maker" to Build.MANUFACTURER, "model" to "${Build.MODEL} ${Build.DEVICE}", // 1.69.0: feste Firmware-Wege (ELINK)
        )
    }

    /// Aktiver Trigger einer LED („[none] battery-charging …“ → „none“), leer = unbekannt.
    private fun ledTriggerOf(f: java.io.File): String = runCatching {
        Regex("\\[([^\\]]+)\\]").find(f.readText())?.groupValues?.get(1) ?: ""
    }.getOrDefault("")

    private val ledTriggerSaved = mutableMapOf<String, String>() // LED-Ordner → Trigger vor der Übernahme

    /// 1.69.0: LED vom Kernel-Trigger lösen (sonst überschreibt z. B. die Lade-Anzeige die Farbe des Clients).
    private fun ledTakeOver(path: String) {
        if (ledTriggerSaved.containsKey(path)) return
        val t = java.io.File(path, "trigger")
        val cur = ledTriggerOf(t)
        if (cur.isEmpty() || cur == "none") return
        if (runCatching { t.writeText("none"); true }.getOrDefault(false)) ledTriggerSaved[path] = cur
    }

    /// Übernommene LEDs wieder an den Kernel zurückgeben (Status-LED aus).
    private fun ledRelease() {
        for ((p, trig) in ledTriggerSaved) runCatching { java.io.File(p, "trigger").writeText(trig) }
        ledTriggerSaved.clear()
    }

    @android.annotation.TargetApi(31)
    private fun ledInputNames(): List<String> {
        val out = mutableListOf<String>()
        for (id in android.view.InputDevice.getDeviceIds()) {
            val dev = android.view.InputDevice.getDevice(id) ?: continue
            runCatching {
                for (l in dev.lightsManager.lights) if (l.type != 10002) out.add("${dev.name}: ${l.name}") // 10002 = Spieler-Nr.
            }
        }
        return out
    }

    @android.annotation.TargetApi(31)
    private fun ledInput(color: Int) {
        if (color == 0) {
            for ((s, _) in ledSessions) runCatching { (s as android.hardware.lights.LightsManager.LightsSession).close() }
            ledSessions.clear()
            return
        }
        if (ledSessions.isEmpty()) {
            for (id in android.view.InputDevice.getDeviceIds()) {
                val dev = android.view.InputDevice.getDevice(id) ?: continue
                val lm = dev.lightsManager
                val lights = lm.lights.filter { it.type != 10002 }
                if (lights.isEmpty()) continue
                ledSessions.add(lm.openSession() to lights)
            }
            if (ledSessions.isEmpty()) throw IllegalStateException("keine Eingabe-LED")
        }
        for ((s, lights) in ledSessions) {
            val rq = android.hardware.lights.LightsRequest.Builder()
            for (l in lights) rq.addLight(l as android.hardware.lights.Light, android.hardware.lights.LightState.Builder().setColor(color).build())
            (s as android.hardware.lights.LightsManager.LightsSession).requestLights(rq.build())
        }
    }

    @Suppress("DEPRECATION")
    private fun ledNotify(argb: Int, onMs: Int, offMs: Int) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        nm.cancel(ledNotifyId) // neu melden statt aktualisieren – sonst übernimmt Android die neue Farbe nicht
        if (argb == 0) return
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) throw IllegalStateException("Benachrichtigungen nicht erlaubt")
        val b: android.app.Notification.Builder
        if (Build.VERSION.SDK_INT >= 26) {
            // Ab Android 8 gehört die Lichtfarbe zum Kanal → ein Kanal je Farbe.
            val id = "n8_led_" + String.format("%06x", argb and 0xFFFFFF)
            if (nm.getNotificationChannel(id) == null) {
                val ch = android.app.NotificationChannel(id, "Status-LED", android.app.NotificationManager.IMPORTANCE_DEFAULT)
                ch.description = "Nur für die LED des Funkgeräts (Senden, Empfang, Bereitschaft) – ohne Ton"
                ch.enableLights(true)
                ch.lightColor = argb
                ch.setSound(null, null)
                ch.enableVibration(false)
                ch.setShowBadge(false)
                nm.createNotificationChannel(ch)
            }
            b = android.app.Notification.Builder(this, id)
        } else {
            b = android.app.Notification.Builder(this).setDefaults(0).setPriority(android.app.Notification.PRIORITY_LOW)
        }
        b.setSmallIcon(applicationInfo.icon)
            .setContentTitle("N8 Client")
            .setContentText("Status-LED")
            .setOngoing(true)
            .setShowWhen(false)
            .setLights(argb, onMs.coerceAtLeast(1), offMs)
        nm.notify(ledNotifyId, b.build())
    }

    private fun ledSet(args: Map<String, Any?>): Map<String, String> {
        val backends = (args["backends"] as? List<*>)?.map { "$it" } ?: emptyList()
        val argb = (args["argb"] as? Number)?.toInt() ?: 0
        val onMs = (args["onMs"] as? Number)?.toInt() ?: 1000
        val offMs = (args["offMs"] as? Number)?.toInt() ?: 0
        val sysfs = (args["sysfs"] as? Map<*, *>)?.entries?.associate { "${it.key}" to ((it.value as? Number)?.toInt() ?: 0) } ?: emptyMap()
        val intents = (args["intents"] as? List<*>) ?: emptyList<Any>()
        ledBlink?.let { main.removeCallbacks(it) }
        ledBlink = null
        val out = mutableMapOf<String, String>()
        val toggles = mutableListOf<(Boolean) -> Unit>()
        for (b in backends) {
            out[b] = try {
                when (b) {
                    "sysfs" -> {
                        if (sysfs.isEmpty()) throw IllegalStateException("keine schaltbare LED")
                        ledLastSysfs = sysfs.keys.toList()
                        if (args["release"] == true) {
                            for (p in sysfs.keys) runCatching { java.io.File(p, "brightness").writeText("0") }
                            ledRelease()
                        } else {
                            for (p in sysfs.keys) ledTakeOver(p)
                            val w = { on: Boolean ->
                                for ((p, v) in sysfs) java.io.File(p, "brightness").writeText(if (on) "$v" else "0")
                            }
                            w(true)
                            toggles.add(w)
                        }
                        "ok"
                    }
                    "input" -> {
                        if (Build.VERSION.SDK_INT >= 31) {
                            ledInput(argb)
                            toggles.add { on ->
                                if (Build.VERSION.SDK_INT >= 31) {
                                    ledInput(if (on) argb else 0)
                                }
                            }
                            "ok"
                        } else {
                            "erst ab Android 12"
                        }
                    }
                    "notify" -> {
                        ledNotify(argb, onMs, offMs)
                        "ok"
                    }
                    "firmware" -> {
                        // 1.69.0: ELINK-Firmware (YM-258): LED über ihre PTT-Nachrichten (android.ptt.send/recv.start/over …)
                        for (a in (args["fw"] as? List<*>) ?: emptyList<Any>()) {
                            val i = Intent("$a")
                            i.addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES or Intent.FLAG_RECEIVER_FOREGROUND)
                            sendBroadcast(i)
                        }
                        "ok"
                    }
                    "broadcast" -> {
                        if (intents.isEmpty()) throw IllegalStateException("keine Vorlage")
                        for (m in intents.filterIsInstance<Map<*, *>>()) {
                            val i = Intent("${m["action"]}")
                            (m["package"] as? String)?.takeIf { it.isNotEmpty() }?.let { i.setPackage(it) }
                            (m["extras"] as? Map<*, *>)?.forEach { (k, v) ->
                                val key = "$k"
                                when (v) {
                                    is Int -> i.putExtra(key, v)
                                    is Long -> if (v in Int.MIN_VALUE..Int.MAX_VALUE) i.putExtra(key, v.toInt()) else i.putExtra(key, v)
                                    is Boolean -> i.putExtra(key, v)
                                    else -> i.putExtra(key, "$v")
                                }
                            }
                            i.addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
                            sendBroadcast(i)
                        }
                        "ok"
                    }
                    else -> "unbekannt"
                }
            } catch (e: Throwable) {
                e.message ?: e.javaClass.simpleName
            }
        }
        // Blinken für sysfs/Eingabe-LED (Benachrichtigungs-LED und Firmware blinken selbst)
        if (argb != 0 && offMs > 0 && toggles.isNotEmpty()) {
            val r = object : Runnable {
                var on = true
                override fun run() {
                    on = !on
                    for (t in toggles) runCatching { t(on) }
                    main.postDelayed(this, (if (on) onMs else offMs).toLong())
                }
            }
            ledBlink = r
            main.postDelayed(r, onMs.toLong())
        }
        return out
    }

    // 1.68.0: Geräte-Suche im Netz – manche WLAN-Treiber verwerfen Rundrufe (Broadcast), solange keine App eine
    // Multicast-Sperre hält. Nur gehalten, während „Programmieren über WLAN“ an ist.
    private var mcLock: android.net.wifi.WifiManager.MulticastLock? = null
    private fun cpsMulticast(on: Boolean): Boolean = try {
        if (on) {
            if (mcLock == null) {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as android.net.wifi.WifiManager
                mcLock = wm.createMulticastLock("n8-cps").apply { setReferenceCounted(false); acquire() }
            }
        } else {
            mcLock?.let { if (it.isHeld) it.release() }
            mcLock = null
        }
        true
    } catch (e: Exception) {
        false
    }

    private fun torch(on: Boolean): Boolean {
        val cm = getSystemService(Context.CAMERA_SERVICE) as android.hardware.camera2.CameraManager
        val id = cm.cameraIdList.firstOrNull {
            cm.getCameraCharacteristics(it).get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: throw IllegalStateException("keine Taschenlampe")
        cm.setTorchMode(id, on)
        return on
    }

    // ------------------------------------------------------------ 1.66.0: Beenden
    /**
     * Client schließen (Dart hat schon getrennt und den Vordergrunddienst gestoppt). Fenster und Eintrag in der
     * Übersicht entfernen; läuft die PTT-Bedienungshilfe nicht, auch den Prozess beenden. Als Startbildschirm
     * würde Android den Client sofort wieder öffnen – dann nichts schließen (Rückgabe false).
     */
    private fun quitApp(home: Boolean): Boolean {
        val isHome = home || runCatching { homeState()["isDefault"] == true }.getOrDefault(false)
        if (isHome) return false
        PttHub.sink = null
        PttHub.resumed = false
        main.post {
            runCatching { finishAndRemoveTask() }
            // Die Bedienungshilfe (PTT-Taste systemweit) lebt im selben Prozess – dann nur die Oberfläche schließen
            if (!PttHub.serviceOn) main.postDelayed({ android.os.Process.killProcess(android.os.Process.myPid()) }, 800)
        }
        return true
    }

    // ------------------------------------------------------------ Home-App (Startbildschirm)
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.hasCategory(Intent.CATEGORY_HOME)) emit(mapOf("type" to "home"))
    }

    /** Akkustand für die Statusleiste der Mini-Ansicht (Prozent, lädt, Quelle). */
    /// 1.73.x (Daniel: „Akku-Symbol ist nicht live“, auch nach 1.70.0): ACTION_BATTERY_CHANGED und damit auch die
    /// Android-Statusleiste sind nur so frisch wie healthd. Meldet der Kernel-Treiber (ELINK YM-258) Änderungen nicht
    /// per uevent, liest healthd ohne Ladekabel nur alle 1–10 min nach – die Nachricht kommt dann gar nicht.
    /// Deshalb zuerst direkt den Kernel lesen (/sys/class/power_supply, auf dem YM-258 lesbar), dann
    /// BATTERY_PROPERTY_CAPACITY (healthd liest dabei die Kernel-Datei frisch), zuletzt die Systemnachricht.
    private fun batteryFrom(i: Intent?): Map<String, Any> {
        val level = i?.getIntExtra(android.os.BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = i?.getIntExtra(android.os.BatteryManager.EXTRA_SCALE, -1) ?: -1
        val status = i?.getIntExtra(android.os.BatteryManager.EXTRA_STATUS, -1) ?: -1
        val plugged = i?.getIntExtra(android.os.BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        val intentPct = if (level >= 0 && scale > 0) Math.round(level * 100f / scale) else -1
        val intentCharging = status == android.os.BatteryManager.BATTERY_STATUS_CHARGING ||
            status == android.os.BatteryManager.BATTERY_STATUS_FULL && plugged != 0
        val k = kernelBattery()
        var pct = k.first
        var source = "kernel"
        if (pct !in 0..100) {
            pct = runCatching {
                (getSystemService(Context.BATTERY_SERVICE) as android.os.BatteryManager)
                    .getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY)
            }.getOrDefault(-1)
            source = "healthd"
        }
        if (pct !in 0..100) {
            pct = intentPct
            source = "intent"
        }
        val charging = k.second ?: intentCharging
        return mapOf("level" to pct, "charging" to charging, "source" to source, "intentLevel" to intentPct)
    }

    @Volatile private var batteryDir: java.io.File? = null
    @Volatile private var chargerDirs: List<java.io.File> = emptyList()
    @Volatile private var batteryScanned = false

    private fun sysRead(f: java.io.File): String = runCatching { f.readText().trim() }.getOrDefault("")

    /** Ladestand und Ladezustand direkt vom Kernel-Treiber; (−1, null) wenn nicht lesbar (SELinux, kein Treiber). */
    private fun kernelBattery(): Pair<Int, Boolean?> {
        if (!batteryScanned) {
            batteryScanned = true
            val all = runCatching { java.io.File("/sys/class/power_supply").listFiles()?.toList() }.getOrNull().orEmpty()
            val bats = all.filter { sysRead(java.io.File(it, "type")).equals("Battery", true) }
            batteryDir = (bats.firstOrNull { it.name == "battery" } ?: bats.firstOrNull())
                ?.takeIf { sysRead(java.io.File(it, "capacity")).toIntOrNull() != null }
            chargerDirs = all.filter { sysRead(java.io.File(it, "type")) in setOf("Mains", "USB", "USB_DCP", "USB_CDP", "USB_ACA", "USB_C", "USB_PD", "Wireless") }
        }
        val d = batteryDir ?: return -1 to null
        val cap = sysRead(java.io.File(d, "capacity")).toIntOrNull() ?: return -1 to null
        val st = sysRead(java.io.File(d, "status"))
        val online = chargerDirs.any { sysRead(java.io.File(it, "online")) == "1" }
        val charging: Boolean? = when {
            st.equals("Charging", true) -> true
            st.equals("Full", true) -> online
            st.isEmpty() || st.equals("Unknown", true) -> null
            else -> false
        }
        return cap.coerceIn(0, 100) to charging
    }

    private fun battery(): Map<String, Any> =
        batteryFrom(registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)))

    // 1.56.0: Empfangsstärke Mobilfunk und WLAN für die Statuszeile der Mini-Ansicht – ohne zusätzliche Berechtigung
    // (getSignalStrength ab Android 9 frei; davor merkt sich ein PhoneStateListener den letzten Wert).
    @Volatile private var cellLevelOld = -1
    private var cellListener: android.telephony.PhoneStateListener? = null

    private fun cellGen(ss: android.telephony.SignalStrength?): String {
        if (ss == null || Build.VERSION.SDK_INT < 29) return ""
        val all = runCatching { ss.cellSignalStrengths }.getOrDefault(emptyList())
        return when {
            all.any { it is android.telephony.CellSignalStrengthNr } -> "5G"
            all.any { it is android.telephony.CellSignalStrengthLte } -> "4G"
            all.any { it is android.telephony.CellSignalStrengthWcdma || it is android.telephony.CellSignalStrengthTdscdma } -> "3G"
            all.any { it is android.telephony.CellSignalStrengthGsm || it is android.telephony.CellSignalStrengthCdma } -> "2G"
            else -> ""
        }
    }

    /** Statuszeile: sim (SIM bereit), cell 0–4 (−1 unbekannt), gen 2G–5G, wifiOn, wifi 0–4 (−1 = nicht verbunden). */
    @Suppress("DEPRECATION")
    private fun signal(): Map<String, Any?> {
        val out = mutableMapOf<String, Any?>("sim" to false, "cell" to -1, "gen" to "", "wifiOn" to false, "wifi" to -1)
        runCatching {
            val tm = getSystemService(Context.TELEPHONY_SERVICE) as android.telephony.TelephonyManager
            val sim = tm.simState == android.telephony.TelephonyManager.SIM_STATE_READY
            out["sim"] = sim
            if (sim) {
                if (Build.VERSION.SDK_INT >= 28) {
                    val ss = tm.signalStrength
                    out["cell"] = ss?.level ?: -1
                    out["gen"] = cellGen(ss)
                } else {
                    if (cellListener == null) {
                        val l = object : android.telephony.PhoneStateListener() {
                            override fun onSignalStrengthsChanged(ss: android.telephony.SignalStrength?) {
                                cellLevelOld = ss?.level ?: -1
                            }
                        }
                        cellListener = l
                        tm.listen(l, android.telephony.PhoneStateListener.LISTEN_SIGNAL_STRENGTHS)
                    }
                    out["cell"] = cellLevelOld
                    out["gen"] = ""
                }
            }
        }
        runCatching {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as android.net.wifi.WifiManager
            out["wifiOn"] = wm.isWifiEnabled
            val info = wm.connectionInfo
            if (wm.isWifiEnabled && info != null && info.networkId != -1 && info.rssi > -127) {
                out["wifi"] = android.net.wifi.WifiManager.calculateSignalLevel(info.rssi, 5)
            }
        }
        return out
    }

    /** Art der Internetverbindung für „Updates nur über WLAN oder LAN“: type wifi/ethernet/cellular/bluetooth/vpn/none, metered. */
    private fun netInfo(): Map<String, Any> {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        val net = cm.activeNetwork ?: return mapOf("type" to "none", "metered" to false)
        val nc = cm.getNetworkCapabilities(net) ?: return mapOf("type" to "none", "metered" to false)
        val type = when {
            nc.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            nc.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            nc.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            nc.hasTransport(android.net.NetworkCapabilities.TRANSPORT_BLUETOOTH) -> "bluetooth"
            nc.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
            else -> "other"
        }
        return mapOf("type" to type, "metered" to cm.isActiveNetworkMetered)
    }

    private fun homeComponent() = android.content.ComponentName(this, homeAlias)

    private fun homeState(): Map<String, Any?> {
        val st = packageManager.getComponentEnabledSetting(homeComponent())
        val home = packageManager.resolveActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), android.content.pm.PackageManager.MATCH_DEFAULT_ONLY
        )
        return mapOf(
            "offered" to (st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED),
            "isDefault" to (home?.activityInfo?.packageName == packageName),
            "current" to (home?.activityInfo?.packageName ?: ""),
            "launchedAsHome" to (intent?.hasCategory(Intent.CATEGORY_HOME) == true),
        )
    }

    /** Client als Startbildschirm anbieten (an) bzw. zurückziehen (aus); an → Auswahl des Startbildschirms öffnen. */
    private fun setHomeApp(on: Boolean): Map<String, Any?> {
        packageManager.setComponentEnabledSetting(
            homeComponent(),
            if (on) android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            android.content.pm.PackageManager.DONT_KILL_APP
        )
        if (on) main.postDelayed({ openHomeSettings() }, 400)
        return homeState()
    }

    private fun openHomeSettings(): Boolean {
        val tries = listOf(
            Intent(android.provider.Settings.ACTION_HOME_SETTINGS),
            Intent(android.provider.Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS),
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), // Auswahldialog, solange kein Standard gesetzt ist
        )
        for (i in tries) {
            if (runCatching { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true }.getOrDefault(false)) return true
        }
        return false
    }

    /** Startbare Apps (für die Mini-Ansicht als Startbildschirm), ohne den Client selbst. */
    private fun launcherApps(): List<Map<String, String>> {
        val pm = packageManager
        return pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .filter { it.activityInfo.packageName != packageName }
            .map { mapOf("label" to it.loadLabel(pm).toString(), "package" to it.activityInfo.packageName) }
            .distinctBy { it["package"] }
            .sortedBy { it["label"]?.lowercase() }
    }

    private fun launchApp(pkg: String): Boolean {
        if (pkg == "settings") {
            return runCatching { startActivity(Intent(android.provider.Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true }.getOrDefault(false)
        }
        val i = packageManager.getLaunchIntentForPackage(pkg) ?: return false
        return runCatching { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true }.getOrDefault(false)
    }

    override fun onPause() {
        PttHub.resumed = false
        // Taste beim Wechsel in den Hintergrund nicht „hängen“ lassen
        if (pocDown >= 0) {
            emit(mapOf("type" to "ptt", "down" to false, "action" to "Taste $pocDown"))
            pocDown = -1
        }
        super.onPause()
    }

    /** 1.45.0: Echte Displaygröße in Pixeln (ohne abgezogene System-/Navigationsleisten), Dichte und dpi. */
    private fun displayInfo(): Map<String, Any> {
        var w = 0
        var h = 0
        if (Build.VERSION.SDK_INT >= 30) {
            runCatching {
                val b = windowManager.maximumWindowMetrics.bounds
                w = b.width(); h = b.height()
            }
        }
        val dm = android.util.DisplayMetrics()
        @Suppress("DEPRECATION")
        runCatching { windowManager.defaultDisplay.getRealMetrics(dm) }
        if (w <= 0 || h <= 0) { w = dm.widthPixels; h = dm.heightPixels }
        val r = resources.displayMetrics
        if (w <= 0 || h <= 0) { w = r.widthPixels; h = r.heightPixels }
        return mapOf(
            "widthPx" to w,
            "heightPx" to h,
            "density" to r.density.toDouble(),
            "densityDpi" to r.densityDpi,
            "xdpi" to (if (dm.xdpi > 0) dm.xdpi else r.xdpi).toDouble(),
            "ydpi" to (if (dm.ydpi > 0) dm.ydpi else r.ydpi).toDouble(),
        )
    }

    /** Angaben für die PoC-Erkennung: Hersteller/Modell, PTT-Tasten der Eingabegeräte, Eingabegeräte, PoC-Apps. */
    private fun pocInfo(): Map<String, Any> {
        val keys = mutableSetOf<Int>()
        val inputs = mutableListOf<String>()
        // 1.49.1: Touchscreen vorhanden? Eingabegerät mit Touch-Quelle oder Systemmerkmal (manche Geräte melden nur eins)
        val touch = packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_TOUCHSCREEN)
        var touchInput = false
        for (id in android.view.InputDevice.getDeviceIds()) {
            val d = android.view.InputDevice.getDevice(id) ?: continue
            if (d.isVirtual) continue
            inputs.add(d.name)
            if ((d.sources and android.view.InputDevice.SOURCE_TOUCHSCREEN) == android.view.InputDevice.SOURCE_TOUCHSCREEN) touchInput = true
            if (Build.VERSION.SDK_INT >= 29 && d.isExternal) continue // Tastaturen/Headsets zählen nicht
            val has = d.hasKeys(*pttKeyCandidates)
            pttKeyCandidates.forEachIndexed { n, k -> if (has[n]) keys.add(k) }
        }
        val apps = pocPackages.filter { p ->
            runCatching { packageManager.getPackageInfo(p, 0); true }.getOrDefault(false)
        }
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
            "device" to Build.DEVICE,
            "product" to Build.PRODUCT,
            "android" to Build.VERSION.RELEASE,
            "sdk" to Build.VERSION.SDK_INT,
            "pttKeys" to keys.sorted(),
            "inputs" to inputs.distinct(),
            "apps" to apps,
            "touch" to (touch && touchInput),
            "touchFeature" to touch,
            "touchInput" to touchInput,
            "firmware" to isN8Firmware(), // 1.50.0: läuft im N8-Mini-Android
            "silentInstall" to silentInstall(), // 1.51.0: Updates ohne Rückfrage
            "systemCopy" to systemCopyState(), // 1.55.0: ok / outdated / nogrant / user
        )
    }

    override fun onDestroy() {
        PttHub.resumed = false
        PttHub.sink = null
        CarHub.detach() // 1.83.0: Android Auto zeigt „N8 Client öffnen“
        runCatching { ledSet(mapOf("backends" to listOf("sysfs", "input", "notify"), "argb" to 0, "sysfs" to ledLastSysfs.associateWith { 0 })) }
        spp.stop()
        runCatching {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            for ((p, proxy) in profiles) bm.adapter?.closeProfileProxy(p, proxy)
        }
        pttReceiver?.let { runCatching { unregisterReceiver(it) } }
        btReceiver?.let { runCatching { unregisterReceiver(it) } }
        installReceiver?.let { runCatching { unregisterReceiver(it) } }
        screenReceiver?.let { runCatching { unregisterReceiver(it) } }
        audioCallback?.let { runCatching { (getSystemService(Context.AUDIO_SERVICE) as AudioManager).unregisterAudioDeviceCallback(it) } }
        super.onDestroy()
    }

    /** Hardware-Angaben für „Update & Version“: Hersteller, Modell, SoC, ABIs, Arbeitsspeicher, Android-Version. */
    private fun hwInfo(): Map<String, Any> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        val mi = android.app.ActivityManager.MemoryInfo()
        am.getMemoryInfo(mi)
        val m = mutableMapOf<String, Any>(
            "manufacturer" to Build.MANUFACTURER,
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
            "device" to Build.DEVICE,
            "board" to Build.BOARD,
            "hardware" to Build.HARDWARE,
            "release" to Build.VERSION.RELEASE,
            "sdk" to Build.VERSION.SDK_INT,
            "abis" to Build.SUPPORTED_ABIS.joinToString(", "),
            "ramTotal" to mi.totalMem,
            "ramFree" to mi.availMem,
            "lowRam" to am.isLowRamDevice,
            "security" to (if (Build.VERSION.SDK_INT >= 23) Build.VERSION.SECURITY_PATCH else ""),
        )
        if (Build.VERSION.SDK_INT >= 31) {
            m["soc"] = "${Build.SOC_MANUFACTURER} ${Build.SOC_MODEL}".trim()
        }
        return m
    }

    // ------------------------------------------------------------ USB-Soundkarte CM108/CM119 (Gateway: PTT-GPIO, Squelch)
    private var cmConn: android.hardware.usb.UsbDeviceConnection? = null
    private var cmIface: android.hardware.usb.UsbInterface? = null
    @Volatile private var cm108Last = -1
    @Volatile private var cmRun = false
    private var cmThread: Thread? = null

    private fun isCm(d: android.hardware.usb.UsbDevice) =
        d.vendorId == 0x0D8C || (d.vendorId == 0x1209 && d.productId == 0x7388)

    private fun usbManager() = getSystemService(Context.USB_SERVICE) as android.hardware.usb.UsbManager

    private fun cm108List(): List<Map<String, Any>> = usbManager().deviceList.values.filter { isCm(it) }.map {
        mapOf("id" to it.deviceName, "name" to "${it.productName ?: "USB-Soundkarte"} (%04x:%04x)".format(it.vendorId, it.productId))
    }

    private fun cm108Open(id: String, done: (Boolean) -> Unit) {
        val um = usbManager()
        val d = um.deviceList[id] ?: um.deviceList.values.firstOrNull { isCm(it) }
        if (d == null) { done(false); return }
        if (um.hasPermission(d)) { done(cm108Attach(d)); return }
        val action = "de.dien8schicht.n8.USB_PERMISSION"
        val rcv = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) {
                try { unregisterReceiver(this) } catch (_: Exception) {}
                val ok = i.getBooleanExtra(android.hardware.usb.UsbManager.EXTRA_PERMISSION_GRANTED, false)
                main.post { done(ok && cm108Attach(d)) }
            }
        }
        androidx.core.content.ContextCompat.registerReceiver(this, rcv, IntentFilter(action), androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
        val flags = if (Build.VERSION.SDK_INT >= 31) android.app.PendingIntent.FLAG_MUTABLE else 0
        val pi = android.app.PendingIntent.getBroadcast(this, 0, Intent(action).setPackage(packageName), flags)
        um.requestPermission(d, pi)
    }

    private fun cm108Attach(d: android.hardware.usb.UsbDevice): Boolean {
        cm108Close()
        var hid: android.hardware.usb.UsbInterface? = null
        for (i in 0 until d.interfaceCount) {
            val f = d.getInterface(i)
            if (f.interfaceClass == android.hardware.usb.UsbConstants.USB_CLASS_HID) { hid = f; break }
        }
        if (hid == null) return false
        val conn = usbManager().openDevice(d) ?: return false
        if (!conn.claimInterface(hid, true)) { conn.close(); return false }
        cmConn = conn
        cmIface = hid
        var ep: android.hardware.usb.UsbEndpoint? = null
        for (e in 0 until hid.endpointCount) {
            val x = hid.getEndpoint(e)
            if (x.direction == android.hardware.usb.UsbConstants.USB_DIR_IN) { ep = x; break }
        }
        cmRun = true
        val inEp = ep
        if (inEp != null) {
            cmThread = Thread {
                val buf = ByteArray(maxOf(4, inEp.maxPacketSize))
                while (cmRun) {
                    val n = try { conn.bulkTransfer(inEp, buf, buf.size, 200) } catch (_: Exception) { -1 }
                    if (n > 0) cm108Last = buf[0].toInt() and 0xff
                }
            }.apply { isDaemon = true; start() }
        }
        return true
    }

    /** HID SET_REPORT (Ausgabe): [0, Daten, Richtung, 0] */
    private fun cm108Gpio(data: Int, dir: Int): Boolean {
        val c = cmConn ?: return false
        val f = cmIface ?: return false
        val rep = byteArrayOf(0, data.toByte(), dir.toByte(), 0)
        return c.controlTransfer(0x21, 0x09, 0x0200, f.id, rep, rep.size, 300) >= 0
    }

    private fun cm108Close() {
        cmRun = false
        try { cmThread?.join(300) } catch (_: Exception) {}
        cmThread = null
        try { cmIface?.let { cmConn?.releaseInterface(it) } } catch (_: Exception) {}
        try { cmConn?.close() } catch (_: Exception) {}
        cmConn = null
        cmIface = null
        cm108Last = -1
    }
}
