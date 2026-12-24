package com.dompetku.dompetku

import kotlin.math.roundToLong

/**
 * Merapikan teks hasil ucapan: angka yang dieja ("dua puluh lima ribu",
 * "satu setengah juta", "1 juta 500 ribu") menjadi digit, dan memecah
 * kalimat berisi beberapa transaksi.
 *
 * PENTING: salinan dari SpokenText di lib/services/quick_parser.dart.
 * Ubah keduanya bersamaan.
 */
object SpokenText {
    private val digits = mapOf(
        "nol" to 0, "satu" to 1, "dua" to 2, "tiga" to 3, "empat" to 4, "lima" to 5,
        "enam" to 6, "tujuh" to 7, "delapan" to 8, "sembilan" to 9,
    )
    private val big = mapOf(
        "ribu" to 1_000L, "juta" to 1_000_000L, "miliar" to 1_000_000_000L, "milyar" to 1_000_000_000L,
    )
    private val words = digits.keys + setOf(
        "sepuluh", "sebelas", "belas", "puluh", "ratus", "seratus",
        "seribu", "sejuta", "setengah", "ribu", "juta", "miliar", "milyar",
    )
    private val numTok = Regex("""^\d+(?:[.,]\d+)?$""")
    private val tokRe = Regex("""\S+""")

    private fun ci(p: String) = Regex(p, RegexOption.IGNORE_CASE)

    /** Sebutan nominal sehari-hari. */
    private val slang = listOf(
        ci("""\bgo\s?ceng\b""") to "5 ribu",
        ci("""\bse\s?ceng\b""") to "1 ribu",
        ci("""\bnoceng\b""") to "2 ribu",
        ci("""\bce\s?ban\b""") to "10 ribu",
        ci("""\bnoban\b""") to "20 ribu",
        ci("""\bgo\s?ban\b""") to "50 ribu",
        ci("""\bjigo(?:\s+(?:ribu|rb))?\b""") to "25 ribu",
        ci("""\bgo\s?cap(?:\s+(?:ribu|rb))?\b""") to "50 ribu",
        ci("""\bpek\s?go(?:\s+(?:ribu|rb))?\b""") to "150 ribu",
        ci("""\bgo\s?pek\b""") to "500",
        ci("""\bce\s?pek\b""") to "100",
        ci("""\b(?:rebu(?:an)?|ribuan)\b""") to "ribu",
        ci("""\b(?:jutaan|jeti|jete)\b""") to "juta",
        ci("""\bsejeti\b""") to "sejuta",
        ci("""(?<=\d)(?:\s*-?\s*an)(?=\s+(?:ribu|rb|juta|jt)\b)""") to "",
        ci("""(?<=\d)(\s*)(rb|jt|k)an\b""") to " \$2",
        ci("""(?<=\d)\s*perak\b""") to "",
        ci("""\bseperempat\s+juta\b""") to "250 ribu",
    )

    private const val AMT = """(?:rp\.?\s*)?\d[\d.,]*\s*(?:ribu|rb|k|juta|jt)?"""
    private val fixAmount = ci(
        AMT + """((?:\s*,?\s*\b(?:eh+|salah|ralat|koreksi|maksudnya|maksudku|maksud saya|maksud aku|sori|sorry|maaf|bukan|tapi|deh|ding|duh)\b)+)\s*,?\s*(?=(?:rp\.?\s*)?\d)"""
    )
    private val notButAmount = ci(
        """\bbukan\s+""" + AMT + """\s*,?\s*(?:tapi|melainkan)\s+(?=(?:rp\.?\s*)?\d)"""
    )
    private val strongFix = ci("""\b(?:eh+|salah|ralat|koreksi|maksud\w*)\b""")
    private val fixWord = ci(
        """\b(?!(?:ribu|rb|juta|jt)\b)[a-z]{3,}\s*,?\s+(?:(?:eh+|ralat)\s*,?\s+(?:bukan|salah|maksudnya|maksud saya)|ralat|maksudnya)\s*,?\s+(?=[a-z]{2,})"""
    )

