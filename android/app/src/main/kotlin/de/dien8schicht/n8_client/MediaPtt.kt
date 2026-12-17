package de.dien8schicht.n8_client

// 1.81.0: PTT über die Taste von Bluetooth-Headsets und -Lautsprechermikrofonen, die sich als Medientaste melden
// (Play/Pause, Headset-Taste – Bluetooth-Profil AVRCP). Praxisbug Daniel/Torsten DGN am Hytera P50: die BT-PTT kam nie an.
//
// Solche Tasten laufen unter Android NICHT über dispatchKeyEvent der Activity und auch nicht über die Bedienungshilfe:
// Der Bluetooth-Stapel gibt sie direkt an die Mediensitzung (MediaSession) der App, die zuletzt Ton abgespielt hat.
// Ohne eigene Sitzung landeten sie beim Musikplayer bzw. im Nichts – „Taste anlernen“ sah nichts.
//
// Die Sitzung ist nur aktiv, solange angelernt wird oder eine Medientaste als PTT-Taste eingetragen ist – sonst würde
// der Client dem Musikplayer die Play/Pause-Taste wegnehmen. Weil viele Headsets beim Drücken sofort „gedrückt“ und
// „losgelassen“ schicken, entscheidet die Oberfläche (MediaPttLogic in Dart): kurzer Druck = Senden ein/aus,
// langes Halten (Taste meldet echtes Loslassen) = Senden, solange gehalten.

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent

object MediaPtt {
    /** Tastencodes, die Android als Medientasten an die Mediensitzung gibt. */
    val mediaKeys = setOf(
        KeyEvent.KEYCODE_HEADSETHOOK, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_MEDIA_PLAY,
        KeyEvent.KEYCODE_MEDIA_PAUSE, KeyEvent.KEYCODE_MEDIA_STOP, KeyEvent.KEYCODE_MEDIA_NEXT,
        KeyEvent.KEYCODE_MEDIA_PREVIOUS, KeyEvent.KEYCODE_MEDIA_REWIND, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
        KeyEvent.KEYCODE_MEDIA_RECORD
    )

    private var session: MediaSession? = null
    private val main = Handler(Looper.getMainLooper())
    @Volatile var active = false
        private set

    /** Sitzung nötig? Beim Anlernen oder wenn eine Medientaste als PTT eingetragen ist. */
    fun wanted(): Boolean = PttHub.pocLearn || PttHub.cpsLearn || PttHub.allKeys().any { it in mediaKeys }

    /** Sitzung passend zum aktuellen Stand ein- bzw. ausschalten (beliebiger Thread). */
    fun refresh(c: Context) {
        val app = c.applicationContext
        main.post { if (wanted()) start(app) else stop() }
    }

    private fun start(c: Context) {
        if (session != null) return
        val s = runCatching { MediaSession(c, "N8 Client PTT") }.getOrNull() ?: return
        s.setCallback(object : MediaSession.Callback() {
            override fun onMediaButtonEvent(intent: Intent): Boolean {
                val ke = keyEventOf(intent) ?: return false
                return onKey(c, ke)
            }
        }, main)
        if (Build.VERSION.SDK_INT < 26) legacyFlags(s)
        // „Spielt“ – Android gibt Medientasten bevorzugt an die Sitzung, die gerade bzw. zuletzt Ton abgespielt hat
        s.setPlaybackState(
            PlaybackState.Builder()
                .setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_STOP)
                .setState(PlaybackState.STATE_PLAYING, 0, 1f)
                .build()
        )
        s.isActive = true
        session = s
        active = true
        claimMediaButtons()
    }

    /** Vor Android 8 musste eine Sitzung ausdrücklich sagen, dass sie Medientasten will. */
    @Suppress("DEPRECATION")
    private fun legacyFlags(s: MediaSession) {
        s.setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS)
    }

    private fun stop() {
        session?.let {
            runCatching { it.isActive = false }
            runCatching { it.release() }
        }
        session = null
        active = false
    }

    /**
     * Ab Android 8 bekommt die Sitzung der App die Medientasten, die zuletzt Ton abgespielt hat. Ein Viertelsekunde
     * Stille macht den Client dazu, ohne Audiofokus – laufende Musik wird nicht unterbrochen.
     */
    private fun claimMediaButtons() {
        Thread({
            runCatching {
                val rate = 8000
                val n = rate / 4
                val t = AudioTrack.Builder()
                    .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                    .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(rate).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                    .setBufferSizeInBytes(n * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()
                t.write(ShortArray(n), 0, n)
                t.play()
                Thread.sleep(350)
                t.stop()
                t.release()
            }
        }, "n8-media-claim").apply { isDaemon = true; start() }
    }

    @Suppress("DEPRECATION")
    private fun keyEventOf(i: Intent): KeyEvent? =
        if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_KEY_EVENT, KeyEvent::class.java)
        else i.getParcelableExtra(Intent.EXTRA_KEY_EVENT)

    /** Eine Medientaste auswerten: anlernen, als PTT melden oder (nicht belegt) an Android zurückgeben. */
    fun onKey(c: Context, e: KeyEvent): Boolean {
        val sink = PttHub.sink
        val id = PttHub.keyId(e)
        if (id <= 0) return false
        val desc = "Medientaste $id über Bluetooth (Keycode ${e.keyCode})"
        if (PttHub.pocLearn && sink != null) {
            if (e.action == KeyEvent.ACTION_DOWN && e.repeatCount == 0) sink(mapOf("type" to "pockey", "code" to id, "action" to desc))
            return true
        }
        if (PttHub.cpsLearn && sink != null) {
            if (e.action == KeyEvent.ACTION_DOWN && e.repeatCount == 0) sink(mapOf("type" to "rawkey", "code" to id, "source" to "key"))
            return true
        }
        val m = PttHub.match(PttHub.allKeys(), e) ?: return false
        if (e.repeatCount > 0) return true
        val down = e.action == KeyEvent.ACTION_DOWN
        if (sink != null) {
            sink(mapOf("type" to "mediakey", "down" to down, "code" to m, "action" to "Medientaste ${PttHub.label(m)} (Bluetooth)"))
        } else if (down) {
            // Oberfläche läuft nicht: Client starten und senden lassen, solange die Taste als gedrückt gilt
            PttHub.deliver(c, true, "Medientaste ${PttHub.label(m)} (Bluetooth)")
        }
        return true
    }
}
