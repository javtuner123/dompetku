import '../core/icons.dart';
import 'dart:math';

/// Target tabungan, mis. "Beli rumah Rp 500 jt".
///
/// Dana terkumpul diambil dari saldo kantong yang ditautkan ([accountId]),
/// atau dari angka [saved] yang diisi manual.
class Goal {
  final String id;
  final String name;
  /// Kunci ikon (lihat AppIcons). JSON tetap memakai kunci 'emoji'.
  final String icon;
  final int target;
  final int saved;
  final String? accountId;
  final DateTime? deadline;

  const Goal({
    required this.id,
    required this.name,
    this.icon = 'target',
    required this.target,
    this.saved = 0,
    this.accountId,
    this.deadline,
  });

  static const maxGoals = 20;
  static const maxAmount = 1000000000000;

  Goal copyWith({
    String? name,
    String? icon,
    int? target,
    int? saved,
    Object? accountId = _keep,
    Object? deadline = _keep,
  }) =>
      Goal(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        target: target ?? this.target,
        saved: saved ?? this.saved,
        accountId: identical(accountId, _keep) ? this.accountId : accountId as String?,
        deadline: identical(deadline, _keep) ? this.deadline : deadline as DateTime?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'emoji': icon,
        'target': target,
        'saved': saved,
        if (accountId != null) 'account_id': accountId,
        if (deadline != null) 'deadline': deadline!.toIso8601String().substring(0, 10),
      };

  /// Defensif: data bisa datang dari profil cloud.
  static Goal? fromJson(Object? o) {
    if (o is! Map) return null;
    final id = o['id'], name = o['name'], target = o['target'];
    if (id is! String || name is! String || target is! num) return null;
    int clampAmt(Object? v) =>
        v is num ? v.toInt().clamp(0, maxAmount) : 0;
    final dl = o['deadline'];
    return Goal(
      id: id,
      name: name.length > 40 ? name.substring(0, 40) : name,
      icon: AppIcons.goal(o['emoji'] is String ? o['emoji'] as String : null),
      target: clampAmt(target),
      saved: clampAmt(o['saved']),
      accountId: o['account_id'] is String ? o['account_id'] as String : null,
      deadline: dl is String ? DateTime.tryParse(dl) : null,
    );
  }

  static List<Goal> listFromJson(Object? o) => o is List
      ? o.map(fromJson).whereType<Goal>().take(maxGoals).toList()
      : const [];
}

const _keep = Object();


/// Perhitungan "butuh berapa lama lagi" berdasarkan kebiasaan menabung.
class GoalPlan {
  final int saved;
  final int target;
  /// Rata-rata sisa uang per bulan (pemasukan - pengeluaran).
  final int monthlySaving;
  /// Berapa bulan lengkap yang dipakai untuk menghitung rata-rata (0 = bulan ini saja).
  final int basisMonths;
  final DateTime now;
  final DateTime? deadline;

  const GoalPlan({
    required this.saved,
    required this.target,
    required this.monthlySaving,
    required this.basisMonths,
    required this.now,
    this.deadline,
  });

  int get remaining => max(0, target - saved);
  bool get done => remaining == 0;
  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  /// Bulan yang dibutuhkan dengan kebiasaan sekarang (null = tidak akan tercapai).
  int? get monthsNeeded {
    if (done) return 0;
    if (monthlySaving <= 0) return null;
    return (remaining / monthlySaving).ceil();
  }

  DateTime? get eta {
    final m = monthsNeeded;
    return m == null ? null : DateTime(now.year, now.month + m);
  }

  /// Sisa bulan sampai tenggat (min. 1).
  int? get monthsToDeadline {
    final d = deadline;
    if (d == null) return null;
    return max(1, (d.year - now.year) * 12 + d.month - now.month);
  }

  /// Tabungan per bulan yang dibutuhkan agar tepat waktu.
  int? get requiredPerMonth {
    final m = monthsToDeadline;
    if (m == null || done) return null;
    return (remaining / m).ceil();
  }

  bool? get onTrack {
    final r = requiredPerMonth;
    if (r == null) return deadline == null ? null : true;
    return monthlySaving >= r;
  }

  /// Rata-rata sisa uang per bulan dari maks. 3 bulan lengkap terakhir yang
  /// ada transaksinya. Kalau belum ada, pakai bulan berjalan.
  /// [months]: urutan lama -> baru, elemen terakhir = bulan berjalan.
  static (int, int) savingHabit(List<(int income, int expense)> months) {
    if (months.isEmpty) return (0, 0);
    final complete = months
        .sublist(0, months.length - 1)
        .where((m) => m.$1 > 0 || m.$2 > 0)
        .toList();
    final use = complete.length > 3 ? complete.sublist(complete.length - 3) : complete;
    if (use.isEmpty) {
      final cur = months.last;
      return (cur.$1 - cur.$2, 0);
    }
    final total = use.fold<int>(0, (a, m) => a + m.$1 - m.$2);
    return ((total / use.length).round(), use.length);
  }
}

/// "2 tahun 4 bulan", "7 bulan", "kurang dari sebulan".
String durationLabel(int months) {
  if (months <= 0) return 'kurang dari sebulan';
  final y = months ~/ 12, m = months % 12;
  if (y == 0) return '$m bulan';
  if (m == 0) return '$y tahun';
  return '$y tahun $m bulan';
}