    /** Ralat di tengah ucapan: "20 ribu eh bukan 25 ribu" -> "25 ribu". */
    private fun corrected(t: String) = t
        .replace(notButAmount, "")
        .replace(fixAmount) { if (strongFix.containsMatchIn(it.groupValues[1])) "" else it.value }
        .replace(fixWord, "")

    /**
     * Kalimat yang butuh layar cek di aplikasi: tanggal, pindah saldo,
     * tabungan, cicilan, dan utang. Pop-up hanya menyimpan transaksi biasa.
     */
    private val richer = ci(
        """\b(?:kemarin|kemaren|kmrn|semalam|semalem|(?:lalu|silam)\s*$|\w+\s+(?:hari|minggu|pekan|bulan)\s+(?:yang\s+|yg\s+)?lalu|se(?:minggu|bulan)\s+(?:yang\s+)?lalu|minggu\s+lalu|malam\s+tadi|tadi\s+malam|tanggal|tgl|\d{1,2}\s+(?:januari|februari|maret|april|mei|juni|juli|agustus|september|oktober|november|desember)|hari\s+(?:senin|selasa|rabu|kamis|jumat|sabtu|minggu)|(?:senin|selasa|rabu|kamis|jumat|sabtu)\s+(?:lalu|kemarin)""" +
            """|(?:me)?nabung\w*|tabung\w*|celengan|\w*sisih\w*|setor\w*|nyetor|cicil\w*|nyicil|mencicil|angsur\w*|kpr|kos|kosan|kost|sewa|langganan|asuransi|kontrakan|iuran""" +
            """|\w*utang\w*|\w*pinj[ae]m\w*|minj[ae]m\w*|kasbon|\w*talang\w*|balikin|lunas\w*""" +
            """|tarik|narik|ambil\s+(?:uang|duit|tunai|cash)|top\s?up|transfer|tf|trf|nransfer|pindah\w*|mindah\w*|memindah\w*|mutasi|oper|alih(?:in|kan)|geser)\b"""
    )

    /** Dua rekening = memindah uang; tunai tanpa rekening = perlu dibuatkan. */
    fun needsApp(text: String, accounts: List<Pair<String, String>> = emptyList()): Boolean {
        if (richer.containsMatchIn(text)) return true
        val hits = AccountWords.find(text, AccountWords.withCash(accounts))
        return hits.any { it.id == AccountWords.NEW_CASH } ||
            (hits.any { it.into } && hits.size > 1)
    }

    /** Salah dengar -> yang dimaksud, dari assets/words.json. */
    var heard: Map<String, String> = emptyMap()
        set(m) {
            field = m
            heardRe = if (m.isEmpty()) null else ci(
                m.keys.sortedByDescending { it.length }
                    .joinToString("|", "(?<![a-z0-9])(?:", ")(?![a-z0-9])") { Regex.escape(it) })
        }
    private var heardRe: Regex? = null

    fun normalize(raw: String): String {
        if (raw.isEmpty()) return raw
        var input = raw
        heardRe?.let { re -> input = re.replace(input) { heard[it.value.lowercase()] ?: it.value } }
        for ((re, to) in slang) input = input.replace(re, to)
        val toks = tokRe.findAll(input).toList()
        val out = StringBuilder()
        var last = 0
        var i = 0
        while (i < toks.size) {
            var j = i
            while (j < toks.size && isNumTok(toks, j)) {
                // "dua | dua puluh ribu", "tanggal lima | dua puluh ribu"
                if (j > i && unitTok(toks[j - 1].value) && unitTok(toks[j].value)) break
                j++
            }
            if (j > i) {
                val run = (i until j).map { toks[it].value.lowercase() }
                val hasWord = run.any { it in words && it !in big }
                val bigCount = run.count { it in big }
                // "1 juta 200" = 1.200.000
                val tail = run.size == 3 && run[1] == "juta" && Regex("[1-9]\\d\\d").matches(run[2])
                val v = if (hasWord || bigCount >= 2 || tail) value(run) else null
                if (v != null) {
                    out.append(input, last, toks[i].range.first)
                    out.append(v.toString())
                    last = toks[j - 1].range.last + 1
                }
                i = j
            } else {
                i++
            }
        }
        out.append(input.substring(last))
        return corrected(out.toString()
            .replace(Regex("""\s*\brupiah\b""", RegexOption.IGNORE_CASE), "")
            .replace(Regex("""\s+"""), " ")
            .trim())
    }

