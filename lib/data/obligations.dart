import 'dart:math';

import 'package:uuid/uuid.dart';

/// Jenis kewajiban: menentukan ikon & label.
enum ObligationKind {
  cicilan('cicilan', 'Cicilan barang', 'obl_cicilan'),
  kendaraan('kendaraan', 'Kredit kendaraan', 'obl_kendaraan'),
  rumah('rumah', 'KPR / rumah', 'obl_rumah'),
  pinjaman('pinjaman', 'Pinjaman', 'obl_pinjaman'),
  kartu('kartu', 'Kartu kredit', 'obl_kartu'),
  paylater('paylater', 'Paylater', 'obl_paylater'),
  sewa('sewa', 'Sewa / kos', 'obl_sewa'),
  asuransi('asuransi', 'Asuransi', 'obl_asuransi'),
  langganan('langganan', 'Langganan', 'obl_langganan'),
  lainnya('lainnya', 'Lainnya', 'obl_lainnya');

  final String id;
  final String label;
  final String icon;
  const ObligationKind(this.id, this.label, this.icon);

  static ObligationKind of(Object? id) =>
      values.firstWhere((k) => k.id == id, orElse: () => ObligationKind.lainnya);
}

/// Cicilan / kewajiban rutin bulanan, mis. "Kredit motor Rp 850rb × 24".
///
/// Pembayarannya adalah transaksi pengeluaran biasa dengan ID tetap per bulan
/// ([paymentId]), jadi saldo rekening ikut berkurang, tersinkron, dan bisa
/// dihapus (= batal bayar) seperti transaksi lain.
class Obligation {
  final String id;
  final String name;
  final ObligationKind kind;

  /// Nominal per bulan (Rp).
  final int amount;

  /// Tanggal jatuh tempo 1..31 (31 = tanggal terakhir di bulan pendek).
  final int dueDay;

  /// Total kali bayar (tenor). 0 = tanpa akhir (sewa, langganan, asuransi).
  final int tenor;

  /// Sudah dibayar berapa kali sebelum dicatat di Dompetku.
  final int paidBefore;

  /// Bulan pertama yang dicatat di Dompetku, 'yyyy-mm'.
  final String start;

  /// Rekening pembayaran (null = tidak terikat rekening).
  final String? accountId;

  /// Autodebet: dicatat otomatis di tanggal jatuh tempo.
  final bool autoPay;

  /// Ingatkan H-1 & di hari jatuh tempo (bila belum dibayar).
  final bool remind;

  const Obligation({
    required this.id,
    required this.name,
    this.kind = ObligationKind.cicilan,
    required this.amount,
    required this.dueDay,
    this.tenor = 0,
    this.paidBefore = 0,
    required this.start,
    this.accountId,
    this.autoPay = false,
    this.remind = true,
  });

  static const maxItems = 20;
  static const maxAmount = 1000000000000;
  static const maxTenor = 600; // 50 tahun

  static const _ns = '6f0c1c1e-2f1b-4a59-9a77-0b5d3c7e9a42';

  /// ID transaksi pembayaran bulan [month] ('yyyy-mm'). ID kewajiban sudah
  /// acak (v4), jadi tetap unik antar pengguna & sama di semua HP.
  static String paymentId(String obligationId, String month) =>
      const Uuid().v5(_ns, 'obl:$obligationId:$month');

  static String monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  static DateTime? parseMonth(String k) {
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(k);
    if (m == null) return null;
    final mo = int.parse(m.group(2)!);
    if (mo < 1 || mo > 12) return null;
    return DateTime(int.parse(m.group(1)!), mo);
  }

  DateTime get startMonth => parseMonth(start) ?? DateTime(2000);

  /// Jumlah bulan yang masih dijadwalkan di Dompetku (null = tanpa akhir).
  int? get scheduledCount => tenor == 0 ? null : max(0, tenor - paidBefore);

  /// Urutan pembayaran ke-n (0-based, dihitung dari [start]) untuk bulan [m];
  /// null bila bulan itu di luar jadwal.
  int? indexOf(DateTime m) {
    final s = startMonth;
    final n = (m.year - s.year) * 12 + m.month - s.month;
    if (n < 0) return null;
    final c = scheduledCount;
    if (c != null && n >= c) return null;
    return n;
  }

  /// Tanggal jatuh tempo bulan [m] (tgl 31 -> tanggal terakhir bulan pendek).
  DateTime dueDate(DateTime m) {
    final last = DateTime(m.year, m.month + 1, 0).day;
    return DateTime(m.year, m.month, min(max(dueDay, 1), last));
  }

