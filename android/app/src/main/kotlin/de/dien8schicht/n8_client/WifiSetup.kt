package de.dien8schicht.n8_client

// N8 Client 1.43.0 – WLAN einrichten (Provisioning), z. B. für PoC-Funkgeräte wie das ELINK YM-258 ohne Touch:
//  • state()   – WLAN an/aus, verbundenes Netz (SSID, Signal, Frequenz, IP), gespeicherte Netze
//  • scan()    – Netze in Reichweite (stärkster Zugangspunkt je SSID, Band 2,4/5/6 GHz, Sicherheit, gespeichert)
//  • connect() – Netz mit SSID/Kennwort anlegen und verbinden. Bis Android 9 über WifiConfiguration (addNetwork/
//                enableNetwork) – auf dem YM-258 (Android 8.1) der eigentliche Weg. Ab Android 10 dürfen normale Apps
//                das nicht mehr; dort wird ein WLAN-Vorschlag (WifiNetworkSuggestion) hinterlegt.
//  • forget()  – gespeichertes Netz entfernen (bis Android 9 nur Netze, die der Client selbst angelegt hat, außer als
//                System-App mit passenden Rechten)
// Ob die Verbindung zustande kommt, prüft die Dart-Seite durch Abfragen von state() (lib/core/wifi.dart).

import android.annotation.SuppressLint
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.wifi.ScanResult
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper

@Suppress("DEPRECATION")
class WifiSetup(private val ctx: Context) {
    private val wm = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val main = Handler(Looper.getMainLooper())

    private fun unquote(s: String?): String {
        if (s == null || s == WifiManager.UNKNOWN_SSID || s == "<unknown ssid>") return ""
        return if (s.length >= 2 && s.startsWith("\"") && s.endsWith("\"")) s.substring(1, s.length - 1) else s
    }

    private fun quote(s: String) = "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

    private fun ip(i: Int): String =
        if (i == 0) "" else "${i and 0xff}.${(i shr 8) and 0xff}.${(i shr 16) and 0xff}.${(i shr 24) and 0xff}"

    private fun security(caps: String): String = when {
        caps.contains("EAP") -> "eap"
        caps.contains("SAE") -> "sae"
        caps.contains("PSK") -> "wpa"
        caps.contains("WEP") -> "wep"
        else -> "open"
    }

    @SuppressLint("MissingPermission")
    private fun saved(): List<WifiConfiguration> = runCatching { wm.configuredNetworks ?: emptyList() }.getOrDefault(emptyList())

    @SuppressLint("MissingPermission")
    fun state(): Map<String, Any?> {
        val out = mutableMapOf<String, Any?>("sdk" to Build.VERSION.SDK_INT, "enabled" to wm.isWifiEnabled)
        runCatching { out["band5"] = wm.is5GHzBandSupported }
        val info = wm.connectionInfo
        if (info != null && info.networkId != -1) {
            out["ssid"] = unquote(info.ssid)
            out["bssid"] = info.bssid ?: ""
            out["rssi"] = info.rssi
            out["level"] = WifiManager.calculateSignalLevel(info.rssi, 5)
            out["freq"] = info.frequency
            out["linkMbps"] = info.linkSpeed
            out["ip"] = ip(info.ipAddress)
            out["networkId"] = info.networkId
            out["supplicant"] = info.supplicantState?.name ?: ""
        }
        out["saved"] = saved().map { mapOf("ssid" to unquote(it.SSID), "id" to it.networkId) }.filter { (it["ssid"] as String).isNotEmpty() }
        return out
    }

