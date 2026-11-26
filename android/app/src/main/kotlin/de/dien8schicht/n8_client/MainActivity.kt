package de.dien8schicht.n8_client

// N8 Client – Android-Anbindung:
//  • Bluetooth-Audio: verbundene Headsets/Lautsprecher mit Name, Profil und Akkustand, Audio-Route (Mikrofon/Ton über BT)
//  • PoC-Funkgeräte: PTT-Taste über Broadcast-Intents der Hersteller (auch im Hintergrund)
//  • Hintergrund: „Zurück“ schickt die App in den Hintergrund statt sie zu beenden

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

    // Bekannte PTT-Broadcasts von PoC-Geräten (Inrico, Sonim, Runbo, Hytera, Caltta, BoxChip, Zello-kompatible …)
    private val defaultDown = listOf(
        "android.intent.action.PTT.down", "android.intent.action.PTT_DOWN", "android.intent.action.PTT_KEY_DOWN",
        "android.intent.action.ptt.down", "android.intent.action.pttkey.down", "android.intent.action.PTT_BUTTON_DOWN",
        "com.sonim.intent.action.PTT_KEY_DOWN", "com.runbo.ptt.key.down", "com.zello.ptt.down",
        "com.android.action.ptt.down", "android.intent.action.side_key.keydown.PTT", "com.ptt.key.down",
        "android.intent.action.DOWN_PTT_KEY", "com.hytera.ptt.down", "com.caltta.ptt.down"
    )
    private val defaultUp = listOf(
        "android.intent.action.PTT.up", "android.intent.action.PTT_UP", "android.intent.action.PTT_KEY_UP",
        "android.intent.action.ptt.up", "android.intent.action.pttkey.up", "android.intent.action.PTT_BUTTON_UP",
        "com.sonim.intent.action.PTT_KEY_UP", "com.runbo.ptt.key.up", "com.zello.ptt.up",
        "com.android.action.ptt.up", "android.intent.action.side_key.keyup.PTT", "com.ptt.key.up",
        "android.intent.action.UP_PTT_KEY", "com.hytera.ptt.up", "com.caltta.ptt.up"
    )
    private var downActions = defaultDown
    private var upActions = defaultUp

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val msg = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(msg, "de.dien8schicht.n8/system").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "moveToBack" -> result.success(moveTaskToBack(true))
                    "installApk" -> result.success(installApk(call.argument<String>("path") ?: ""))
                    "audioRoute" -> result.success(audioRoute())
                    "setBluetoothRoute" -> result.success(setBluetoothRoute(call.argument<Boolean>("on") ?: false))
                    "setPttActions" -> {
                        val d = call.argument<List<String>>("down") ?: emptyList()
                        val u = call.argument<List<String>>("up") ?: emptyList()
                        downActions = (defaultDown + d).distinct()
                        upActions = (defaultUp + u).distinct()
                        registerPtt()
                        result.success(true)
                    }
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
        registerPtt()
        registerBt()
    }

    private fun emit(m: Map<String, Any?>) {
        main.post { events?.success(m) }
    }

    // ------------------------------------------------------------ PoC-PTT
    private fun registerPtt() {
        pttReceiver?.let { runCatching { unregisterReceiver(it) } }
        val f = IntentFilter()
        (downActions + upActions).forEach { f.addAction(it) }
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                val a = i?.action ?: return
                emit(mapOf("type" to "ptt", "down" to downActions.contains(a), "action" to a))
            }
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(r, f, Context.RECEIVER_EXPORTED) else registerReceiver(r, f)
        pttReceiver = r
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
        }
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

    @SuppressLint("MissingPermission", "DiscouragedPrivateApi")
    private fun btDevices(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        try {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            val ad: BluetoothAdapter = bm.adapter ?: return out
            for (d in ad.bondedDevices ?: emptySet()) {
                val connected = runCatching { d.javaClass.getMethod("isConnected").invoke(d) as Boolean }.getOrDefault(false)
                if (!connected) continue
                val battery = runCatching { d.javaClass.getMethod("getBatteryLevel").invoke(d) as Int }.getOrDefault(-1)
                val alias = if (Build.VERSION.SDK_INT >= 30) runCatching { d.alias }.getOrNull() else null
                out.add(
                    mapOf(
                        "name" to (alias ?: d.name ?: d.address), "address" to d.address, "battery" to battery,
                        "class" to (d.bluetoothClass?.majorDeviceClass ?: 0)
                    )
                )
            }
        } catch (_: SecurityException) {
        }
        return out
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
            "commBt" to (comm?.let { isBt(it.type) } ?: (am.isBluetoothScoOn)),
            "mode" to am.mode
        )
    }

    /** Mikrofon und Ton über das Bluetooth-Headset (Freisprechprofil) – oder zurück aufs Gerät. */
    @Suppress("DEPRECATION")
    private fun setBluetoothRoute(on: Boolean): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (!on) {
            if (Build.VERSION.SDK_INT >= 31) am.clearCommunicationDevice() else {
                am.stopBluetoothSco(); am.isBluetoothScoOn = false
            }
            am.mode = AudioManager.MODE_NORMAL
            return true
        }
        am.mode = AudioManager.MODE_IN_COMMUNICATION
        if (Build.VERSION.SDK_INT >= 31) {
            val dev = am.availableCommunicationDevices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || it.type == 26 }
                ?: return false
            return am.setCommunicationDevice(dev)
        }
        am.startBluetoothSco()
        am.isBluetoothScoOn = true
        return true
    }

    /** Selbst-Update: APK an den System-Installer geben (Android fragt einmal nach Bestätigung). */
    private fun installApk(path: String): Boolean {
        val f = java.io.File(path)
        if (!f.exists()) return false
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, android.net.Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            return false
        }
        val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.updates", f)
        val i = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(i)
        return true
    }

    override fun onDestroy() {
        pttReceiver?.let { runCatching { unregisterReceiver(it) } }
        btReceiver?.let { runCatching { unregisterReceiver(it) } }
        audioCallback?.let { runCatching { (getSystemService(Context.AUDIO_SERVICE) as AudioManager).unregisterAudioDeviceCallback(it) } }
        super.onDestroy()
    }
}
