# Dompetku 💸

Pencatat & auditor keuangan harian. Dibuat dengan Flutter, gaya visual **Neo-Bento Dark**: latar hitam, kartu bento membulat, aksen neon lime + pastel.

## Fitur

| | |
|---|---|
| **Akun** | Daftar / masuk / lupa password langsung dari aplikasi; tiap pengguna punya data sendiri. |
| **Shortcut home screen (Android)** | Tombol **− Pengeluaran / + Pemasukan** di home screen membuka pop-up kecil dengan keyboard HP: ketik nominal, pilih kategori, Simpan, tanpa membuka aplikasi. |
| **Audit harian** | Kalender heatmap: tiap hari dinilai *Hemat / Aman / Boros* terhadap batas harian, plus tanda ◆ untuk hari yang tidak biasa (> 2× kebiasaan). |
| **Analisis bulanan** | Grafik batang pemasukan vs pengeluaran 6 bulan, grafik laju pemasukan vs pengeluaran kumulatif dengan area selisih (gap) & jalur budget, donat kategori + perubahan dibanding bulan lalu. |
| **Saran sisa uang** | Batas aman per hari, proyeksi akhir bulan, kategori yang melonjak, "bocor halus" (transaksi kecil), pola weekend, dan alokasi sisa uang (dana darurat dulu, lalu tabungan tujuan / jangka panjang / self-reward). Plus skor dompet 0–100. |
| **Reminder harian** | Notifikasi "audit harian" di jam pilihanmu (default 21:00). |
| **Cadangan data** | Pengaturan → Cadangan data: semua catatan ke satu file JSON, dan bisa dipulihkan (juga ke akun lain). Tabungan bersama tidak ikut. |
| **Offline-first + sync cloud** | Data disimpan di SQLite di HP (instan, jalan tanpa internet), lalu disinkronkan ke Supabase. |

## Rekomendasi database: **Supabase (Postgres)** + SQLite lokal

Alasannya:
- **Postgres asli.** Datamu bisa di-query pakai SQL, diekspor, atau disambungkan ke Metabase / Google Sheets / Looker Studio. View `monthly_summary` sudah disiapkan.
- **Free tier-nya cukup** untuk pemakaian pribadi seumur hidup (500 MB ≈ jutaan transaksi).
- **Auth + Row Level Security** bawaan, jadi tiap baris terkunci ke akunmu.
- **SQLite lokal sebagai sumber utama.** Catatan dari shortcut langsung tersimpan walau sedang offline, lalu dikirim ke cloud saat online. Firebase/Firestore juga bisa, tapi datanya NoSQL dan susah dianalisis dengan SQL.

### Setup Supabase (±10 menit)

1. Buat project di <https://supabase.com> (region **Singapore**).
2. **SQL Editor → New query**, tempel isi [`supabase/schema.sql`](supabase/schema.sql), lalu **Run**.
3. **Project Settings → API Keys** → salin **Publishable key** (`sb_publishable_…`).
   **Project Settings → Data API** → salin **API URL** (`https://xxxx.supabase.co`).
4. Salin `env.example.json` menjadi `env.json`, isi dua nilai tadi.
   ⚠️ Jangan pakai **Secret key** / `service_role`; aplikasi akan menolaknya.

#### Login & pendaftaran (wajib dicek karena aplikasi dibagikan ke banyak orang)

5. **Authentication → Sign In / Providers → Email**
   - **Allow new users to sign up**: **ON**, supaya orang lain bisa daftar sendiri dari aplikasi.
   - **Confirm email**: **ON** (disarankan), supaya pendaftar harus membuktikan email-nya asli.
   - **Minimum password length**: `8`.
6. **Authentication → Emails → Templates**. Aplikasi memakai **kode 6 digit**, bukan link. Ubah dua template berikut:
   - **Confirm signup** → isi body:
     ```html
     <h2>Kode verifikasi Dompetku</h2>
     <p>Masukkan kode ini di aplikasi:</p>
     <h1>{{ .Token }}</h1>
     ```
   - **Reset Password** → isi body:
     ```html
     <h2>Reset password Dompetku</h2>
     <p>Masukkan kode ini di aplikasi:</p>
     <h1>{{ .Token }}</h1>
     ```
