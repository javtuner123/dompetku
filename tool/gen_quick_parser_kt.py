"""Buat ulang android/.../QuickParser.kt dari kamus di lib/services/quick_parser.dart.

Jalankan dari folder project setiap kali kamus Dart diubah:
    python tool/gen_quick_parser_kt.py
"""
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = (ROOT / 'lib/services/quick_parser.dart').read_text(encoding='utf-8')
OUT = ROOT / 'android/app/src/main/kotlin/com/dompetku/dompetku/QuickParser.kt'


def dict_lists(name):
    b = SRC[SRC.index(f'static const {name}'):]
    b = b[:b.index('};')]
    return [(m.group(1), re.findall(r"'([^']*)'", m.group(2)))
            for m in re.finditer(r"'(\w+)':\s*\[(.*?)\]", b, re.S)]


def q(w):
    return '"' + w.replace('"', '\\"') + '"'


exp = dict_lists('expenseKeywords')
inc = dict_lists('incomeKeywords')
ev_block = SRC[SRC.index('static const expenseVerbs'):]
ev_block = ev_block[:ev_block.index('};')]
ev = re.findall(r"'([^']*)':\s*'([^']*)'", ev_block)
iv_block = SRC[SRC.index('static const incomeVerbs'):]
iv_block = iv_block[:iv_block.index('];')]
iv = re.findall(r"'([^']*)'", iv_block.split('[', 1)[1])


def word_list(name):
    b = SRC[SRC.index(f'static const {name} = <String>['):]
    return re.findall(r"'([^']*)'", b[:b.index('];')].split('[', 1)[1])


def regex_of(name):
    b = SRC[SRC.index(f'static final {name} ='):]
    return re.search(r"r'(.*?)',?\n?\s*[,)]", b, re.S).group(1)


people = word_list('people')
not_names = word_list('notNames')


def kt_map(entries):
    return '\n'.join(f'        {q(k)} to listOf({", ".join(q(w) for w in kws)}),' for k, kws in entries)


