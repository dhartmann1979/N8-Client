package de.dien8schicht.n8_client

// 1.71.0: Tastenbeleuchtung und Benachrichtigungs-Blinken für PoC-Funkgeräte (Vorbild ELINK YM-258).
//
// Am YM-258 hängt die Tastenbeleuchtung (/sys/class/leds/button-backlight) an einem einfachen GPIO: nur an oder aus.
// Glimmen und Ausfaden entstehen deshalb in Software – ein eigener Thread taktet den Ausgang schnell (Software-PWM,
// 100 Hz). Wer das nicht mag, stellt „Pulsieren“ ein (langsames Blinken, kein schnelles Takten).
//
//   Laden (nicht voll)  → glimmen (bzw. pulsieren)
//   Laden, voll         → durchgehend an
//   Taste gedrückt      → an, nach der Nachleuchtzeit ausfaden; Display dunkel/aus → sofort ausfaden
//   Benachrichtigung    → Rot + Grün zusammen (= gelb) blinken, solange nicht gesendet/empfangen wird
//
// Die Dateien müssen für die App beschreibbar sein (Programmieren › Gerät & Wartung › „Tastenlicht freigeben“,
// chmod 0666 über /system/etc/init/n8-keylight.rc). Sind sie es nicht, tut der Dienst nichts.
// Die ELINK-Firmware schaltet das Licht bei Tastendruck selbst ~4 s an (qmmi, Licht-HAL). Solange dieser Dienst einen
// Zustand hält (Laden, Nachleuchten, Faden), setzt er seinen Wert wieder durch; in Ruhe lässt er die Firmware in Ruhe.

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.SystemClock
import java.io.File
import java.io.RandomAccessFile
import kotlin.math.pow

object KeyLight {
    const val BUTTON = "/sys/class/leds/button-backlight/brightness"
    private const val RED = "/sys/class/leds/red/brightness"
    private const val GREEN = "/sys/class/leds/green/brightness"
    private const val PREFS = "n8_keylight"

    // Einstellungen (aus Dart, in Prefs gemerkt, damit die Bedienungshilfe allein auch reicht)
    @Volatile var enabled = true
    @Volatile var style = "glow"      // glow | pulse
    @Volatile var afterMs = 5000L     // Nachleuchten nach dem letzten Tastendruck
    @Volatile var fadeMs = 1200L
    @Volatile var glowLevel = 0.18    // Helligkeit beim Glimmen (0…1)
    @Volatile var notifyOn = true

    // Zustand
    @Volatile var charging = false; private set
    @Volatile var full = false; private set
    @Volatile var level = -1; private set
    @Volatile private var keyAt = 0L          // letzter Tastendruck (elapsedRealtime)
    @Volatile private var fadeFrom = -1L      // Display dunkel/aus: ab hier ausfaden
    @Volatile var notifyCount = 0
    @Volatile var ownHints = 0                 // 1.75.0: eigene Hinweise des Clients (Chat ungelesen, Update)
    @Volatile var radioBusy = false            // Senden/Empfang: Status-LED gehört dann der PTT-Anzeige
    @Volatile var radio = "idle"               // 1.75.0: tx | rx | idle | offline – für den Firmware-Dienst
    @Volatile private var testKind = ""        // 1.75.0: LED-Test aus dem Display-Menü: tx | rx | notify | key
    @Volatile private var testUntil = 0L       // Wanduhr (ms)
    @Volatile private var keyWall = 0L         // letzter Tastendruck (Wanduhr, für den Firmware-Dienst)
    private var stateLast = ""
    private var stateAt = 0L

    private var thread: Thread? = null
    private var ctx: Context? = null
    private var battery: BroadcastReceiver? = null
    private var screen: BroadcastReceiver? = null
    private val files = HashMap<String, RandomAccessFile?>()
    private val last = HashMap<String, Int>()
    private var notifyWasOn = false

    fun writable(path: String) = File(path).let { it.exists() && it.canWrite() }
    fun available() = writable(BUTTON)