  /// Bulan terakhir jadwal (null = tanpa akhir, atau sudah tidak ada jadwal).
  DateTime? get lastMonth {
    final c = scheduledCount;
    if (c == null || c == 0) return null;
    final s = startMonth;
    return DateTime(s.year, s.month + c - 1);
  }

  /// Pembayaran ke berapa (1-based, termasuk [paidBefore]) untuk bulan [m].
  int? numberOf(DateTime m) {
    final n = indexOf(m);
    return n == null ? null : paidBefore + n + 1;
  }

  Obligation copyWith({
    String? name,
    ObligationKind? kind,
    int? amount,
    int? dueDay,
    int? tenor,
    int? paidBefore,
    String? start,
    Object? accountId = _keep,
    bool? autoPay,
    bool? remind,
  }) => Obligation(
    id: id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    amount: amount ?? this.amount,
    dueDay: dueDay ?? this.dueDay,
    tenor: tenor ?? this.tenor,
    paidBefore: paidBefore ?? this.paidBefore,
    start: start ?? this.start,
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
    autoPay: autoPay ?? this.autoPay,
    remind: remind ?? this.remind,
  );

  /// Jadwal berubah (nominal/tanggal/tenor) -> perlu dicek ulang.
  bool sameSchedule(Obligation o) =>
      amount == o.amount &&
      dueDay == o.dueDay &&
      tenor == o.tenor &&
      paidBefore == o.paidBefore &&
      start == o.start;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.id,
    'amount': amount,
    'day': dueDay,
    if (tenor > 0) 'tenor': tenor,
    if (paidBefore > 0) 'paid': paidBefore,
    'start': start,
    if (accountId != null) 'account_id': accountId,
    if (autoPay) 'auto': true,
    if (!remind) 'remind': false,
  };

  /// Defensif: data bisa datang dari profil cloud.
  static Obligation? fromJson(Object? o) {
    if (o is! Map) return null;
    final id = o['id'], name = o['name'], amount = o['amount'];
    if (id is! String || id.isEmpty || id.length > 64) return null;
    if (name is! String || name.trim().isEmpty || amount is! num) return null;
    int clamp(Object? v, int lo, int hi, int d) =>
        v is num ? v.toInt().clamp(lo, hi) : d;
    final start = o['start'];
    final tenor = clamp(o['tenor'], 0, maxTenor, 0);
    return Obligation(
      id: id,
      name: name.length > 40 ? name.substring(0, 40) : name,
      kind: ObligationKind.of(o['kind']),
      amount: clamp(amount, 1, maxAmount, 1),
      dueDay: clamp(o['day'], 1, 31, 1),
      tenor: tenor,
      paidBefore: clamp(o['paid'], 0, tenor == 0 ? 0 : tenor, 0),
      start: start is String && parseMonth(start) != null
          ? start
          : monthKey(DateTime.now()),
      accountId: o['account_id'] is String ? o['account_id'] as String : null,
      autoPay: o['auto'] == true,
      remind: o['remind'] != false,
    );
  }

  static List<Obligation> listFromJson(Object? o) => o is List
      ? o.map(fromJson).whereType<Obligation>().take(maxItems).toList()
      : const [];
}

const _keep = Object();

/// Status pembayaran satu bulan.
enum DueState { paid, upcoming, dueSoon, overdue, none }

/// Ringkasan satu kewajiban terhadap daftar ID transaksi yang sudah ada.
class ObligationStatus {
  final Obligation o;
  final DateTime today;

  /// ID transaksi (yang belum dihapus) — untuk mengecek mana yang sudah dibayar.
  final Set<String> paidIds;

  ObligationStatus(this.o, this.paidIds, {DateTime? today})
    : today = today ?? DateTime.now();

  DateTime get _t => DateTime(today.year, today.month, today.day);
  DateTime get _thisMonth => DateTime(today.year, today.month);

  bool paidIn(DateTime m) =>
      paidIds.contains(Obligation.paymentId(o.id, Obligation.monthKey(m)));

  /// Sudah dibayar berapa kali (termasuk sebelum dicatat).
  late final int paidCount = () {
    var n = o.paidBefore;
    final s = o.startMonth;
    final until = o.lastMonth ?? DateTime(_thisMonth.year, _thisMonth.month + 1);
    for (var m = s; !m.isAfter(until); m = DateTime(m.year, m.month + 1)) {
      if (paidIn(m)) n++;
      if (n > Obligation.maxTenor + o.paidBefore) break;
    }
    return n;
  }();

  bool get finished => o.tenor > 0 && paidCount >= o.tenor;

