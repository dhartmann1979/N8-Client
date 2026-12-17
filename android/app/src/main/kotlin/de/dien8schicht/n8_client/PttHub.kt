package de.dien8schicht.n8_client

// 1.46.0: Zentrale für die PTT-Taste von PoC-Funkgeräten – auch wenn der Client im Hintergrund ist oder gar nicht läuft.
//
// Früher war Zello auf vielen PoC-Geräten die „PTT-App“: Die Firmware schickt beim Drücken der Seitentaste eine
// Nachricht (z. B. com.zello.ptt.down) oder einen Tastencode, und Zello kam nach vorne und sendete. Jetzt übernimmt
// das der N8 Client auf drei Wegen:
//   1. Nachrichten (Broadcasts) der Firmware – im laufenden Client dynamisch, sonst über PttReceiver im Manifest
//      (Android 7 immer; ab Android 8 nur, wenn die Firmware die Nachricht gezielt oder „für Hintergrund-Apps“ schickt).
//   2. Tastencodes systemweit über die Bedienungshilfe PttAccessibilityService (auch wenn eine andere App vorne ist).
//   3. Tastencodes im Vordergrund über MainActivity.dispatchKeyEvent (wie bisher).
// Läuft die Oberfläche (Flutter) gerade nicht, merkt sich der Hub den Druck, startet den Client und meldet ihn
// beim Start („takePendingPtt“). Ist die Taste dann noch gedrückt, sendet der Client, sobald er verbunden ist.

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.SystemClock

object PttHub {
    const val PREFS = "n8_ptt"
    const val EXTRA_PTT = "n8_ptt_down"

    val defaultDown = listOf(
        "android.intent.action.PTT.down", "android.intent.action.PTT_DOWN", "android.intent.action.PTT_KEY_DOWN",
        "android.intent.action.ptt.down", "android.intent.action.pttkey.down", "android.intent.action.PTT_BUTTON_DOWN",
        "com.sonim.intent.action.PTT_KEY_DOWN", "com.runbo.ptt.key.down", "com.zello.ptt.down",
        "com.android.action.ptt.down", "android.intent.action.side_key.keydown.PTT", "com.ptt.key.down",
        "android.intent.action.DOWN_PTT_KEY", "com.hytera.ptt.down", "com.caltta.ptt.down",
        "com.elink.ptt.down", "android.intent.action.PTT_PRESS", "com.android.intent.action.PTT_DOWN",
        // 1.80.0: weitere Namen, auf die PoC-Tastentester (u. a. für Hytera P50 Pro) lauschen
        "android.intent.action.ACTION_PTT_BUTTON_DOWN", "com.hytera.action.PTT_DOWN", "com.hytera.intent.action.PTT_DOWN"
    )
    val defaultUp = listOf(
        "android.intent.action.PTT.up", "android.intent.action.PTT_UP", "android.intent.action.PTT_KEY_UP",
        "android.intent.action.ptt.up", "android.intent.action.pttkey.up", "android.intent.action.PTT_BUTTON_UP",
        "com.sonim.intent.action.PTT_KEY_UP", "com.runbo.ptt.key.up", "com.zello.ptt.up",
        "com.android.action.ptt.up", "android.intent.action.side_key.keyup.PTT", "com.ptt.key.up",
        "android.intent.action.UP_PTT_KEY", "com.hytera.ptt.up", "com.caltta.ptt.up",
        "com.elink.ptt.up", "android.intent.action.PTT_RELEASE", "com.android.intent.action.PTT_UP",
        "android.intent.action.ACTION_PTT_BUTTON_UP", "com.hytera.action.PTT_UP", "com.hytera.intent.action.PTT_UP"
    )
    /** Nachrichten ohne Richtung im Namen: Richtung und Taste stecken in den Extras (KeyEvent bzw. keycode/action). */
    val neutralActions = listOf(
        "com.meigsmart.meigkeyaccessibility.onkeyevent", "android.intent.action.PTT", "com.hytera.ptt",
        "android.intent.action.PTT_BUTTON", "com.kodiak.intent.action.PTT_BUTTON" // 1.80.0
    )

