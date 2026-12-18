package de.dien8schicht.n8_client

// 1.83.0: Android Auto – der N8 Client als Audio-App im Auto.
//
// Android Auto baut die Oberfläche selbst (Vorlagen, damit nichts vom Fahren ablenkt) und fragt die App über diesen
// MediaBrowserService ab:
//   • Wiedergabe-Seite: Titel/Untertitel, das große Bild (Funkbild des Clients), Play/Pause (= Ton an/aus),
//     ⏮ ⏭ (= Kanal zurück/weiter, abschaltbar) und eigene Knöpfe (Senden, Betriebsart, Heimkanal, …).
//   • Menü: bis zu vier Reiter (Kanäle, Räume, Stationen, Gehört) – ein Kanal-Eintrag schaltet um.
//   • Lenkradtasten kommen als Medientasten an (onMediaButtonEvent): Play/Pause = Senden ein/aus (einstellbar).
// Was die Knöpfe bedeuten, entscheidet die Oberfläche (car_auto.dart) – hier wird nur weitergereicht.

import android.app.PendingIntent
import android.content.ContentResolver
import android.content.Intent
import android.media.MediaDescription
import android.media.MediaMetadata
import android.media.browse.MediaBrowser
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Bundle
import android.service.media.MediaBrowserService
import android.view.KeyEvent

class N8CarService : MediaBrowserService() {
    private lateinit var session: MediaSession
    private val clients = mutableSetOf<String>()

    companion object {
        private const val ROOT = "n8root"
        private const val TAB = "tab:"
        // Schlüssel, die Android Auto auswertet (androidx.media.utils.MediaConstants)
        private const val STYLE_SUPPORTED = "android.media.browse.CONTENT_STYLE_SUPPORTED"
        private const val STYLE_BROWSABLE = "android.media.browse.CONTENT_STYLE_BROWSABLE_HINT"
        private const val STYLE_PLAYABLE = "android.media.browse.CONTENT_STYLE_PLAYABLE_HINT"
        private const val STYLE_LIST = 1
        private const val RESERVE_PREV = "android.media.playback.ALWAYS_RESERVE_SPACE_FOR.ACTION_SKIP_TO_PREVIOUS"
        private const val RESERVE_NEXT = "android.media.playback.ALWAYS_RESERVE_SPACE_FOR.ACTION_SKIP_TO_NEXT"
        private const val ERR_LABEL = "android.media.extras.ERROR_RESOLUTION_ACTION_LABEL"
        private const val ERR_INTENT = "android.media.extras.ERROR_RESOLUTION_ACTION_INTENT"
        private val tabTitles = mapOf("channels" to "Kanäle", "rooms" to "Räume", "stations" to "Stationen", "heard" to "Gehört")
    }

    override fun onCreate() {
        super.onCreate()
        CarHub.load(this)
        session = MediaSession(this, "N8 Client (Android Auto)")
        session.setCallback(callback)
        sessionToken = session.sessionToken
        CarHub.service = this
        refresh(listsChanged = false)
        session.isActive = true
    }

    override fun onDestroy() {
        CarHub.service = null
        CarHub.setConnected(false, "")
        runCatching { session.release() }
        super.onDestroy()
    }

    override fun onGetRoot(clientPackageName: String, clientUid: Int, rootHints: Bundle?): BrowserRoot? {
        if (!CarHub.enabled) return null
        clients += clientPackageName
        if (clientPackageName in CarHub.carHosts) CarHub.setConnected(true, if (clientPackageName.contains("gearhead")) "Android Auto" else "Fahrzeug")
        // Läuft die Oberfläche noch nicht, jetzt starten – sie verbindet sich dann selbst (Einstellung „beim Start verbinden“)
        if (!CarHub.hasState) CarHub.launchApp(this)
        val extras = Bundle().apply {
            putBoolean(STYLE_SUPPORTED, true)
            putInt(STYLE_BROWSABLE, STYLE_LIST)
            putInt(STYLE_PLAYABLE, STYLE_LIST)
        }
        return BrowserRoot(ROOT, extras)
    }

    override fun onLoadChildren(parentId: String, result: Result<MutableList<MediaBrowser.MediaItem>>) {
        val out = mutableListOf<MediaBrowser.MediaItem>()
        if (parentId == ROOT) {
            for (t in CarHub.tabs) {
                val d = MediaDescription.Builder()
                    .setMediaId(TAB + t)
                    .setTitle(CarHub.tabNames[t] ?: tabTitles[t] ?: t)
                    .setIconUri(icon(when (t) { "channels" -> "channel"; "rooms" -> "room"; "stations" -> "station"; else -> "heard" }))
                    .build()
                out += MediaBrowser.MediaItem(d, MediaBrowser.MediaItem.FLAG_BROWSABLE)
            }
        } else if (parentId.startsWith(TAB)) {
            for (m in CarHub.lists[parentId.removePrefix(TAB)] ?: emptyList()) {
                val d = MediaDescription.Builder()
                    .setMediaId("${m["id"]}")
                    .setTitle("${m["title"] ?: ""}")
                    .setSubtitle("${m["subtitle"] ?: ""}")
                    .setIconUri(icon("${m["icon"] ?: "channel"}"))
                    .build()
                // Auch Stationen/„Gehört“ als abspielbar melden – Android Auto zeigt sonst nichts an; Antippen tut dort nichts
                out += MediaBrowser.MediaItem(d, MediaBrowser.MediaItem.FLAG_PLAYABLE)
            }
        }
        result.sendResult(out)
    }

