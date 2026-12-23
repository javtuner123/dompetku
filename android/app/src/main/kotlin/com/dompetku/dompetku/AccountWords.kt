package com.dompetku.dompetku

// FILE INI DIBUAT OTOMATIS oleh tool/gen_quick_parser_kt.py. Daftar katanya
// dari lib/services/account_words.dart; logikanya ada di templat generator.

/** Mengenali rekening walau salah dengar: "chrome" = Krom, "gope" = GoPay. */
object AccountWords {
    data class Hit(
        val id: String, val start: Int, val end: Int, val coreStart: Int,
        val out: Boolean, val into: Boolean, val exact: Boolean,
    )

    const val NEW_CASH = "__tunai"
    private val cashWords = setOf("tunai", "cash", "kontan", "dompet")
    private val cashHeard = listOf("kes", "kesh", "kas", "cas", "chas", "cast", "kash")
    private val nicknames: Map<String, List<String>> = linkedMapOf(
        "bca" to listOf("bisiei", "becea", "beca", "bece", "bisia", "besea", "bcah"),
        "bri" to listOf("beeri", "berei", "brimo"),
        "bni" to listOf("beeni", "benei", "beenei"),
        "btn" to listOf("beten", "beteen", "beteten"),
        "bsi" to listOf("beesi", "besei", "bisyi", "byond"),
        "mandiri" to listOf("livin", "livinmandiri", "mandri"),
        "gopay" to listOf("gope", "gopai", "gopei", "gopey", "gopi", "kopay", "gopeh"),
        "ovo" to listOf("ofo", "offo", "oppo", "ovu", "obo", "ofoh"),
        "dana" to listOf("dhana", "danah"),
        "shopeepay" to listOf("spay", "sopipay", "shopipay", "sopipei", "sopay", "shopepay"),
        "linkaja" to listOf("lingaja", "lingkaja", "linkaj"),
        "seabank" to listOf("sibank", "cbank", "seabang", "sibang", "siebank", "sebank"),
        "jago" to listOf("jagoan", "jagoh", "jaguh", "jagoo"),
        "jenius" to listOf("genius", "jinius", "jeniyus"),
        "blu" to listOf("blue", "blubca", "bluebca", "bluebisiei"),
        "krom" to listOf("chrome", "crom", "crome", "kromo", "krum", "grom", "krong", "korom", "karom", "kram", "from", "chromebank", "krone", "chrom", "kroom"),
        "neo" to listOf("nio", "neobank", "neocommerce", "niobank"),
        "allo" to listOf("alo", "alobank", "halobank", "hallobank"),
        "saqu" to listOf("saku", "sakku", "banksaku"),
        "superbank" to listOf("superbang", "supabank"),
        "cimb" to listOf("simbi", "cimbniaga", "simb", "niaga", "octo"),
        "danamon" to listOf("danamond", "dinamon"),
        "maybank" to listOf("mebank", "maibank", "meibank"),
        "ocbc" to listOf("osibisi", "nisp", "ocbcnisp", "nyala"),
        "permata" to listOf("permatabank"),
        "astrapay" to listOf("astrapei", "astrape"),
        "isaku" to listOf("aisaku"),
        "bibit" to listOf("bibid", "bibits"),
        "flip" to listOf("plip", "filip"),
    )
    private val generic = setOf("bank", "rekening", "rek", "tabungan", "utama", "pribadi", "gaji", "akun", "kartu", "debit", "kredit", "saving", "savings", "payroll", "my", "ku", "saya", "dan", "digital", "syariah", "mobile", "m", "wallet", "e", "pay", "card", "account", "tahapan", "harian", "biasa", "baru", "lama")
    private val ordinary = setOf("dana", "dompet", "saku", "uang", "tabungan", "line")
    private val prep = setOf("pakai", "pake", "pk", "pakek", "via", "dari", "dr", "lewat", "ke", "di", "dengan", "rekening", "rek", "bank", "akun", "saldo", "up", "topup", "isi", "atm", "kartu", "masuk")
    private val notDana = setOf("darurat", "pensiun", "masuk", "bos", "desa", "sehat", "umum", "talangan", "cadangan", "pendidikan", "nikah", "liburan")

