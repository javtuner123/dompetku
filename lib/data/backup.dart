import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../services/bank_auto_service.dart';
import '../services/salary_service.dart';
import 'debts.dart';
import 'items.dart';
import 'obligations.dart';

/// Isi file cadangan: salinan tabel di HP ditambah pengaturan.
///
/// Bentuknya JSON biasa, supaya tetap bisa dibaca kapan pun, bahkan tanpa
/// aplikasi ini.
class Backup {
  static const format = 1;
  static const tables = ['transactions', 'accounts', 'transfers', 'debts', 'items'];

  final DateTime created;

  /// Sidik akun pemiliknya, bukan id aslinya.
  final String owner;

  /// Email akun saat dicadangkan; bagian dari id gaji & bunga otomatis.
  final String user;
  final Map<String, List<Map<String, Object?>>> rows;
  final Map<String, Object?> settings;

  /// Baris yang rusak dan dilewati.
  final int broken;

  const Backup({
    required this.created,
    required this.owner,
    required this.user,
    required this.rows,
    required this.settings,
    this.broken = 0,
  });

  /// Banyaknya baris aktif (belum dihapus) di [table].
  int count(String table) =>
      (rows[table] ?? const []).where((r) => r['deleted'] == 0).length;

  static String ownerOf(String? uid) =>
      sha256.convert(utf8.encode('dompetku:${uid ?? 'lokal'}')).toString().substring(0, 24);

  String encode() => jsonEncode({
    'app': 'dompetku',
    'format': format,
    'created': created.toUtc().toIso8601String(),
    'owner': owner,
    'user': user,
    'settings': settings,
    'tables': {
      for (final t in tables)
        t: [
          for (final r in rows[t] ?? const <Map<String, Object?>>[])
            {...r}..remove('synced'),
        ],
    },
  });

  /// Melempar [BackupError] bila bukan cadangan Dompetku yang bisa dibaca.
  static Backup decode(List<int> bytes) {
    Object? o;
    try {
      o = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const BackupError(
        'File ini bukan cadangan Dompetku, atau isinya tidak lengkap.',
      );
    }
    if (o is! Map || o['app'] != 'dompetku' || o['tables'] is! Map) {
      throw const BackupError('File ini bukan cadangan Dompetku.');
    }
    if (o['format'] is! int || (o['format'] as int) > format) {
      throw const BackupError(
        'Cadangan ini dibuat Dompetku yang lebih baru. Perbarui aplikasinya '
        'dulu, lalu coba lagi.',
      );
    }
    final src = o['tables'] as Map;
    var broken = 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = <String, List<Map<String, Object?>>>{};
    for (final t in tables) {
      final seen = <String, Map<String, Object?>>{};
      for (final r in src[t] is List ? src[t] as List : const []) {
        final c = r is Map ? _clean(t, r, now) : null;
        c == null ? broken++ : seen[c['id'] as String] = c;
      }
      rows[t] = seen.values.toList();
    }
    return Backup(
      created: DateTime.tryParse('${o['created']}')?.toLocal() ?? DateTime(2000),
      owner: '${o['owner']}',
      user: o['user'] is String ? o['user'] as String : '',
      rows: rows,
      settings: o['settings'] is Map
          ? (o['settings'] as Map).cast<String, Object?>()
          : const {},
      broken: broken,
    );
  }

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static const _max = 1000000000000;

  /// Baris yang aman disimpan, atau null. Satu baris yang ditolak server bisa
  /// menahan sinkron semua baris lain, jadi aturannya sama dengan server.
  static Map<String, Object?>? _clean(String table, Map r, int now) {
    int? n(String k, int lo, int hi) {
      final v = r[k];
      return v is int && v >= lo && v <= hi ? v : null;
    }

    String text(String k, int max) {
      final v = r[k] is String ? r[k] as String : '';
      return v.length > max ? v.substring(0, max) : v;
    }

    String? id(String k) =>
        r[k] is String && _uuid.hasMatch(r[k] as String) ? r[k] as String : null;

    final updated = n('updated_at', 0, 1 << 52);
    if (updated == null) return null;
    final base = {
      'updated_at': updated > now ? now : updated,
      'deleted': r['deleted'] == 1 ? 1 : 0,
      'synced': 0,
    };
    final rowId = table == 'items' ? r['id'] : id('id');
    if (rowId is! String) return null;
    // Tahun 1970-2200: di luar itu pasti salah.
    final at = n('occurred_at', 0, 7258118400000);
    final amount = n('amount', 1, _max);
    switch (table) {
      case 'transactions':
        final cat = text('category', 40);
        if (at == null || amount == null || cat.isEmpty) return null;
        if (r['type'] != 'expense' && r['type'] != 'income') return null;
        return {
          'id': rowId,
          'type': r['type'],
          'amount': amount,
          'category': cat,
          'note': text('note', 200),
          'occurred_at': at,
          'account_id': id('account_id'),
          ...base,
        };
      case 'accounts':
        final name = text('name', 24), opening = n('opening', -_max, _max);
        if (name.trim().isEmpty || opening == null) return null;
        final auto = text('auto', 480);
        return {
          'id': rowId,
          'name': name,
          'emoji': text('emoji', 8),
          'opening': opening,
          'sort': n('sort', -1 << 30, 1 << 30) ?? 0,
          'auto': Item.decode(auto).isEmpty ? '' : auto,
          ...base,
        };
      case 'transfers':
        final from = id('from_id'), to = id('to_id');
        if (at == null || amount == null) return null;
        if (from == null || to == null || from == to) return null;
        return {
          'id': rowId,
          'from_id': from,
          'to_id': to,
          'amount': amount,
          'note': text('note', 200),
          'occurred_at': at,
          ...base,
        };
      case 'debts':
        final person = text('person', 40), date = text('date', 10);
        if (amount == null || person.trim().isEmpty) return null;
        if (r['kind'] != 'utang' && r['kind'] != 'piutang') return null;
        if (!RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(date) ||
            DateTime.tryParse(date) == null) {
          return null;
        }
        return {
          'id': rowId,
          'person': person,
          'kind': r['kind'],
          'amount': amount,
          'manual_paid': n('manual_paid', 0, _max) ?? 0,
          'pay_count': n('pay_count', 0, Debt.maxPayments) ?? 0,
          'note': text('note', 200),
          'date': date,
          ...base,
        };
      case 'items':
        final kind = text('kind', 24);
        final data = r['data'] is String ? r['data'] as String : '';
        if (!Item.valid(rowId, kind, data) || Item.decode(data).isEmpty) return null;
        return {
          'id': rowId,
          'kind': kind,
          'data': data,
          'sort': n('sort', 0, 1 << 52) ?? 0,
          ...base,
        };
    }
    return null;
  }

