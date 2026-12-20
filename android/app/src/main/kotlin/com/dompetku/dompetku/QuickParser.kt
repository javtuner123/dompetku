package com.dompetku.dompetku

// FILE INI DIBUAT OTOMATIS oleh tool/gen_quick_parser_kt.py dari
// lib/services/quick_parser.dart. Jangan diedit langsung: ubah versi Dart,
// lalu jalankan `python tool/gen_quick_parser_kt.py`.

/** Pengurai kalimat transaksi, mis. "Isi bensin 500 rb" -> Rp 500.000, transport. */
object QuickParser {
    data class Result(
        val amount: Long?,
        val income: Boolean,
        val category: String,
        val note: String,
        val typeDetected: Boolean,
        val expenseCategory: String,
        val incomeCategory: String,
        val accountId: String?,
    ) {
        fun categoryFor(income: Boolean) = if (income) incomeCategory else expenseCategory
    }

    val expenseKeywords: Map<String, List<String>> = linkedMapOf(
        "transport" to listOf("isi bensin", "bensin", "pertalite", "pertamax", "solar", "bbm", "spbu", "parkir", "tol", "e-toll", "etoll", "ojol", "ojek", "gojek", "goride", "gocar", "grab", "grabbike", "grabcar", "maxim", "indriver", "taksi", "taxi", "bus", "busway", "transjakarta", "krl", "mrt", "lrt", "kereta", "commuter", "angkot", "pesawat", "tiket pesawat", "travel", "bengkel", "servis motor", "service motor", "servis mobil", "ganti oli", "oli", "cuci motor", "cuci mobil", "ban", "transport", "kendaraan", "mobil", "motor", "sepeda motor", "sepeda", "servis", "service", "servis kendaraan", "service kendaraan", "tune up", "turun mesin", "sparepart", "spare part", "onderdil", "aki", "kampas rem", "rem", "tambal ban", "ganti ban", "velg", "helm", "spion", "stnk", "pajak motor", "pajak mobil", "pajak kendaraan", "perpanjang sim", "bikin sim", "tilang", "derek", "cuci kendaraan", "steam motor", "salon mobil"),
        "makan" to listOf("makan", "sarapan", "makan siang", "makan malam", "nasi", "ayam", "bakso", "mie", "mi ayam", "soto", "warteg", "padang", "gofood", "grabfood", "shopeefood", "resto", "restoran", "lunch", "dinner", "breakfast", "sate", "pecel", "martabak", "pizza", "burger", "mcd", "kfc", "katering", "catering", "lauk", "sayur", "beras", "telur", "buah", "seafood", "geprek", "nasgor", "nasi goreng", "rendang"),
        "kopi" to listOf("kopi", "coffee", "starbucks", "janji jiwa", "kopi kenangan", "latte", "boba", "es teh", "teh", "jajan", "snack", "cemilan", "camilan", "gorengan", "roti", "kue", "es krim", "chatime", "mixue", "minum"),
        "belanja" to listOf("belanja", "shopee", "tokopedia", "lazada", "tiktok shop", "blibli", "indomaret", "alfamart", "supermarket", "minimarket", "baju", "kaos", "celana", "sepatu", "sandal", "tas", "jaket", "skincare", "kosmetik", "makeup", "sabun", "sampo", "shampo", "odol", "detergen", "tisu", "perabot", "elektronik", "charger", "casing", "headset"),
        "tagihan" to listOf("listrik", "pln", "token listrik", "token", "pdam", "air pdam", "wifi", "internet", "indihome", "pulsa", "kuota", "paket data", "bpjs", "cicilan", "kredit", "angsuran", "paylater", "kos", "kost", "sewa", "kontrakan", "asuransi", "pajak", "iuran", "gas", "elpiji", "lpg", "galon", "tagihan", "laundry"),
        "hiburan" to listOf("nonton", "bioskop", "cgv", "xxi", "netflix", "spotify", "youtube premium", "disney", "game", "top up", "topup", "steam", "konser", "karaoke", "liburan", "wisata", "hotel", "staycation", "nongkrong", "main", "hiburan"),
        "kesehatan" to listOf("obat", "apotek", "apotik", "dokter", "rumah sakit", "klinik", "vitamin", "periksa", "dokter gigi", "cek darah", "lab", "masker", "gym", "fitness", "kesehatan"),
        "pendidikan" to listOf("buku", "kursus", "les", "kuliah", "spp", "sekolah", "ukt", "seminar", "kelas", "udemy", "course", "fotokopi", "print", "alat tulis", "pendidikan"),
        "keluarga" to listOf("orang tua", "ortu", "ibu", "bapak", "ayah", "mama", "papa", "adik", "kakak", "anak", "istri", "suami", "keluarga", "kado", "hadiah", "sumbangan", "zakat", "sedekah", "infaq", "infak", "kondangan", "amplop", "arisan", "donasi"),
    )

