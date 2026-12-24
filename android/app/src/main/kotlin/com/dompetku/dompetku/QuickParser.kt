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
        /** Menyebut cash/tunai, tetapi belum ada rekening tunai. */
        val newCash: Boolean,
        /** Catatan sebelum kata "makan/beli/..." di depannya dibuang. */
        val said: String,
    ) {
        fun categoryFor(income: Boolean) = if (income) incomeCategory else expenseCategory
    }

    /** Koreksi kategori dari user (lihat LearnedWords di Dart). */
    data class Learned(
        val words: List<String>,
        val category: String,
        val income: Boolean,
        val fixType: Boolean,
        val strong: Boolean,
    )

    var learned: List<Learned> = emptyList()

    private fun findLearned(lower: String, known: Boolean): Learned? {
        if (learned.isEmpty()) return null
        val said = Regex("[a-z]+").findAll(lower).map { it.value }.toSet()
        var best: Learned? = null
        var bestHits = 0
        for (e in learned) {
            val hits = e.words.count { it in said || it + "nya" in said }
            val ok = if (e.strong) hits == e.words.size
                else !known && hits > 0 && hits * 2 >= e.words.size
            if (ok && hits >= bestHits) { best = e; bestHits = hits }
        }
        return best
    }

    val expenseKeywords: Map<String, List<String>> = linkedMapOf(
        "transport" to listOf("isi bensin", "bensin", "pertalite", "pertamax", "solar", "bbm", "spbu", "parkir", "tol", "e-toll", "etoll", "ojol", "ojek", "gojek", "goride", "gocar", "grab", "grabbike", "grabcar", "maxim", "indriver", "taksi", "taxi", "bus", "busway", "transjakarta", "krl", "mrt", "lrt", "kereta", "commuter", "angkot", "pesawat", "tiket pesawat", "travel", "bengkel", "servis motor", "service motor", "servis mobil", "ganti oli", "oli", "cuci motor", "cuci mobil", "ban", "transport", "kendaraan", "mobil", "motor", "sepeda motor", "sepeda", "servis", "service", "servis kendaraan", "service kendaraan", "tune up", "turun mesin", "sparepart", "spare part", "onderdil", "aki", "kampas rem", "rem", "tambal ban", "ganti ban", "velg", "helm", "spion", "stnk", "pajak motor", "pajak mobil", "pajak kendaraan", "perpanjang sim", "bikin sim", "tilang", "derek", "cuci kendaraan", "steam motor", "salon mobil", "bahan bakar", "cas mobil", "spklu", "e-money", "emoney", "kartu tol", "flazz", "brizzi", "tapcash", "blue bird", "bluebird", "gosend", "ongkos", "damri", "kapal", "feri", "ferry", "bajaj", "becak", "tiket kereta", "tiket bus", "tiket kapal", "whoosh", "bagasi", "rental mobil", "sewa mobil", "sewa motor", "spooring", "balancing", "tambal", "jas hujan", "parkiran", "pertamini", "isi angin", "angin ban", "oli mesin", "ganti kampas", "kampas", "busi", "rantai motor", "gir", "karburator", "cuci helm", "ojek pangkalan", "zendo", "nebeng", "tebengan", "shuttle", "bus malam", "terminal", "bandara", "stasiun", "kereta cepat", "lion air", "garuda", "citilink", "airasia", "batik air", "parkir motor", "parkir mobil", "parkir inap", "valet", "tilang elektronik", "kir", "sim", "bpkb", "balik nama", "towing", "charger mobil"),
        "makan" to listOf("makan", "sarapan", "makan siang", "makan malam", "nasi", "ayam", "bakso", "mie", "mi ayam", "soto", "warteg", "padang", "gofood", "grabfood", "shopeefood", "resto", "restoran", "lunch", "dinner", "breakfast", "sate", "pecel", "martabak", "pizza", "burger", "mcd", "kfc", "katering", "catering", "lauk", "sayur", "beras", "telur", "buah", "seafood", "geprek", "nasgor", "nasi goreng", "rendang", "warung", "nasi padang", "nasi uduk", "nasi kuning", "bubur", "lontong", "ketoprak", "gado gado", "gado-gado", "siomay", "batagor", "dimsum", "mie ayam", "indomie", "bakmi", "kwetiau", "bihun", "pempek", "rawon", "gudeg", "sop", "sup", "ikan", "daging", "tahu", "tempe", "cabai", "cabe", "bawang", "minyak goreng", "telor", "bumbu", "sambal", "lele", "bebek", "kebab", "ramen", "sushi", "steak", "bekal", "buka puasa", "bukber", "sahur", "takjil", "angkringan", "food court", "foodcourt", "kantin", "hokben", "richeese", "solaria", "sembako", "pasar", "dapur", "mcdonald", "dominos", "makanan", "molen", "risol", "risoles", "pastel", "lumpia", "lemper", "arem-arem", "bakwan", "tahu isi", "tahu bulat", "tahu walik", "tempe mendoan", "mendoan", "gacoan", "mie gacoan", "wingstop", "chicken", "ayam geprek", "ayam bakar", "ayam goreng", "nasi bakar", "nasi campur", "nasi box", "nasi kotak", "nasi rames", "nasi liwet", "nasi pecel", "nasi telur", "mi goreng", "mie goreng", "mi rebus", "mie rebus", "mi instan", "mie instan", "capcay", "fuyunghai", "cah kangkung", "kangkung", "opor", "gulai", "gule", "semur", "tongseng", "tengkleng", "sate padang", "coto", "konro", "papeda", "pindang", "sosis", "nugget", "kornet", "sarden", "kentang", "spaghetti", "pasta", "sandwich", "salad", "udang", "cumi", "kepiting", "kerang", "gurame", "bandeng", "asin", "marugame", "yoshinoya", "sushi tei", "burger king", "carls jr", "texas", "recheese", "a&w", "warteg bahari", "warmindo", "burjo", "rumah makan", "makan bareng", "prasmanan", "santap", "maksi", "brunch", "bento", "onigiri", "udon", "gyoza", "bulgogi", "tteokbokki", "toppoki", "shabu", "suki", "barbeque", "bbq", "grill", "pepes", "botok", "urap", "lalapan", "sayuran", "tomat", "wortel", "kol", "bayam", "tepung", "gula", "garam", "kecap", "saus", "mentega", "keju"),
        "kopi" to listOf("kopi", "coffee", "starbucks", "janji jiwa", "kopi kenangan", "latte", "boba", "es teh", "teh", "jajan", "snack", "cemilan", "camilan", "gorengan", "roti", "kue", "es krim", "chatime", "mixue", "minum", "ngopi", "warkop", "kafe", "cafe", "cappuccino", "americano", "matcha", "thai tea", "jus", "es buah", "es jeruk", "susu", "air mineral", "air minum", "aqua", "minuman", "donat", "jco", "dunkin", "kopken", "seblak", "cireng", "cilok", "pisang goreng", "keripik", "permen", "coklat", "cokelat", "cake", "croissant", "rokok", "vape", "pisang molen", "risoles mayo", "cimol", "basreng", "makaroni", "cuanki", "corndog", "takoyaki", "odading", "cakwe", "onde-onde", "klepon", "kue lapis", "bolu", "brownies", "puding", "dessert", "gelato", "ice cream", "es campur", "es doger", "es cendol", "cendol", "dawet", "es kelapa", "kelapa muda", "es kopi", "kopi susu", "espresso", "mocha", "caramel", "teh botol", "teh pucuk", "es teh manis", "milk tea", "bubble tea", "yakult", "teh kotak", "sprite", "coca cola", "cola", "fanta", "pocari", "soda", "sirup", "chiki", "biskuit", "wafer", "kacang", "kuaci", "popcorn", "rujak", "asinan", "manisan", "kerupuk", "peyek", "martabak mini", "cireng rujak", "tteokpokki", "fore", "tomoro", "point coffee", "kopi tuku", "excelso", "esteh indonesia", "kfc coffee", "nyemil", "ngemil", "rokok elektrik", "liquid", "korek", "sampoerna", "marlboro", "djarum"),
        "belanja" to listOf("belanja", "shopee", "tokopedia", "lazada", "tiktok shop", "blibli", "indomaret", "alfamart", "supermarket", "minimarket", "baju", "kaos", "celana", "sepatu", "sandal", "tas", "jaket", "skincare", "kosmetik", "makeup", "sabun", "sampo", "shampo", "odol", "detergen", "tisu", "perabot", "elektronik", "charger", "casing", "headset", "popok", "pampers", "tisu basah", "pembalut", "parfum", "minyak wangi", "deodoran", "sikat gigi", "pasta gigi", "sunscreen", "lipstik", "bedak", "kerudung", "hijab", "jilbab", "gamis", "kemeja", "dress", "daster", "topi", "jam tangan", "koper", "ransel", "kacamata", "gelang", "kalung", "cincin", "perhiasan", "handphone", "hape", "hp", "laptop", "mouse", "keyboard", "kabel", "powerbank", "earphone", "speaker", "tv", "kulkas", "mesin cuci", "kipas angin", "setrika", "blender", "rice cooker", "panci", "ember", "sapu", "sprei", "seprai", "bantal", "kasur", "lemari", "meja", "kursi", "lampu", "gorden", "tanaman", "semen", "bahan bangunan", "renovasi", "tukang", "makanan kucing", "makanan anjing", "makanan ikan", "makanan burung", "pasir kucing", "kucing", "anjing", "grooming", "dokter hewan", "mainan", "paket", "cod", "ongkir", "jne", "jnt", "sicepat", "anteraja", "zalora", "uniqlo", "miniso", "ikea", "informa", "hypermart", "superindo", "transmart", "potong rambut", "cukur", "pangkas rambut", "barbershop", "salon", "creambath", "jahit", "permak", "servis hp", "service hp", "servis laptop", "service laptop", "kado diri", "baju anak", "daleman", "kaos kaki", "celana dalam", "bra", "beha", "sarung", "mukena", "peci", "sajadah", "ikat pinggang", "dompet", "sepatu olahraga", "sneakers", "sendal", "jeans", "sweater", "hoodie", "rok", "blouse", "toner", "serum", "moisturizer", "facial wash", "sabun muka", "shampoo", "conditioner", "sabun cuci", "pewangi", "rinso", "sunlight", "tissue", "kapas", "cotton bud", "gunting", "piring", "gelas", "sendok", "wajan", "kompor", "dispenser", "galon kosong", "magicom", "rice box", "tupperware", "botol minum", "tumbler", "payung", "baterai", "senter", "colokan", "stop kontak", "lem", "paku", "cat tembok", "kunci", "gembok", "kasir", "tablet", "ipad", "iphone", "samsung", "xiaomi", "smartwatch", "flashdisk", "harddisk", "ssd", "monitor", "printer", "tinta printer", "kamera", "tripod", "sheglam", "wardah", "skintific", "guardian", "watsons", "mr diy", "ace hardware", "matahari", "ramayana", "hnm", "h&m", "thrift", "preloved", "lotte", "yogya", "griya", "circle k", "alfamidi", "lawson", "family mart", "warung kelontong", "kelontong", "potong kuku", "cat rambut", "smoothing", "manicure", "laundry sepatu", "cuci sepatu", "vaksin kucing", "whiskas", "royal canin", "tanaman hias", "pupuk", "pot bunga", "buket"),
        "tagihan" to listOf("listrik", "pln", "token listrik", "token", "pdam", "air pdam", "wifi", "internet", "indihome", "pulsa", "kuota", "paket data", "bpjs", "cicilan", "kredit", "angsuran", "paylater", "kos", "kost", "sewa", "kontrakan", "asuransi", "pajak", "iuran", "gas", "elpiji", "lpg", "galon", "tagihan", "laundry", "bayar air", "paket internet", "telkomsel", "smartfren", "biznet", "first media", "kpr", "dp rumah", "uang kos", "kosan", "ipl", "uang keamanan", "uang kebersihan", "sampah", "pbb", "pajak bumi", "admin", "biaya admin", "biaya transfer", "denda", "materai", "meterai", "notaris", "icloud", "google one", "langganan", "domain", "hosting", "canva", "cuci baju", "laundri", "londri", "servis ac", "service ac", "cuci ac", "spaylater", "kredivo", "akulaku", "cicil", "nyicil", "pinjol", "token pln", "bayar pln", "air minum isi ulang", "isi ulang galon", "isi galon", "air galon", "myrepublic", "iconnet", "oxygen", "cbn", "orbit", "by u", "byu", "telkom", "indosat", "im3", "axis", "xl", "paketan", "kuotaan", "isi pulsa", "beli pulsa", "voucher internet", "iuran rt", "iuran warga", "kas rt", "kas kelas", "uang kas", "parkir bulanan", "sewa kos", "sewa rumah", "bayar kos", "bayar kontrakan", "cicilan motor", "cicilan mobil", "cicilan rumah", "cicilan hp", "kartu kredit", "bayar cc", "home credit", "shopee paylater", "gopaylater", "gopay later", "adira", "fif", "baf", "bunga pinjaman", "premi", "prudential", "bpjs kesehatan", "bpjs ketenagakerjaan", "chatgpt", "google drive", "google storage", "microsoft", "adobe", "capcut", "pajak rumah", "administrasi", "biaya layanan"),
        "hiburan" to listOf("nonton", "bioskop", "cgv", "xxi", "netflix", "spotify", "youtube premium", "disney", "game", "top up", "topup", "steam", "konser", "karaoke", "liburan", "wisata", "hotel", "staycation", "nongkrong", "main", "hiburan", "tiket", "tiket konser", "tiket masuk", "tiket nonton", "tiket bioskop", "vidio", "viu", "wetv", "iqiyi", "hbo", "prime video", "mobile legends", "diamond", "robux", "roblox", "voucher game", "playstation", "billiard", "biliar", "bowling", "futsal", "badminton", "mini soccer", "padel", "renang", "camping", "pantai", "dufan", "timezone", "kebun binatang", "museum", "villa", "penginapan", "airbnb", "traveloka", "oleh-oleh", "oleh oleh", "komik", "novel", "mancing", "hobi", "pijat", "pijit", "spa", "refleksi", "nobar", "sewa lapangan", "lapangan", "tiket bola", "bola", "basket", "tenis", "golf", "gokart", "waterpark", "waterboom", "kolam renang", "berenang", "ancol", "taman mini", "tmii", "taman safari", "snorkeling", "diving", "hiking", "naik gunung", "mendaki", "pendakian", "sewa tenda", "tenda", "glamping", "jalan-jalan", "jalan jalan", "healing", "piknik", "mudik", "clubbing", "bar", "bir", "party", "pesta", "festival", "pameran", "teater", "photobox", "foto studio", "studio foto", "escape room", "warnet", "rental ps", "ps5", "nintendo", "genshin", "free fire", "pubg", "valorant", "gacha", "weekly pass", "mabar", "langganan netflix", "youtube", "bstation", "catchplay", "apple music", "joox", "webtoon", "kuteks", "mainan game", "action figure", "lego", "puzzle", "kartu pokemon", "sauna", "massage", "kerokan", "bekam"),
        "kesehatan" to listOf("obat", "apotek", "apotik", "dokter", "rumah sakit", "klinik", "vitamin", "periksa", "dokter gigi", "cek darah", "lab", "masker", "gym", "fitness", "kesehatan", "berobat", "rs", "puskesmas", "bidan", "usg", "imunisasi", "vaksin", "tes lab", "rontgen", "rawat inap", "operasi", "behel", "scaling", "cabut gigi", "tambal gigi", "softlens", "minyak kayu putih", "tolak angin", "paracetamol", "panadol", "plester", "jamu", "suplemen", "psikolog", "terapi", "optik", "yoga", "pilates", "obat batuk", "obat pusing", "obat maag", "promag", "bodrex", "paramex", "komix", "antangin", "betadine", "hansaplast", "perban", "salep", "balsem", "koyo", "freshcare", "insto", "tetes mata", "antibiotik", "rawat jalan", "igd", "ugd", "kontrol dokter", "konsultasi dokter", "halodoc", "alodokter", "medical check up", "mcu", "cek gula", "cek kolesterol", "fisioterapi", "akupuntur", "khitan", "sunat", "melahirkan", "persalinan", "kontrasepsi", "kb", "test pack", "testpack", "alat kesehatan", "tensimeter", "termometer", "kursi roda", "kacamata minus", "protein", "whey", "zumba", "membership gym", "multivitamin", "minyak telon", "minyak angin", "kayu putih"),
        "pendidikan" to listOf("buku", "kursus", "les", "kuliah", "spp", "sekolah", "ukt", "seminar", "kelas", "udemy", "course", "fotokopi", "print", "alat tulis", "pendidikan", "bimbel", "uang sekolah", "uang kuliah", "semesteran", "wisuda", "skripsi", "sertifikasi", "toefl", "ielts", "bootcamp", "workshop", "pelatihan", "training", "seragam", "pensil", "pulpen", "bolpen", "photocopy", "foto copy", "fotocopy", "ngeprint", "jilid", "ujian", "daftar ulang", "paud", "pesantren", "ngaji", "buku tulis", "buku pelajaran", "lks", "tas sekolah", "sepatu sekolah", "uang gedung", "uang pangkal", "uang semester", "uang ujian", "uang praktikum", "praktikum", "kkn", "ppl", "magang", "laminating", "scan", "ebook", "e-book", "gramedia", "zenius", "ruangguru", "quipper", "coursera", "skillshare", "duolingo", "les privat", "les renang", "les musik", "les inggris", "kursus mengemudi", "mengaji", "tpa", "tk", "penggaris", "penghapus", "spidol", "binder", "map", "kertas", "hvs", "study tour", "karyawisata", "ekskul", "pramuka"),
        "keluarga" to listOf("orang tua", "ortu", "ibu", "bapak", "ayah", "mama", "papa", "adik", "kakak", "anak", "istri", "suami", "keluarga", "kado", "hadiah", "sumbangan", "zakat", "sedekah", "infaq", "infak", "kondangan", "amplop", "arisan", "donasi", "mamah", "emak", "bunda", "abah", "nenek", "kakek", "mertua", "ponakan", "keponakan", "sepupu", "susu anak", "susu bayi", "uang bulanan", "nafkah", "pembantu", "pengasuh", "qurban", "kurban", "aqiqah", "akikah", "takziah", "pengamen", "pengemis", "angpao", "angpau", "santunan", "wakaf", "perpuluhan", "kolekte", "jajan anak", "uang jajan anak", "pacar", "buat ibu", "buat bapak", "uang ibu", "uang bapak", "uang belanja istri", "uang saku", "uang saku anak", "jajan adik", "susu formula", "sufor", "mpasi", "perlengkapan bayi", "stroller", "bayi", "popok anak", "baby sitter", "babysitter", "art", "asisten rumah tangga", "kondangan nikah", "nikahan", "sumbangan nikah", "uang duka", "melayat", "layat", "jenguk", "besuk", "parsel", "hampers", "thr keluarga", "thr ponakan", "fitrah", "zakat fitrah", "zakat mal", "fidyah", "infaq masjid", "kotak amal", "masjid", "gereja", "persembahan", "sesajen", "yatim", "panti", "bantuan", "kitabisa", "tasyakuran", "syukuran", "selamatan", "tahlilan", "ulang tahun", "kue ulang tahun", "gebetan", "kencan"),
    )

    val incomeKeywords: Map<String, List<String>> = linkedMapOf(
        "gaji" to listOf("gaji", "gajian", "salary", "thr", "upah", "lembur", "uang lembur", "tunjangan", "payroll", "gaji pokok", "gaji bulanan", "gaji mingguan", "gaji harian", "uang makan kantor", "uang transport kantor", "uang dinas", "sppd", "rapel", "pesangon", "dana pensiun", "gaji ke 13", "gaji 13"),
        "freelance" to listOf("freelance", "proyek", "project", "fee", "honor", "klien", "client", "job", "side job", "ngajar", "honorarium", "bayaran", "bayaran proyek", "dp proyek", "pelunasan proyek", "orderan", "endorse", "endorsement", "adsense", "narasumber", "ngelesin", "job foto", "hasil ngojek", "narik ojol", "hasil ojol", "borongan"),
        "bonus" to listOf("bonus", "insentif", "komisi", "reward", "tip", "tips", "hadiah lomba", "uang kaget", "menang lomba", "hadiah undian", "giveaway", "give away", "doorprize", "bonus tahunan", "bonus target"),
        "investasi" to listOf("dividen", "bunga", "investasi", "saham", "reksadana", "profit", "cuan", "untung", "crypto", "kripto", "kupon", "deposito", "bagi hasil", "capital gain", "sbn", "obligasi", "imbal hasil", "reksa dana", "jual saham", "jual emas", "bunga bank", "bunga deposito", "staking", "trading"),
        "masuk_lain" to listOf("refund", "cashback", "jual", "jualan", "penjualan", "pemasukan", "kembalian", "pinjaman masuk", "warisan", "hasil jual", "kiriman", "transferan", "sisa uang", "uang kembali", "balikan uang", "refund shopee", "uang sewa", "hasil sewa", "hasil panen", "hasil dagang", "omzet", "omset", "bansos", "blt", "beasiswa", "uang saku dari", "klaim asuransi", "jual motor", "jual hp", "jual barang"),
    )

    /** Kamus yang dipakai: bawaan ditambah kata dari assets/words.json. */
    private var exp1 = expenseKeywords
    private var inc1 = incomeKeywords

    /** Tambahkan kata. Yang sudah ada di kategori lain dipindahkan. */
    fun extend(expense: Map<String, List<String>>, income: Map<String, List<String>>) {
        val moved = (expense.values + income.values).flatten().toSet()
        fun join(base: Map<String, List<String>>, more: Map<String, List<String>>) =
            if (moved.isEmpty()) base
            else (base.keys + more.keys).associateWith { k ->
                (base[k] ?: emptyList()).filter { it !in moved } + (more[k] ?: emptyList())
            }
        exp1 = join(expenseKeywords, expense)
        inc1 = join(incomeKeywords, income)
    }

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
        "kasihin" to "keluarga",
        "ngasihin" to "keluarga",
        "sedekahin" to "keluarga",
        "jajanin" to "keluarga",
        "byr" to "",
        "membayar" to "",
        "bayarkan" to "",
        "membeli" to "",
        "belikan" to "",
        "pesan" to "",
        "pesen" to "",
        "order" to "",
        "checkout" to "",
        "kena" to "",
        "dipotong" to "",
        "kepotong" to "",
        "hilang" to "",
        "transferin ke" to "",
        "trf ke" to "",
        "ngirim ke" to "",
        "ngeluarin" to "",
        "keluarin" to "",
    )

    /** Kata kerja menerima -> pemasukan. */
    val incomeVerbs: List<String> = listOf("dapat", "dapet", "terima", "diterima", "nerima", "dikasih", "dikasi", "diberi", "dikirim", "ditransfer", "transfer masuk", "tf masuk", "cair", "dibayar", "dibayarin", "ditraktir", "dapetin", "menerima", "dikirimin", "dikirimi", "ditransferin", "ditf", "dikasihin", "menang", "terjual", "kejual", "laku", "diganti", "reimburse", "nemu", "pencairan", "uang masuk", "duit masuk", "dana masuk", "gaji masuk")

    val people = setOf("ibu", "mama", "mamah", "mami", "emak", "bunda", "bapak", "papa", "papah", "ayah", "abah", "kakak", "adik", "adek", "abang", "om", "tante", "paman", "bibi", "nenek", "kakek", "istri", "suami", "anak", "pacar", "mertua", "ponakan", "keponakan", "sepupu", "ortu", "teman", "temen", "kawan", "sahabat", "saudara", "bos", "atasan", "kantor", "klien", "client", "pelanggan", "pembeli", "customer", "tetangga", "orang")
    val notNames = setOf("aku", "saya", "gue", "gw", "gua", "kami", "kita", "mau", "buat", "untuk", "beli", "bayar", "uang", "duit", "dana", "total", "biaya", "habis", "lupa", "lagi", "juga", "ini", "itu", "yang", "di", "ke", "dari", "pakai", "minta", "tolong", "catat", "hari", "sama", "dengan", "terima", "dapat", "masuk", "keluar", "pulang", "pergi", "online", "bank", "atm", "rekening", "saldo", "pindah", "sudah", "udah", "abis", "baru", "barusan", "tadi")
    private val sender = Regex("""^(?:(?:tadi|barusan|si|ada|alhamdulillah|eh|dan|terus|yang|pak|bu|mas|mbak|bang|kak)\s+)*((?:[a-z]+\s+){1,3}?)(?:(?:baru|barusan|udah|sudah|habis|abis|tadi)\s+)*(transfer|tf|trf|nransfer|ngetransfer|transferin|kirim|ngirim|kirimin|ngirimin|kasih|ngasih|kasi|ngasi|beri|memberi|bayar)\b(.*)$""")
    private val toOther = Regex("""\b(?:ke|kepada)\s+(?!(?:aku|saya|gue|gw|rekening|sini)\b)[a-z]""")
    private val moneyFrom = Regex("""\b(?:uang|duit|kiriman|transferan|titipan|jatah|angpao|angpau|hadiah|kado|sangu)\b.*\bdari\s+[a-z]""")
    private val comesIn = Regex("""\bmasuk(?:\s*$|\s+(?:rp|\d))""")
    private val lead = Regex("""^(?:(?:eh+|em+|hm+|anu|oke|ok|halo|hai|nah|tolong|coba|catat(?:kan|in)?|catet(?:in)?|dan|terus|trus|jadi|ya|aku|saya|gue|gw|tadi|baru|habis|abis|sudah|udah|buat|untuk)\s+)+(?=\S)""", RegexOption.IGNORE_CASE)
    private val plainVerb = Regex("""\b(?:makan|minum|jajan|belanja|beli|bayar)\b""")
    private val noteVerb = Regex("""^(?:makan|minum|jajan|belanja|beli(?:in|kan)?|membeli|bayar(?:in|kan)?|byr|membayar)\s+(?!(?:siang|malam|pagi|sore|sahur|sama|bareng|bersama|berdua|bertiga|berempat|rame|ramai|di|ke|dari|dengan|untuk|buat|lagi|bulanan|mingguan|harian|online|besar|enak|utang|hutang|cicilan|orang|dan|\d)\b)(?=[a-z]{2,})""", RegexOption.IGNORE_CASE)
    val moveVerb = Regex("""\b(?:transfer|tf|trf|nransfer|pindah(?:in|kan)?|mindah(?:in|kan)|memindahkan|mutasi|oper|alih(?:in|kan)|geser|kirim|top ?up|isi|setor|nyetor|tarik|narik|masukin|simpan)\b""", RegexOption.IGNORE_CASE)
    private val tail = Regex("""(?:\s+(?:dong|ya|deh|nih|sih|aja|pakai|pake|via|dari|lewat|ke|di|sebesar|seharga|senilai|harganya|totalnya))+$""", RegexOption.IGNORE_CASE)

    fun isKeyword(w: String) =
        exp1.values.any { w in it } || inc1.values.any { w in it }

    /** "ibu transfer 200 ribu", "uang jajan dari ibu": uangnya datang ke kita. */
    private fun isIncoming(lower: String, paying: Boolean, thing: Boolean): Boolean {
        val m = sender.find(lower)
        if (m != null) {
            val who = m.groupValues[1].trim().split(" ")
            val known = who.first() in people
            val rest = m.groupValues[3]
            val next = Regex("[a-z]+").find(rest)?.value ?: ""
            val name = known || who.all { it.length > 2 && it !in notNames && !isKeyword(it) }
            if (name && !toOther.containsMatchIn(rest) && next !in people) {
                if (m.groupValues[2] != "bayar") return true
                if (known && match(rest, exp1) == null) return true
            }
        }
        if (paying) return false
        if (moneyFrom.containsMatchIn(lower)) return true
        return !thing && comesIn.containsMatchIn(lower)
    }

    /** Bentuk lain dan salah dengar: "bensinnya", "parkiran", "bengsin". */
    private fun loose(lower: String, dict: Map<String, List<String>>): Pair<String, Int>? {
        for (m in Regex("[a-z]{5,}").findAll(lower)) {
            val w = m.value
            if (w in people || w in notNames) continue
            val forms = listOf("nya", "kan", "an", "in", "ku")
                .filter { w.endsWith(it) && w.length - it.length >= 3 }
                .map { w.dropLast(it.length) }
            for ((k, kws) in dict) if (forms.any { it in kws }) return k to m.range.first
            if (w.length < 6) continue
            for ((k, kws) in dict) for (kw in kws) {
                if (kw.length >= 5 && kw[0] == w[0] && oneTypo(kw, w)) return k to m.range.first
            }
        }
        return null
    }

    fun oneTypo(a: String, b: String): Boolean {
        if (kotlin.math.abs(a.length - b.length) > 1) return false
        val i = a.commonPrefixWith(b).length
        val x = a.substring(i)
        val y = b.substring(i)
        if (x.isEmpty() || y.isEmpty()) return true
        return x.drop(1) == y.drop(1) || x.drop(1) == y || x == y.drop(1)
    }

    private val shares = mapOf("berdua" to 2, "bertiga" to 3, "berempat" to 4, "berlima" to 5, "berenam" to 6)

    /** "2 x 15 ribu", "3 kopi masing-masing 20 ribu", "150 ribu dibagi 3". */
    private fun scaled(amount: Long, before: String, after: String): Long {
        val all = "$before $after"
        val div = Regex("""\b(?:dibagi|di bagi|bagi|patungan)\s+(\d{1,2}|berdua|bertiga|berempat|berlima|berenam)\b(?!\s*(?:ribu|rb|juta|jt))""").find(all)
        if (div != null) {
            val n = shares[div.groupValues[1]] ?: div.groupValues[1].toIntOrNull() ?: 1
            return if (n >= 2) Math.round(amount.toDouble() / n) else amount
        }
        val mul = Regex("""(?:^|\s)(\d{1,2})\s*(?:x|kali|@)\s*$""").find(before)
            ?: Regex("""^\s*(?:x|kali)\s*(\d{1,2})\b""").find(after)
            ?: if (Regex("""\b(?:masing[- ]masing|satunya|satuannya|per (?:orang|porsi|bungkus|gelas|buah|biji))\b""").containsMatchIn(all))
                Regex("""(?:^|\s)(\d{1,2})(?=\s+[a-z])""").find(all) else null
        val n = mul?.groupValues?.get(1)?.toIntOrNull() ?: 1
        return if (n >= 1) amount * n else amount
    }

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

        // ---- Rekening ----
        var accountId: String? = null
        val found = AccountWords.pick(text, AccountWords.withCash(accounts))
        val newCash = found?.id == AccountWords.NEW_CASH
        if (found != null) {
            if (!newCash) accountId = found.id
            text = (text.substring(0, found.start) + " " + text.substring(found.end)).trim()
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
        used?.let { u ->
            amount = amount?.let { scaled(it, lower.substring(0, u.range.first), lower.substring(u.range.last + 1)) }
        }
        if (amount != null && (amount <= 0 || amount > 1_000_000_000_000L)) amount = null

        // ---- Tipe & kategori ----
        var income = defaultIncome
        var detected = false
        if (lower.startsWith("+")) { income = true; detected = true }
        else if (lower.startsWith("-")) { income = false; detected = true }
        var inc = match(lower, inc1)
        var exp = match(lower, exp1)
        // "makan" di "makan gacoan" terlalu umum untuk mengalahkan koreksi.
        val specific = lower.replace(plainVerb, " ")
        val own = findLearned(lower,
            (inc != null && match(specific, inc1) != null) ||
                (exp != null && match(specific, exp1) != null))
        if (own != null) {
            val hit = own.category to (exp?.second ?: inc?.second ?: 0)
            if (own.income) inc = hit else exp = hit
        }
        if (inc == null && exp == null) {
            exp = loose(lower, exp1)
            if (exp == null) inc = loose(lower, inc1)
        }
        val ev = match(lower, expenseVerbs.keys.associateWith { listOf(it) })
        val iv = match(lower, mapOf("v" to incomeVerbs))
        if (!detected) {
            var t: Boolean? = null
            if (isIncoming(lower, ev != null, exp != null)) {
                t = true
            } else if (ev != null || iv != null) {
                t = !(ev != null && (iv == null || ev.second < iv.second))
            } else if (inc != null && (exp == null || inc.second <= exp.second)) {
                t = true
            } else if (exp != null) {
                t = false
            }
            if (own != null && own.fixType) t = own.income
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
            .replaceFirst(lead, "")
            .replaceFirst(tail, "")
            .trim()
        fun tidy(t: String) =
            (if (t.isEmpty()) t else t[0].uppercaseChar() + t.substring(1)).take(60)
        val said = tidy(note)
        // Kategorinya sudah "Makan", jadi keterangannya cukup "Molen".
        if (!income) repeat(2) { note = note.replaceFirst(noteVerb, "") }
        note = tidy(note)

        return Result(amount, income, category, note, detected, expenseCategory, incomeCategory,
            accountId, newCash, said)
    }

    /** Beberapa transaksi dalam satu kalimat (lihat SpokenText.split). */
    fun parseMany(
        input: String,
        defaultIncome: Boolean,
        accounts: List<Pair<String, String>> = emptyList(),
    ): List<Result> =
        SpokenText.split(SpokenText.normalize(input.trim())) {
            parse(it, defaultIncome, accounts).amount != null
        }.flatMap { splitByAmounts(it, accounts) }.map { parse(it, defaultIncome, accounts) }

    /** Suara tidak punya koma: "sarapan 10rb bca makan siang 20rb mandiri". */
    private fun splitByAmounts(text: String, accounts: List<Pair<String, String>>): List<String> {
        val amts = amountRe.findAll(text.lowercase()).filter {
            it.groups[1] != null || it.groups[3] != null || (value(it.groupValues[2], null) ?: 0) >= 1000
        }.toList()
        if (amts.size < 2) return listOf(text)
        val out = mutableListOf<String>()
        var from = 0
        for (i in 0 until amts.size - 1) {
            var cut = amts[i].range.last + 1
            val next = amts[i + 1].range.first
            val seg = text.substring(from, cut)
            val move = moveVerb.containsMatchIn(seg)
            for (k in (if (AccountWords.pick(seg, accounts) != null) 1 else 0) until (if (move) 2 else 1)) {
                val rest = text.substring(cut, next)
                val acc = AccountWords.find(rest, accounts).firstOrNull()
                if (acc != null && rest.substring(0, acc.start).isBlank()) cut += acc.end
            }
            if (!Regex("[a-zA-Z]{2,}").containsMatchIn(text.substring(cut, next))) continue
            out.add(text.substring(from, cut).trim())
            from = cut
        }
        out.add(text.substring(from).trim())
        return out.filter { it.isNotEmpty() }
    }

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
