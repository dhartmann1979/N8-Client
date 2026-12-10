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
        if (code !in PttHub.allKeys()) return false
        // Client vorne: die Activity wertet selbst aus (kurz/lang, Lernen …) – außer eine Taste, die wir schon halten
        if (PttHub.resumed && code !in held) return false
        when (event.action) {
            KeyEvent.ACTION_DOWN -> if (event.repeatCount == 0 && held.add(code)) {
                PttHub.deliver(this, true, "Taste $code (Bedienungshilfe)", viaService = true)
            }
            KeyEvent.ACTION_UP -> if (held.remove(code)) {
                PttHub.deliver(this, false, "Taste $code (Bedienungshilfe)", viaService = true)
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
        for (c in held.toList()) PttHub.deliver(this, false, "Taste $c (Bedienungshilfe)", viaService = true)
        held.clear()
    }
}
