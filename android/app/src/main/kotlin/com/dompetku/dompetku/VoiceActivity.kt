package com.dompetku.dompetku

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.view.View
import android.view.WindowInsets
import android.widget.ImageView
import android.widget.TextView
import androidx.annotation.RequiresApi

/**
 * Layar "Bicara sekarang" milik Dompetku, dipakai aplikasi dan pop-up widget.
 *
 * Tidak memakai jendela suara aplikasi Google: jendela itu bisa menolak
 * ("Voice search isn't available") tanpa memberi tahu sebabnya. Di sini kita
 * bicara langsung ke mesin suara HP:
 *  1. mesin di dalam HP (tanpa internet), bila bahasa Indonesia sudah ada;
 *  2. mesin suara biasa, yang bisa memakai internet, HANYA bila user setuju.
 *
 * Hasil: RESULT_OK + EXTRA_RESULTS, sama seperti ACTION_RECOGNIZE_SPEECH.
 */
class VoiceActivity : Activity() {
    companion object {
        private const val REQ_MIC = 1
        /** Dibaca juga oleh Dart (SettingsStore.voiceOnline). */
        private const val PREFS = "FlutterSharedPreferences"
        private const val KEY_ONLINE = "flutter.voice_online"
    }

    private val wt by lazy { WidgetTheme.of(this) }
    private val main = Handler(Looper.getMainLooper())
    private val accounts by lazy { QuickInputActivity.readAccounts(this) }
    private var recognizer: SpeechRecognizer? = null

    /** Naik setiap percobaan baru; jawaban dari percobaan lama diabaikan. */
    private var turn = 0
    private var listening = false
    private var canDownload = false