    private val tok = Regex("[a-z0-9]+")
    private val digitsOnly = Regex("^\\d+$")
    private val unitNext = Regex("""^(?:\s*(?:ribu|rb|k|juta|jt|miliar|m)\b|[.,]\d)""")
    private val afterAmount = Regex("""(?:\d|\d\s*(?:ribu|rb|k|juta|jt|miliar|m))\s*$""")
    private val gap = Regex("""^[\s._-]*$""")
    private val lead = Regex("""(?:(?<=\S\s)(?:bayar(?:nya)?|dibayar)\s+)?(?:\b(?:pakai|pake|pakek|pk|via|dari|dr|lewat|ke|di|dengan)\s+(?:(?:rekening|rek|bank|akun|saldo|uang|duit|kartu|atm)\s+)*|\b(?:(?:rekening|rek|bank|akun|saldo|kartu|atm)\s+)+)$""")
    private val bareCashLead = Regex("""(?<=\S\s)(?:bayar(?:nya)?|dibayar)\s+$""")
    private val outWord = Regex("""\b(?:dari|dr|pakai|pake|pakek|pk|via|lewat|dengan)\b""")
    private val intoWord = Regex("""\bke\b""")
    private val sounds = listOf("sh" to "s", "sy" to "s", "ch" to "k", "ph" to "f", "ck" to "k", "dj" to "j", "oo" to "u", "oe" to "u", "ee" to "i", "ea" to "i", "ay" to "e", "ai" to "e", "ey" to "e", "ei" to "e", "c" to "k", "q" to "k", "x" to "ks", "v" to "f", "z" to "s", "y" to "i")

    fun sound(s: String): String {
        var t = s.lowercase().replace(Regex("[^a-z0-9]"), "")
        for ((a, b) in sounds) t = t.replace(a, b)
        t = t.replace(Regex("(.)\\1+"), "\$1")
        if (t.length > 4) t = t.replaceFirst(Regex("(?<=[^aiueo])e$|h$"), "")
        return t
    }

    fun isCash(name: String) = tok.findAll(name.lowercase()).any { it.value in cashWords }

    fun withCash(accounts: List<Pair<String, String>>) =
        if (accounts.isEmpty() || accounts.any { isCash(it.second) }) accounts
        else accounts + (NEW_CASH to "Tunai")

    private class Alias(val word: String, val id: String, val strong: Boolean, val guard: Boolean)

    private fun isPlain(w: String) =
        w in ordinary || w in generic || w in QuickParser.people || QuickParser.isKeyword(w)

    private fun aliases(accounts: List<Pair<String, String>>): List<Alias> {
        val out = mutableListOf<Alias>()
        val owners = linkedMapOf<String, MutableSet<String>>()
        val weak = linkedMapOf<String, MutableSet<String>>()
        fun MutableMap<String, MutableSet<String>>.put1(w: String, id: String) {
            getOrPut(w) { linkedSetOf() }.add(id)
        }
        for ((id, name) in accounts) {
            val words = tok.findAll(name.lowercase()).map { it.value }.toList()
            if (words.isEmpty()) continue
            val joined = words.joinToString("")
            out.add(Alias(joined, id, true, words.size == 1 && isPlain(joined)))
            for (w in words) if (w.length >= 3 && w !in generic) owners.put1(w, id)
            if (words.any { it in cashWords }) {
                cashWords.forEach { owners.put1(it, id) }
                cashHeard.forEach { weak.put1(it, id) }
            }
            for ((k, v) in nicknames) {
                if (k in words || joined == k || (k.length >= 5 && k in joined)) {
                    owners.put1(k, id)
                    v.forEach { weak.put1(it, id) }
                }
            }
        }
        for ((w, ids) in owners) if (ids.size == 1) out.add(Alias(w, ids.first(), true, isPlain(w)))
        for ((w, ids) in weak) if (ids.size == 1 && w !in owners) out.add(Alias(w, ids.first(), false, true))
        return out
    }

