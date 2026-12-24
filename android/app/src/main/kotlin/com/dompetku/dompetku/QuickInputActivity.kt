package com.dompetku.dompetku

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.speech.RecognizerIntent
import android.text.Editable
import android.text.TextWatcher
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

/**
 * Pop-up kecil di atas home screen: user cukup mengetik kalimat bebas
 * ("Isi bensin 500rb"), nominal & kategori dibaca otomatis (QuickParser).
 * exported=false: hanya bisa dibuka dari shortcut milik app ini.
 */
class QuickInputActivity : Activity() {
    companion object {
        const val EXTRA_TYPE = "type"
        private const val REQ_VOICE = 4711

        /** (id, nama) rekening yang dikirim Dart ke widget. */
        fun readAccounts(ctx: Context): List<Pair<String, String>> = try {
            val arr = JSONArray(HomeWidgetPlugin.getData(ctx).getString("accounts_json", "[]") ?: "[]")
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                o.getString("id") to o.getString("name")
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private val wt by lazy { WidgetTheme.of(this) }
    private val LIME get() = wt.accent
    private val MINT get() = wt.mint
    private val BLACK get() = wt.on
    private val MUTED get() = wt.muted
    private val FAINT get() = wt.faint
    private val TEXT get() = wt.text
    private val CHIP get() = wt.surface2

    private var tabIncome = false // tab yang dipilih user
    private var income = false // tipe efektif (bisa berubah karena kata kunci)
    private var category = "lainnya"
    private var catManual = false
    private var typeManual = false // user memilih jenis sendiri -> jangan ditimpa
    private var amount: Long? = null
    private var note = ""
    private var said = "" // catatan lengkap, untuk mengingat koreksi
    /** Keyboard dibuka sekali saat jendela siap, tidak dipaksa berulang. */
    private var wantKeyboard = false
    private var saving = false
    /** Kalimat butuh layar cek di aplikasi (tanggal, pindah saldo, utang, ...). */
    private var inApp = false
    /** >1 transaksi dalam satu kalimat (mis. hasil suara). */
    private var multi: List<QuickParser.Result> = emptyList()

    private data class Acc(val id: String, val name: String)
    private var accounts: List<Acc> = emptyList()
    private var accPairs: List<Pair<String, String>> = emptyList()
    private var defaultAcc: String? = null
    private var accountId: String? = null
    private var accManual = false
    private lateinit var accs: LinearLayout

    private lateinit var sheet: View
    private lateinit var text: EditText
    private lateinit var cats: LinearLayout
    private lateinit var error: TextView
    private var sheetPadBottom = 0

    /** Kategori buatan user: (kategori, pemasukan?). */
    private var ownCats: List<Pair<Cat, Boolean>> = emptyList()

    /** Kata tambahan dari ExtraWords di Dart. */
    private fun loadWords(raw: String?) {
        fun lists(o: org.json.JSONObject?): Map<String, List<String>> =
            o?.keys()?.asSequence()?.associateWith { k ->
                val a = o.getJSONArray(k)
                (0 until a.length()).map { a.getString(it) }
            } ?: emptyMap()
        try {
            val o = org.json.JSONObject(raw ?: "{}")
            val h = o.optJSONObject("h")
            QuickParser.extend(lists(o.optJSONObject("e")), lists(o.optJSONObject("i")))
            SpokenText.heard =
                h?.keys()?.asSequence()?.associateWith { h.getString(it) } ?: emptyMap()
        } catch (_: Exception) {
            QuickParser.extend(emptyMap(), emptyMap())
            SpokenText.heard = emptyMap()
        }
    }

    /** Bawaan lalu buatan user; "Lainnya" tetap paling akhir. */
    private fun catsOf(inc: Boolean): List<Cat> {
        val base = if (inc) WidgetRenderer.incomeCats else WidgetRenderer.expenseCats
        return base.dropLast(1) + ownCats.filter { it.second == inc }.map { it.first } + base.last()
    }

    private val list get() = catsOf(income)
    private val accent get() = if (income) MINT else LIME

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Belum login -> buka aplikasi untuk masuk.
        val data = HomeWidgetPlugin.getData(this)
        if (data.getString("logged_in", "false") != "true") {
            openApp()
            return
        }
        accPairs = readAccounts(this)
        accounts = accPairs.map { Acc(it.first, it.second) }
        loadWords(data.getString("words_json", null))
        QuickParser.learned = try {
            val arr = JSONArray(data.getString("learned_json", "[]") ?: "[]")
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                QuickParser.Learned(
                    o.getString("k").split(" "), o.getString("c"),
                    o.optBoolean("i"), o.optBoolean("t"), o.optBoolean("s"),
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
        ownCats = try {
            val arr = JSONArray(data.getString("categories_json", "[]") ?: "[]")
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                Cat(o.getString("k"), o.getString("n")) to o.optBoolean("i")
            }
        } catch (_: Exception) {
            emptyList()
        }
        defaultAcc = data.getString("default_account", "")?.takeIf { id -> accounts.any { it.id == id } }
            ?: accounts.firstOrNull()?.id
        accountId = defaultAcc

        setContentView(R.layout.quick_input)
        fitAboveKeyboard()

        val launchType = intent.getStringExtra(EXTRA_TYPE)
        tabIncome = launchType == "income"
        income = tabIncome
        category = list.first().key

        sheet = findViewById(R.id.sheet)
        text = findViewById(R.id.q_text)
        cats = findViewById(R.id.q_cats)
        error = findViewById(R.id.q_error)
        accs = findViewById(R.id.q_accs)
        findViewById<View>(R.id.q_accs_scroll).visibility =
            if (accounts.isEmpty()) View.GONE else View.VISIBLE
        sheetPadBottom = sheet.paddingBottom
        applyTheme()

        findViewById<View>(R.id.scrim).setOnClickListener { finish() }
        findViewById<TextView>(R.id.q_expense).setOnClickListener { setTab(false) }
        findViewById<TextView>(R.id.q_income).setOnClickListener { setTab(true) }
        findViewById<TextView>(R.id.q_save).setOnClickListener { save() }
        findViewById<TextView>(R.id.q_open_app).setOnClickListener { openApp() }
        findViewById<View>(R.id.q_mic).setOnClickListener { startVoice() }
        findViewById<TextView>(R.id.q_type_auto).setOnClickListener {
            typeManual = false
            catManual = false
            reparse()
        }

        text.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            override fun afterTextChanged(s: Editable?) = reparse()
        })
        text.setOnEditorActionListener { _, id, _ ->
            if (id == EditorInfo.IME_ACTION_DONE) { save(); true } else false
        }

        render()
        if (launchType == "voice" && savedInstanceState == null) {
            startVoice()
            return
        }
        wantKeyboard = true
        text.requestFocus()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && wantKeyboard) {
            wantKeyboard = false
            showKeyboard()
        }
    }

    /** Warna sesuai tema yang dipilih di aplikasi. */
    @Suppress("DEPRECATION")
    private fun applyTheme() {
        fun tint(v: View, c: Int) { v.backgroundTintList = ColorStateList.valueOf(c) }
        tint(sheet, wt.surface)
        tint(findViewById(R.id.q_handle), FAINT)
        tint(findViewById(R.id.q_tabs), CHIP)
        tint(text, CHIP)
        text.setTextColor(TEXT)
        text.setHintTextColor(MUTED)
        val mic = findViewById<ImageView>(R.id.q_mic)
        tint(mic, CHIP)
        mic.setColorFilter(TEXT)
        val open = findViewById<TextView>(R.id.q_open_app)
        tint(open, CHIP)
        open.setTextColor(TEXT)
        findViewById<TextView>(R.id.q_type_hint).setTextColor(MUTED)
        findViewById<TextView>(R.id.q_note_preview).setTextColor(MUTED)
        findViewById<TextView>(R.id.q_multi).setTextColor(TEXT)
        error.setTextColor(wt.coral)
        window.navigationBarColor = wt.surface
        if (!wt.dark && Build.VERSION.SDK_INT >= 26) {
            window.decorView.systemUiVisibility =
                window.decorView.systemUiVisibility or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        }
    }

    private fun showKeyboard() {
        text.requestFocus()
        text.postDelayed({
            (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager)
                .showSoftInput(text, InputMethodManager.SHOW_IMPLICIT)
        }, 80)
    }

    /** Buka layar "Bicara sekarang" (VoiceActivity). */
    private fun startVoice() {
        wantKeyboard = false
        (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager)
            .hideSoftInputFromWindow(text.windowToken, 0)
        @Suppress("DEPRECATION")
        startActivityForResult(Intent(this, VoiceActivity::class.java), REQ_VOICE)
    }

    /**
     * Pop-up ditutup saat ditinggalkan (layar suara tembus pandang, jadi pop-up
     * di belakangnya tidak dianggap ditinggalkan). Tidak memakai android:noHistory, karena
     * dengan itu Android tidak mengirim hasil suara ke onActivityResult.
     */
    override fun onStop() {
        super.onStop()
        val screenOn = (getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        if (screenOn && !isChangingConfigurations) finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_VOICE) return
        val spoken = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        if (resultCode == RESULT_OK && !spoken.isNullOrBlank()) {
            // Hasilnya tinggal dicek: keyboard tidak perlu muncul.
            text.setText(AccountWords.repair(spoken, accPairs).take(200))
            text.setSelection(text.text.length)
        } else {
            wantKeyboard = true
            if (hasWindowFocus()) onWindowFocusChanged(true)
        }
    }

    /**
     * Android 15+ memaksa edge-to-edge sehingga adjustResize tidak lagi
     * menggeser jendela. Kita baca tinggi keyboard (IME inset) sendiri dan
     * angkat lembar input tepat di atasnya.
     */
    @Suppress("DEPRECATION")
    private fun fitAboveKeyboard() {
        val root = findViewById<View>(R.id.scrim)
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
        } else {
            root.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        }
        root.setOnApplyWindowInsetsListener { _, insets ->
            val bottom = if (Build.VERSION.SDK_INT >= 30) {
                insets.getInsets(WindowInsets.Type.ime() or WindowInsets.Type.navigationBars()).bottom
            } else {
                insets.systemWindowInsetBottom
            }
            sheet.setPadding(sheet.paddingLeft, sheet.paddingTop, sheet.paddingRight, sheetPadBottom + bottom)
            insets
        }
    }

    /** User mengetuk Pengeluaran/Pemasukan: dikunci sampai "Kembali ke otomatis". */
    private fun setTab(inc: Boolean) {
        tabIncome = inc
        typeManual = text.text.isNotBlank()
        catManual = false
        income = inc
        reparse(force = true)
    }

    private fun reparse(force: Boolean = false) {
        val raw = text.text.toString()
        inApp = SpokenText.needsApp(raw, accPairs)
        if (raw.isBlank()) {
            multi = emptyList()
            amount = null
            note = ""
            said = ""
            if (!accManual) accountId = defaultAcc
            if (force || income != tabIncome) {
                income = tabIncome
                category = list.first().key
            }
        } else {
            val many = QuickParser.parseMany(raw, tabIncome, accPairs)
            multi = if (many.size > 1) many else emptyList()
            val r = many.firstOrNull() ?: QuickParser.parse(raw, tabIncome, accPairs)
            if (!accManual) accountId = r.accountId ?: defaultAcc
            amount = r.amount
            note = r.note
            said = r.said
            if (!typeManual && income != r.income) {
                income = r.income
                catManual = false
            }
            if (!catManual) category = r.categoryFor(income)
        }
        error.visibility = View.GONE
        render()
    }

    private fun dp(v: Int) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun pill(color: Int, radius: Int = 12) = GradientDrawable().apply {
        setColor(color); cornerRadius = dp(radius).toFloat()
    }

    private fun render() {
        val exp = findViewById<TextView>(R.id.q_expense)
        val inc = findViewById<TextView>(R.id.q_income)
        exp.background = pill(if (!income) LIME else 0)
        exp.setTextColor(if (!income) BLACK else MUTED)
        inc.background = pill(if (income) MINT else 0)
        inc.setTextColor(if (income) BLACK else MUTED)

        val isMulti = multi.isNotEmpty()
        val typeRow = findViewById<View>(R.id.q_type_row)
        typeRow.visibility = when {
            isMulti -> View.GONE
            // Tempatnya tetap, supaya pop-up tidak naik turun.
            text.text.isBlank() -> View.INVISIBLE
            else -> View.VISIBLE
        }
        findViewById<View>(R.id.q_cats_scroll).visibility = if (isMulti) View.GONE else View.VISIBLE
        val multiView = findViewById<TextView>(R.id.q_multi)
        multiView.visibility = if (isMulti) View.VISIBLE else View.GONE
        multiView.text = multi.joinToString("\n") { m ->
            val cat = catsOf(m.income).firstOrNull { it.key == m.category }?.name ?: m.category
            "${if (m.income) "+" else "−"}Rp ${WidgetRenderer.formatRp(m.amount ?: 0)}  ·  $cat" +
                (if (m.note.isNotEmpty()) "  ·  ${m.note}" else "")
        }
        findViewById<TextView>(R.id.q_type_hint).text =
            if (typeManual) "Jenis dipilih manual"
            else "Jenis ditebak otomatis · ketuk di atas untuk ganti"
        findViewById<TextView>(R.id.q_type_auto).apply {
            visibility = if (typeManual) View.VISIBLE else View.GONE
            setTextColor(accent)
        }

        val amt = findViewById<TextView>(R.id.q_amount)
        val a = amount
        if (isMulti) {
            amt.text = "${multi.size} transaksi"
            amt.setTextColor(TEXT)
            amt.setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
        } else if (a == null) {
            amt.text = if (text.text.isBlank()) "Rp 0" else "Rp 0 · tulis nominalnya"
            amt.setTextColor(FAINT)
            amt.setTextSize(TypedValue.COMPLEX_UNIT_SP, if (text.text.isBlank()) 26f else 18f)
        } else {
            amt.text = "${if (income) "+" else "−"}Rp ${WidgetRenderer.formatRp(a)}"
            amt.setTextColor(accent)
            amt.setTextSize(TypedValue.COMPLEX_UNIT_SP, 26f)
        }
        findViewById<TextView>(R.id.q_note_preview).text = if (isMulti) "" else note

        val save = findViewById<TextView>(R.id.q_save)
        val ready = inApp || if (isMulti) multi.all { it.amount != null } else a != null
        save.background = pill(if (ready) (if (isMulti) LIME else accent) else CHIP, 14)
        save.setTextColor(if (ready) BLACK else FAINT)
        save.text = when {
            inApp -> "Cek di aplikasi"
            isMulti -> "Simpan ${multi.size} transaksi"
            income -> "Simpan pemasukan"
            else -> "Simpan pengeluaran"
        }

        cats.removeAllViews()
        var selView: View? = null
        list.forEach { c ->
            val sel = c.key == category
            val chip = TextView(this).apply {
                text = c.name
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setTextColor(if (sel) BLACK else TEXT)
                gravity = Gravity.CENTER
                setPadding(dp(14), 0, dp(14), 0)
                background = pill(if (sel) accent else CHIP)
                setOnClickListener {
                    category = c.key
                    catManual = true
                    render()
                }
            }
            if (sel) selView = chip
            cats.addView(chip, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT
            ).apply { marginEnd = dp(8) })
        }
        renderAccounts()

        // Pastikan kategori terpilih terlihat.
        selView?.let { v ->
            findViewById<HorizontalScrollView>(R.id.q_cats_scroll).post {
                findViewById<HorizontalScrollView>(R.id.q_cats_scroll)
                    .smoothScrollTo((v.left - dp(24)).coerceAtLeast(0), 0)
            }
        }
    }

    private fun renderAccounts() {
        if (accounts.isEmpty()) return
        accs.removeAllViews()
        var selView: View? = null
        val items = accounts.map { Triple(it.id, it.name, it.id == accountId) }
        items.forEach { (id, label, sel) ->
            val chip = TextView(this).apply {
                text = label
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                setTextColor(if (sel) BLACK else TEXT)
                gravity = Gravity.CENTER
                setPadding(dp(12), 0, dp(12), 0)
                background = pill(if (sel) TEXT else CHIP)
                setOnClickListener {
                    accountId = id
                    accManual = true
                    renderAccounts()
                }
            }
            if (sel) selView = chip
            accs.addView(chip, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT
            ).apply { marginEnd = dp(8) })
        }
        selView?.let { v ->
            val scroll = findViewById<HorizontalScrollView>(R.id.q_accs_scroll)
            scroll.post { scroll.smoothScrollTo((v.left - dp(24)).coerceAtLeast(0), 0) }
        }
    }

    private fun save() {
        if (saving) return
        if (inApp) {
            openApp("dompetku://voice?text=" + Uri.encode(text.text.toString().trim()))
            return
        }
        if (multi.isNotEmpty()) {
            saveMulti()
            return
        }
        val value = amount
        if (value == null) {
            error.text = if (text.text.isBlank())
                "Ketik dulu, mis. \"Makan siang 25rb\""
            else
                "Nominal belum terbaca. Tambahkan angka, mis. 25rb atau 25000"
            error.visibility = View.VISIBLE
            return
        }
        saving = true
        val cat = list.firstOrNull { it.key == category } ?: list.first()
        val type = if (income) "income" else "expense"
        val uri = Uri.parse(
            "dompetku://save?type=$type&amount=$value&cat=${cat.key}" +
                "&note=${Uri.encode(note)}&n=${System.currentTimeMillis()}" +
                (accountId?.let { "&acc=${Uri.encode(it)}" } ?: "") +
                // kategori/jenis dipilih sendiri: ingat untuk berikutnya
                (if (catManual || typeManual) "&fix=1&said=${Uri.encode(said)}" else "")
        )
        HomeWidgetBackgroundIntent.getBroadcast(this, uri).send()
        SyncWorker.schedule(this)

        // Status langsung di shortcut sambil Dart menyimpan.
        WidgetRenderer.input(this).edit()
            .putString("status", "Menyimpan…")
            .putBoolean("status_err", false)
            .putLong("status_at", System.currentTimeMillis())
            .commit()
        val mgr = AppWidgetManager.getInstance(this)
        for (id in WidgetRenderer.ids(this)) {
            mgr.partiallyUpdateAppWidget(id, WidgetRenderer.partial(this))
        }

        Toast.makeText(
            this,
            "Tersimpan: ${cat.name} · Rp ${WidgetRenderer.formatRp(value)}",
            Toast.LENGTH_SHORT
        ).show()
        finish()
    }

    private fun saveMulti() {
        if (multi.any { it.amount == null }) return
        saving = true
        val base = System.currentTimeMillis()
        multi.forEachIndexed { i, m ->
            val acc = m.accountId ?: accountId
            val uri = Uri.parse(
                "dompetku://save?type=${if (m.income) "income" else "expense"}" +
                    "&amount=${m.amount}&cat=${m.category}" +
                    "&note=${Uri.encode(m.note)}&n=${base + i}" +
                    (acc?.let { "&acc=${Uri.encode(it)}" } ?: "")
            )
            HomeWidgetBackgroundIntent.getBroadcast(this, uri).send()
        }
        SyncWorker.schedule(this)
        Toast.makeText(this, "Tersimpan: ${multi.size} transaksi", Toast.LENGTH_SHORT).show()
        finish()
    }

    private fun openApp(uri: String = "dompetku://open") {
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction("es.antonborri.home_widget.action.LAUNCH")
                .setData(Uri.parse(uri))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        finish()
    }
}
