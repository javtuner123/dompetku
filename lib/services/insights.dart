import 'dart:math';

import '../core/format.dart';
import '../data/models.dart';
import '../data/obligations.dart';
import '../data/settings_store.dart';

enum Tone { good, info, warn, bad }

class Advice {
  /// Kunci ikon (lihat AppIcons).
  final String icon;
  final String title;
  final String body;
  final Tone tone;
  const Advice(this.icon, this.title, this.body, this.tone);
}

enum DayVerdict { none, hemat, aman, boros }

class DayAudit {
  final DateTime day;
  final int expense;
  final int income;
  final List<Txn> txns;
  final DayVerdict verdict;
  final bool anomaly; // jauh di atas kebiasaan
  final Category? topCategory;

  /// Batas aman hari itu (dihitung dari sisa uang di awal hari), null untuk
  /// hari yang belum tiba.
  final int? limit;

  /// Saldo di akhir hari (sisa uang sesudah semua transaksi hari itu),
  /// null untuk hari yang belum tiba.
  final int? balance;

  /// Utang piutang hari itu: masuk dikurangi keluar. Mengubah saldo, tetapi
  /// tidak ikut dinilai.
  final int loan;
  const DayAudit(this.day, this.expense, this.income, this.txns, this.verdict,
      this.anomaly, this.topCategory, [this.limit, this.balance, this.loan = 0]);

  int get net => income - expense + loan;

  /// Sisa batas hari itu (negatif = lewat batas).
  int? get left => limit == null ? null : limit! - expense;
}

class CatSlice {
  final Category cat;
  final int amount;
  final double share;
  final double? changeVsLastMonth; // 0.4 = naik 40%
  const CatSlice(this.cat, this.amount, this.share, this.changeVsLastMonth);
}

class MonthTotals {
  final DateTime month;
  final int income;
  final int expense;
  const MonthTotals(this.month, this.income, this.expense);
  int get net => income - expense;
}

/// Mesin audit & rekomendasi. Murni Dart (mudah dites), tanpa I/O.
class Insights {
  final List<Txn> all;
  final AppSettings s;
  final DateTime now;
  final ObligationSummary? _obl;
  Insights(
    this.all,
    this.s, {
    DateTime? now,
    ObligationSummary? obligations,
    Map<String, int>? balances,
  }) : now = now ?? DateTime.now(),
       _obl = obligations,
       _balances = balances ?? const {};

  /// Cicilan & kewajiban (dihitung sendiri bila tidak diberikan, mis. di widget).
  late final ObligationSummary obligations =
      _obl ??
      ObligationSummary.of(s.obligations, all.map((t) => t.id), today: now);

  /// Saldo rekening (kosong = belum punya rekening).
  final Map<String, int> _balances;
  bool get hasAccounts => _balances.isNotEmpty;

  /// Uang yang dimiliki sekarang: saldo semua rekening + transaksi bulan ini
  /// yang tidak terikat rekening. Tanpa rekening: pemasukan − pengeluaran.
  late final int money = () {
    if (!hasAccounts) return flow(monthTx);
    final untied = monthTx.where(
      (t) => t.accountId == null || !_balances.containsKey(t.accountId),
    );
    return _balances.values.fold(0, (a, b) => a + b) + flow(untied);
  }();

  late final DateTime month = monthStart(now);
  late final List<Txn> monthTx = inMonth(month);
  late final List<Txn> prevMonthTx =
      inMonth(DateTime(month.year, month.month - 1));

  List<Txn> inMonth(DateTime m) {
    final a = monthStart(m), b = nextMonth(m);
    return all
        .where((t) => !t.occurredAt.isBefore(a) && t.occurredAt.isBefore(b))
        .toList();
  }

  /// Total pemasukan atau pengeluaran, tanpa utang piutang.
  static int sumOf(Iterable<Txn> t, TxType type) =>
      t.where((e) => e.type == type && !e.isLoan).fold(0, (a, e) => a + e.amount);

  /// Perubahan uang yang sebenarnya, termasuk utang piutang.
  static int flow(Iterable<Txn> t) =>
      t.fold(0, (a, e) => a + (e.isExpense ? -e.amount : e.amount));