    /** Netze suchen; [done] bekommt die Liste (bei Zeitüberschreitung die zuletzt bekannten Ergebnisse). */
    @SuppressLint("MissingPermission")
    fun scan(done: (Map<String, Any?>) -> Unit) {
        var finished = false
        var rcv: BroadcastReceiver? = null
        fun finish(fresh: Boolean) {
            if (finished) return
            finished = true
            rcv?.let { runCatching { ctx.unregisterReceiver(it) } }
            val savedSsids = saved().map { unquote(it.SSID) }.toSet()
            val list = runCatching { wm.scanResults ?: emptyList<ScanResult>() }.getOrDefault(emptyList())
            val best = list.filter { !it.SSID.isNullOrEmpty() }
                .groupBy { it.SSID }
                .map { (_, v) -> v.maxByOrNull { it.level }!! }
                .sortedByDescending { it.level }
                .map {
                    mapOf(
                        "ssid" to it.SSID,
                        "bssid" to (it.BSSID ?: ""),
                        "rssi" to it.level,
                        "level" to WifiManager.calculateSignalLevel(it.level, 5),
                        "freq" to it.frequency,
                        "security" to security(it.capabilities ?: ""),
                        "saved" to savedSsids.contains(it.SSID),
                    )
                }
            done(mapOf("fresh" to fresh, "nets" to best, "enabled" to wm.isWifiEnabled))
        }
        if (!wm.isWifiEnabled) runCatching { wm.setWifiEnabled(true) }
        rcv = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) = finish(true)
        }
        val f = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
        if (Build.VERSION.SDK_INT >= 33) ctx.registerReceiver(rcv, f, Context.RECEIVER_NOT_EXPORTED) else ctx.registerReceiver(rcv, f)
        val started = runCatching { wm.startScan() }.getOrDefault(false)
        main.postDelayed({ finish(false) }, if (started) 10000 else 1500)
    }

    /**
     * Netz anlegen und verbinden. [security]: open | wep | wpa (WPA/WPA2-PSK) | sae (WPA3, ab Android 10).
     * Antwort: ok, way (config | suggestion), networkId bzw. error.
     */
    @SuppressLint("MissingPermission")
    fun connect(ssid: String, password: String, security: String, hidden: Boolean): Map<String, Any?> {
        if (ssid.isEmpty()) return mapOf("ok" to false, "error" to "SSID fehlt")
        if (!wm.isWifiEnabled) runCatching { wm.setWifiEnabled(true) }
        if (Build.VERSION.SDK_INT >= 29) return suggest(ssid, password, security, hidden)

        val c = WifiConfiguration()
        c.SSID = quote(ssid)
        c.hiddenSSID = hidden
        when (security) {
            "wpa" -> {
                c.allowedKeyManagement.set(WifiConfiguration.KeyMgmt.WPA_PSK)
                c.preSharedKey = if (password.length == 64 && password.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' }) password else quote(password)
            }
            "wep" -> {
                c.allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
                c.allowedAuthAlgorithms.set(WifiConfiguration.AuthAlgorithm.OPEN)
                c.allowedAuthAlgorithms.set(WifiConfiguration.AuthAlgorithm.SHARED)
                val hex = (password.length == 10 || password.length == 26) && password.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' }
                c.wepKeys[0] = if (hex) password else quote(password)
                c.wepTxKeyIndex = 0
            }
            "open" -> c.allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
            else -> return mapOf("ok" to false, "error" to "Sicherheit „$security“ kann dieses Android nicht")
        }
        // Gleichnamiges Netz ersetzen (sonst bleibt ein altes Kennwort gespeichert)
        val old = saved().filter { unquote(it.SSID) == ssid }
        var id = -1
        for (o in old) {
            c.networkId = o.networkId
            id = wm.updateNetwork(c)
            if (id != -1) break
        }
        if (id == -1) {
            old.forEach { runCatching { wm.removeNetwork(it.networkId) } }
            c.networkId = -1
            id = wm.addNetwork(c)
        }
        if (id == -1) return mapOf("ok" to false, "error" to "Android hat das Netz nicht angenommen")
        runCatching { wm.saveConfiguration() }
        val enabled = wm.enableNetwork(id, true)
        runCatching { wm.reconnect() }
        return mapOf("ok" to enabled, "way" to "config", "networkId" to id, "error" to if (enabled) null else "Netz gespeichert, aber nicht aktiviert")
    }

    @android.annotation.TargetApi(29)
    private fun suggest(ssid: String, password: String, security: String, hidden: Boolean): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 29) return mapOf("ok" to false, "error" to "nicht verfügbar")
        val b = android.net.wifi.WifiNetworkSuggestion.Builder().setSsid(ssid).setIsHiddenSsid(hidden)
        when (security) {
            "wpa" -> b.setWpa2Passphrase(password)
            "sae" -> b.setWpa3Passphrase(password)
            "open" -> {}
            else -> return mapOf("ok" to false, "error" to "Sicherheit „$security“ geht ab Android 10 nicht mehr")
        }
        val s = b.build()
        runCatching { wm.removeNetworkSuggestions(listOf(s)) }
        val st = wm.addNetworkSuggestions(listOf(s))
        val ok = st == WifiManager.STATUS_NETWORK_SUGGESTIONS_SUCCESS
        return mapOf(
            "ok" to ok, "way" to "suggestion",
            "error" to if (ok) null else "WLAN-Vorschlag abgelehnt (Status $st)",
        )
    }

    @SuppressLint("MissingPermission")
    fun forget(ssid: String): Boolean {
        var any = false
        for (c in saved().filter { unquote(it.SSID) == ssid }) {
            if (runCatching { wm.removeNetwork(c.networkId) }.getOrDefault(false)) any = true
        }
        if (any) runCatching { wm.saveConfiguration() }
        return any
    }

    /** Gespeichertes Netz wählen (Mini-Ansicht am Gerät, ohne Kennwort-Eingabe). */
    @SuppressLint("MissingPermission")
    fun select(ssid: String): Boolean {
        val c = saved().firstOrNull { unquote(it.SSID) == ssid } ?: return false
        if (!wm.isWifiEnabled) runCatching { wm.setWifiEnabled(true) }
        val ok = wm.enableNetwork(c.networkId, true)
        runCatching { wm.reconnect() }
        return ok
    }

    fun setEnabled(on: Boolean): Boolean = runCatching { wm.setWifiEnabled(on) }.getOrDefault(false)
}