code = f'''package com.dompetku.dompetku

// FILE INI DIBUAT OTOMATIS oleh tool/gen_quick_parser_kt.py dari
// lib/services/quick_parser.dart. Jangan diedit langsung: ubah versi Dart,
// lalu jalankan `python tool/gen_quick_parser_kt.py`.

/** Pengurai kalimat transaksi, mis. "Isi bensin 500 rb" -> Rp 500.000, transport. */
object QuickParser {{
    data class Result(
        val amount: Long?,
        val income: Boolean,
        val category: String,
        val note: String,
        val typeDetected: Boolean,
        val expenseCategory: String,
        val incomeCategory: String,
        val accountId: String?,
    ) {{
        fun categoryFor(income: Boolean) = if (income) incomeCategory else expenseCategory
    }}

    /** Koreksi kategori dari user (lihat LearnedWords di Dart). */
    data class Learned(
        val words: List<String>,
        val category: String,
        val income: Boolean,
        val fixType: Boolean,
        val strong: Boolean,
    )

    var learned: List<Learned> = emptyList()

    private fun findLearned(lower: String, known: Boolean): Learned? {{
        if (learned.isEmpty()) return null
        val said = Regex("[a-z]+").findAll(lower).map {{ it.value }}.toSet()
        var best: Learned? = null
        var bestHits = 0
        for (e in learned) {{
            val hits = e.words.count {{ it in said || it + "nya" in said }}
            val ok = if (e.strong) hits == e.words.size
                else !known && hits > 0 && hits * 2 >= e.words.size
            if (ok && hits >= bestHits) {{ best = e; bestHits = hits }}
        }}
        return best
    }}

    val expenseKeywords: Map<String, List<String>> = linkedMapOf(
{kt_map(exp)}
    )

    val incomeKeywords: Map<String, List<String>> = linkedMapOf(
{kt_map(inc)}
    )

    /** Kata kerja memberi/membayar -> pengeluaran; nilai = kategori cadangan. */
    val expenseVerbs: Map<String, String> = linkedMapOf(
{chr(10).join(f"        {q(k)} to {q(v)}," for k, v in ev)}
    )

    /** Kata kerja menerima -> pemasukan. */
    val incomeVerbs: List<String> = listOf({", ".join(q(w) for w in iv)})

    private val people = setOf({", ".join(q(w) for w in people)})
    private val notNames = setOf({", ".join(q(w) for w in not_names)})
    private val sender = Regex("""{regex_of('_sender')}""")
    private val toOther = Regex("""{regex_of('_toOther')}""")
    private val moneyFrom = Regex("""{regex_of('_moneyFrom')}""")
    private val comesIn = Regex("""{regex_of('_comesIn')}""")
    private val lead = Regex("""{regex_of('_lead')}""", RegexOption.IGNORE_CASE)
    private val tail = Regex("""{regex_of('_tail')}""", RegexOption.IGNORE_CASE)

    private fun isKeyword(w: String) =
        expenseKeywords.values.any {{ w in it }} || incomeKeywords.values.any {{ w in it }}

    /** "ibu transfer 200 ribu", "uang jajan dari ibu": uangnya datang ke kita. */
    private fun isIncoming(lower: String, paying: Boolean, thing: Boolean): Boolean {{
        val m = sender.find(lower)
        if (m != null) {{
            val who = m.groupValues[1].trim().split(" ")
            val known = who.first() in people
            val rest = m.groupValues[3]
            val next = Regex("[a-z]+").find(rest)?.value ?: ""
            val name = known || who.all {{ it.length > 2 && it !in notNames && !isKeyword(it) }}
            if (name && !toOther.containsMatchIn(rest) && next !in people) {{
                if (m.groupValues[2] != "bayar") return true
                if (known && match(rest, expenseKeywords) == null) return true
            }}
        }}
        if (paying) return false
        if (moneyFrom.containsMatchIn(lower)) return true
        return !thing && comesIn.containsMatchIn(lower)
    }}

    /** Bentuk lain dan salah dengar: "bensinnya", "parkiran", "bengsin". */
    private fun loose(lower: String, dict: Map<String, List<String>>): Pair<String, Int>? {{
        for (m in Regex("[a-z]{{5,}}").findAll(lower)) {{
            val w = m.value
            if (w in people || w in notNames) continue
            val forms = listOf("nya", "kan", "an", "in", "ku")
                .filter {{ w.endsWith(it) && w.length - it.length >= 3 }}
                .map {{ w.dropLast(it.length) }}
            for ((k, kws) in dict) if (forms.any {{ it in kws }}) return k to m.range.first
            if (w.length < 6) continue
            for ((k, kws) in dict) for (kw in kws) {{
                if (kw.length >= 5 && kw[0] == w[0] && oneTypo(kw, w)) return k to m.range.first
            }}
        }}
        return null
    }}

    private fun oneTypo(a: String, b: String): Boolean {{
        if (kotlin.math.abs(a.length - b.length) > 1) return false
        val i = a.commonPrefixWith(b).length
        val x = a.substring(i)
        val y = b.substring(i)
        if (x.isEmpty() || y.isEmpty()) return true
        return x.drop(1) == y.drop(1) || x.drop(1) == y || x == y.drop(1)
    }}

    private val shares = mapOf("berdua" to 2, "bertiga" to 3, "berempat" to 4, "berlima" to 5, "berenam" to 6)

    /** "2 x 15 ribu", "3 kopi masing-masing 20 ribu", "150 ribu dibagi 3". */
    private fun scaled(amount: Long, before: String, after: String): Long {{
        val all = "$before $after"
        val div = Regex("""\\b(?:dibagi|di bagi|bagi|patungan)\\s+(\\d{{1,2}}|berdua|bertiga|berempat|berlima|berenam)\\b(?!\\s*(?:ribu|rb|juta|jt))""").find(all)
        if (div != null) {{
            val n = shares[div.groupValues[1]] ?: div.groupValues[1].toIntOrNull() ?: 1
            return if (n >= 2) Math.round(amount.toDouble() / n) else amount
        }}
        val mul = Regex("""(?:^|\\s)(\\d{{1,2}})\\s*(?:x|kali|@)\\s*$""").find(before)
            ?: Regex("""^\\s*(?:x|kali)\\s*(\\d{{1,2}})\\b""").find(after)
            ?: if (Regex("""\\b(?:masing[- ]masing|satunya|satuannya|per (?:orang|porsi|bungkus|gelas|buah|biji))\\b""").containsMatchIn(all))
                Regex("""(?:^|\\s)(\\d{{1,2}})(?=\\s+[a-z])""").find(all) else null
        val n = mul?.groupValues?.get(1)?.toIntOrNull() ?: 1
        return if (n >= 1) amount * n else amount
    }}

    private val amountRe = Regex(
        """(rp\\.?\\s*)?(\\d+(?:[.,]\\d+)*)\\s*(ribu|rb|k|juta|jt|miliar|m)?(?![a-z])""",
        RegexOption.IGNORE_CASE
    )

    private val kwRegex = HashMap<String, Regex>()

    /** [accounts]: pasangan (id, nama) rekening milik user. */
    fun parse(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): Result {{
        var text = SpokenText.normalize(input.trim())

        // ---- Rekening: nama terpanjang yang muncul sebagai kata utuh ----
        var accountId: String? = null
        for ((id, name) in accounts.sortedByDescending {{ it.second.length }}) {{
            val n = name.trim().lowercase()
            if (n.isEmpty()) continue
            val re = Regex(
                "(?:\\\\b(?:pakai|pake|via|dari|lewat|ke|di)\\\\s+)?(?<![a-z0-9])" +
                    Regex.escape(n) + "(?![a-z0-9])"
            )
            val m = re.find(text.lowercase()) ?: continue
            accountId = id
            text = (text.substring(0, m.range.first) + " " + text.substring(m.range.last + 1)).trim()
            break
        }}
        val lower = text.lowercase()

        // ---- Nominal ----
        var amount: Long? = null
        var used: MatchResult? = null
        val matches = amountRe.findAll(lower).toList()
        for (m in matches) {{
            if (m.groups[1] != null || m.groups[3] != null) {{
                amount = value(m.groupValues[2], m.groups[3]?.value)
                used = m
                break
            }}
        }}
        if (amount == null) {{
            for (m in matches) {{
                val v = value(m.groupValues[2], null)
                if (v != null && v >= 100 && (amount == null || v > amount)) {{
                    amount = v
                    used = m
                }}
            }}
        }}
        used?.let {{ u ->
            amount = amount?.let {{ scaled(it, lower.substring(0, u.range.first), lower.substring(u.range.last + 1)) }}
        }}
        if (amount != null && (amount <= 0 || amount > 1_000_000_000_000L)) amount = null

        // ---- Tipe & kategori ----
        var income = defaultIncome
        var detected = false
        if (lower.startsWith("+")) {{ income = true; detected = true }}
        else if (lower.startsWith("-")) {{ income = false; detected = true }}
        var inc = match(lower, incomeKeywords)
        var exp = match(lower, expenseKeywords)
        val own = findLearned(lower, inc != null || exp != null)
        if (own != null) {{
            val hit = own.category to (exp?.second ?: inc?.second ?: 0)
            if (own.income) inc = hit else exp = hit
        }}
        if (inc == null && exp == null) {{
            exp = loose(lower, expenseKeywords)
            if (exp == null) inc = loose(lower, incomeKeywords)
        }}
        val ev = match(lower, expenseVerbs.keys.associateWith {{ listOf(it) }})
        val iv = match(lower, mapOf("v" to incomeVerbs))
        if (!detected) {{
            var t: Boolean? = null
            if (isIncoming(lower, ev != null, exp != null)) {{
                t = true
            }} else if (ev != null || iv != null) {{
                t = !(ev != null && (iv == null || ev.second < iv.second))
            }} else if (inc != null && (exp == null || inc.second <= exp.second)) {{
                t = true
            }} else if (exp != null) {{
                t = false
            }}
            if (own != null && own.fixType) t = own.income
            if (t != null) {{ income = t; detected = true }}
        }}
        val verbCat = ev?.let {{ expenseVerbs[it.first] }} ?: ""
        val expenseCategory = exp?.first ?: if (verbCat.isEmpty()) "lainnya" else verbCat
        val incomeCategory = inc?.first ?: "masuk_lain"
        val category = if (income) incomeCategory else expenseCategory

        // ---- Catatan ----
        var note = if (used == null) text
            else text.substring(0, used.range.first) + text.substring(used.range.last + 1)
        note = note
            .replace(Regex("^[+\\\\-]\\\\s*"), "")
            .replace(Regex("\\\\s+"), " ")
            .replace(Regex("\\\\s+([,.])"), "\\$1")
            .trim()
            .replace(Regex("[,.\\\\-:]+$"), "")
            .trim()
            .replaceFirst(lead, "")
            .replaceFirst(tail, "")
            .trim()
        if (note.isNotEmpty()) note = note[0].uppercaseChar() + note.substring(1)
        if (note.length > 60) note = note.substring(0, 60)

        return Result(amount, income, category, note, detected, expenseCategory, incomeCategory, accountId)
    }}

    /** Beberapa transaksi dalam satu kalimat (lihat SpokenText.split). */
    fun parseMany(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): List<Result> =
        SpokenText.split(SpokenText.normalize(input.trim())) {{
            parse(it, defaultIncome, accounts).amount != null
        }}.map {{ parse(it, defaultIncome, accounts) }}

    private fun value(num: String, unit: String?): Long? {{
        val mult = when (unit?.lowercase()) {{
            "ribu", "rb", "k" -> 1_000L
            "juta", "jt" -> 1_000_000L
            "miliar", "m" -> 1_000_000_000L
            else -> 1L
        }}
        val v: Double? = if (mult == 1L) {{
            num.replace(Regex("[.,]"), "").toDoubleOrNull()
        }} else {{
            val parts = num.split(Regex("[.,]"))
            if (parts.size == 2 && parts[1].length != 3) "${{parts[0]}}.${{parts[1]}}".toDoubleOrNull()
            else num.replace(Regex("[.,]"), "").toDoubleOrNull()
        }}
        return v?.let {{ Math.round(it * mult) }}
    }}

    /** (kategori, posisi) — paling awal menang; seri -> kata kunci terpanjang. */
    private fun match(lower: String, dict: Map<String, List<String>>): Pair<String, Int>? {{
        var bestKey: String? = null
        var bestPos = Int.MAX_VALUE
        var bestLen = 0
        for ((key, kws) in dict) {{
            for (kw in kws) {{
                val re = kwRegex.getOrPut(kw) {{
                    Regex("(?<![a-z])" + Regex.escape(kw) + "(?![a-z])")
                }}
                val m = re.find(lower) ?: continue
                val pos = m.range.first
                if (bestKey == null || pos < bestPos || (pos == bestPos && kw.length > bestLen)) {{
                    bestKey = key; bestPos = pos; bestLen = kw.length
                }}
            }}
        }}
        return bestKey?.let {{ it to bestPos }}
    }}
}}
'''
OUT.write_text(code, encoding='utf-8')
print(f'OK: {len(exp)} kategori pengeluaran, {len(inc)} pemasukan, '
      f'{len(ev)} kata kerja keluar, {len(iv)} kata kerja masuk -> {OUT.name}')
