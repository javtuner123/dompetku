import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/sync_service.dart';
import 'insights.dart';

/// Statistik yang dibagikan ke teman: hanya persentase & jumlah hari,
/// tidak pernah nominal.
class FriendStats {
  final String month; // yyyy-mm
  final int savingPct; // % pemasukan yang tersisa bulan ini (-100..100)
  final int hematDays; // hari "hemat" bulan ini
  final int recordedDays; // hari yang ada catatannya bulan ini
  final int streak; // hari berturut-turut mencatat

  const FriendStats({
    required this.month,
    required this.savingPct,
    required this.hematDays,
    required this.recordedDays,
    required this.streak,
  });

  Map<String, Object> toJson() => {
    'm': month,
    'sp': savingPct,
    'hd': hematDays,
    'rd': recordedDays,
    'st': streak,
  };

  static FriendStats? fromJson(Object? o) {
    if (o is! Map || o['m'] is! String) return null;
    int i(Object? v, int lo, int hi) => v is num ? v.toInt().clamp(lo, hi) : 0;
    return FriendStats(
      month: (o['m'] as String).length > 7
          ? (o['m'] as String).substring(0, 7)
          : o['m'] as String,
      savingPct: i(o['sp'], -100, 100),
      hematDays: i(o['hd'], 0, 31),
      recordedDays: i(o['rd'], 0, 31),
      streak: i(o['st'], 0, 3650),
    );
  }

  /// Dihitung dari data di HP (murni, mudah dites).
  static FriendStats of(Insights ins) {
    final now = ins.now;
    final days = ins.auditMonth(ins.month);
    final txDays = {
      for (final t in ins.all)
        DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day),
    };
    var d = DateTime(now.year, now.month, now.day);
    // Hari ini belum mencatat: streak dihitung sampai kemarin.
    if (!txDays.contains(d)) d = d.subtract(const Duration(days: 1));
    var streak = 0;
    while (txDays.contains(d) && streak < 3650) {
      streak++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return FriendStats(
      month:
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}',
      savingPct: ins.monthIncome <= 0
          ? 0
          : (ins.savingsRate * 100).round().clamp(-100, 100),
      hematDays: days.where((x) => x.verdict == DayVerdict.hemat).length,
      recordedDays: days.where((x) => x.txns.isNotEmpty).length,
      streak: streak,
    );
  }
}

class Friend {
  final String link;
  final String user;
  final String name;
  final bool accepted;
  final bool incoming; // permintaan untukku
  final FriendStats? stats;

  const Friend({
    required this.link,
    required this.user,
    required this.name,
    required this.accepted,
    required this.incoming,
    this.stats,
  });

  static Friend? fromJson(Object? o) {
    if (o is! Map) return null;
    final link = o['link'], user = o['user'], name = o['name'];
    if (link is! String || user is! String || name is! String) return null;
    return Friend(
      link: link,
      user: user,
      name: name,
      accepted: o['status'] == 'accepted',
      incoming: o['incoming'] == true,
      stats: FriendStats.fromJson(o['stats']),
    );
  }
}

class SharedMember {
  final String user;
  final String name;
  final bool me;
  final int total;
  const SharedMember(this.user, this.name, this.me, this.total);
}

class SharedGoal {
  final String id;
  final String name;
  final String icon;
  final int target;
  final int collected;
  final DateTime? deadline;
  final bool mine;
  final List<SharedMember> members;
  final String bank; // mis. "BCA"
  final String? holder; // user id pemegang rekening
  final String? holderName;

  const SharedGoal({
    this.bank = '',
    this.holder,
    this.holderName,
    required this.id,
    required this.name,
    required this.icon,
    required this.target,
    required this.collected,
    this.deadline,
    required this.mine,
    required this.members,
  });

  double get progress =>
      target <= 0 ? 0 : (collected / target).clamp(0.0, 1.0);
  int get remaining => max(0, target - collected);

