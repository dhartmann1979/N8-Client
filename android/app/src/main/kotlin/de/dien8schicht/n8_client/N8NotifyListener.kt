package de.dien8schicht.n8_client

// 1.71.0: Benachrichtigungen zählen, damit die Status-LED gelb blinkt (KeyLight). Liest nur, ob es ungelesene,
// wegwischbare Benachrichtigungen anderer Apps gibt – keine Inhalte. Laufende Anzeigen (Vordergrunddienste, auch die
// FRN-Verbindung des Clients) zählen nicht. Einschalten: Einstellungen › Benachrichtigungszugriff, oder per USB über
// „Programmieren › Gerät & Wartung“ (cmd notification allow_listener).

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class N8NotifyListener : NotificationListenerService() {
    companion object {
        @Volatile var connected = false
    }

    override fun onListenerConnected() {
        connected = true
        KeyLight.start(this)
        recount()
    }

    override fun onListenerDisconnected() {
        connected = false
        KeyLight.notifyCount = 0
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) = recount()
    override fun onNotificationRemoved(sbn: StatusBarNotification?) = recount()

    private fun recount() {
        val list = runCatching { activeNotifications }.getOrNull() ?: return
        KeyLight.notifyCount = list.count { counts(it) }
    }

    private fun counts(s: StatusBarNotification): Boolean {
        if (s.isOngoing || !s.isClearable) return false
        val n = s.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        // eigene Hinweise des Clients nur, wenn sie Nachrichten sind (Chat) – nicht Status/Updates
        if (s.packageName == packageName) return n.category == Notification.CATEGORY_MESSAGE
        return true
    }
}