    @Volatile var downActions = defaultDown
    @Volatile var upActions = defaultUp
    /** PTT-Tastencodes (PoC-Profil + in der CPS auf „PTT“ gelegte Tasten). */
    @Volatile var pocKeys: Set<Int> = emptySet()
    @Volatile var pttKeys: Set<Int> = emptySet()
    @Volatile var pocLearn = false
    /** 1.77.0: CPS „Tasten lernen“ – auch die Bedienungshilfe meldet dann jede Taste. */
    @Volatile var cpsLearn = false

    // ------------------------------------------------------------ Tasten ohne Keycode (1.77.0, Motorola LEX L11)
    // Manche Geräte melden Seitentasten als GPIO-Taste ohne Android-Keycode (KEYCODE_UNKNOWN = 0); unterscheiden
    // lassen sie sich nur am Scancode. Solche Tasten führt der Client als SCAN_BASE + Scancode (Anzeige „s744“).
    // Eine eingetragene Zahl ohne „s“ passt bei Tasten ohne Keycode auch auf den Scancode (Daniel trug 744 ein).
    const val SCAN_BASE = 100000

    /** Kennung einer Taste zum Anlernen/Belegen: Keycode, sonst SCAN_BASE + Scancode, sonst -1. */
    fun keyId(e: android.view.KeyEvent): Int = when {
        e.keyCode > 0 -> e.keyCode
        e.scanCode > 0 -> SCAN_BASE + e.scanCode
        else -> -1
    }

    /** Welche Kennung aus [set] passt auf die Taste? null = keine. */
    fun match(set: Collection<Int>, e: android.view.KeyEvent): Int? {
        if (set.isEmpty()) return null
        if (e.keyCode > 0 && e.keyCode in set) return e.keyCode
        if (e.scanCode > 0) {
            if (SCAN_BASE + e.scanCode in set) return SCAN_BASE + e.scanCode
            if (e.keyCode <= 0 && e.scanCode in set) return e.scanCode
        }
        return null
    }

    /** Anzeige einer Kennung: Keycode als Zahl, Scancode-Tasten als „s744“. */
    fun label(id: Int): String = if (id >= SCAN_BASE) "s${id - SCAN_BASE}" else "$id"

    /** Lesbare Beschreibung für „Zuletzt empfangen“ (Keycode und Scancode). */
    fun describe(e: android.view.KeyEvent): String =
        "Taste ${if (e.keyCode > 0) "${e.keyCode}" else "s${e.scanCode}"} (Keycode ${e.keyCode}, Scancode ${e.scanCode})"

    /** Laufende Oberfläche: Ereignisse an Flutter. null = Client-Oberfläche läuft nicht. */
    @Volatile var sink: ((Map<String, Any?>) -> Unit)? = null
    @Volatile var resumed = false
    @Volatile var serviceOn = false

    @Volatile private var pendingDown = false
    @Volatile private var pendingAction = ""
    @Volatile private var pendingAt = 0L
    private var lastKey = ""
    private var lastAt = 0L
    private var appReceiver: BroadcastReceiver? = null

    // ------------------------------------------------------------ Einstellungen (überleben Neustarts)
    private fun prefs(c: Context) = c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Volatile var loaded = false

    fun load(c: Context) {
        loaded = true
        val p = prefs(c)
        pocKeys = p.getStringSet("pocKeys", emptySet())!!.mapNotNull { it.toIntOrNull() }.toSet()
        pttKeys = p.getStringSet("pttKeys", emptySet())!!.mapNotNull { it.toIntOrNull() }.toSet()
        val d = p.getStringSet("down", emptySet())!!
        val u = p.getStringSet("up", emptySet())!!
        downActions = (defaultDown + d).distinct()
        upActions = (defaultUp + u).distinct()
        MediaPtt.refresh(c) // 1.81.0: als PTT eingetragene Medientaste (Bluetooth-Headset) → Mediensitzung
    }

