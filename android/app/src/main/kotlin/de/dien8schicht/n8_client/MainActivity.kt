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
                    "btLink" -> result.success(btLink(call.argument<Boolean>("on") ?: false))
                    "apkInfo" -> result.success(apkInfo(call.argument<String>("path") ?: ""))
                    "saveApkToDownloads" -> result.success(saveApkToDownloads(call.argument<String>("path") ?: ""))
                    "uninstallSelf" -> {
                        startActivity(Intent(Intent.ACTION_DELETE, android.net.Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "audioRoute" -> result.success(audioRoute())
                    "setBluetoothRoute" -> result.success(setBluetoothRoute(call.argument<Boolean>("on") ?: false, call.argument<Boolean>("media") ?: false))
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

    /**
     * Bluetooth-Route:
     *  • Headset-Modus (on): Telefonie-Modus, Kommunikationsgerät = Bluetooth-Headset (SCO bzw. LE-Audio). Die App spielt
     *    dann als Sprachanruf ab und nimmt mit dem Sprach-Preset auf – nur so laufen Ton UND Mikrofon über das Headset.
     *  • sonst: normaler Modus ohne erzwungenes Gerät – Android gibt Medien-Ton von selbst an ein A2DP-Headset.
     *    Ein evtl. eingeschalteter Lautsprecher-Zwang wird aufgehoben.
     */
    @Suppress("DEPRECATION")
    private fun setBluetoothRoute(on: Boolean, @Suppress("UNUSED_PARAMETER") media: Boolean): Boolean {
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
            val devs = am.availableCommunicationDevices
            val dev = devs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLE_HEADSET }
                ?: devs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }
                ?: return false
            return am.setCommunicationDevice(dev)
        }
        // Android 7–11: SCO-Verbindung aufbauen
        am.startBluetoothSco()
        am.isBluetoothScoOn = true
        return am.isBluetoothScoAvailableOffCall
    }

    /**
     * Nur die Sprachverbindung (SCO bzw. LE-Audio) zum Headset an/aus – der Telefonie-Modus bleibt. So läuft zwischen
     * den Durchgängen kein Bluetooth-Sprachverkehr; bei RX/TX baut die App die Verbindung wieder auf.
     */
    @Suppress("DEPRECATION")
    private fun btLink(on: Boolean): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (on) {
            if (am.mode != AudioManager.MODE_IN_COMMUNICATION) am.mode = AudioManager.MODE_IN_COMMUNICATION
            if (Build.VERSION.SDK_INT >= 31) {
                val devs = am.availableCommunicationDevices
                val dev = devs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLE_HEADSET }
                    ?: devs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO } ?: return false
                return am.setCommunicationDevice(dev)
            }
            am.startBluetoothSco(); am.isBluetoothScoOn = true
            return true
        }
        if (Build.VERSION.SDK_INT >= 31) am.clearCommunicationDevice()
        else runCatching { am.stopBluetoothSco(); am.isBluetoothScoOn = false }
        return true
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

    /**
     * Update über die PackageInstaller-Schnittstelle: liefert im Gegensatz zum einfachen Installer-Intent einen Status
     * zurück (Erfolg, abgebrochen, Signatur passt nicht, zu wenig Speicher …), den die App anzeigen kann.
     */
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
        val action = "$packageName.INSTALL_STATUS"
        if (installReceiver == null) {
            val r = object : BroadcastReceiver() {
                override fun onReceive(c: Context?, i: Intent?) {
                    val status = i?.getIntExtra(android.content.pm.PackageInstaller.EXTRA_STATUS, -999) ?: -999
                    val msg = i?.getStringExtra(android.content.pm.PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""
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
        val params = android.content.pm.PackageInstaller.SessionParams(android.content.pm.PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(packageName)
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(android.content.pm.PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            if (Build.VERSION.SDK_INT >= 34) setRequestUpdateOwnership(true)
        }
        val id = pi.createSession(params)
        pi.openSession(id).use { session ->
            session.openWrite("n8-client.apk", 0, f.length()).use { out ->
                f.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val intent = Intent(action).setPackage(packageName)
            val flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) android.app.PendingIntent.FLAG_MUTABLE else 0)
            val sender = android.app.PendingIntent.getBroadcast(this, id, intent, flags)
            session.commit(sender.intentSender)
        }
        return true
    }

    override fun onDestroy() {
        pttReceiver?.let { runCatching { unregisterReceiver(it) } }
        btReceiver?.let { runCatching { unregisterReceiver(it) } }
        installReceiver?.let { runCatching { unregisterReceiver(it) } }
        audioCallback?.let { runCatching { (getSystemService(Context.AUDIO_SERVICE) as AudioManager).unregisterAudioDeviceCallback(it) } }
        super.onDestroy()
    }
}
