package com.dompetku.dompetku

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognizerIntent
import androidx.core.content.FileProvider
import java.io.File
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity diperlukan untuk dialog sidik jari (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private var voiceResult: MethodChannel.Result? = null
    override fun onCreate(savedInstanceState: Bundle?) {
        // Pasang FLAG_SECURE sebelum frame pertama, supaya isi aplikasi tidak
        // sempat terekam di recent apps / screenshot. Default: aktif.
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        applySecure(prefs.getBoolean("flutter.secure_screen", true))
        super.onCreate(savedInstanceState)
        // Cek harian di background (gaji otomatis). KEEP: tidak menggandakan jadwal.
        DailyWorker.schedule(applicationContext)
    }

    private fun applySecure(on: Boolean) {
        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    /**
     * Buka pemasang paket Android untuk APK update. Android sendiri memastikan
     * APK ditandatangani dengan kunci yang sama dengan versi terpasang.
     * Hasil: "ok" | "permission" (perlu izin "Instal aplikasi tak dikenal") | "error".
     */
    private fun installApk(path: String?): String {
        val dir = File(cacheDir, "updates").canonicalFile
        val f = path?.let { File(it).canonicalFile } ?: return "error"
        // Hanya file di folder update kita sendiri.
        if (f.parentFile != dir || !f.exists() || !f.name.endsWith(".apk")) return "error"
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            )
            return "permission"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", f)
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        })
        return "ok"
    }

    /** Buka layar "Bicara sekarang"; hasil teks (null bila batal). */
    private fun listen(result: MethodChannel.Result) {
        voiceResult?.success(null)
        voiceResult = result
        @Suppress("DEPRECATION")
        startActivityForResult(Intent(this, VoiceActivity::class.java), REQ_VOICE)
    }

    /** Pengaturan input suara HP, tempat mengunduh bahasa offline. */
    private fun openVoiceSettings(): Boolean {
        for (action in listOf(Settings.ACTION_VOICE_INPUT_SETTINGS, Settings.ACTION_SETTINGS)) {
            try {
                startActivity(Intent(action))
                return true
            } catch (_: ActivityNotFoundException) {
                // coba halaman berikutnya
            }
        }
        return false
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_VOICE) return
        val text = if (resultCode == RESULT_OK)
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        else null
        voiceResult?.success(text)
        voiceResult = null
    }

    companion object {
        private const val REQ_VOICE = 4712
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dompetku/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleSync" -> {
                        SyncWorker.schedule(applicationContext)
                        result.success(true)
                    }
                    "appInfo" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode
                        else @Suppress("DEPRECATION") info.versionCode.toLong()
                        result.success(mapOf(
                            "versionName" to (info.versionName ?: ""),
                            "versionCode" to code,
                            "updateDir" to File(cacheDir, "updates").apply { mkdirs() }.absolutePath,
                        ))
                    }
                    "updateStart" -> result.success(UpdateDownloader.start(applicationContext,
                        call.argument<Int>("build") ?: 0, call.argument<String>("url") ?: ""))
                    "updateStatus" -> result.success(
                        UpdateDownloader.status(applicationContext, call.arguments as? Int ?: 0))
                    "updateTake" -> {
                        val build = call.arguments as? Int ?: 0
                        Thread {
                            val path = UpdateDownloader.take(applicationContext, build)
                            runOnUiThread { result.success(path) }
                        }.start()
                    }
                    "updateClear" -> {
                        UpdateDownloader.clear(applicationContext)
                        result.success(true)
                    }
                    "listen" -> listen(result)
                    "voiceSettings" -> result.success(openVoiceSettings())
                    "installApk" -> result.success(installApk(call.arguments as? String))
                    "setSecure" -> {
                        applySecure(call.arguments as? Boolean ?: true)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
