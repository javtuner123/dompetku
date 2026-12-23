package com.dompetku.dompetku

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import java.io.File

/**
 * Mengunduh APK update lewat pengunduh bawaan Android, supaya tetap jalan
 * (dan tidak mulai dari nol) walau Dompetku ditutup.
 *
 * Folder unduhannya di penyimpanan luar, jadi hasilnya selalu disalin dulu ke
 * folder dalam aplikasi ([take]); Dart mencocokkan SHA-256 salinan itu sebelum
 * dipasang.
 */
object UpdateDownloader {
    private const val PREFS = "update_download"
    private const val DIR = "updates"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun manager(c: Context) = c.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager

    /** False bila pengunduh bawaan tidak bisa dipakai di HP ini. */
    fun start(c: Context, build: Int, url: String): Boolean {
        val uri = Uri.parse(url)
        if (uri.scheme != "https" || uri.host != "github.com") return false
        return try {
            clear(c)
            val id = manager(c).enqueue(
                DownloadManager.Request(uri)
                    .setTitle("Pembaruan Dompetku")
                    .setDescription("Build $build")
                    .setMimeType("application/vnd.android.package-archive")
                    // Pemasangan hanya lewat aplikasi, setelah berkasnya diperiksa.
                    .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
                    .setDestinationInExternalFilesDir(c, DIR, "dompetku-$build.apk")
            )
            prefs(c).edit().putLong("id", id).putInt("build", build).commit()
        } catch (_: Exception) {
            false
        }
    }

    /** state: none | running | waiting | done | failed */
    fun status(c: Context, build: Int): Map<String, Any> {
        val none = mapOf<String, Any>("state" to "none")
        val p = prefs(c)
        val id = p.getLong("id", -1)
        if (id < 0 || p.getInt("build", 0) != build) return none
        return try {
            manager(c).query(DownloadManager.Query().setFilterById(id))?.use { q ->
                if (!q.moveToFirst()) return none
                fun long(name: String) = q.getLong(q.getColumnIndexOrThrow(name))
                val state = when (long(DownloadManager.COLUMN_STATUS).toInt()) {
                    DownloadManager.STATUS_SUCCESSFUL -> "done"
                    DownloadManager.STATUS_FAILED -> "failed"
                    DownloadManager.STATUS_PAUSED -> "waiting"
                    else -> "running"
                }
                mapOf(
                    "state" to state,
                    "got" to long(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR),
                    "total" to long(DownloadManager.COLUMN_TOTAL_SIZE_BYTES),
                )
            } ?: none
        } catch (_: Exception) {
            none
        }
    }

    /** Salin hasilnya ke folder dalam aplikasi. Lambat: jangan di main thread. */
    fun take(c: Context, build: Int): String? {
        if (status(c, build)["state"] != "done") return null
        return try {
            val dir = File(c.cacheDir, DIR).apply { mkdirs() }
            dir.listFiles()?.forEach { it.delete() }
            val out = File(dir, "dompetku-$build.apk")
            manager(c).openDownloadedFile(prefs(c).getLong("id", -1)).use { fd ->
                java.io.FileInputStream(fd.fileDescriptor).use { i ->
                    out.outputStream().use { o -> i.copyTo(o) }
                }
            }
            out.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    /** Batalkan dan hapus unduhan yang tersisa. */
    fun clear(c: Context) {
        val id = prefs(c).getLong("id", -1)
        if (id >= 0) try {
            manager(c).remove(id)
        } catch (_: Exception) {
            // sudah tidak ada
        }
        prefs(c).edit().clear().commit()
    }
}