    private fun unitTok(t: String) = t.lowercase() in digits || numTok.matches(t)

    private fun isNumTok(toks: List<MatchResult>, j: Int): Boolean {
        val t = toks[j].value.lowercase()
        if (t == "setengah") {
            fun isBig(k: Int): Boolean {
                if (k < 0 || k >= toks.size) return false
                val w = toks[k].value.lowercase()
                return w in big || w == "sejuta" || w == "seribu"
            }
            return isBig(j + 1) || isBig(j - 1)
        }
        if (t in words) return true
        if (numTok.matches(t)) {
            fun word(k: Int) = k >= 0 && k < toks.size && toks[k].value.lowercase() in words
            return word(j - 1) || word(j + 1)
        }
        return false
    }

    private fun value(run: List<String>): Long? {
        var total = 0.0
        var group = 0.0
        var small = 0.0
        var unit = 0.0
        for ((i, t) in run.withIndex()) {
            val d = digits[t]
            when {
                d != null -> small += d
                numTok.matches(t) -> {
                    val decimal = t.contains(',') ||
                        (t.contains('.') && t.substringAfterLast('.').length != 3)
                    val v = if (decimal) t.replace(',', '.').toDoubleOrNull()
                        else t.replace(Regex("[.,]"), "").toDoubleOrNull()
                    small += v ?: return null
                }
                t == "sepuluh" -> small += 10
                t == "sebelas" -> small += 11
                t == "belas" -> small += 10
                t == "puluh" -> small = (if (small == 0.0) 1.0 else small) * 10
                t == "seratus" -> group += 100
                t == "ratus" -> { group += (if (small == 0.0) 1.0 else small) * 100; small = 0.0 }
                t == "setengah" -> if (run.getOrNull(i + 1) in big) small += 0.5 else total += unit / 2
                t == "seribu" -> { unit = 1_000.0; total += unit }
                t == "sejuta" -> { unit = 1_000_000.0; total += unit }
                t in big -> {
                    val g = group + small
                    unit = big.getValue(t).toDouble()
                    total += (if (g == 0.0) 1.0 else g) * unit
                    group = 0.0
                    small = 0.0
                }
            }
        }
        var rest = group + small
        // "sejuta dua ratus" = 1.200.000, "dua juta lima" = 2.500.000
        if (unit == 1_000_000.0) {
            if (rest >= 100 && rest < 1000) rest *= 1000
            if (rest >= 1 && rest < 10) rest *= 100_000
        }
        val v = (total + rest).roundToLong()
        return if (v > 0) v else null
    }

    private val sep = Regex(
        """\s*(?:,(?!\d)|;|\b(?:dan|terus|trus|(?<!(?:hari|minggu|pekan|bulan|tahun|yang|yg|senin|selasa|rabu|kamis|jumat|sabtu) )lalu|sama|kemudian|habis itu|abis itu|plus|serta)\b)\s*""",
        RegexOption.IGNORE_CASE
    )

    /** Memecah kalimat; [hasAmount] menilai apakah potongan punya nominal. */
    fun split(text: String, hasAmount: (String) -> Boolean): List<String> {
        val parts = mutableListOf<String>()
        val seps = mutableListOf<String>()
        var last = 0
        for (m in sep.findAll(text)) {
            parts.add(text.substring(last, m.range.first))
            seps.add(m.value)
            last = m.range.last + 1
        }
        parts.add(text.substring(last))
        if (parts.size == 1) return listOf(text.trim())

        val out = mutableListOf<String>()
        var pending = ""
        for (k in parts.indices) {
            val cur = pending + parts[k]
            if (hasAmount(cur) || k == parts.size - 1) {
                if (!hasAmount(cur) && out.isNotEmpty()) {
                    out[out.size - 1] = out.last() + seps[k - 1] + cur
                } else {
                    out.add(cur)
                }
                pending = ""
            } else {
                pending = cur + seps[k]
            }
        }
        return out.map { it.trim() }.filter { it.isNotEmpty() }
    }
}