  /// Bagian rata per anggota yang masih kurang.
  int get sharePerMember =>
      members.isEmpty ? remaining : (remaining / members.length).ceil();

  static SharedGoal? fromJson(Object? o) {
    if (o is! Map) return null;
    final id = o['id'], name = o['name'], target = o['target'];
    if (id is! String || name is! String || target is! num) return null;
    int n(Object? v) => v is num ? v.toInt() : 0;
    final dl = o['deadline'];
    return SharedGoal(
      id: id,
      name: name,
      icon: o['icon'] is String ? o['icon'] as String : 'target',
      target: target.toInt(),
      collected: n(o['collected']),
      deadline: dl is String ? DateTime.tryParse(dl) : null,
      mine: o['mine'] == true,
      bank: o['bank'] is String ? o['bank'] as String : '',
      holder: o['holder'] is String ? o['holder'] as String : null,
      holderName: o['holder_name'] is String ? o['holder_name'] as String : null,
      members: [
        if (o['members'] is List)
          for (final m in o['members'] as List)
            if (m is Map && m['user'] is String)
              SharedMember(
                m['user'] as String,
                m['name'] is String ? m['name'] as String : 'Anggota',
                m['me'] == true,
                n(m['total']),
              ),
      ],
    );
  }
}

/// Semua panggilan server untuk fitur Teman & tabungan bersama.
/// Butuh internet & login; kesalahan dilempar sebagai [OnlineError].
class FriendsService {
  static const _codeKey = 'friend_code';
  static const _statsAtKey = 'friend_stats_at';

  static Future<String?> cachedCode() async =>
      (await SharedPreferences.getInstance()).getString(_codeKey);

  /// Buat/perbarui profil teman; kembalikan (kode, berbagi statistik?).
  static Future<(String, bool)> ensureProfile(String name) =>
      SyncService.online((c, _) async {
        final r = await c.rpc('ensure_friend_profile', params: {'p_name': name});
        final m = r is List ? (r.isEmpty ? null : r.first) : r;
        if (m is! Map || m['code'] is! String) {
          throw const OnlineError('Gagal membuat kode teman.');
        }
        await (await SharedPreferences.getInstance()).setString(
          _codeKey,
          m['code'] as String,
        );
        return (m['code'] as String, m['share_stats'] != false);
      });

  /// Nama pemilik kode, untuk dikonfirmasi sebelum menambah teman.
  static Future<({String name, bool self, bool friend})?> lookup(String code) =>
      SyncService.online((c, _) async {
        final r = await c.rpc('lookup_friend', params: {'p_code': code});
        if (r is! Map || r['name'] is! String) return null;
        return (
          name: r['name'] as String,
          self: r['self'] == true,
          friend: r['friend'] == true,
        );
      });

  static String cleanCode(String code) =>
      code.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');

  static Future<void> setBank(String goal, String? holder, String bank) =>
      SyncService.online(
        (c, _) => c.rpc(
          'set_goal_bank',
          params: {'p_goal': goal, 'p_holder': holder, 'p_bank': bank},
        ),
      );

  static Future<List<Friend>> friends() => SyncService.online((c, _) async {
    final r = await c.rpc('friends_overview');
    return r is List
        ? r.map(Friend.fromJson).whereType<Friend>().toList()
        : const <Friend>[];
  });

  /// Kembalikan pesan untuk pengguna.
  static Future<String> request(String code) => SyncService.online((c, _) async {
    final clean = code.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (clean.length != 8) return 'Kode teman terdiri dari 8 huruf/angka.';
    final r = await c.rpc('request_friend', params: {'p_code': clean});
    return switch (r) {
      'sent' => 'Permintaan terkirim. Tunggu temanmu menerima.',
      'accepted' => 'Kalian sekarang berteman.',
      'already' => 'Kalian sudah berteman.',
      'pending' => 'Permintaan sudah terkirim sebelumnya.',
      'self' => 'Itu kode milikmu sendiri.',
      'not_found' => 'Kode tidak ditemukan. Cek lagi hurufnya.',
      'limit' => 'Terlalu banyak permintaan yang belum dijawab.',
      'no_profile' => 'Buat kode temanmu dulu.',
      _ => 'Gagal menambah teman.',
    };
  });

