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


AW = (ROOT / 'lib/services/account_words.dart').read_text(encoding='utf-8')
AW_OUT = OUT.with_name('AccountWords.kt')


def aw_block(name, end):
    b = AW[AW.index(name):]
    b = re.sub(r'//.*', '', b[:b.index(end)])
    return b[b.index('=') + 1:]


def aw_set(name, end='};'):
    return ', '.join(q(w) for w in re.findall(r"'([^']*)'", aw_block(name, end)))


def aw_regex(name):
    b = AW[AW.index(f'static final {name} ='):]
    return re.search(r"r'(.*?)'\);", b, re.S).group(1)


nick = [(m.group(1), re.findall(r"'([^']*)'", m.group(2)))
        for m in re.finditer(r"'(\w+)':\s*\[(.*?)\]", aw_block('static const nicknames', '};'), re.S)]
sounds = re.findall(r"\('(\w+)', '(\w+)'\)", AW[AW.index('static String sound('):])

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
        /** Menyebut cash/tunai, tetapi belum ada rekening tunai. */
        val newCash: Boolean,
        /** Catatan sebelum kata "makan/beli/..." di depannya dibuang. */
        val said: String,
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

    /** Kamus yang dipakai: bawaan ditambah kata dari assets/words.json. */
    private var exp1 = expenseKeywords
    private var inc1 = incomeKeywords

    /** Tambahkan kata. Yang sudah ada di kategori lain dipindahkan. */
    fun extend(expense: Map<String, List<String>>, income: Map<String, List<String>>) {{
        val moved = (expense.values + income.values).flatten().toSet()
        fun join(base: Map<String, List<String>>, more: Map<String, List<String>>) =
            if (moved.isEmpty()) base
            else (base.keys + more.keys).associateWith {{ k ->
                (base[k] ?: emptyList()).filter {{ it !in moved }} + (more[k] ?: emptyList())
            }}
        exp1 = join(expenseKeywords, expense)
        inc1 = join(incomeKeywords, income)
    }}

    /** Kata kerja memberi/membayar -> pengeluaran; nilai = kategori cadangan. */
    val expenseVerbs: Map<String, String> = linkedMapOf(
{chr(10).join(f"        {q(k)} to {q(v)}," for k, v in ev)}
    )

    /** Kata kerja menerima -> pemasukan. */
    val incomeVerbs: List<String> = listOf({", ".join(q(w) for w in iv)})

    val people = setOf({", ".join(q(w) for w in people)})
    val notNames = setOf({", ".join(q(w) for w in not_names)})
    private val sender = Regex("""{regex_of('_sender')}""")
    private val toOther = Regex("""{regex_of('_toOther')}""")
    private val moneyFrom = Regex("""{regex_of('_moneyFrom')}""")
    private val comesIn = Regex("""{regex_of('_comesIn')}""")
    private val lead = Regex("""{regex_of('_lead')}""", RegexOption.IGNORE_CASE)
    private val plainVerb = Regex("""{regex_of('_plainVerb')}""")
    private val noteVerb = Regex("""{regex_of('_noteVerb')}""", RegexOption.IGNORE_CASE)
    val moveVerb = Regex("""{regex_of('moveVerb')}""", RegexOption.IGNORE_CASE)
    private val tail = Regex("""{regex_of('_tail')}""", RegexOption.IGNORE_CASE)

    fun isKeyword(w: String) =
        exp1.values.any {{ w in it }} || inc1.values.any {{ w in it }}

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
                if (known && match(rest, exp1) == null) return true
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

    fun oneTypo(a: String, b: String): Boolean {{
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

        // ---- Rekening ----
        var accountId: String? = null
        val found = AccountWords.pick(text, AccountWords.withCash(accounts))
        val newCash = found?.id == AccountWords.NEW_CASH
        if (found != null) {{
            if (!newCash) accountId = found.id
            text = (text.substring(0, found.start) + " " + text.substring(found.end)).trim()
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
        var inc = match(lower, inc1)
        var exp = match(lower, exp1)
        // "makan" di "makan gacoan" terlalu umum untuk mengalahkan koreksi.
        val specific = lower.replace(plainVerb, " ")
        val own = findLearned(lower,
            (inc != null && match(specific, inc1) != null) ||
                (exp != null && match(specific, exp1) != null))
        if (own != null) {{
            val hit = own.category to (exp?.second ?: inc?.second ?: 0)
            if (own.income) inc = hit else exp = hit
        }}
        if (inc == null && exp == null) {{
            exp = loose(lower, exp1)
            if (exp == null) inc = loose(lower, inc1)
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
        fun tidy(t: String) =
            (if (t.isEmpty()) t else t[0].uppercaseChar() + t.substring(1)).take(60)
        val said = tidy(note)
        // Kategorinya sudah "Makan", jadi keterangannya cukup "Molen".
        if (!income) repeat(2) {{ note = note.replaceFirst(noteVerb, "") }}
        note = tidy(note)

        return Result(amount, income, category, note, detected, expenseCategory, incomeCategory,
            accountId, newCash, said)
    }}

    /** Beberapa transaksi dalam satu kalimat (lihat SpokenText.split). */
    fun parseMany(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): List<Result> =
        SpokenText.split(SpokenText.normalize(input.trim())) {{
            parse(it, defaultIncome, accounts).amount != null
        }}.flatMap {{ splitByAmounts(it, accounts) }}.map {{ parse(it, defaultIncome, accounts) }}

    /** Suara tidak punya koma: "sarapan 10rb bca makan siang 20rb mandiri". */
    private fun splitByAmounts(text: String, accounts: List<Pair<String, String>>): List<String> {{
        val amts = amountRe.findAll(text.lowercase()).filter {{
            it.groups[1] != null || it.groups[3] != null || (value(it.groupValues[2], null) ?: 0) >= 1000
        }}.toList()
        if (amts.size < 2) return listOf(text)
        val out = mutableListOf<String>()
        var from = 0
        for (i in 0 until amts.size - 1) {{
            var cut = amts[i].range.last + 1
            val next = amts[i + 1].range.first
            val seg = text.substring(from, cut)
            val move = moveVerb.containsMatchIn(seg)
            for (k in (if (AccountWords.pick(seg, accounts) != null) 1 else 0) until (if (move) 2 else 1)) {{
                val rest = text.substring(cut, next)
                val acc = AccountWords.find(rest, accounts).firstOrNull()
                if (acc != null && rest.substring(0, acc.start).isBlank()) cut += acc.end
            }}
            if (!Regex("[a-zA-Z]{{2,}}").containsMatchIn(text.substring(cut, next))) continue
            out.add(text.substring(from, cut).trim())
            from = cut
        }}
        out.add(text.substring(from).trim())
        return out.filter {{ it.isNotEmpty() }}
    }}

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

aw = f'''package com.dompetku.dompetku

// FILE INI DIBUAT OTOMATIS oleh tool/gen_quick_parser_kt.py. Daftar katanya
// dari lib/services/account_words.dart; logikanya ada di templat generator.

/** Mengenali rekening walau salah dengar: "chrome" = Krom, "gope" = GoPay. */
object AccountWords {{
    data class Hit(
        val id: String, val start: Int, val end: Int, val coreStart: Int,
        val out: Boolean, val into: Boolean, val exact: Boolean,
    )

    const val NEW_CASH = "__tunai"
    private val cashWords = setOf({aw_set('static const cashWords')})
    private val cashHeard = listOf({aw_set('static const _cashHeard', '];')})
    private val nicknames: Map<String, List<String>> = linkedMapOf(
{kt_map(nick)}
    )
    private val generic = setOf({aw_set('static const _generic')})
    private val ordinary = setOf({aw_set('static const _ordinary')})
    private val prep = setOf({aw_set('static const _prep')})
    private val notDana = setOf({aw_set('static const _notDana')})

    private val tok = Regex("[a-z0-9]+")
    private val digitsOnly = Regex("^\\\\d+$")
    private val unitNext = Regex("""{aw_regex('_unitNext')}""")
    private val afterAmount = Regex("""{aw_regex('_afterAmount')}""")
    private val gap = Regex("""{aw_regex('_gap')}""")
    private val lead = Regex("""{aw_regex('_lead')}""")
    private val bareCashLead = Regex("""{aw_regex('_bareCashLead')}""")
    private val outWord = Regex("""{aw_regex('_out')}""")
    private val intoWord = Regex("""{aw_regex('_into')}""")
    private val sounds = listOf({', '.join(f'{q(a)} to {q(b)}' for a, b in sounds)})

    fun sound(s: String): String {{
        var t = s.lowercase().replace(Regex("[^a-z0-9]"), "")
        for ((a, b) in sounds) t = t.replace(a, b)
        t = t.replace(Regex("(.)\\\\1+"), "\\$1")
        if (t.length > 4) t = t.replaceFirst(Regex("(?<=[^aiueo])e$|h$"), "")
        return t
    }}

    fun isCash(name: String) = tok.findAll(name.lowercase()).any {{ it.value in cashWords }}

    fun withCash(accounts: List<Pair<String, String>>) =
        if (accounts.isEmpty() || accounts.any {{ isCash(it.second) }}) accounts
        else accounts + (NEW_CASH to "Tunai")

    private class Alias(val word: String, val id: String, val strong: Boolean, val guard: Boolean)

    private fun isPlain(w: String) =
        w in ordinary || w in generic || w in QuickParser.people || QuickParser.isKeyword(w)

    private fun aliases(accounts: List<Pair<String, String>>): List<Alias> {{
        val out = mutableListOf<Alias>()
        val owners = linkedMapOf<String, MutableSet<String>>()
        val weak = linkedMapOf<String, MutableSet<String>>()
        fun MutableMap<String, MutableSet<String>>.put1(w: String, id: String) {{
            getOrPut(w) {{ linkedSetOf() }}.add(id)
        }}
        for ((id, name) in accounts) {{
            val words = tok.findAll(name.lowercase()).map {{ it.value }}.toList()
            if (words.isEmpty()) continue
            val joined = words.joinToString("")
            out.add(Alias(joined, id, true, words.size == 1 && isPlain(joined)))
            for (w in words) if (w.length >= 3 && w !in generic) owners.put1(w, id)
            if (words.any {{ it in cashWords }}) {{
                cashWords.forEach {{ owners.put1(it, id) }}
                cashHeard.forEach {{ weak.put1(it, id) }}
            }}
            for ((k, v) in nicknames) {{
                if (k in words || joined == k || (k.length >= 5 && k in joined)) {{
                    owners.put1(k, id)
                    v.forEach {{ weak.put1(it, id) }}
                }}
            }}
        }}
        for ((w, ids) in owners) if (ids.size == 1) out.add(Alias(w, ids.first(), true, isPlain(w)))
        for ((w, ids) in weak) if (ids.size == 1 && w !in owners) out.add(Alias(w, ids.first(), false, true))
        return out
    }}

    private class Cand(val id: String, val start: Int, val end: Int, val score: Int)

    fun find(text: String, accounts: List<Pair<String, String>>): List<Hit> {{
        if (accounts.isEmpty()) return emptyList()
        val lower = text.lowercase()
        val toks = tok.findAll(lower).toList()
        val names = aliases(accounts)
        val moving = QuickParser.moveVerb.containsMatchIn(lower)
        val cands = mutableListOf<Cand>()
        for (i in toks.indices) {{
            val prepared = i > 0 && toks[i - 1].value in prep
            val amountBefore = afterAmount.containsMatchIn(lower.substring(0, toks[i].range.first))
            val near = prepared || amountBefore
            var joined = ""
            for (j in i until minOf(toks.size, i + 4)) {{
                if (j > i && !gap.containsMatchIn(
                        lower.substring(toks[j - 1].range.last + 1, toks[j].range.first))) break
                joined += toks[j].value
                val end = toks[j].range.last + 1
                if (digitsOnly.matches(toks[j].value) && unitNext.containsMatchIn(lower.substring(end))) break
                val next = toks.getOrNull(j + 1)?.value ?: ""
                val snd = sound(joined)
                val plain = isPlain(joined) || joined in QuickParser.notNames
                for (a in names) {{
                    var score = 0
                    if (joined == a.word) {{
                        if (joined == "cash" && next == "back") continue
                        if (a.guard && a.strong) {{
                            if (joined in ordinary) {{
                                val starts = i == 0 && next == "ke"
                                if (next in notDana || !(near || starts) ||
                                    (amountBefore && !prepared && moving && (next == "dari" || next == "ke"))
                                ) continue
                            }} else if (!prepared) continue
                        }}
                        if (!a.strong && !(near || moving)) continue
                        score = if (a.strong) 1000 else 600
                    }} else if (a.strong && !plain && joined.length >= 3 && a.word.length >= 3) {{
                        val want = sound(a.word)
                        if (snd == want && (want.length >= 4 || near || moving)) score = 400
                        else if (joined.length >= 5 && a.word.length >= 5 && joined[0] == a.word[0] &&
                            !a.guard && near && QuickParser.oneTypo(joined, a.word)) score = 200
                    }}
                    if (score > 0) cands.add(Cand(a.id, toks[i].range.first, end, score + joined.length))
                }}
            }}
        }}
        val picked = mutableListOf<Cand>()
        for (c in cands.sortedWith(compareBy({{ -it.score }}, {{ it.start }}))) {{
            if (picked.none {{ it.id == c.id || (c.start < it.end && it.start < c.end) }}) picked.add(c)
        }}
        picked.sortBy {{ it.start }}
        var limit = 0
        return picked.map {{ p ->
            val before = lower.substring(limit, p.start)
            val l = (lead.find(before) ?: bareCashLead.find(before))?.value ?: ""
            limit = p.end
            Hit(p.id, p.start - l.length, p.end, p.start,
                outWord.containsMatchIn(l), intoWord.containsMatchIn(l), p.score >= 1000)
        }}
    }}

    fun pick(text: String, accounts: List<Pair<String, String>>): Hit? {{
        val all = find(text, accounts)
        return all.firstOrNull {{ it.out }} ?: all.firstOrNull()
    }}

    /** Ganti nama yang salah dengar dengan nama rekeningnya. */
    fun repair(text: String, accounts: List<Pair<String, String>>): String {{
        var out = text
        for (h in find(text, accounts).reversed()) {{
            if (!h.exact) out = out.replaceRange(h.coreStart, h.end, accounts.first {{ it.first == h.id }}.second)
        }}
        return out
    }}

    /** Dari beberapa dugaan mesin suara, ambil yang paling masuk akal. */
    fun best(heard: List<String>, accounts: List<Pair<String, String>>): String? {{
        fun score(t: String): Int {{
            val r = QuickParser.parse(t, false, accounts)
            return (if (r.amount != null) 4 else 0) + (if (r.accountId != null) 2 else 0) +
                (if (r.typeDetected) 1 else 0)
        }}
        return heard.map {{ it.trim() }}.filter {{ it.isNotEmpty() }}.maxByOrNull {{ score(it) }}
    }}
}}
'''
AW_OUT.write_text(aw, encoding='utf-8')
print(f'OK: {len(nick)} sebutan bank -> {AW_OUT.name}')
