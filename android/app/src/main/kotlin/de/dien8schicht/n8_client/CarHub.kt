package de.dien8schicht.n8_client

// 1.83.0: Android Auto – Zentrale zwischen Oberfläche (Flutter) und N8CarService.
//
// Die Oberfläche schickt bei jeder sichtbaren Änderung den fertigen Zustand („carState“): Titel, Untertitel, das
// selbst gezeichnete Funkbild (PNG), die Knöpfe und die Listen fürs Menü. Der Hub merkt ihn sich – auch wenn gerade
// kein Auto verbunden ist –, damit Android Auto beim Verbinden sofort das richtige Bild zeigt.
// Befehle aus dem Auto (Knöpfe, Lenkradtasten, Listeneinträge) gehen über PttHub.sink als {type: car} zurück.
// Läuft die Oberfläche nicht, startet der Hub den Client (wie bei der PoC-PTT-Taste).

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.io.File

object CarHub {
    private const val PREFS = "n8_car"
    /** Pakete, die als „Auto“ gelten (Android Auto am Handy, Android Automotive im Fahrzeug, Testprogramm DHU). */
    val carHosts = setOf(
        "com.google.android.projection.gearhead", "com.google.android.carassistant", "com.android.car.media",
        "com.google.android.apps.automotive.templates.host", "com.google.android.autosimulator"
    )

    private val main = Handler(Looper.getMainLooper())

    @Volatile var enabled = true
    @Volatile var skip = true
    @Volatile var play = true
    @Volatile var tabs: List<String> = listOf("channels", "stations", "heard")

    // Zustand von der Oberfläche
    @Volatile var hasState = false
    @Volatile var title = "N8 Client"
    @Volatile var subtitle = "Startet …"
    @Volatile var album = ""
    @Volatile var state = "offline" // offline · connecting · online
    @Volatile var muted = false
    @Volatile var transmitting = false
    @Volatile var artSeq = 0
    @Volatile var buttons: List<Map<*, *>> = emptyList()
    @Volatile var lists: Map<String, List<Map<*, *>>> = emptyMap()
    @Volatile var tabNames: Map<String, String> = emptyMap()

    @Volatile var service: N8CarService? = null
    @Volatile var connected = false
    @Volatile var host = ""

    fun load(c: Context) {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        enabled = p.getBoolean("enabled", true)
        skip = p.getBoolean("skip", true)
        play = p.getBoolean("play", true)
        tabs = (p.getString("tabs", null) ?: "channels,stations,heard").split(',').filter { it.isNotBlank() }
    }

    /** Einstellungen aus der Oberfläche (dauerhaft, damit der Dienst sie auch ohne laufenden Client kennt). */
    fun setConfig(c: Context, m: Map<*, *>) {
        enabled = m["enabled"] as? Boolean ?: true
        skip = m["skip"] as? Boolean ?: true
        play = m["play"] as? Boolean ?: true
        tabs = (m["tabs"] as? List<*>)?.map { "$it" } ?: tabs
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean("enabled", enabled).putBoolean("skip", skip).putBoolean("play", play)
            .putString("tabs", tabs.joinToString(",")).apply()
        main.post { service?.refresh(listsChanged = true) }
    }

    fun artFile(c: Context): File = File(c.filesDir, "car/art.png")

    /** Bild-Adresse für Android Auto – jede neue Fassung bekommt eine neue Adresse, sonst bleibt das alte Bild stehen. */
    fun artUri(c: Context): Uri? =
        if (artFile(c).exists()) Uri.parse("content://${c.packageName}.carart/art/$artSeq.png") else null

    /** Zustand von der Oberfläche übernehmen. */
    fun setState(c: Context, m: Map<*, *>) {
        val app = c.applicationContext
        (m["art"] as? ByteArray)?.let { png ->
            runCatching {
                val f = artFile(app)
                f.parentFile?.mkdirs()
                val tmp = File(f.parentFile, "art.tmp")
                tmp.writeBytes(png)
                tmp.renameTo(f)
                artSeq = (m["seq"] as? Number)?.toInt() ?: (artSeq + 1)
            }
        }
        title = m["title"] as? String ?: title
        subtitle = m["subtitle"] as? String ?: subtitle
        album = m["album"] as? String ?: album
        state = m["state"] as? String ?: state
        muted = m["muted"] as? Boolean ?: muted
        transmitting = m["transmitting"] as? Boolean ?: transmitting
        buttons = (m["buttons"] as? List<*>)?.filterIsInstance<Map<*, *>>() ?: buttons
        @Suppress("UNCHECKED_CAST")
        val newLists = (m["lists"] as? Map<*, *>)?.entries?.associate { (k, v) ->
            "$k" to ((v as? List<*>)?.filterIsInstance<Map<*, *>>() ?: emptyList())
        }
        val changed = newLists != null && newLists != lists
        if (newLists != null) lists = newLists
        tabNames = (m["tabNames"] as? Map<*, *>)?.entries?.associate { (k, v) -> "$k" to "$v" } ?: tabNames
        hasState = true
        main.post { service?.refresh(listsChanged = changed) }
    }

    /** Befehl aus dem Auto an die Oberfläche. Läuft sie nicht, den Client starten (er verbindet dann selbst). */
    fun command(c: Context, cmd: String, wheel: Boolean = false) {
        val s = PttHub.sink
        if (s != null && hasState) {
            s(mapOf("type" to "car", "cmd" to cmd, "wheel" to wheel))
        } else {
            launchApp(c)
        }
    }

    fun launchApp(c: Context) {
        runCatching {
            c.startActivity(Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
        }
    }

    fun setConnected(on: Boolean, h: String) {
        if (on == connected && h == host) return
        connected = on
        host = h
        PttHub.sink?.invoke(mapOf("type" to "carConn", "connected" to on, "host" to h))
    }

    /** Oberfläche beendet: Android Auto zeigt den Hinweis „N8 Client öffnen“. */
    fun detach() {
        hasState = false
        main.post { service?.refresh(listsChanged = false) }
    }

    fun status(): Map<String, Any?> = mapOf("connected" to connected, "host" to host, "enabled" to enabled)
}
