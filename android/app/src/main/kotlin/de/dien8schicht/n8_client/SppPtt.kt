package de.dien8schicht.n8_client

// Klassische Bluetooth-Lautsprechermikrofone mit PTT über das Serial Port Profile (SPP, RFCOMM):
// Viele Zello-kompatible Handmikrofone (Inrico B01, Anysecu, Savox, AINA, BlueParrott …) melden die PTT-Taste als Text
// über eine serielle Bluetooth-Verbindung, z. B. „+PTT=P“ / „+PTT=R“, „+PTTS=P“ / „+PTTS=R“ oder „#p“ / „#r“.
// Ton und Mikrofon laufen davon unabhängig über das Freisprechprofil (HFP/SCO).

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothSocket
import java.io.InputStream
import java.util.UUID

class SppPtt(private val emit: (Map<String, Any?>) -> Unit) {
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    @Volatile private var address = ""
    @Volatile private var running = false
    @Volatile private var socket: BluetoothSocket? = null
    private var thread: Thread? = null

    fun start(addr: String) {
        stop()
        if (addr.isEmpty()) return
        address = addr
        running = true
        thread = Thread({ loop() }, "n8-spp").apply { isDaemon = true; start() }
    }

    fun stop() {
        running = false
        runCatching { socket?.close() }
        socket = null
        thread?.interrupt()
        thread = null
    }

    private fun status(s: String) = emit(mapOf("type" to "spp", "status" to s))

    @SuppressLint("MissingPermission")
    private fun loop() {
        var wait = 2000L
        while (running) {
            try {
                val ad = BluetoothAdapter.getDefaultAdapter() ?: throw Exception("kein Bluetooth")
                val dev = ad.getRemoteDevice(address)
                status("verbinde mit ${dev.name ?: address} …")
                runCatching { ad.cancelDiscovery() }
                val s = try {
                    dev.createRfcommSocketToServiceRecord(sppUuid).also { it.connect() }
                } catch (e: Exception) {
                    // manche Mikrofone melden den SPP-Dienst nicht sauber: direkt Kanal 1 versuchen
                    @Suppress("UNCHECKED_CAST")
                    (dev.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType).invoke(dev, 1) as BluetoothSocket)
                        .also { it.connect() }
                }
                socket = s
                wait = 2000L
                status("verbunden")
                read(s.inputStream)
            } catch (e: Exception) {
                if (!running) break
                status("getrennt – neuer Versuch (${e.message ?: e.javaClass.simpleName})")
            } finally {
                runCatching { socket?.close() }
                socket = null
            }
            if (!running) break
            try { Thread.sleep(wait) } catch (_: InterruptedException) { break }
            wait = (wait * 2).coerceAtMost(15000L)
        }
        status("aus")
    }

    private fun read(inp: InputStream) {
        val buf = ByteArray(256)
        val line = StringBuilder()
        while (running) {
            val n = inp.read(buf)
            if (n < 0) throw Exception("Verbindung beendet")
            for (i in 0 until n) {
                val c = (buf[i].toInt() and 0xFF).toChar()
                line.append(c)
                // Befehle enden mit \r/\n – manche Geräte senden sie ohne Zeilenende, daher auch laufend prüfen
                val t = line.toString()
                val ev = parse(t)
                if (ev != null) {
                    emit(mapOf("type" to "ptt", "down" to ev, "action" to "SPP ${t.trim()}"))
                    line.setLength(0)
                } else if (c == '\r' || c == '\n' || line.length > 64) {
                    val raw = t.trim()
                    if (raw.isNotEmpty()) emit(mapOf("type" to "spp", "raw" to raw))
                    line.setLength(0)
                }
            }
        }
    }

    /** true = gedrückt, false = losgelassen, null = (noch) kein PTT-Befehl. */
    private fun parse(s: String): Boolean? {
        val u = s.uppercase()
        return when {
            u.contains("PTT=P") || u.contains("PTTS=P") || u.contains("PTT_DOWN") || u.contains("PTTDOWN") -> true
            u.contains("PTT=R") || u.contains("PTTS=R") || u.contains("PTT_UP") || u.contains("PTTUP") -> false
            s.contains("#p") -> true
            s.contains("#r") -> false
            else -> null
        }
    }
}