    val incomeKeywords: Map<String, List<String>> = linkedMapOf(
        "gaji" to listOf("gaji", "gajian", "salary", "thr", "upah"),
        "freelance" to listOf("freelance", "proyek", "project", "fee", "honor", "klien", "client", "job", "side job", "ngajar"),
        "bonus" to listOf("bonus", "insentif", "komisi", "reward"),
        "investasi" to listOf("dividen", "bunga", "investasi", "saham", "reksadana", "profit", "cuan", "untung", "crypto", "kripto"),
        "masuk_lain" to listOf("refund", "cashback", "jual", "jualan", "penjualan", "pemasukan", "kembalian", "pinjaman masuk"),
    )

    /** Kata kerja memberi/membayar -> pengeluaran; nilai = kategori cadangan. */
    val expenseVerbs: Map<String, String> = linkedMapOf(
        "kasih" to "keluarga",
        "ngasih" to "keluarga",
        "kasih ke" to "keluarga",
        "memberi" to "keluarga",
        "beri" to "keluarga",
        "kasi" to "keluarga",
        "sumbang" to "keluarga",
        "nyumbang" to "keluarga",
        "traktir" to "makan",
        "nraktir" to "makan",
        "bayar" to "",
        "bayarin" to "",
        "beli" to "",
        "beliin" to "",
        "transfer ke" to "",
        "tf ke" to "",
        "kirim ke" to "",
        "keluar" to "",
        "pinjamkan" to "",
        "minjemin" to "",
        "top up ke" to "",
    )

    /** Kata kerja menerima -> pemasukan. */
    val incomeVerbs: List<String> = listOf("dapat", "dapet", "terima", "diterima", "nerima", "dikasih", "dikasi", "diberi", "dikirim", "ditransfer", "transfer masuk", "tf masuk", "cair", "dibayar", "dibayarin", "ditraktir")

    private val amountRe = Regex(
        """(rp\.?\s*)?(\d+(?:[.,]\d+)*)\s*(ribu|rb|k|juta|jt|miliar|m)?(?![a-z])""",
        RegexOption.IGNORE_CASE
    )

    private val kwRegex = HashMap<String, Regex>()

