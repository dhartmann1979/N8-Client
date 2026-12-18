package de.dien8schicht.n8_client

// 1.83.0: Android Auto – liefert das Funkbild (art.png) an Android Auto. Bilder gehen bei Android Auto über eine
// Inhalts-Adresse statt direkt mit (große Bilder sprengen sonst die Übergabe zwischen den Apps). Nur diese eine Datei,
// nur lesend – alle anderen Anfragen bekommen nichts.

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.FileNotFoundException

class N8CarArtProvider : ContentProvider() {
    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException("nur lesend")
        val seg = uri.pathSegments
        if (seg.size != 2 || seg[0] != "art" || !seg[1].endsWith(".png")) throw FileNotFoundException(uri.toString())
        val f = CarHub.artFile(context ?: throw FileNotFoundException("kein Kontext"))
        if (!f.exists()) throw FileNotFoundException("noch kein Bild")
        return ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri) = "image/png"
    override fun query(uri: Uri, p: Array<out String>?, s: String?, a: Array<out String>?, o: String?): Cursor? = null
    override fun insert(uri: Uri, v: ContentValues?): Uri? = null
    override fun delete(uri: Uri, s: String?, a: Array<out String>?) = 0
    override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<out String>?) = 0
}