    private class Cand(val id: String, val start: Int, val end: Int, val score: Int)

    fun find(text: String, accounts: List<Pair<String, String>>): List<Hit> {
        if (accounts.isEmpty()) return emptyList()
        val lower = text.lowercase()
        val toks = tok.findAll(lower).toList()
        val names = aliases(accounts)
        val moving = QuickParser.moveVerb.containsMatchIn(lower)
        val cands = mutableListOf<Cand>()
        for (i in toks.indices) {
            val prepared = i > 0 && toks[i - 1].value in prep
            val amountBefore = afterAmount.containsMatchIn(lower.substring(0, toks[i].range.first))
            val near = prepared || amountBefore
            var joined = ""
            for (j in i until minOf(toks.size, i + 4)) {
                if (j > i && !gap.containsMatchIn(
                        lower.substring(toks[j - 1].range.last + 1, toks[j].range.first))) break
                joined += toks[j].value
                val end = toks[j].range.last + 1
                if (digitsOnly.matches(toks[j].value) && unitNext.containsMatchIn(lower.substring(end))) break
                val next = toks.getOrNull(j + 1)?.value ?: ""
                val snd = sound(joined)
                val plain = isPlain(joined) || joined in QuickParser.notNames
                for (a in names) {
                    var score = 0
                    if (joined == a.word) {
                        if (joined == "cash" && next == "back") continue
                        if (a.guard && a.strong) {
                            if (joined in ordinary) {
                                val starts = i == 0 && next == "ke"
                                if (next in notDana || !(near || starts) ||
                                    (amountBefore && !prepared && moving && (next == "dari" || next == "ke"))
                                ) continue
                            } else if (!prepared) continue
                        }
                        if (!a.strong && !(near || moving)) continue
                        score = if (a.strong) 1000 else 600
                    } else if (a.strong && !plain && joined.length >= 3 && a.word.length >= 3) {
                        val want = sound(a.word)
                        if (snd == want && (want.length >= 4 || near || moving)) score = 400
                        else if (joined.length >= 5 && a.word.length >= 5 && joined[0] == a.word[0] &&
                            !a.guard && near && QuickParser.oneTypo(joined, a.word)) score = 200
                    }
                    if (score > 0) cands.add(Cand(a.id, toks[i].range.first, end, score + joined.length))
                }
            }
        }
        val picked = mutableListOf<Cand>()
        for (c in cands.sortedWith(compareBy({ -it.score }, { it.start }))) {
            if (picked.none { it.id == c.id || (c.start < it.end && it.start < c.end) }) picked.add(c)
        }
        picked.sortBy { it.start }
        var limit = 0
        return picked.map { p ->
            val before = lower.substring(limit, p.start)
            val l = (lead.find(before) ?: bareCashLead.find(before))?.value ?: ""
            limit = p.end
            Hit(p.id, p.start - l.length, p.end, p.start,
                outWord.containsMatchIn(l), intoWord.containsMatchIn(l), p.score >= 1000)
        }
    }

    fun pick(text: String, accounts: List<Pair<String, String>>): Hit? {
        val all = find(text, accounts)
        return all.firstOrNull { it.out } ?: all.firstOrNull()
    }

    /** Ganti nama yang salah dengar dengan nama rekeningnya. */
    fun repair(text: String, accounts: List<Pair<String, String>>): String {
        var out = text
        for (h in find(text, accounts).reversed()) {
            if (!h.exact) out = out.replaceRange(h.coreStart, h.end, accounts.first { it.first == h.id }.second)
        }
        return out
    }

    /** Dari beberapa dugaan mesin suara, ambil yang paling masuk akal. */
    fun best(heard: List<String>, accounts: List<Pair<String, String>>): String? {
        fun score(t: String): Int {
            val r = QuickParser.parse(t, false, accounts)
            return (if (r.amount != null) 4 else 0) + (if (r.accountId != null) 2 else 0) +
                (if (r.typeDetected) 1 else 0)
        }
        return heard.map { it.trim() }.filter { it.isNotEmpty() }.maxByOrNull { score(it) }
    }
}