  static Future<void> respond(String link, bool accept) => SyncService.online(
    (c, _) => c.rpc(
      'respond_friend',
      params: {'p_link': link, 'p_accept': accept},
    ),
  );

  static Future<void> remove(String link) => SyncService.online(
    (c, _) => c.from('friend_links').delete().eq('id', link),
  );

  static Future<void> setShareStats(bool on) => SyncService.online(
    (c, uid) => c
        .from('friend_profiles')
        .update({'share_stats': on, 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', uid),
  );

  /// Kirim statistik (tanpa nominal), paling sering tiap 3 jam.
  static Future<void> pushStats(FriendStats s, {bool force = false}) async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_codeKey) == null) return; // belum memakai fitur Teman
    final last = p.getInt(_statsAtKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - last < const Duration(hours: 3).inMilliseconds) return;
    try {
      await SyncService.online(
        (c, uid) => c
            .from('friend_profiles')
            .update({
              'stats': s.toJson(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('user_id', uid),
      );
      await p.setInt(_statsAtKey, now);
    } on OnlineError {
      // offline: coba lagi nanti
    }
  }

  static Future<List<SharedGoal>> sharedGoals() =>
      SyncService.online((c, _) async {
        final r = await c.rpc('shared_goals_overview');
        final list = r is List ? r : const [];
        // Disimpan untuk Beranda (tetap tampil saat offline).
        await (await SharedPreferences.getInstance())
            .setString(_sharedKey, jsonEncode(list));
        return list.map(SharedGoal.fromJson).whereType<SharedGoal>().toList();
      });

  static const _sharedKey = 'shared_goals_cache';

  static Future<List<SharedGoal>> cachedShared() async {
    final raw = (await SharedPreferences.getInstance()).getString(_sharedKey);
    if (raw == null) return const [];
    try {
      final l = jsonDecode(raw);
      return l is List
          ? l.map(SharedGoal.fromJson).whereType<SharedGoal>().toList()
          : const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> createShared({
    required String name,
    required String icon,
    required int target,
    DateTime? deadline,
    required List<String> members,
    String? holder,
    String bank = '',
  }) => SyncService.online((c, uid) async {
    final id = await c.rpc(
      'create_shared_goal',
      params: {
        'p_name': name,
        'p_icon': icon,
        'p_target': target,
        'p_deadline': deadline?.toIso8601String().substring(0, 10),
        'p_members': members,
      },
    );
    if (id is String && (bank.isNotEmpty || holder != null)) {
      await c.rpc(
        'set_goal_bank',
        params: {'p_goal': id, 'p_holder': holder ?? uid, 'p_bank': bank},
      );
    }
  });

  static Future<void> addMember(String goal, String user) => SyncService.online(
    (c, _) => c.rpc('add_goal_member', params: {'p_goal': goal, 'p_user': user}),
  );

  /// Setoran (negatif = ambil kembali).
  static Future<void> deposit(String goal, int amount, String note) =>
      SyncService.online(
        (c, uid) => c.from('shared_goal_deposits').insert({
          'goal_id': goal,
          'user_id': uid,
          'amount': amount,
          'note': note.length > 60 ? note.substring(0, 60) : note,
        }),
      );

  static Future<void> leave(String goal) => SyncService.online(
    (c, uid) => c
        .from('shared_goal_members')
        .delete()
        .eq('goal_id', goal)
        .eq('user_id', uid),
  );

  static Future<void> deleteShared(String goal) => SyncService.online(
    (c, _) => c.from('shared_goals').delete().eq('id', goal),
  );
}