7. **Batas email bawaan Supabase sangat kecil** (sekitar 2 email/jam untuk seluruh project). Untuk lebih dari beberapa pengguna, pasang SMTP sendiri di **Authentication → Emails → SMTP Settings**. [Resend](https://resend.com) gratis 3.000 email/bulan.
   Alternatif cepat untuk uji coba: matikan **Confirm email**. Pengguna langsung masuk setelah daftar, tapi email tidak diverifikasi.

Setelah itu setiap pengguna cukup **Daftar** di aplikasi. Tidak perlu menambah user manual di dashboard. Data tiap pengguna terpisah otomatis (Row Level Security).

## Menjalankan

```powershell
flutter pub get
```
```powershell
flutter run --dart-define-from-file=env.json
```

Build APK rilis:
```powershell
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define-from-file=env.json
```

> Untuk rilis ke Play Store, buat keystore sendiri dan ganti `signingConfig` di `android/app/build.gradle.kts`. Saat ini rilis masih ditandatangani dengan debug key.

## Menambah kata tanpa update aplikasi

Kalau ada kata yang belum dikenali saat mencatat, tambahkan di [`assets/words.json`](assets/words.json) langsung dari GitHub (ikon pensil), lalu **Commit changes** ke `main`:

```json
"pengeluaran": {
  "Makan": ["seblak", "warung bu tejo"]
},
"salah_dengar": {
  "gojeg": "gojek"
}
```

- Aplikasi mengambilnya sendiri paling lama seminggu sekali. Mau langsung: **Pengaturan → Cek update**.
- Nama kategori ditulis persis seperti di aplikasi. Kata yang salah tulis dilewati, file yang rusak diabaikan.
- Mengubah file ini (juga `assets/bank_rates.json`, `supabase/`, dan `.md`) tidak membuat rilis baru.
- File ini bisa dibaca siapa saja, jadi jangan menulis nama orang atau data pribadi.

## Sinkronisasi

Tidak ada tombol sync. Semua otomatis:
- Setiap catatan langsung tersimpan di HP (jalan offline), lalu dikirim ke cloud.
- Begitu internet tersambung, data yang tertunda langsung terkirim. Ini juga berlaku saat aplikasi ditutup, karena Android WorkManager menunggu sinyal internet.
- Saat aplikasi dibuka / ditarik ke bawah (refresh), perubahan dari HP lain ditarik, **termasuk baris yang dihapus langsung di Supabase Table Editor**.
- Status terlihat di **Pengaturan → Akun** (Tersinkron / Offline / menunggu dikirim).
- Profil (nama, budget, dana darurat, reminder) ikut tersimpan di akun, jadi pindah HP tinggal masuk.

## Memasang shortcut (home screen)

**Pengaturan → Pasang shortcut**, atau tahan layar home → *Widget* → **Dompetku** (4×2, bisa di-resize).

Isi shortcut:
- **Ringkasan**: pengeluaran hari ini + batas aman + progress. Ketuk untuk membuka tab Audit. ↗ membuka aplikasi.
- **− Pengeluaran / + Pemasukan**: memunculkan **pop-up kecil di atas home screen**. Cukup ketik kalimat biasa, mis. `Isi bensin 500rb`. Nominal (Rp 500.000), kategori (🛵 Transport), dan catatan ("Isi bensin") dibaca otomatis; kategori bisa diganti sekali ketuk kalau tebakannya salah. Tekan **Simpan** atau ✓ di keyboard. Aplikasi tidak perlu dibuka.
- **Salah input?** Buka aplikasi lalu ketuk transaksinya untuk mengubah atau menghapus. Baris `✓ … tersimpan` di shortcut hanya konfirmasi; mengetuknya membuka aplikasi.

> Android tidak mengizinkan kolom ketik di dalam widget, jadi input memakai pop-up native yang ringan (bukan membuka aplikasi Flutter).

## Rekening & kantong

**Beranda → Rekening** (atau Pengaturan → Rekening & kantong). Tambah sebanyak apa pun: rekening bank, e-wallet, tunai, atau kantong tabungan khusus ("Dana darurat", "Tabungan rumah").

- **Saldo otomatis**: saldo awal + pemasukan − pengeluaran yang memakai rekening itu. Total saldo & saldo per rekening tampil di Beranda dan di shortcut home screen.
- **Pilih rekening saat mencatat**: otomatis memakai rekening utama (⭐); bisa diganti di form, atau sebut namanya saat ketik cepat (`kopi 25rb gopay`, `bayar listrik 300rb pakai bca`).
- **Cocokkan saldo**: ketik saldo asli dari aplikasi bank; selisihnya (mis. potongan admin yang lupa dicatat) disesuaikan.
- **Pindah saldo**: top up e-wallet / tarik tunai / transfer antar rekening. Tidak dihitung sebagai pemasukan/pengeluaran.
- Aplikasi **tidak pernah** terhubung ke m-banking dan tidak meminta PIN/password bank.

> **Wajib setelah update:** jalankan ulang `supabase/schema.sql` di SQL Editor Supabase (aman dijalankan ulang, data lama tidak hilang). Sebelum itu, rekening tetap tersimpan di HP tapi belum tersinkron; aplikasi menampilkan peringatan di layar Rekening.

## Gaji otomatis (opsional)

**Pengaturan → Gaji otomatis.** Untuk gaji tetap; biarkan mati bila tanggal gajian tidak menentu.

- Isi nominal, tanggal gajian (1–31), rekening tujuan, dan aturan hari libur:
  - **Tanggal persis**: dicatat di tanggal itu apa pun harinya.
  - **Libur Sabtu & Minggu**: jatuh di Sabtu/Minggu → dimajukan ke Jumat.
  - **Libur Minggu saja**: jatuh di Minggu → dimajukan ke Sabtu.
- Tanggal 29–31 di bulan yang lebih pendek → tanggal terakhir bulan itu.
- Hanya gajian **setelah** fitur dinyalakan / jadwal diubah yang dicatat (tidak dobel dengan catatan manual). Layar pengaturan menampilkan tanggal pencatatan berikutnya.
- Dicatat walau app tidak dibuka (cek harian sekitar pukul 07.00 via WorkManager), dan saat app dibuka.
- Muncul notifikasi "Gaji tercatat" (tanpa nominal). Ketuk untuk mengubah nominal bulan itu. Kalau dihapus, gaji bulan itu tidak dicatat ulang.
- ID transaksi tetap per bulan, jadi dua HP dengan akun sama tidak mencatat dobel.
- **Libur nasional otomatis**: untuk aturan "Libur Sabtu & Minggu" / "Libur Minggu saja", gajian yang jatuh di tanggal merah mundur ke hari kerja sebelumnya. Data diambil dari kalender libur Indonesia publik Google (seminggu sekali, saat ada internet) dan disimpan di HP; cadangan bawaan ada di `lib/data/holidays_fallback.dart` (perbarui setahun sekali dengan `python tool/gen_holidays.py`). Tidak ada data pengguna yang dikirim.
- **Cuti bersama** opsional: sakelar "Kantor ikut cuti bersama".

## Cicilan & kewajiban

Beranda → **Cicilan & kewajiban** (atau Pengaturan → Cicilan & kewajiban). Untuk kredit barang/kendaraan, KPR, pinjaman, kartu kredit, paylater, sewa/kos, asuransi, dan langganan.

- **Isi sekali**: nominal per bulan, tanggal jatuh tempo, lama cicilan (bulan) dan sudah dibayar berapa kali, atau pilih "Rutin tanpa akhir" untuk sewa/langganan. Langsung terlihat pembayaran berikutnya (mis. ke-7 dari 24), bulan lunas, dan sisa utang.
- **Tandai sudah dibayar**: dicatat sebagai pengeluaran kategori Tagihan (nominal bisa diubah bila ada denda), jadi saldo rekening ikut berkurang. Salah tandai: hapus transaksinya di Riwayat.
- **Autodebet** (opsional): dicatat otomatis di tanggal jatuh tempo, walau app tidak dibuka. Pembayaran yang dihapus tidak dibuat ulang.
- **Pengingat**: notifikasi H-1, di hari jatuh tempo, dan bila terlambat (maks. 7 hari), tanpa menampilkan nominal.
- **Batas aman harian**: tagihan bulan ini disisihkan di muka, dan membayarnya tidak dihitung sebagai belanja hari ini.
- Tersimpan di profil akun (ikut pindah HP), maksimal 20 kewajiban. Tidak perlu mengubah skema Supabase.

## Utang & piutang

Beranda → **Utang & piutang**. Dikelompokkan per orang; bisa bayar sebagian/lunas (dari catatan paling lama).

Lewat suara / ketik cepat di form tambah transaksi, kalimat utang langsung dikenali:

- **Utang** (aku berutang): "utang Budi 50rb", "saya pinjam ke Budi 50rb", "Budi minjemin saya 50rb"
- **Piutang** (orang berutang ke aku): "Budi utang sama saya 50rb", "Budi pinjam ke aku 50rb", "pinjemin Budi 50rb", "kasih pinjam Budi 50rb"
- **Pembayaran**: "bayar utang ke Budi 20rb", "Budi bayar utang 20rb", "Budi balikin 20rb"

Catatan utang/piutang tidak mengubah saldo; kalau uangnya memang keluar/masuk rekening, catat juga sebagai transaksi biasa.

## Teman & tabungan bersama

Beranda → **Teman & tabungan bersama** (butuh login & internet, dan `supabase/schema.sql` terbaru).

- **Kode teman** 8 karakter: bagikan ke teman, atau masukkan kode mereka. Teman harus menerima dulu.
- **Saling semangat tanpa nominal**: yang dibagikan hanya nama panggilan, persen sisa uang bulan ini, jumlah hari hemat, hari mencatat, dan hari beruntun. Bisa dimatikan ("Bagikan statistik hemat").
- **Nama tampil dulu**: setelah memasukkan kode, nama pemiliknya ditampilkan untuk dikonfirmasi sebelum permintaan dikirim.
- **Rekening tujuan**: pemilik tabungan memilih rekening siapa (anggota) dan bank apa untuk setoran.
- **Tabungan bersama**: buat target (mis. Liburan Bali), ajak teman, tiap anggota setor/ambil; terlihat total, kekurangan, bagian per orang, dan setoran tiap anggota. Setoran bisa sekaligus dicatat sebagai pengeluaran dari rekeningmu.
- Keamanan: data teman hanya bisa dibaca lewat fungsi server yang dibatasi (RLS), bukan tabel langsung. Email, saldo, dan transaksi tidak pernah dibagikan. Maks. 20 permintaan tertunda & 20 tabungan bersama per akun.

## Target

**Beranda → Target → Buat target**, mis. 🏠 Beli rumah Rp 500 jt.

- Dana terkumpul diambil dari **saldo kantong** yang ditautkan (otomatis), atau diisi manual.
- **Perkiraan waktu** = sisa target ÷ kebiasaan menabung (rata-rata pemasukan − pengeluaran per bulan, 3 bulan lengkap terakhir). Contoh: kurang Rp 450 jt, menabung Rp 3 jt/bulan → ± 12 tahun 6 bulan.
- **Tenggat opsional**: menunjukkan tabungan per bulan yang dibutuhkan dan apakah kebiasaanmu sekarang cukup.
- Simulasi "tambah 20%" untuk melihat seberapa cepat target tercapai kalau sedikit lebih hemat.
- Target ikut tersinkron lewat profil akun.

## Ketik cepat

Di pop-up shortcut dan di tombol **+** aplikasi (kolom ✨ "Ketik cepat"):

| Ketik | Hasil |
|---|---|
| `Isi bensin 500rb` | −Rp 500.000 · 🛵 Transport · "Isi bensin" |
| `kopi 25k` | −Rp 25.000 · ☕ Kopi |
| `bayar kos 1,5jt` | −Rp 1.500.000 · Tagihan |
| `gaji desember 8jt` | **+**Rp 8.000.000 · Gaji (otomatis jadi pemasukan) |
| `+ jual barang 300rb` | awalan `+` = pemasukan |

Aturan tebakan (urut dari yang terkuat):
1. Awalan `+` = pemasukan, `-` = pengeluaran.
2. Kata kerja: *kasih, bayar, beli, traktir, transfer ke…* = pengeluaran; *dapat, terima, dikasih, cair…* = pemasukan.
3. Kata benda: *gaji, bonus, fee…* = pemasukan; *bensin, makan, listrik…* = pengeluaran (yang muncul lebih dulu menang).
4. Tidak ada petunjuk → ikut tombol yang diketuk.
5. **Pilihan manual selalu menang**: ketuk Pengeluaran/Pemasukan setelah mengetik untuk mengunci jenis; "Kembali ke otomatis" untuk membuka lagi. Kategori yang diketuk sendiri juga tidak ditimpa.

Satuan yang dikenali: `rb`, `ribu`, `k`, `jt`, `juta`, `m`/`miliar`, atau angka biasa (`25000`, `25.000`). Pengenalan berjalan **offline di HP** memakai kamus kata kunci di `lib/services/quick_parser.dart` (kamus yang sama disalin ke `QuickParser.kt` untuk pop-up). Tambah kata kunci di file Dart, lalu jalankan `python tool/gen_quick_parser_kt.py` untuk memperbarui versi Kotlin.

## Salah nominal?

- **Di aplikasi**: ketuk transaksinya (di Beranda, Audit, atau Riwayat). Layar ubah akan terbuka: perbaiki nominal/kategori/tanggal lalu **Simpan perubahan**, atau tekan ikon 🗑 untuk menghapus (bisa *Urungkan*).
- Perubahan ikut tersinkron ke cloud.

## Keamanan

| Area | Perlindungan |
|---|---|
| Akses data cloud | Row Level Security `user_id = auth.uid()`, `FORCE RLS`, akses `anon` dicabut, policy hanya untuk `authenticated` |
| Validasi server | Batas panjang catatan (200) & kategori (40), nominal > 0 dan ≤ 1 triliun, `type` hanya `expense`/`income` |
| Kunci API | Hanya anon key yang di-bundle. App menolak `service_role`/`sb_secret_` key dan URL non-HTTPS |
| Koneksi | HTTPS saja (`usesCleartextTraffic=false`) |
| Data di HP | Auto-backup Android & device-transfer **dimatikan**, jadi DB keuangan dan token sesi tidak ikut terbackup ke cloud pihak ketiga |
| Kunci aplikasi | Opsional (Pengaturan → Keamanan): sidik jari / wajah / PIN-pola layar HP saat app dibuka dan setelah 30 detik di background. Layar kunci menutupi semua sheet & dialog. Mengaktifkan/mematikan butuh verifikasi. Shortcut tetap bisa mencatat tanpa membuka kunci (tidak menampilkan riwayat) |
| Layar | `FLAG_SECURE` aktif sejak frame pertama (default): isi app tidak tampil di recent apps, tidak bisa di-screenshot/direkam. Bisa dimatikan di Pengaturan |
| Sesi | Refresh token disimpan di **brankas terenkripsi** (Android Keystore + AES-GCM via `flutter_secure_storage`), token versi lama dimigrasikan otomatis; rotasi token diserialisasi agar app & shortcut tidak bentrok. Logout mencabut sesi di server |
| Akun | Daftar dengan verifikasi kode email, password min. 8 karakter (huruf + angka), pesan error tidak membocorkan apakah email terdaftar saat reset password |
| Ganti akun / logout | Data lokal & isi shortcut dihapus dari HP saat logout atau saat akun lain masuk; reminder dibatalkan |
| Shortcut | Pop-up input & receiver `exported=false`, PendingIntent `IMMUTABLE`, nominal/kategori/jenis divalidasi ulang di Dart, Simpan ganda tidak dobel, undo 10 menit, mode privasi, terkunci saat belum login |
| Notifikasi | Tidak menampilkan nominal apa pun di lock screen |
| Query lokal | Semua query SQLite memakai parameter (tidak ada SQL injection) |

**Batasan yang perlu diketahui**
- Admin project Supabase (pemilik dashboard) **bisa melihat transaksi semua pengguna** di Table Editor. Beri tahu pengguna, dan aktifkan **2FA** di akun Supabase serta Gmail SMTP.
- Database transaksi di HP (SQLite) dilindungi sandbox Android, tapi tidak dienkripsi terpisah; di HP yang di-root isinya bisa dibaca.
- Build rilis masih ditandatangani dengan kunci debug. Buat keystore rilis sendiri sebelum dibagikan luas.

## Struktur

```
lib/
  core/      tema (warna, tipografi), format rupiah, konfigurasi env
  data/      model, SQLite, pengaturan, sync Supabase
  services/  mesin audit & rekomendasi, shortcut, notifikasi
  state/     AppState (provider)
  ui/        beranda, audit, analisis, saran, input (numpad), pengaturan
android/app/src/main/
  kotlin/.../WidgetRenderer.kt, QuickInputActivity.kt, QuickParser.kt, SyncWorker.kt   shortcut, pop-up input, sync saat online
  res/layout/dompet_widget.xml          tata letak shortcut; quick_input.xml = pop-up
supabase/schema.sql                     tabel, RLS, trigger, view
test/insights_test.dart                 unit test logika audit/rekomendasi
```

## Catatan build di Windows

- `android/gradle.properties` berisi `kotlin.incremental=false` karena project ada di drive D: sedangkan pub cache di C:.
- Jika Gradle gagal dengan *"Unable to establish loopback connection"*, set `TEMP`/`TMP` ke folder tanpa spasi (mis. `D:\gradle_tmp`).
- `flutter doctor` memperingatkan path Android SDK yang mengandung spasi (`C:\Users\HYPE AMD\...`). Build APK tetap berhasil, tapi sebaiknya SDK dipindah ke path tanpa spasi.
- Saran di tab *Saran* adalah aturan budgeting umum, **bukan** nasihat keuangan/investasi profesional.

## Update otomatis (GitHub Releases)

Setiap `git push` ke branch `main`, GitHub Actions ([.github/workflows/release.yml](.github/workflows/release.yml)) menjalankan test, membangun APK rilis, lalu menerbitkannya sebagai GitHub Release (`build-<nomor>`). Aplikasi mengecek rilis terbaru maks. 6 jam sekali (dan lewat Pengaturan → Cek update), lalu menampilkan kartu **Versi baru tersedia** → **Perbarui** → Android meminta konfirmasi **Instal**. Data tidak hilang.

- Commit dengan `[skip release]` di pesannya tidak dirilis.
- Versi (`1.0.0`) diambil dari `pubspec.yaml`; nomor build naik otomatis.
- Keamanan: unduhan hanya dari host GitHub via HTTPS, SHA-256 dicocokkan dengan catatan rilis, dan Android menolak APK yang tanda tangannya berbeda.
- Repo harus **public** (aplikasi mengecek rilis tanpa login). Tidak ada rahasia di repo: `env.json`, `android/key.properties`, dan keystore di-ignore.

### Kunci tanda tangan rilis — WAJIB dicadangkan

`android/keystore/dompetku-release.jks` + `android/key.properties` (berisi password). Simpan salinannya di tempat aman (mis. Google Drive pribadi + flashdisk). **Kalau hilang, update tidak bisa dipasang menimpa versi lama**; semua pengguna harus uninstall lalu instal ulang.

### Secrets GitHub (Settings → Secrets and variables → Actions)

| Nama | Isi |
|---|---|
| `SUPABASE_URL` | sama dengan di `env.json` |
| `SUPABASE_ANON_KEY` | sama dengan di `env.json` (publishable key) |
| `KEYSTORE_BASE64` | isi keystore dalam base64 |
| `KEYSTORE_PASSWORD` | nilai `storePassword` di `android/key.properties` |

Untuk build lokal, tambahkan `"UPDATE_REPO": "namakamu/dompetku"` ke `env.json`.

## Catat dengan suara

Tombol mic ada di form **+** dan di shortcut (tombol ungu). Ucapkan transaksinya, mis. *"makan siang tiga puluh lima ribu terus dapat bonus lima ratus ribu"*. Angka yang dieja ("satu setengah juta", "1 juta 500 ribu") dibaca sebagai digit, dan beberapa transaksi dalam satu kalimat (dipisah "dan / terus / lalu / koma") disimpan sekaligus. Suara diproses oleh layanan pengenal suara bawaan HP (Google), bukan oleh Dompetku.

## Biaya admin & bunga otomatis

Saat menambah/mengubah rekening, isi **Admin / bulan**, **Bunga % / tahun**, dan tanggalnya (default akhir bulan), atau ketuk usulan yang muncul dari nama rekening (mis. "BCA", "Krom Boost", "Deposito Krom").

- **Tarif disimpan di [assets/bank_rates.json](assets/bank_rates.json)** (34 produk, riset lintas sumber 20 Des 2026: situs resmi, RIPLAY/PDF bank, Kontan, CNBC, akun resmi bank di X/Threads). Tiap produk punya satu angka admin, tanggal potong (`feeDay`), tanggal bunga masuk (`payDay`), sumber, dan tingkat keyakinan (`confidence`). Aplikasi mengunduh file ini dari GitHub seminggu sekali: **ubah file itu di branch `main` dan semua pengguna mendapat tarif baru tanpa APK baru.** Tarif baru hanya mengubah usulan; rekening yang sudah diatur tidak berubah sendiri.
- Tanggal potong admin (default): BCA & Mandiri tgl 1, BRI tgl 16, BSI tgl 3, BNI akhir bulan (keyakinan rendah). Bunga: bank besar akhir bulan; Jago, Krom, Superbank tgl 28; Jenius tgl 27; LINE Bank tgl 25; SeaBank & Neo harian (dicatat akhir bulan).
- Bunga progresif (Jenius) dan admin gratis bila saldo cukup (BSI Easy Wadiah ≥ Rp 1 juta) didukung.
- Pajak bunga: 20% final atas bunga kotor bila total tabungan + deposito di bank yang sama > Rp 7,5 juta (PP 131/2000, PMK 212/PMK.03/2018).
- **Bunga bersih otomatis:** saldo × bunga ÷ 12 (bertingkat menurut saldo bila bank begitu), lalu dipotong pajak 20% bila total saldo di bank yang sama (semua kantong) di atas Rp 7,5 juta. Bulan pertama dihitung sebagian.
- **Deposito:** pilih Deposito + tenor (1/3/6/12 bulan). Bunga bersih masuk saat jatuh tempo dan menambah pokok (perpanjangan otomatis).
- Satu bank dengan beberapa produk (mis. Krom Tabungan Utama, Kantong Boost, Deposito) = beberapa kantong; pajaknya dihitung gabungan.
- Dicatat otomatis (cek harian ~07.00 & saat aplikasi dibuka), mulai sejak aturan dibuat; tidak dobel di beberapa HP; transaksi otomatis yang dihapus tidak dibuat ulang.
- **Perlu menjalankan ulang `supabase/schema.sql`** (kolom `accounts.auto`). Sebelum itu, pengaturan tetap jalan di HP tapi belum tersinkron.
