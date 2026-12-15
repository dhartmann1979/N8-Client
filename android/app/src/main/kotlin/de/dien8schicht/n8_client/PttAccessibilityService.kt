package de.dien8schicht.n8_client

// 1.46.0: Bedienungshilfe „N8 Client – PTT-Taste“. Android gibt Tastendrücke nur an die App im Vordergrund.
// Damit die Seitentaste eines PoC-Funkgeräts auch dann sendet, wenn eine andere App vorne ist (oder der Client
// geschlossen wurde), fängt dieser Dienst die PTT-Tastencodes systemweit ab und reicht sie an PttHub weiter.
// Außerdem hält der Dienst den Prozess am Leben und ist von den Einschränkungen für Starts aus dem Hintergrund
// ausgenommen – der Client kann also bei PTT nach vorne kommen. Er liest keine Bildschirminhalte.
// Einschalten: Einstellungen › Bedienungshilfen, oder per USB über „Programmieren › Gerät einrichten“.

import android.accessibilityservice.AccessibilityService
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

class PttAccessibilityService : AccessibilityService() {
    private val held = mutableSetOf<Int>()

    override fun onServiceConnected() {
        super.onServiceConnected()
        PttHub.load(this)
        PttHub.serviceOn = true
        PttHub.ensureAppReceiver(this)
        KeyLight.start(this)
        PttHub.sink?.invoke(mapOf("type" to "pttService", "on" to true))
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        val code = event.keyCode
        if (event.action == KeyEvent.ACTION_DOWN) KeyLight.key() // 1.71.0: Tastenbeleuchtung auch außerhalb des Clients
        // 1.77.0: Anlernen auch hier – manche Firmware (Motorola LEX L11) gibt die PTT-Taste nie an die App im
        // Vordergrund weiter, die Bedienungshilfe sieht sie aber vorher.
        val sink = PttHub.sink
        if (sink != null && (PttHub.pocLearn || PttHub.cpsLearn) &&
            code != KeyEvent.KEYCODE_HOME && code != KeyEvent.KEYCODE_POWER && code != KeyEvent.KEYCODE_BACK) {
            val id = PttHub.keyId(event)
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 && id > 0) {
                if (PttHub.pocLearn) sink(mapOf("type" to "pockey", "code" to id, "action" to PttHub.describe(event)))
                else sink(mapOf("type" to "rawkey", "code" to id, "source" to "key"))
            }
            return true
        }
        val id = held.firstOrNull { PttHub.match(listOf(it), event) != null } ?: PttHub.match(PttHub.allKeys(), event) ?: return false
        // 1.77.0: PTT-Tasten wertet immer die Bedienungshilfe aus, auch wenn der Client vorne ist. Bis 1.76 gab sie
        // sie dann an die Activity weiter – auf dem Motorola LEX L11 fängt die Firmware die Taste aber vorher ab
        // (Talkgroup-Wippe/Motorola-PTT-App): PTT ging nur, solange der Client im Hintergrund war.
        when (event.action) {
            KeyEvent.ACTION_DOWN -> if (event.repeatCount == 0 && held.add(id)) {
                PttHub.deliver(this, true, "Taste ${PttHub.label(id)} (Bedienungshilfe)", viaService = true)
            }
            KeyEvent.ACTION_UP -> if (held.remove(id)) {
                PttHub.deliver(this, false, "Taste ${PttHub.label(id)} (Bedienungshilfe)", viaService = true)
            }
        }
        return true
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {
        releaseAll()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        releaseAll()
        PttHub.serviceOn = false
        PttHub.dropAppReceiver(this)
        PttHub.sink?.invoke(mapOf("type" to "pttService", "on" to false))
        return super.onUnbind(intent)
    }

    private fun releaseAll() {
        for (c in held.toList()) PttHub.deliver(this, false, "Taste ${PttHub.label(c)} (Bedienungshilfe)", viaService = true)
        held.clear()
    }
}