    fun saveKeys(c: Context, poc: Set<Int>, ptt: Set<Int>) {
        pocKeys = poc
        pttKeys = ptt
        prefs(c).edit().putStringSet("pocKeys", poc.map { "$it" }.toSet()).putStringSet("pttKeys", ptt.map { "$it" }.toSet()).apply()
        MediaPtt.refresh(c)
    }

    fun saveActions(c: Context, down: List<String>, up: List<String>) {
        downActions = (defaultDown + down).distinct()
        upActions = (defaultUp + up).distinct()
        prefs(c).edit().putStringSet("down", down.toSet()).putStringSet("up", up.toSet()).apply()
        appReceiver?.let { runCatching { c.applicationContext.unregisterReceiver(it) } }
        appReceiver = null
        if (serviceOn) ensureAppReceiver(c)
    }

    /** Verhalten: front = Client bei PTT nach vorne holen, wake = geschlossenen Client bei PTT starten, boot = Autostart. */
    fun saveBehaviour(c: Context, front: Boolean, wake: Boolean, boot: Boolean) {
        prefs(c).edit().putBoolean("front", front).putBoolean("wake", wake).putBoolean("boot", boot).apply()
    }

    fun front(c: Context) = prefs(c).getBoolean("front", true)
    fun wake(c: Context) = prefs(c).getBoolean("wake", true)
    fun boot(c: Context) = prefs(c).getBoolean("boot", false)

    /** Alle Tasten, die (auch im Hintergrund) PTT auslösen. */
    fun allKeys(): Set<Int> = pocKeys + pttKeys

    // ------------------------------------------------------------ Nachrichten der Firmware
    fun filter(): IntentFilter {
        val f = IntentFilter()
        (downActions + upActions + neutralActions).distinct().forEach { f.addAction(it) }
        return f
    }