    private lateinit var title: TextView
    private lateinit var body: TextView
    private lateinit var mic: ImageView
    private lateinit var primary: TextView
    private lateinit var secondary: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.voice_input)
        title = findViewById(R.id.v_title)
        body = findViewById(R.id.v_body)
        mic = findViewById(R.id.v_mic)
        primary = findViewById(R.id.v_primary)
        secondary = findViewById(R.id.v_secondary)
        findViewById<View>(R.id.v_scrim).setOnClickListener { finish() }
        applyTheme()
        begin()
    }

    @Suppress("DEPRECATION")
    private fun applyTheme() {
        fun tint(v: View, c: Int) { v.backgroundTintList = ColorStateList.valueOf(c) }
        val sheet = findViewById<View>(R.id.v_sheet)
        tint(sheet, wt.surface)
        tint(mic, wt.accent)
        mic.setColorFilter(wt.on)
        tint(primary, wt.accent)
        primary.setTextColor(wt.on)
        title.setTextColor(wt.text)
        body.setTextColor(wt.muted)
        secondary.setTextColor(wt.text)
        window.navigationBarColor = wt.surface
        if (!wt.dark && Build.VERSION.SDK_INT >= 26) {
            window.decorView.systemUiVisibility =
                window.decorView.systemUiVisibility or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        }
        // Android 15+ menggambar sampai tepi layar: jaga jarak dari tombol navigasi.
        val pad = sheet.paddingBottom
        findViewById<View>(R.id.v_scrim).setOnApplyWindowInsetsListener { _, insets ->
            val nav = if (Build.VERSION.SDK_INT >= 30)
                insets.getInsets(WindowInsets.Type.navigationBars()).bottom
            else insets.systemWindowInsetBottom
            sheet.setPadding(sheet.paddingLeft, sheet.paddingTop, sheet.paddingRight, pad + nav)
            insets
        }
    }

    private fun show(
        head: String, text: String,
        main: String, onMain: () -> Unit,
        other: String = "Batal", onOther: () -> Unit = { finish() },
    ) {
        title.text = head
        body.text = text
        primary.text = main
        primary.setOnClickListener { onMain() }
        secondary.text = other
        secondary.setOnClickListener { onOther() }
        mic.visibility = if (listening) View.VISIBLE else View.GONE
    }

    // ---------- Izin mikrofon ----------

    private fun begin() {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            show("Izinkan mikrofon", "Dompetku memakai mikrofon hanya saat layar ini terbuka.",
                "Izinkan", { requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC) })
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
            return
        }
        chooseEngine()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        // Kosong = dialog terputus (mis. layar diputar), bukan ditolak.
        if (code != REQ_MIC || results.isEmpty()) return
        if (results[0] == PackageManager.PERMISSION_GRANTED) {
            chooseEngine()
        } else {
            show("Mikrofon belum diizinkan",
                "Buka pengaturan Dompetku, izinkan Mikrofon, lalu ketuk tombol mikrofon lagi.",
                "Buka pengaturan", {
                    openSettings(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName")))
                }, "Ketik saja")
        }
    }

    private fun openSettings(i: Intent) {
        try {
            startActivity(i)
        } catch (_: ActivityNotFoundException) {
            // tidak ada halaman pengaturan: biarkan layar ini terbuka
        }
    }

    // ---------- Memilih mesin suara ----------

    private fun speechIntent() = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "id-ID")
        .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
        .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
        // Jeda sebentar saat berpikir belum berarti selesai bicara.
        .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2500)
        .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 2500)

    private fun hasDeviceEngine() =
        Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this)

    private fun chooseEngine() {
        release()
        canDownload = false
        show("Menyiapkan suara", "Sebentar.", "Batal", { finish() }, "")
        when {
            Build.VERSION.SDK_INT >= 33 && hasDeviceEngine() -> checkDeviceLanguage()
            hasDeviceEngine() -> listenOnDevice()
            else -> useService()
        }
    }

    /** Apakah bahasa Indonesia sudah ada di mesin suara dalam HP? */
    @RequiresApi(33)
    private fun checkDeviceLanguage() {
        val mine = ++turn
        var answered = false
        fun once(next: () -> Unit) {
            if (answered || mine != turn || isFinishing) return
            answered = true
            next()
        }
        fun List<String>.hasIndonesian() =
            any { it.lowercase().replace('_', '-').substringBefore('-') in setOf("id", "in") }
        val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
        recognizer = r
        r.checkRecognitionSupport(speechIntent(), mainExecutor, object : RecognitionSupportCallback {
            override fun onSupportResult(s: RecognitionSupport) = once {
                if (s.installedOnDeviceLanguages.hasIndonesian()) {
                    listenOnDevice()
                } else {
                    canDownload = s.supportedOnDeviceLanguages.hasIndonesian() ||
                        s.pendingOnDeviceLanguages.hasIndonesian()
                    useService()
                }
            }

            // Tidak bisa dicek: langsung coba saja.
            override fun onError(error: Int) = once { listenOnDevice() }
        })
        main.postDelayed({ once { useService() } }, 4000)
    }

    @RequiresApi(31)
    private fun listenOnDevice() {
        release()
        val i = speechIntent()
        // Nama rekening hanya diberitahukan ke mesin di dalam HP, tidak ke internet.
        if (Build.VERSION.SDK_INT >= 33 && accounts.isNotEmpty()) {
            i.putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS,
                ArrayList(accounts.map { it.second } + "tunai"))
        }
        listen(SpeechRecognizer.createOnDeviceSpeechRecognizer(this), i) { useService() }
    }

    /** Mesin suara biasa. Bisa memakai internet, jadi minta persetujuan dulu. */
    private fun useService() {
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val available = SpeechRecognizer.isRecognitionAvailable(this)
        if (available && prefs.getBoolean(KEY_ONLINE, false)) {
            listenViaService(preferOffline = !hasDeviceEngine())
            return
        }
        listening = false
        val allow = {
            prefs.edit().putBoolean(KEY_ONLINE, true).apply()
            listenViaService(preferOffline = !hasDeviceEngine())
        }
        val info = "Pakai internet berarti suaramu bisa dikirim ke mesin suara HP, " +
            "biasanya Google. Pilihan ini bisa diubah di Pengaturan."
        when {
            canDownload && Build.VERSION.SDK_INT >= 33 -> if (available) {
                show("Suara offline belum siap",
                    "Unduh bahasa Indonesia supaya suaramu diolah di HP ini. $info",
                    "Unduh bahasa Indonesia", { download() }, "Pakai internet", allow)
            } else {
                show("Suara offline belum siap",
                    "Unduh bahasa Indonesia supaya suaramu diolah di HP ini.",
                    "Unduh bahasa Indonesia", { download() })
            }
            available -> show("Suara offline belum siap",
                "Mesin suara di HP ini belum bisa bahasa Indonesia tanpa internet. $info",
                "Pakai internet", allow, "Ketik saja")
            else -> show("Suara tidak tersedia",
                "HP ini tidak punya mesin suara yang aktif. Pasang atau aktifkan aplikasi " +
                    "Google, lalu coba lagi.",
                "Coba lagi", { chooseEngine() }, "Ketik saja")
        }
    }

    @RequiresApi(33)
    private fun download() {
        release()
        // Dibiarkan hidup sampai layar ditutup, supaya permintaannya terkirim.
        recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(this).also {
            it.triggerModelDownload(speechIntent())
        }
        show("Unduhan diminta",
            "HP mengunduh bahasa Indonesia di latar belakang. Ini bisa makan waktu beberapa menit.",
            "Coba bicara", { chooseEngine() }, "Tutup")
    }

    private fun listenViaService(preferOffline: Boolean) {
        release()
        val i = speechIntent()
        if (preferOffline) i.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
        listen(SpeechRecognizer.createSpeechRecognizer(this), i) { error ->
            if (preferOffline) listenViaService(preferOffline = false) else failed(error)
        }
    }

    // ---------- Mendengarkan ----------

    /** [onFail]: mesinnya yang gagal (bukan suaranya tidak terdengar). */
    private fun listen(r: SpeechRecognizer, i: Intent, onFail: (Int) -> Unit) {
        val mine = ++turn
        recognizer = r
        listening = true
        var ready = false
        // Kata yang sudah tampil di layar. Mesin suara kadang menutup dengan "tidak
        // cocok" atau hasil kosong, padahal katanya sudah terbaca.
        var heard = ""
        var spoke = false
        show("Menyiapkan suara", "Sebentar.", "Batal", { finish() }, "")
        fun fail(error: Int) {
            if (mine != turn || isFinishing) return
            if (heard.isNotEmpty()) return accept(heard)
            release()
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                    show(if (spoke) "Katanya belum terbaca" else "Belum terdengar",
                        (if (spoke) "Suaramu terdengar, tetapi katanya tidak jelas. Coba ucapkan lagi lebih pelan."
                        else "Coba bicara sedikit lebih dekat ke HP.") + " (kode $error)",
                        "Coba lagi", { chooseEngine() }, "Ketik saja")
                else -> onFail(error)
            }
        }
        r.setRecognitionListener(object : RecognitionListener {
            private fun words(b: Bundle?) =
                b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim().orEmpty()

            override fun onReadyForSpeech(params: Bundle?) {
                if (mine != turn) return
                ready = true
                show("Bicara sekarang", "Contoh: kopi 25 ribu dan dapat bonus 500 ribu",
                    "Selesai bicara", { r.stopListening() })
            }

            override fun onRmsChanged(rms: Float) {
                if (mine != turn) return
                val s = 1f + rms.coerceIn(0f, 10f) / 40f
                mic.scaleX = s
                mic.scaleY = s
            }

            override fun onPartialResults(b: Bundle?) {
                // Mesin Google mengirim ekor yang belum pasti secara terpisah.
                val tail = b?.getStringArrayList("android.speech.extra.UNSTABLE_TEXT")
                    ?.firstOrNull()?.trim().orEmpty()
                val t = "${words(b)} $tail".trim()
                if (mine != turn || t.isEmpty()) return
                heard = t
                body.text = t
            }

            override fun onEndOfSpeech() {
                if (mine != turn) return
                title.text = "Membaca suaramu"
                // Ada mesin yang tidak pernah mengirim hasil akhirnya.
                main.postDelayed({ fail(SpeechRecognizer.ERROR_NO_MATCH) }, 8000)
            }

            override fun onResults(b: Bundle?) {
                if (mine != turn) return
                val t = AccountWords.best(
                    b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty(), accounts,
                ).orEmpty()
                if (t.isEmpty()) return fail(SpeechRecognizer.ERROR_NO_MATCH)
                accept(t)
            }

            override fun onError(error: Int) = fail(error)
            override fun onBeginningOfSpeech() { spoke = true }
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        r.startListening(i)
        // Mesin yang tidak menjawab sama sekali dianggap gagal.
        main.postDelayed({ if (!ready) fail(SpeechRecognizer.ERROR_CLIENT) }, 6000)
    }

    private fun accept(text: String) {
        release()
        setResult(RESULT_OK, Intent().putStringArrayListExtra(
            RecognizerIntent.EXTRA_RESULTS, arrayListOf(text)))
        finish()
    }

    private fun failed(error: Int) {
        val text = when (error) {
            SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                "Tidak ada internet, dan bahasa Indonesia offline belum siap di HP ini."
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                "Mesin suara HP belum boleh memakai mikrofon. Izinkan Mikrofon untuk " +
                    "aplikasi Google di pengaturan HP."
            SpeechRecognizer.ERROR_AUDIO ->
                "Mikrofon sedang dipakai aplikasi lain."
            else ->
                "Mesin suara HP tidak merespons. Perbarui aplikasi Google di Play Store, lalu coba lagi."
        }
        show("Suara belum bisa dipakai", "$text (kode $error)",
            "Coba lagi", { chooseEngine() }, "Ketik saja")
    }

    private fun release() {
        turn++
        listening = false
        main.removeCallbacksAndMessages(null)
        recognizer?.destroy()
        recognizer = null
    }

    override fun onStop() {
        super.onStop()
        // Jangan pernah mendengarkan di latar belakang.
        if (!isChangingConfigurations) finish()
    }

    override fun onDestroy() {
        release()
        super.onDestroy()
    }
}