    /** [accounts]: pasangan (id, nama) rekening milik user. */
    fun parse(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): Result {
        var text = SpokenText.normalize(input.trim())

        // ---- Rekening: nama terpanjang yang muncul sebagai kata utuh ----
        var accountId: String? = null
        for ((id, name) in accounts.sortedByDescending { it.second.length }) {
            val n = name.trim().lowercase()
            if (n.isEmpty()) continue
            val re = Regex(
                "(?:\\b(?:pakai|pake|via|dari|lewat|ke|di)\\s+)?(?<![a-z0-9])" +
                    Regex.escape(n) + "(?![a-z0-9])"
            )
            val m = re.find(text.lowercase()) ?: continue
            accountId = id
            text = (text.substring(0, m.range.first) + " " + text.substring(m.range.last + 1)).trim()
            break
        }
        val lower = text.lowercase()

        // ---- Nominal ----
        var amount: Long? = null
        var used: MatchResult? = null
        val matches = amountRe.findAll(lower).toList()
        for (m in matches) {
            if (m.groups[1] != null || m.groups[3] != null) {
                amount = value(m.groupValues[2], m.groups[3]?.value)
                used = m
                break
            }
        }
        if (amount == null) {
            for (m in matches) {
                val v = value(m.groupValues[2], null)
                if (v != null && v >= 100 && (amount == null || v > amount)) {
                    amount = v
                    used = m
                }
            }
        }
        if (amount != null && (amount <= 0 || amount > 1_000_000_000_000L)) amount = null

        // ---- Tipe & kategori ----
        var income = defaultIncome
        var detected = false
        if (lower.startsWith("+")) { income = true; detected = true }
        else if (lower.startsWith("-")) { income = false; detected = true }
        val inc = match(lower, incomeKeywords)
        val exp = match(lower, expenseKeywords)
        val ev = match(lower, expenseVerbs.keys.associateWith { listOf(it) })
        val iv = match(lower, mapOf("v" to incomeVerbs))
        if (!detected) {
            var t: Boolean? = null
            if (ev != null || iv != null) {
                t = !(ev != null && (iv == null || ev.second < iv.second))
            } else if (inc != null && (exp == null || inc.second <= exp.second)) {
                t = true
            } else if (exp != null) {
                t = false
            }
            if (t != null) { income = t; detected = true }
        }
        val verbCat = ev?.let { expenseVerbs[it.first] } ?: ""
        val expenseCategory = exp?.first ?: if (verbCat.isEmpty()) "lainnya" else verbCat
        val incomeCategory = inc?.first ?: "masuk_lain"
        val category = if (income) incomeCategory else expenseCategory

        // ---- Catatan ----
        var note = if (used == null) text
            else text.substring(0, used.range.first) + text.substring(used.range.last + 1)
        note = note
            .replace(Regex("^[+\\-]\\s*"), "")
            .replace(Regex("\\s+"), " ")
            .replace(Regex("\\s+([,.])"), "\$1")
            .trim()
            .replace(Regex("[,.\\-:]+$"), "")
            .trim()
        if (note.isNotEmpty()) note = note[0].uppercaseChar() + note.substring(1)
        if (note.length > 60) note = note.substring(0, 60)

        return Result(amount, income, category, note, detected, expenseCategory, incomeCategory, accountId)
    }

    /** Beberapa transaksi dalam satu kalimat (lihat SpokenText.split). */
    fun parseMany(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): List<Result> =
        SpokenText.split(SpokenText.normalize(input.trim())) {
            parse(it, defaultIncome, accounts).amount != null
        }.map { parse(it, defaultIncome, accounts) }

    private fun value(num: String, unit: String?): Long? {
        val mult = when (unit?.lowercase()) {
            "ribu", "rb", "k" -> 1_000L
            "juta", "jt" -> 1_000_000L
            "miliar", "m" -> 1_000_000_000L
            else -> 1L
        }
        val v: Double? = if (mult == 1L) {
            num.replace(Regex("[.,]"), "").toDoubleOrNull()
        } else {
            val parts = num.split(Regex("[.,]"))
            if (parts.size == 2 && parts[1].length != 3) "${parts[0]}.${parts[1]}".toDoubleOrNull()
            else num.replace(Regex("[.,]"), "").toDoubleOrNull()
        }
        return v?.let { Math.round(it * mult) }
    }

    /** (kategori, posisi) — paling awal menang; seri -> kata kunci terpanjang. */
    private fun match(lower: String, dict: Map<String, List<String>>): Pair<String, Int>? {
        var bestKey: String? = null
        var bestPos = Int.MAX_VALUE
        var bestLen = 0
        for ((key, kws) in dict) {
            for (kw in kws) {
                val re = kwRegex.getOrPut(kw) {
                    Regex("(?<![a-z])" + Regex.escape(kw) + "(?![a-z])")
                }
                val m = re.find(lower) ?: continue
                val pos = m.range.first
                if (bestKey == null || pos < bestPos || (pos == bestPos && kw.length > bestLen)) {
                    bestKey = key; bestPos = pos; bestLen = kw.length
                }
            }
        }
        return bestKey?.let { it to bestPos }
    }
}