  /// Salinan untuk akun lain ([uid], [user]).
  ///
  /// Id di server unik untuk semua pengguna, jadi barisnya perlu id baru. Id
  /// baru dihitung dari id lama: memulihkan file yang sama dua kali tidak
  /// membuat catatan ganda. Id yang punya arti (gaji, bunga, cicilan,
  /// pembayaran utang) dihitung ulang dengan rumusnya masing-masing, supaya
  /// tetap tersambung dan tidak dicatat otomatis sekali lagi.
  Backup forAccount(String uid, String newUser) {
    final ids = <String, String>{};
    String map(String old) =>
        ids[old] ??= const Uuid().v5(uid, 'dompetku:pulih:$old');

    final months = _months();
    final accounts = [for (final a in rows['accounts']!) a['id'] as String];
    for (final m in months) {
      ids[SalaryService.txnId(user, m)] = SalaryService.txnId(newUser, m);
      for (final a in accounts) {
        ids[BankAutoService.feeId(user, a, m)] =
            BankAutoService.feeId(newUser, map(a), m);
        ids[BankAutoService.interestId(user, a, m)] =
            BankAutoService.interestId(newUser, map(a), m);
      }
    }
    for (final d in rows['debts']!) {
      final id = d['id'] as String, to = map(id);
      ids[Debt.originId(id)] = Debt.originId(to);
      for (var n = 0; n <= (d['pay_count'] as int); n++) {
        ids[Debt.paymentId(id, n)] = Debt.paymentId(to, n);
      }
    }
    const byId = {Item.goal, Item.obligation};
    String keyOf(Map<String, Object?> r) =>
        (r['id'] as String).substring((r['kind'] as String).length + 1);
    for (final r in rows['items']!) {
      if (r['kind'] != Item.obligation) continue;
      final id = keyOf(r), to = map(id);
      for (final m in months) {
        ids[Obligation.paymentId(id, m)] = Obligation.paymentId(to, m);
      }
    }

    Map<String, Object?> item(Map<String, Object?> r) {
      if (!byId.contains(r['kind'])) return r;
      final key = map(keyOf(r)), data = {...Item.decode(r['data']), 'id': key};
      if (data['account_id'] case final String a) data['account_id'] = map(a);
      return {
        ...r,
        'id': Item.idOf(r['kind'] as String, key),
        'data': jsonEncode(data),
      };
    }

    Object? ref(Object? v) => v is String && v.isNotEmpty ? map(v) : v;
    return Backup(
      created: created,
      owner: ownerOf(uid),
      user: newUser,
      broken: broken,
      settings: {
        ...settings,
        for (final k in const ['salary_account', 'default_account'])
          if (settings.containsKey(k)) k: ref(settings[k]),
      },
      rows: {
        for (final t in tables)
          t: [
            for (final r in rows[t]!)
              if (t == 'items')
                item(r)
              else
                {
                  ...r,
                  'id': map(r['id'] as String),
                  for (final k in const ['account_id', 'from_id', 'to_id'])
                    if (r.containsKey(k)) k: ref(r[k]),
                },
          ],
      },
    );
  }

  /// Bulan (yyyy-mm) yang mungkin punya catatan otomatis.
  List<String> _months() {
    int? lo, hi;
    for (final r in rows['transactions']!) {
      final at = r['occurred_at'] as int;
      if (lo == null || at < lo) lo = at;
      if (hi == null || at > hi) hi = at;
    }
    if (lo == null) return const [];
    final a = DateTime.fromMillisecondsSinceEpoch(lo);
    final b = DateTime.fromMillisecondsSinceEpoch(hi!);
    final n = (b.year - a.year) * 12 + b.month - a.month;
    if (n > 1200) return const []; // tanggalnya ngawur
    return [
      for (var i = -12; i <= n + 12; i++)
        Obligation.monthKey(DateTime(a.year, a.month + i)),
    ];
  }
}

class BackupError implements Exception {
  final String message;
  const BackupError(this.message);
}

/// Yang akan terjadi bila cadangan dipulihkan.
class RestorePlan {
  /// Belum ada di HP ini, per tabel (hanya baris aktif).
  final Map<String, int> missing;

  /// Masih ada di cadangan, tetapi sudah pernah dihapus di sini.
  final int removed;

  const RestorePlan(this.missing, this.removed);
  int get added => missing.values.fold(0, (a, b) => a + b);
}