  /// Penjelasan untuk layar yang totalnya tidak memuat utang piutang;
  /// null bila tidak ada.
  static String? loanNote(Iterable<Txn> t) {
    final x = loanSum(t);
    return x == null ? null : 'Utang piutang tidak dihitung: $x.';
  }

  /// "keluar Rp 50.000, masuk Rp 20.000"; null bila tidak ada utang piutang.
  static String? loanSum(Iterable<Txn> t) {
    final loans = t.where((e) => e.isLoan);
    if (loans.isEmpty) return null;
    int of(TxType x) =>
        loans.where((e) => e.type == x).fold(0, (a, e) => a + e.amount);
    final out = of(TxType.expense), inn = of(TxType.income);
    return [
      if (out > 0) 'keluar ${rp(out)}',
      if (inn > 0) 'masuk ${rp(inn)}',
    ].join(', ');
  }

  late final int monthIncome = sumOf(monthTx, TxType.income);
  late final int monthExpense = sumOf(monthTx, TxType.expense);
  late final int balance = monthIncome - monthExpense;

  late final int todayExpense = sumOf(
      monthTx.where((t) => sameDay(t.occurredAt, now)), TxType.expense);

  late final int daysTotal = daysInMonth(now);
  late final int dayIndex = now.day; // hari ke-n
  late final int daysLeft = daysTotal - now.day + 1; // termasuk hari ini

  /// Uang yang masih boleh dipakai bulan ini. Cicilan baru mengurangi
  /// setelah dibayar (tercatat sebagai pengeluaran).
  late final int spendable = () {
    if (s.monthlyBudget <= 0) return money;
    final budgetLeft = s.monthlyBudget - monthExpense;
    return hasAccounts || monthIncome > 0 ? min(budgetLeft, money) : budgetLeft;
  }();

  /// Batas aman per hari, dihitung dari awal hari ini.
  late final int safeDaily = () {
    // Sisa uang saat hari ini dimulai (pengeluaran hari ini belum dikurangi).
    final start = money + todayExpense;
    final int pool;
    if (s.monthlyBudget <= 0) {
      pool = start;
    } else {
      final budgetLeft = s.monthlyBudget - (monthExpense - todayExpense);
      pool = hasAccounts || monthIncome > 0 ? min(budgetLeft, start) : budgetLeft;
    }
    return max(0, (pool / daysLeft).floor());
  }();

  late final double todayProgress =
      safeDaily == 0 ? (todayExpense > 0 ? 1 : 0) : todayExpense / safeDaily;

  late final double avgDailyExpense =
      monthExpense / max(1, dayIndex);
  late final int projectedExpense = (avgDailyExpense * daysTotal).round();

  late final double savingsRate =
      monthIncome == 0 ? 0 : (monthIncome - monthExpense) / monthIncome;

  /// Rata-rata pengeluaran bulanan 3 bulan terakhir (tanpa bulan ini).
  late final int avgMonthlyExpense = () {
    final totals = [1, 2, 3]
        .map((i) => sumOf(inMonth(DateTime(month.year, month.month - i)),
            TxType.expense))
        .where((v) => v > 0)
        .toList();
    if (totals.isEmpty) return projectedExpense;
    return (totals.reduce((a, b) => a + b) / totals.length).round();
  }();