    /**
     * Empfänger, der so lange lebt wie der Prozess (vom Bedienungshilfe-Dienst gehalten) – fängt Nachrichten auch,
     * wenn die Oberfläche beendet wurde. Doppelte Zustellung (Activity + Prozess + Manifest) filtert [deliver].
     */
    fun ensureAppReceiver(c: Context) {
        if (appReceiver != null) return
        val app = c.applicationContext
        val r = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context?, i: Intent?) {
                if (i != null) onBroadcast(app, i)
            }
        }
        if (Build.VERSION.SDK_INT >= 33) app.registerReceiver(r, filter(), Context.RECEIVER_EXPORTED) else app.registerReceiver(r, filter())
        appReceiver = r
    }

    fun dropAppReceiver(c: Context) {
        appReceiver?.let { runCatching { c.applicationContext.unregisterReceiver(it) } }
        appReceiver = null
    }

    @Suppress("DEPRECATION")
    private fun keyEventOf(i: Intent): android.view.KeyEvent? =
        if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_KEY_EVENT, android.view.KeyEvent::class.java)
        else i.getParcelableExtra(Intent.EXTRA_KEY_EVENT)

    /** Eine PTT-Nachricht der Firmware auswerten (Richtung aus dem Namen oder aus den Extras). */
    fun onBroadcast(c: Context, i: Intent) {
        val a = i.action ?: return
        if (a in downActions || a in upActions) {
            deliver(c, downActions.contains(a), a)
            return
        }
        val x = i.extras
        val ke = keyEventOf(i)
        val code = ke?.keyCode ?: listOf("keycode", "keyCode", "KEYCODE", "key_code", "code").firstNotNullOfOrNull { k ->
            @Suppress("DEPRECATION") x?.get(k)?.toString()?.toIntOrNull()
        } ?: -1
        val dirRaw = ke?.action?.toString() ?: listOf("action", "keyaction", "key_action", "event", "state", "down").firstNotNullOfOrNull { k ->
            @Suppress("DEPRECATION") x?.get(k)?.toString()
        }
        val down = when (dirRaw?.lowercase()) {
            "0", "down", "true", "pressed", "keydown" -> true
            "1", "up", "false", "released", "keyup" -> false
            else -> null
        }
        @Suppress("DEPRECATION")
        val keys = x?.keySet()?.joinToString(",") { "$it=${x.get(it)}" } ?: ""
        if (pocLearn && code > 0) sink?.invoke(mapOf("type" to "pockey", "code" to code, "action" to a))
        if (down != null && (code < 0 || code in allKeys())) {
            deliver(c, down, "$a${if (code > 0) " ($code)" else ""}")
        } else if (!dedupe("raw $a $keys")) {
            sink?.invoke(mapOf("type" to "pocraw", "action" to "$a [$keys]"))
        }
    }

    /** Dieselbe Nachricht kommt evtl. über mehrere Empfänger – innerhalb von 250 ms nur einmal auswerten. */
    @Synchronized private fun dedupe(key: String): Boolean {
        val now = SystemClock.uptimeMillis()
        val dup = key == lastKey && now - lastAt < 250
        lastKey = key
        lastAt = now
        return dup
    }

    // ------------------------------------------------------------ PTT ausliefern
    /** PTT gedrückt/losgelassen – an die laufende Oberfläche, sonst merken und den Client starten. */
    fun deliver(c: Context, down: Boolean, action: String, viaService: Boolean = false) {
        if (dedupe("${if (down) "D" else "U"} ${action.substringBefore(" (")}")) return
        val s = sink
        if (s != null) {
            s(mapOf("type" to "ptt", "down" to down, "action" to action, "bg" to !resumed))
            if (down && !resumed && front(c)) bringToFront(c, false, action)
            return
        }
        if (down) {
            pendingDown = true
            pendingAction = action
            pendingAt = SystemClock.uptimeMillis()
            if (wake(c) || viaService) bringToFront(c, true, action)
        } else {
            pendingDown = false
        }
    }

    /** Beim Start der Oberfläche: Taste noch gedrückt? (höchstens 30 s alt) */
    fun takePending(): Map<String, Any?> {
        val held = pendingDown && SystemClock.uptimeMillis() - pendingAt < 30_000
        val m = mapOf("down" to held, "action" to pendingAction)
        pendingDown = false
        return m
    }

    /** Client nach vorne holen bzw. starten. Ab Android 10 nur erlaubt, wenn die Bedienungshilfe an ist oder
     *  „Über anderen Apps einblenden“ erlaubt wurde (beides stellt „Programmieren › Gerät einrichten“ per USB ein). */
    fun bringToFront(c: Context, cold: Boolean, action: String) {
        val i = Intent(c.applicationContext, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (cold) i.putExtra(EXTRA_PTT, true).putExtra("n8_ptt_action", action)
        runCatching { c.applicationContext.startActivity(i) }
    }

    /** Darf die App von selbst nach vorne kommen? (für die Anzeige in den Einstellungen) */
    fun canStartFromBackground(c: Context): Boolean =
        Build.VERSION.SDK_INT < 29 || serviceOn || android.provider.Settings.canDrawOverlays(c)
}

/** Nachrichten der Firmware, wenn der Client nicht läuft (im Manifest eingetragen). */
class PttReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (!PttHub.loaded) PttHub.load(c)
        PttHub.onBroadcast(c, i)
    }
}

/** Autostart nach dem Einschalten und nach einem Update (wenn eingestellt). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val a = i.action ?: return
        if (a != Intent.ACTION_BOOT_COMPLETED && a != Intent.ACTION_MY_PACKAGE_REPLACED &&
            a != "android.intent.action.QUICKBOOT_POWERON" && a != "com.htc.intent.action.QUICKBOOT_POWERON") return
        if (!PttHub.boot(c)) return
        runCatching {
            c.startActivity(Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra("n8_boot", true))
        }
    }
}