    private fun icon(name: String): Uri {
        val id = resources.getIdentifier("ic_car_$name", "drawable", packageName).takeIf { it != 0 } ?: R.drawable.ic_car_channel
        return Uri.Builder()
            .scheme(ContentResolver.SCHEME_ANDROID_RESOURCE)
            .authority(resources.getResourcePackageName(id))
            .appendPath(resources.getResourceTypeName(id))
            .appendPath(resources.getResourceEntryName(id))
            .build()
    }

    /** Zustand neu an Android Auto melden (vom CarHub auf dem Hauptthread aufgerufen). */
    fun refresh(listsChanged: Boolean) {
        val art = CarHub.artUri(this)
        val md = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_MEDIA_ID, "n8live")
            .putString(MediaMetadata.METADATA_KEY_TITLE, CarHub.title)
            .putString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE, CarHub.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, CarHub.subtitle)
            .putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, CarHub.subtitle)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, CarHub.album)
        if (art != null) {
            md.putString(MediaMetadata.METADATA_KEY_ALBUM_ART_URI, art.toString())
            md.putString(MediaMetadata.METADATA_KEY_ART_URI, art.toString())
            md.putString(MediaMetadata.METADATA_KEY_DISPLAY_ICON_URI, art.toString())
        }
        session.setMetadata(md.build())

        var actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_PLAY_FROM_MEDIA_ID or PlaybackState.ACTION_STOP
        if (CarHub.skip) actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        val extras = Bundle().apply {
            // ⏮ ⏭ als Kanaltasten: Plätze freihalten; abgeschaltet: Platz für eigene Knöpfe
            putBoolean(RESERVE_PREV, CarHub.skip)
            putBoolean(RESERVE_NEXT, CarHub.skip)
        }
        val ps = PlaybackState.Builder().setActions(actions)
        if (!CarHub.hasState) {
            // Oberfläche läuft (noch) nicht: Hinweis mit Knopf „Öffnen“ am Handy
            val pi = PendingIntent.getActivity(
                this, 4711, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            extras.putString(ERR_LABEL, "N8 Client öffnen")
            extras.putParcelable(ERR_INTENT, pi)
            ps.setState(PlaybackState.STATE_ERROR, PlaybackState.PLAYBACK_POSITION_UNKNOWN, 0f)
            ps.setErrorMessage("N8 Client startet – bitte einmal am Handy öffnen")
        } else {
            val st = when {
                CarHub.state == "connecting" -> PlaybackState.STATE_BUFFERING
                CarHub.state == "offline" -> PlaybackState.STATE_PAUSED
                CarHub.muted -> PlaybackState.STATE_PAUSED
                else -> PlaybackState.STATE_PLAYING
            }
            ps.setState(st, PlaybackState.PLAYBACK_POSITION_UNKNOWN, if (st == PlaybackState.STATE_PLAYING) 1f else 0f)
            for (b in CarHub.buttons) {
                val id = "${b["id"] ?: continue}"
                val res = resources.getIdentifier("ic_car_${b["icon"] ?: id}", "drawable", packageName).takeIf { it != 0 } ?: R.drawable.ic_car_ptt
                ps.addCustomAction(PlaybackState.CustomAction.Builder(id, "${b["label"] ?: id}", res).build())
            }
        }
        ps.setExtras(extras)
        session.setPlaybackState(ps.build())
        if (listsChanged) {
            notifyChildrenChanged(ROOT)
            for (t in CarHub.tabs) notifyChildrenChanged(TAB + t)
        }
    }

    private val callback = object : MediaSession.Callback() {
        override fun onPlay() = CarHub.command(this@N8CarService, "play")
        override fun onPause() = CarHub.command(this@N8CarService, "pause")
        override fun onStop() = CarHub.command(this@N8CarService, "stop")
        override fun onSkipToNext() = CarHub.command(this@N8CarService, "next")
        override fun onSkipToPrevious() = CarHub.command(this@N8CarService, "prev")
        override fun onCustomAction(action: String, extras: Bundle?) = CarHub.command(this@N8CarService, action)
        override fun onPlayFromMediaId(mediaId: String, extras: Bundle?) = CarHub.command(this@N8CarService, mediaId)

        // Lenkrad- und Headset-Tasten: als „wheel“ melden, damit Play/Pause dort Senden schalten kann
        override fun onMediaButtonEvent(intent: Intent): Boolean {
            @Suppress("DEPRECATION")
            val e = intent.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT) ?: return super.onMediaButtonEvent(intent)
            if (e.action != KeyEvent.ACTION_DOWN || e.repeatCount > 0) return true
            val cmd = when (e.keyCode) {
                KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK -> "playpause"
                KeyEvent.KEYCODE_MEDIA_PLAY -> "play"
                KeyEvent.KEYCODE_MEDIA_PAUSE -> "pause"
                KeyEvent.KEYCODE_MEDIA_NEXT -> "next"
                KeyEvent.KEYCODE_MEDIA_PREVIOUS -> "prev"
                KeyEvent.KEYCODE_MEDIA_STOP -> "stop"
                else -> return super.onMediaButtonEvent(intent)
            }
            if (cmd == "playpause" || cmd == "play" || cmd == "pause") {
                if (!CarHub.play) return true
            }
            CarHub.command(this@N8CarService, cmd, wheel = true)
            return true
        }
    }
}
