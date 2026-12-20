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

    fun normalize(input: String): String {
        if (input.isEmpty()) return input
        val toks = tokRe.findAll(input).toList()
        val out = StringBuilder()
        var last = 0
        var i = 0
        while (i < toks.size) {
            var j = i
            while (j < toks.size && isNumTok(toks, j)) j++
            if (j > i) {
                val run = (i until j).map { toks[it].value.lowercase() }
                val hasWord = run.any { it in words && it !in big }
                val bigCount = run.count { it in big }
                val v = if (hasWord || bigCount >= 2) value(run) else null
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
        return out.toString()
            .replace(Regex("""\s*\brupiah\b""", RegexOption.IGNORE_CASE), "")
            .replace(Regex("""\s+"""), " ")
            .trim()
    }

    private fun isNumTok(toks: List<MatchResult>, j: Int): Boolean {
        val t = toks[j].value.lowercase()
        if (t == "setengah") {
            return j + 1 < toks.size && toks[j + 1].value.lowercase() in big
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
        for (t in run) {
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
                t == "setengah" -> small += 0.5
                t == "seribu" -> total += 1_000
                t == "sejuta" -> total += 1_000_000
                t in big -> {
                    val g = group + small
                    total += (if (g == 0.0) 1.0 else g) * big.getValue(t)
                    group = 0.0
                    small = 0.0
                }
            }
        }
        val v = (total + group + small).roundToLong()
        return if (v > 0) v else null
    }

    private val sep = Regex(
        """\s*(?:,(?!\d)|;|\b(?:dan|terus|trus|lalu|sama|kemudian|habis itu|abis itu|plus|serta)\b)\s*""",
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