  /// Streak hari berturut-turut yang ada catatannya.
  late final int streak = () {
    final days = all.map((t) => dayOnly(t.occurredAt)).toSet();
    var d = dayOnly(now);
    if (!days.contains(d)) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(d)) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }();

  // ---------- Grafik ----------
  List<MonthTotals> lastMonths(int n) => List.generate(n, (i) {
        final m = DateTime(month.year, month.month - (n - 1 - i));
        final tx = inMonth(m);
        return MonthTotals(m, sumOf(tx, TxType.income), sumOf(tx, TxType.expense));
      });

  List<CatSlice> categoryBreakdown(DateTime m) =>
      breakdownOf(inMonth(m), inMonth(DateTime(m.year, m.month - 1)));

  /// Pengeluaran per kategori, dibandingkan dengan [before] bila diisi.
  static List<CatSlice> breakdownOf(Iterable<Txn> txns, [Iterable<Txn> before = const []]) {
    final tx = txns.where((t) => t.isSpending);
    final prev = before.where((t) => t.isSpending);
    final total = tx.fold<int>(0, (a, t) => a + t.amount);
    final byCat = <String, int>{};
    for (final t in tx) {
      byCat[t.category] = (byCat[t.category] ?? 0) + t.amount;
    }
    final prevByCat = <String, int>{};
    for (final t in prev) {
      prevByCat[t.category] = (prevByCat[t.category] ?? 0) + t.amount;
    }
    final list = byCat.entries.map((e) {
      final p = prevByCat[e.key];
      return CatSlice(categoryOf(e.key), e.value,
          total == 0 ? 0 : e.value / total, p == null || p == 0 ? null : e.value / p - 1);
    }).toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    return list;
  }

  /// Total kumulatif per hari dalam bulan [m] (default: pengeluaran).
  List<int> cumulativeDaily(DateTime m, {TxType type = TxType.expense}) {
    final n = daysInMonth(m);
    final perDay = List<int>.filled(n, 0);
    for (final t in inMonth(m).where((t) => t.type == type && !t.isLoan)) {
      perDay[t.occurredAt.day - 1] += t.amount;
    }
    var acc = 0;
    return [for (final v in perDay) acc += v];
  }

  // ---------- Audit harian ----------
  List<DayAudit> auditMonth(DateTime m) {
    final tx = inMonth(m);
    final n = daysInMonth(m);
    final expenses = List<int>.filled(n, 0);
    for (final t in tx.where((t) => t.isSpending)) {
      expenses[t.occurredAt.day - 1] += t.amount;
    }
    final nonZero = expenses.where((e) => e > 0).toList()..sort();
    final median = nonZero.isEmpty ? 0 : nonZero[nonZero.length ~/ 2];
    final dailyBudget = s.monthlyBudget > 0
        ? s.monthlyBudget / n
        : (avgMonthlyExpense > 0 ? avgMonthlyExpense / n : median.toDouble());

    // Sisa uang di akhir bulan m: uang sekarang dikurangi transaksi sesudahnya.
    final end = nextMonth(m);
    final int moneyEnd;
    if (hasAccounts || sameDay(monthStart(m), month)) {
      moneyEnd = money - flow(all.where((t) => !t.occurredAt.isBefore(end)));
    } else {
      moneyEnd = flow(tx);
    }
    final today = DateTime(now.year, now.month, now.day);

    return List.generate(n, (i) {
      final day = DateTime(m.year, m.month, i + 1);
      int? limit;
      int? balance;
      if (!day.isAfter(today)) {
        balance = moneyEnd - flow(tx.where((t) => t.occurredAt.day > i + 1));
        // Uang di awal hari = uang akhir bulan − transaksi hari itu & sesudahnya.
        final start = moneyEnd - flow(tx.where((t) => t.occurredAt.day > i));
        final int pool;
        if (s.monthlyBudget <= 0) {
          pool = start;
        } else {
          final spent = expenses.take(i).fold(0, (a, b) => a + b);
          final budgetLeft = s.monthlyBudget - spent;
          pool = hasAccounts || sumOf(tx, TxType.income) > 0
              ? min(budgetLeft, start)
              : budgetLeft;
        }
        limit = max(0, (pool / (n - i)).floor());
      }
      final dt = tx.where((t) => t.occurredAt.day == i + 1).toList();
      final exp = expenses[i];
      final inc = sumOf(dt, TxType.income);
      DayVerdict v;
      if (dt.isEmpty) {
        v = DayVerdict.none;
      } else if (dailyBudget <= 0) {
        v = DayVerdict.aman;
      } else if (exp <= dailyBudget * 0.7) {
        v = DayVerdict.hemat;
      } else if (exp <= dailyBudget) {
        v = DayVerdict.aman;
      } else {
        v = DayVerdict.boros;
      }
      final byCat = <String, int>{};
      for (final t in dt.where((t) => t.isSpending)) {
        byCat[t.category] = (byCat[t.category] ?? 0) + t.amount;
      }
      final top = byCat.isEmpty
          ? null
          : categoryOf((byCat.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .first
              .key);
      return DayAudit(day, exp, inc, dt, v,
          median > 0 && exp > median * 2 && nonZero.length >= 4, top, limit, balance,
          flow(dt.where((t) => t.isLoan)));
    });
  }

  // ---------- Rekomendasi ----------
  List<Advice> recommendations() {
    final out = <Advice>[];

    if (monthTx.isEmpty) {
      return const [
        Advice('wave', 'Mulai dari satu catatan',
            'Catat pemasukan bulan ini dulu, lalu pengeluaran harian lewat widget. Rekomendasi akan makin akurat setelah sekitar 7 hari.',
            Tone.info),
      ];
    }

    if (monthIncome == 0) {
      out.add(const Advice('gaji', 'Pemasukan belum dicatat',
          'Tambahkan gaji/pemasukan bulan ini supaya sisa uang & batas harian bisa dihitung dengan benar.',
          Tone.info));
    }

    // 0. Cicilan jatuh tempo
    final att = obligations.attention;
    if (att.isNotEmpty) {
      final late = att.where((x) => x.state == DueState.overdue).length;
      out.add(Advice(
          'calendar',
          late > 0
              ? '$late cicilan terlambat'
              : att.length == 1
              ? '${att.first.o.name} jatuh tempo ${att.first.daysLeft == 0 ? 'hari ini' : '${att.first.daysLeft} hari lagi'}'
              : '${att.length} cicilan segera jatuh tempo',
          'Siapkan ${rp(att.fold(0, (a, x) => a + x.o.amount))}. Tandai sudah dibayar di menu Cicilan & kewajiban.',
          late > 0 ? Tone.bad : Tone.warn));
    }

    // 1. Batas aman per hari
    if (spendable > 0) {
      out.add(Advice('target', 'Batas aman: ${rpShort(safeDaily)}/hari',
          'Sisa ${rp(spendable)} untuk $daysLeft hari ke depan${obligations.monthUnpaid > 0 ? ', termasuk cicilan belum dibayar ${rp(obligations.monthUnpaid)}' : ''}. Selama pengeluaran harian di bawah angka ini, bulan ini aman.',
          Tone.good));
    } else if (monthIncome > 0 || s.monthlyBudget > 0) {
      out.add(Advice('alert', 'Sudah lewat batas',
          'Pengeluaran sudah melebihi ${s.monthlyBudget > 0 ? 'budget' : 'pemasukan'} sebesar ${rp(-spendable)}. Tahan belanja non-esensial sampai akhir bulan.',
          Tone.bad));
    }

    // 2. Proyeksi akhir bulan
    final cap = s.monthlyBudget > 0 ? s.monthlyBudget : monthIncome;
    if (cap > 0 && dayIndex >= 5 && projectedExpense > cap) {
      final over = projectedExpense - cap;
      final cut = (over / max(1, daysLeft)).round();
      out.add(Advice('trend_down', 'Proyeksi bocor ${rpShort(over)}',
          'Dengan ritme sekarang (${rpShort(avgDailyExpense)}/hari), total bulan ini sekitar ${rp(projectedExpense)}. Kurangi sekitar ${rpShort(cut)} per hari untuk kembali aman.',
          Tone.warn));
    }

    // 3. Kategori yang melonjak
    final slices = categoryBreakdown(month);
    final spikes = slices
        .where((c) =>
            c.changeVsLastMonth != null &&
            c.changeVsLastMonth! > 0.3 &&
            c.amount > 100000)
        .toList();
    if (spikes.isNotEmpty) {
      final c = spikes.first;
      out.add(Advice(c.cat.key, '${c.cat.name} naik ${pct(c.changeVsLastMonth!)}',
          'Bulan ini ${rp(c.amount)} untuk ${c.cat.name.toLowerCase()}, lebih tinggi dari bulan lalu. Coba tetapkan jatah mingguan untuk kategori ini.',
          Tone.warn));
    } else if (slices.isNotEmpty && slices.first.share > 0.4) {
      final c = slices.first;
      out.add(Advice(c.cat.key, '${pct(c.share)} habis di ${c.cat.name}',
          'Satu kategori menyerap hampir setengah pengeluaran. Cek apakah ada yang bisa dipangkas atau diganti alternatif lebih murah.',
          Tone.info));
    }

    // 4. Kebocoran kecil (latte factor)
    final small = monthTx.where((t) => t.isSpending && t.amount <= 30000).toList();
    final smallSum = small.fold<int>(0, (a, t) => a + t.amount);
    if (small.length >= 8 && monthExpense > 0 && smallSum / monthExpense > 0.12) {
      out.add(Advice('leak', 'Bocor halus: ${rpShort(smallSum)}',
          '${small.length} transaksi kecil (≤ Rp30rb) = ${pct(smallSum / monthExpense)} pengeluaran. Kalau dikurangi separuhnya, kamu hemat sekitar ${rpShort(smallSum / 2 / dayIndex * daysTotal)} sebulan.',
          Tone.info));
    }

    // 5. Pola akhir pekan
    final weekend = monthTx.where((t) => t.isSpending && t.occurredAt.weekday >= 6);
    final weekday = monthTx.where((t) => t.isSpending && t.occurredAt.weekday < 6);
    final wkDays = _countDays(6), wdDays = _countDays(1);
    if (wkDays >= 2 && wdDays >= 4) {
      final we = weekend.fold<int>(0, (a, t) => a + t.amount) / wkDays;
      final wd = weekday.fold<int>(0, (a, t) => a + t.amount) / wdDays;
      if (wd > 0 && we > wd * 1.6) {
        out.add(Advice('weekend', 'Weekend ${(we / wd).toStringAsFixed(1)}× lebih boros',
            'Rata-rata ${rpShort(we)}/hari saat weekend vs ${rpShort(wd)} di hari kerja. Rencanakan aktivitas weekend dengan budget tetap.',
            Tone.info));
      }
    }

    // 6. Apa yang dilakukan dengan sisa uang
    out.addAll(_allocateSurplus());

    // 7. Kebiasaan mencatat
    if (streak >= 7) {
      out.add(Advice('streak', 'Mencatat $streak hari berturut-turut',
          'Catatan yang lengkap membuat batas harian dan perkiraanmu lebih tepat.',
          Tone.good));
    }
    return out;
  }

  int _countDays(int startWeekday) {
    var n = 0;
    for (var d = 1; d <= now.day; d++) {
      final w = DateTime(now.year, now.month, d).weekday;
      if (startWeekday == 6 ? w >= 6 : w < 6) n++;
    }
    return n;
  }

  /// Saran alokasi sisa uang. Aturan umum budgeting (bukan nasihat investasi).
  List<Advice> _allocateSurplus() {
    // Perkiraan sisa di akhir bulan berdasarkan ritme saat ini.
    final expectedLeft = monthIncome - max(monthExpense, projectedExpense);
    if (monthIncome == 0 || expectedLeft <= 0) return const [];

    final baseExpense = max(avgMonthlyExpense, projectedExpense);
    final efTarget = baseExpense * 3; // minimal 3× pengeluaran bulanan
    final efGap = max(0, efTarget - s.emergencyFund);
    final left = expectedLeft;

    if (efGap > 0) {
      final toEf = (left * 0.6).round();
      final toGoal = (left * 0.3).round();
      final treat = left - toEf - toGoal;
      final months = (efGap / max(1, toEf)).ceil();
      return [
        Advice('emergency', 'Sisa sekitar ${rpShort(left)}: prioritaskan dana darurat',
            'Saran alokasi: ${rpShort(toEf)} (60%) ke dana darurat, ${rpShort(toGoal)} (30%) tabungan tujuan, ${rpShort(treat)} (10%) self-reward.\n'
                'Target dana darurat ${rp(efTarget)} (3 kali pengeluaran bulanan), kurang ${rp(efGap)}, tercapai sekitar $months bulan lagi.',
            Tone.good),
      ];
    }
    final toGoal = (left * 0.5).round();
    final toLong = (left * 0.3).round();
    final treat = left - toGoal - toLong;
    return [
      Advice('growth', 'Dana darurat aman, sisa sekitar ${rpShort(left)}',
          'Saran alokasi: ${rpShort(toGoal)} (50%) tabungan tujuan (liburan, gadget, DP), ${rpShort(toLong)} (30%) tabungan/investasi jangka panjang sesuai profil risikomu, ${rpShort(treat)} (20%) self-reward tanpa rasa bersalah.',
          Tone.good),
    ];
  }
}