    @Synchronized
    fun start(c: Context) {
        val app = c.applicationContext
        if (ctx == null) {
            ctx = app
            load(app)
            val b = object : BroadcastReceiver() {
                override fun onReceive(x: Context?, i: Intent?) { if (i != null) onBattery(i) }
            }
            app.registerReceiver(b, IntentFilter(Intent.ACTION_BATTERY_CHANGED))?.let { onBattery(it) }
            battery = b
            val s = object : BroadcastReceiver() {
                override fun onReceive(x: Context?, i: Intent?) {
                    when (i?.action) {
                        Intent.ACTION_SCREEN_OFF -> screenDim(true)
                        Intent.ACTION_USER_PRESENT, Intent.ACTION_SCREEN_ON -> Unit
                    }
                }
            }
            app.registerReceiver(s, IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON)
            })
            screen = s
        }
        if (thread?.isAlive != true) {
            thread = Thread(::loop, "n8-keylight").apply { isDaemon = true; priority = Thread.MAX_PRIORITY - 1; start() }
        }
    }

    private fun onBattery(i: Intent) {
        val plugged = i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
        val lv = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val sc = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
        val pct = if (lv < 0) -1 else lv * 100 / sc
        level = pct
        charging = plugged
        // Der YM-258-Kernel meldet „voll“ schon bei 49 % – deshalb zählt nur der Ladestand
        full = plugged && pct >= 100
    }

    /** Taste gedrückt (Activity oder Bedienungshilfe). */
    fun key() {
        keyWall = System.currentTimeMillis()
        keyAt = SystemClock.elapsedRealtime()
        fadeFrom = -1L
    }

    /** Display wird dunkel (Schoner) oder geht aus: Tastenlicht jetzt ausfaden. */
    fun screenDim(dim: Boolean) {
        if (dim && keyLit()) fadeFrom = SystemClock.elapsedRealtime()
    }

    private fun keyLit() = keyAt > 0 && SystemClock.elapsedRealtime() - keyAt < afterMs + fadeMs

    fun configure(c: Context, m: Map<String, Any?>) {
        (m["enabled"] as? Boolean)?.let { enabled = it }
        (m["style"] as? String)?.let { style = if (it == "pulse") "pulse" else "glow" }
        (m["afterMs"] as? Number)?.let { afterMs = it.toLong().coerceIn(1000, 60000) }
        (m["glow"] as? Number)?.let { glowLevel = it.toDouble().coerceIn(.02, 1.0) }
        (m["notify"] as? Boolean)?.let { notifyOn = it }
        (m["busy"] as? Boolean)?.let { radioBusy = it }
        (m["hints"] as? Number)?.let { ownHints = it.toInt() }
        (m["radio"] as? String)?.let { radio = it; radioBusy = it == "tx" || it == "rx" }
        (m["test"] as? String)?.let { k ->
            testKind = k
            testUntil = System.currentTimeMillis() + ((m["testMs"] as? Number)?.toLong() ?: 3000L)
            if (k == "key") key()
        }
        c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean("enabled", enabled).putString("style", style).putLong("afterMs", afterMs)
            .putFloat("glow", glowLevel.toFloat()).putBoolean("notify", notifyOn).apply()
        start(c)
    }

    private fun load(c: Context) {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        enabled = p.getBoolean("enabled", true)
        style = p.getString("style", "glow") ?: "glow"
        afterMs = p.getLong("afterMs", 5000L)
        glowLevel = p.getFloat("glow", .18f).toDouble()
        notifyOn = p.getBoolean("notify", true)
    }

    private fun hinting() = notifyOn && (notifyCount > 0 || ownHints > 0)

    fun state(): Map<String, Any?> = mapOf(
        "lowRam" to ((ctx?.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager)?.isLowRamDevice == true),
        "available" to available(),
        "notifyLeds" to (writable(RED) && writable(GREEN)),
        "charging" to charging, "full" to full, "level" to level,
        "notifyCount" to notifyCount, "listener" to N8NotifyListener.connected,
        "enabled" to enabled, "style" to style,
        "fwService" to File(FW_RC).exists(), // 1.75.0: n8-chargeled (N8-Firmware) steuert die LEDs
    )

    // ------------------------------------------------------------ 1.75.0: Zustand für den Firmware-Dienst
    //
    // Auf der N8-Firmware (YM-258) gehören Rot, Grün und die Tastenbeleuchtung dem Root-Dienst n8-chargeled – Apps
    // und die ELINK-Firmware dürfen sie nicht schreiben. Der Client meldet ihm deshalb seinen Zustand über eine Datei
    // in seinem Datenordner (root liest sie): eine Zeile „schlüssel=wert …“. Ändert sich nichts, wird sie alle 5 s
    // neu geschrieben (t = Herzschlag); ist sie älter als 15 s, nimmt der Dienst „idle“ an.
    //   radio=tx|rx|idle|offline  notify=0|1  key=<ms>  test=<tx|rx|notify|key|>  until=<ms>
    //   keylight=0|1  style=glow|pulse  after=<ms>  glow=<0..1>  t=<ms>
    const val FW_RC = "/system/etc/init/n8-chargeled.rc"
    const val STATE_FILE = "n8-led"

    fun stateLine(now: Long): String {
        val test = if (testKind.isNotEmpty() && now < testUntil) testKind else ""
        return "radio=$radio notify=${if (hinting()) 1 else 0} key=$keyWall test=$test until=${if (test.isEmpty()) 0 else testUntil} " +
            "keylight=${if (enabled) 1 else 0} style=$style after=$afterMs glow=${"%.2f".format(java.util.Locale.ROOT, glowLevel)}"
    }

    private fun writeState() {
        val c = ctx ?: return
        val now = System.currentTimeMillis()
        val line = stateLine(now)
        if (line == stateLast && now - stateAt < 5000) return
        stateLast = line
        stateAt = now
        runCatching {
            val dir = c.filesDir
            val tmp = File(dir, "$STATE_FILE.tmp")
            tmp.writeText("$line t=$now\n")
            tmp.renameTo(File(dir, STATE_FILE))
        }
    }

    /** Ziel-Helligkeit der Tastenbeleuchtung (0…1) zum Zeitpunkt [now]. */
    private fun target(now: Long): Double {
        if (!enabled) return 0.0
        val base = when {
            full -> 1.0
            charging -> if (style == "pulse") (if ((now / 1000) % 3 == 0L) 1.0 else 0.0) else glowLevel
            else -> 0.0
        }
        if (keyAt == 0L) return base
        val since = now - keyAt
        val fadeStart = if (fadeFrom > 0) fadeFrom else keyAt + afterMs
        val keyLevel = when {
            now < fadeStart -> 1.0
            now < fadeStart + fadeMs -> 1.0 - (now - fadeStart).toDouble() / fadeMs
            else -> 0.0
        }
        if (since > afterMs + fadeMs * 2 && keyLevel == 0.0) keyAt = 0L
        return maxOf(base, keyLevel)
    }

    private fun loop() {
        val period = 10L // ms → 100 Hz
        var idleSince = 0L
        while (true) {
            val now = SystemClock.elapsedRealtime()
            try {
                writeState()
                val raw = target(now)
                // „Pulsieren“: nie schnell takten – Faden wird zu hartem Aus nach halber Zeit
                val t = if (style == "pulse") (if (raw >= .5) 1.0 else 0.0) else raw
                if (available()) {
                    // wahrgenommene Helligkeit: Gamma 2,2
                    val duty = t.pow(2.2)
                    when {
                        t <= 0.0 -> {
                            // in Ruhe nur einmal ausschalten, danach die Firmware (Tastendruck außerhalb des Clients) lassen
                            if (idleSince == 0L) { put(BUTTON, 0, force = true); idleSince = now }
                        }
                        t >= 1.0 -> { idleSince = 0L; put(BUTTON, 255, force = (now % 250) < period) }
                        else -> {
                            idleSince = 0L
                            val on = (period * duty).toLong().coerceIn(1, period - 1)
                            put(BUTTON, 255, force = true)
                            sleepNs(on)
                            put(BUTTON, 0, force = true)
                            sleepNs(period - on)
                            notifyStep(SystemClock.elapsedRealtime())
                            continue
                        }
                    }
                }
                notifyStep(now)
            } catch (_: Throwable) {}
            Thread.sleep(if (keyAt > 0 || charging) period else 50L)
        }
    }

    /** Benachrichtigungen: Rot + Grün zusammen blinken (0,4 s an, 1,6 s aus). */
    private fun notifyStep(now: Long) {
        val wall = System.currentTimeMillis()
        val test = if (testKind.isNotEmpty() && wall < testUntil) testKind else ""
        if ((test == "tx" || test == "rx") && writable(RED) && writable(GREEN)) {
            // 1.75.0: LED-Test (nur wenn der Client die LEDs selbst schreiben darf)
            put(RED, if (test == "tx") 255 else 0); put(GREEN, if (test == "rx") 255 else 0)
            notifyWasOn = true
            return
        }
        val want = (test == "notify" || hinting() && !radioBusy) && writable(RED) && writable(GREEN)
        if (want) {
            val on = now % 2000 < 400
            val v = if (on) 255 else 0
            put(RED, v); put(GREEN, v)
            notifyWasOn = true
        } else if (notifyWasOn) {
            notifyWasOn = false
            // aufräumen: in Ruhe zeigt die ELINK-Firmware beim Laden Rot – das stellen wir wieder her
            if (!radioBusy) { put(RED, if (charging && !full) 255 else 0, force = true); put(GREEN, if (full) 255 else 0, force = true) }
        }
    }

    private fun sleepNs(ms: Long) {
        if (ms > 0) Thread.sleep(ms)
    }

    private fun put(path: String, v: Int, force: Boolean = false) {
        if (!force && last[path] == v) return
        val f = files.getOrPut(path) { runCatching { RandomAccessFile(path, "rw") }.getOrNull() } ?: run {
            files.remove(path); return
        }
        try {
            f.seek(0)
            f.write("$v\n".toByteArray())
            last[path] = v
        } catch (_: Throwable) {
            runCatching { f.close() }
            files.remove(path)
        }
    }
}