  int? get remainingCount => o.tenor == 0 ? null : max(0, o.tenor - paidCount);
  int? get remainingAmount =>
      remainingCount == null ? null : remainingCount! * o.amount;

  double get progress =>
      o.tenor == 0 ? 0 : (paidCount / o.tenor).clamp(0.0, 1.0);

  /// Bulan tertua yang belum dibayar dan sudah jatuh tempo (maks. 12 bulan ke
  /// belakang), atau bulan ini/bulan depan yang akan datang.
  late final DateTime? nextMonth = () {
    if (finished) return null;
    for (var i = -12; i <= 1; i++) {
      final m = DateTime(_thisMonth.year, _thisMonth.month + i);
      if (o.indexOf(m) == null || paidIn(m)) continue;
      return m;
    }
    return null;
  }();

  DateTime? get nextDue => nextMonth == null ? null : o.dueDate(nextMonth!);

  /// Nomor pembayaran berikutnya, mis. 7 (dari 24).
  int? get nextNumber => nextMonth == null ? null : o.numberOf(nextMonth!);

  DueState get state {
    final d = nextDue;
    if (d == null) return finished ? DueState.paid : DueState.none;
    final days = d.difference(_t).inDays;
    if (days < 0) return DueState.overdue;
    if (days <= 3) return DueState.dueSoon;
    // Pembayaran berikutnya baru bulan depan: bulan ini sudah beres.
    if (nextMonth!.isAfter(_thisMonth)) return DueState.paid;
    return DueState.upcoming;
  }

  int get daysLeft => nextDue == null ? 0 : nextDue!.difference(_t).inDays;

  /// Tagihan bulan ini menurut jadwal (0 bila tidak ada jadwal bulan ini).
  int get thisMonthAmount => o.indexOf(_thisMonth) == null ? 0 : o.amount;

  bool get thisMonthPaid => o.indexOf(_thisMonth) != null && paidIn(_thisMonth);

  /// Bulan pertama yang dicatat untuk kewajiban baru: bila tanggal jatuh tempo
  /// bulan ini sudah lewat, dianggap sudah dibayar (masuk "sudah dibayar") dan
  /// pencatatan mulai bulan depan.
  static String firstMonth(int dueDay, DateTime today) {
    final m = DateTime(today.year, today.month);
    final due = Obligation(id: '', name: '', amount: 1, dueDay: dueDay, start: '')
        .dueDate(m);
    final t = DateTime(today.year, today.month, today.day);
    return Obligation.monthKey(due.isBefore(t) ? DateTime(m.year, m.month + 1) : m);
  }

  /// Perkiraan lunas (bulan pembayaran terakhir).
  DateTime? get payoffMonth {
    final r = remainingCount;
    if (r == null) return null;
    if (r == 0) return null;
    final from = nextMonth ?? _thisMonth;
    return DateTime(from.year, from.month + r - 1);
  }
}

/// Ringkasan semua kewajiban bulan ini (untuk Beranda & batas aman harian).
class ObligationSummary {
  final List<ObligationStatus> items;
  ObligationSummary(this.items);

  factory ObligationSummary.of(
    List<Obligation> list,
    Iterable<String> txnIds, {
    DateTime? today,
  }) {
    final ids = txnIds.toSet();
    return ObligationSummary([
      for (final o in list) ObligationStatus(o, ids, today: today),
    ]);
  }

  List<ObligationStatus> get active =>
      items.where((s) => !s.finished).toList();

  /// Total tagihan bulan ini (dibayar + belum).
  int get monthTotal => items.fold(0, (a, s) => a + s.thisMonthAmount);

  int get monthPaid => items.fold(
    0,
    (a, s) => a + (s.thisMonthPaid ? s.thisMonthAmount : 0),
  );

  int get monthUnpaid => monthTotal - monthPaid;

  /// ID pembayaran bulan ini (untuk dipisahkan dari belanja harian).
  Set<String> monthPaymentIds(DateTime today) => {
    for (final s in items)
      Obligation.paymentId(s.o.id, Obligation.monthKey(today)),
  };

  List<ObligationStatus> get overdue =>
      items.where((s) => s.state == DueState.overdue).toList();

  /// Belum dibayar & jatuh tempo <= 3 hari lagi (termasuk terlambat).
  List<ObligationStatus> get attention => items
      .where((s) => s.state == DueState.overdue || s.state == DueState.dueSoon)
      .toList()
    ..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));

  /// Total sisa utang yang bertenor.
  int get remainingDebt =>
      items.fold(0, (a, s) => a + (s.remainingAmount ?? 0));
}
