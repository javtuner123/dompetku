import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'categories.dart';
import 'debts.dart';
import 'models.dart';
import 'goals.dart';
import 'items.dart';
import 'obligations.dart';

class AppSettings {
  final String name;
  final int monthlyBudget; // batas pengeluaran per bulan, 0 = belum diatur
  final int reminderHour;
  final int reminderMinute;
  final bool reminderOn;
  final int emergencyFund; // dana darurat yang sudah terkumpul
  final bool widgetPrivacy; // sembunyikan nominal di shortcut home screen
  final List<Goal> goals; // target tabungan
  final List<Obligation> obligations; // cicilan & kewajiban

  /// Penyimpanan lama utang & piutang. Sekarang di tabel debts; ini hanya
  /// salinan untuk profil akun selama server belum punya tabelnya.
  final List<Debt> debts;
  final List<Category> categories; // buatan user, termasuk yang disembunyikan

  // ---- Gaji otomatis ----
  final bool salaryAuto;
  final int salaryAmount;
  final int salaryDay; // 1-31; bila bulan lebih pendek -> tanggal terakhir
  /// 'exact' | 'fri' (Sabtu & Minggu libur -> Jumat) | 'sat' (Minggu libur -> Sabtu)
  final String salaryRule;
  final String? salaryAccountId;
  /// Tanggal fitur dinyalakan (yyyy-mm-dd): hanya gajian SETELAH tanggal ini
  /// yang dicatat, agar tidak dobel dengan catatan manual.
  final String salaryStart;
  /// Bulan gaji terakhir yang sudah dicatat otomatis (yyyy-mm).
  final String salaryLast;
  /// Cuti bersama ikut dihitung sebagai hari libur kantor.
  final bool salaryCuti;

  const AppSettings({
    this.name = '',
    this.monthlyBudget = 0,
    this.reminderHour = 21,
    this.reminderMinute = 0,
    this.reminderOn = true,
    this.emergencyFund = 0,
    this.widgetPrivacy = false,
    this.goals = const [],
    this.obligations = const [],
    this.debts = const [],
    this.categories = const [],
    this.salaryAuto = false,
    this.salaryAmount = 0,
    this.salaryDay = 25,
    this.salaryRule = 'exact',
    this.salaryAccountId,
    this.salaryStart = '',
    this.salaryLast = '',
    this.salaryCuti = false,
  });

  AppSettings copyWith({
    String? name,
    int? monthlyBudget,
    int? reminderHour,
    int? reminderMinute,
    bool? reminderOn,
    int? emergencyFund,
    bool? widgetPrivacy,
    List<Goal>? goals,
    List<Obligation>? obligations,
    List<Debt>? debts,
    List<Category>? categories,
    bool? salaryAuto,
    int? salaryAmount,
    int? salaryDay,
    String? salaryRule,
    Object? salaryAccountId = _keepAcc,
    String? salaryStart,
    String? salaryLast,
    bool? salaryCuti,
  }) =>
      AppSettings(
        name: name ?? this.name,
        monthlyBudget: monthlyBudget ?? this.monthlyBudget,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        reminderOn: reminderOn ?? this.reminderOn,
        emergencyFund: emergencyFund ?? this.emergencyFund,
        widgetPrivacy: widgetPrivacy ?? this.widgetPrivacy,
        goals: goals ?? this.goals,
        obligations: obligations ?? this.obligations,
        debts: debts ?? this.debts,
        categories: categories ?? this.categories,
        salaryAuto: salaryAuto ?? this.salaryAuto,
        salaryAmount: salaryAmount ?? this.salaryAmount,
        salaryDay: salaryDay ?? this.salaryDay,
        salaryRule: salaryRule ?? this.salaryRule,
        salaryAccountId: identical(salaryAccountId, _keepAcc)
            ? this.salaryAccountId
            : salaryAccountId as String?,
        salaryStart: salaryStart ?? this.salaryStart,
        salaryLast: salaryLast ?? this.salaryLast,
        salaryCuti: salaryCuti ?? this.salaryCuti,
      );

  Map<String, Object?> get _salaryMap => {
        'salary_auto': salaryAuto,
        'salary_amount': salaryAmount,
        'salary_day': salaryDay,
        'salary_rule': salaryRule,
        'salary_account': salaryAccountId,
        'salary_start': salaryStart,
        'salary_last': salaryLast,
        'salary_cuti': salaryCuti,
      };

  /// Banyaknya target & cicilan yang ikut disalin ke profil akun selama server
  /// belum punya tabelnya. Di HP sendiri tidak ada batasnya.
  static const profileMax = 20;

  /// Disimpan di user_metadata Supabase agar ikut pindah HP.
  /// [listsInCloud]: daftarnya sudah punya tabel sendiri, jadi salinan di
  /// profil dikosongkan.
  Map<String, Object> toProfile({bool listsInCloud = false}) => {
        'name': name,
        'monthly_budget': monthlyBudget,
        'reminder_hour': reminderHour,
        'reminder_minute': reminderMinute,
        'reminder_on': reminderOn,
        'emergency_fund': emergencyFund,
        'widget_privacy': widgetPrivacy,
        'goals': [
          if (!listsInCloud)
            for (final g in goals.take(profileMax)) g.toJson(),
        ],
        'obligations': [
          if (!listsInCloud)
            for (final o in obligations.take(profileMax)) o.toJson(),
        ],
        'debts': [for (final d in debts) d.toJson()],
        'categories': listsInCloud
            ? const <Object>[]
            : Categories.toJson(categories.take(profileMax * 2).toList()),
        ..._salaryMap.map((k, v) => MapEntry(k, v ?? '')),
      };

  factory AppSettings.fromProfile(Map<String, dynamic> m, AppSettings base) {
    int i(String k, int d) => m[k] is num ? (m[k] as num).toInt() : d;
    bool b(String k, bool d) => m[k] is bool ? m[k] as bool : d;
    String s(String k, String d) => m[k] is String ? m[k] as String : d;
    return AppSettings(
      name: s('name', base.name),
      monthlyBudget: i('monthly_budget', base.monthlyBudget).clamp(0, 1000000000000),
      reminderHour: i('reminder_hour', base.reminderHour).clamp(0, 23),
      reminderMinute: i('reminder_minute', base.reminderMinute).clamp(0, 59),
      reminderOn: b('reminder_on', base.reminderOn),
      emergencyFund: i('emergency_fund', base.emergencyFund).clamp(0, 1000000000000),
      widgetPrivacy: b('widget_privacy', base.widgetPrivacy),
      goals: base.goals,
      obligations: base.obligations,
      debts: m.containsKey('debts') ? Debt.listFromJson(m['debts']) : base.debts,
      categories: base.categories,
      salaryAuto: b('salary_auto', base.salaryAuto),
      salaryAmount: i('salary_amount', base.salaryAmount).clamp(0, 1000000000000),
      salaryDay: i('salary_day', base.salaryDay).clamp(1, 31),
      salaryRule: const ['exact', 'fri', 'sat'].contains(m['salary_rule'])
          ? m['salary_rule'] as String
          : base.salaryRule,
      salaryAccountId: m.containsKey('salary_account')
          ? (s('salary_account', '').isEmpty ? null : s('salary_account', ''))
          : base.salaryAccountId,
      salaryStart: s('salary_start', base.salaryStart),
      salaryLast: s('salary_last', base.salaryLast),
      salaryCuti: b('salary_cuti', base.salaryCuti),
    );
  }
}

const _keepAcc = Object();

class SettingsStore {
  static Future<SharedPreferences> _prefs() async {
    final p = await SharedPreferences.getInstance();
    await p.reload(); // isolate shortcut bisa saja baru menulis
    return p;
  }

  static Future<AppSettings> load() async {
    final p = await _prefs();
    await Items.migrate(p);
    final items = await Items.store.all();
    List<Map<String, Object?>> data(String kind) =>
        [for (final i in items) if (i.kind == kind) i.data];
    return AppSettings(
      name: p.getString('name') ?? '',
      monthlyBudget: p.getInt('monthlyBudget') ?? 0,
      reminderHour: p.getInt('reminderHour') ?? 21,
      reminderMinute: p.getInt('reminderMinute') ?? 0,
      reminderOn: p.getBool('reminderOn') ?? true,
      emergencyFund: p.getInt('emergencyFund') ?? 0,
      widgetPrivacy: p.getBool('widgetPrivacy') ?? false,
      goals: Goal.listFromJson(data(Item.goal)),
      obligations: Obligation.listFromJson(data(Item.obligation)),
      debts: _debts(p.getString('debts')),
      categories: Categories.custom = Categories.fromJson(data(Item.category)),
      salaryAuto: p.getBool('salaryAuto') ?? false,
      salaryAmount: p.getInt('salaryAmount') ?? 0,
      salaryDay: p.getInt('salaryDay') ?? 25,
      salaryRule: p.getString('salaryRule') ?? 'exact',
      salaryAccountId: p.getString('salaryAccount'),
      salaryStart: p.getString('salaryStart') ?? '',
      salaryLast: p.getString('salaryLast') ?? '',
      salaryCuti: p.getBool('salaryCuti') ?? false,
    );
  }

  static List<Debt> _debts(String? raw) {
    if (raw == null) return const [];
    try {
      return Debt.listFromJson(jsonDecode(raw));
    } catch (_) {
      return const [];
    }
  }

  /// Target, cicilan, dan kategori tidak ikut disimpan di sini: diubah satu
  /// per satu lewat [Items], supaya pengaturan yang sudah basi tidak menimpa
  /// perubahan dari widget atau HP lain.
  static Future<void> save(AppSettings s, {bool markDirty = true}) async {
    final p = await _prefs();
    await p.setString('name', s.name);
    await p.setInt('monthlyBudget', s.monthlyBudget);
    await p.setInt('reminderHour', s.reminderHour);
    await p.setInt('reminderMinute', s.reminderMinute);
    await p.setBool('reminderOn', s.reminderOn);
    await p.setInt('emergencyFund', s.emergencyFund);
    await p.setBool('widgetPrivacy', s.widgetPrivacy);
    await p.setString('debts', jsonEncode([for (final d in s.debts) d.toJson()]));
    await p.setBool('salaryAuto', s.salaryAuto);
    await p.setInt('salaryAmount', s.salaryAmount);
    await p.setInt('salaryDay', s.salaryDay);
    await p.setString('salaryRule', s.salaryRule);
    if (s.salaryAccountId == null) {
      await p.remove('salaryAccount');
    } else {
      await p.setString('salaryAccount', s.salaryAccountId!);
    }
    await p.setString('salaryStart', s.salaryStart);
    await p.setString('salaryLast', s.salaryLast);
    await p.setBool('salaryCuti', s.salaryCuti);
    if (markDirty) await p.setBool('profile_dirty', true);
  }

  static Future<bool> profileDirty() async =>
      (await _prefs()).getBool('profile_dirty') ?? false;
  static Future<void> setProfileClean() async =>
      (await _prefs()).setBool('profile_dirty', false);

  static Future<bool> isOnboarded() async =>
      (await _prefs()).getBool('onboarded') ?? false;
  static Future<void> setOnboarded([bool v = true]) async =>
      (await _prefs()).setBool('onboarded', v);

  // --- sesi Supabase (dibagi antara app & isolate shortcut) ---
  // Token login disimpan di brankas terenkripsi (Android Keystore + AES-GCM),
  // bukan SharedPreferences biasa. Versi lama dimigrasikan otomatis.
  static const _vault = FlutterSecureStorage();
  static const _tokenKey = 'sb_refresh';

  static Future<String?> refreshToken() async {
    try {
      final v = await _vault.read(key: _tokenKey);
      if (v != null) return v;
    } catch (e) {
      debugPrint('vault read: $e');
    }
    // Migrasi dari penyimpanan lama (teks biasa).
    final p = await _prefs();
    final old = p.getString(_tokenKey);
    if (old != null) {
      try {
        await _vault.write(key: _tokenKey, value: old);
        await p.remove(_tokenKey);
      } catch (e) {
        debugPrint('vault migrate: $e');
      }
    }
    return old;
  }

  static Future<void> setRefreshToken(String? t) async {
    final p = await _prefs();
    try {
      if (t == null) {
        await _vault.delete(key: _tokenKey);
      } else {
        await _vault.write(key: _tokenKey, value: t);
      }
      await p.remove(_tokenKey);
    } catch (e) {
      // Keystore rusak di sebagian kecil perangkat: tetap login daripada
      // memaksa keluar, tapi jangan pernah menyimpan token baru tanpa enkripsi
      // kecuali vault benar-benar gagal.
      debugPrint('vault write: $e');
      t == null ? await p.remove(_tokenKey) : await p.setString(_tokenKey, t);
    }
  }

  // --- keamanan perangkat (tidak ikut sinkron ke akun) ---
  static Future<bool> appLock() async =>
      (await _prefs()).getBool('app_lock') ?? false;
  static Future<void> setAppLock(bool v) async =>
      (await _prefs()).setBool('app_lock', v);

  /// Sembunyikan dari layar recent apps & blok screenshot (default: aktif).
  /// Boleh memakai mesin suara yang butuh internet bila suara offline belum
  /// siap. Ditulis juga oleh VoiceActivity.kt.
  static Future<bool> voiceOnline() async {
    final p = await _prefs();
    await p.reload();
    return p.getBool('voice_online') ?? false;
  }

  static Future<void> setVoiceOnline(bool v) async =>
      (await _prefs()).setBool('voice_online', v);

  static Future<bool> secureScreen() async =>
      (await _prefs()).getBool('secure_screen') ?? true;
  static Future<void> setSecureScreen(bool v) async =>
      (await _prefs()).setBool('secure_screen', v);

  // --- tema (setelan HP ini) ---
  static Future<(String?, String?)> theme() async {
    final p = await _prefs();
    return (p.getString('theme_mode'), p.getString('theme_accent'));
  }

  static Future<void> setTheme(String mode, String accent) async {
    final p = await _prefs();
    await p.setString('theme_mode', mode);
    await p.setString('theme_accent', accent);
  }

  static Future<String?> syncEmail() async =>
      (await _prefs()).getString('sb_email');
  static Future<void> setSyncEmail(String? e) async {
    final p = await _prefs();
    e == null ? await p.remove('sb_email') : await p.setString('sb_email', e);
  }

  /// Pemilik data lokal saat ini (user id Supabase).
  static Future<String?> ownerId() async =>
      (await _prefs()).getString('owner_uid');
  static Future<void> setOwnerId(String? id) async {
    final p = await _prefs();
    id == null ? await p.remove('owner_uid') : await p.setString('owner_uid', id);
  }

  static Future<DateTime?> lastSyncAt() async {
    final v = (await _prefs()).getInt('last_sync_at');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  static Future<void> setLastSyncAt(DateTime t) async =>
      (await _prefs()).setInt('last_sync_at', t.millisecondsSinceEpoch);

  /// Terakhir kali cadangan disimpan ke file dari HP ini.
  static Future<DateTime?> lastBackup() async {
    final v = (await _prefs()).getInt('last_backup');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  static Future<void> setLastBackup(DateTime t) async =>
      (await _prefs()).setInt('last_backup', t.millisecondsSinceEpoch);

  static Future<String?> defaultAccount() async =>
      (await _prefs()).getString('default_account');
  static Future<void> setDefaultAccount(String? id) async {
    final p = await _prefs();
    id == null ? await p.remove('default_account') : await p.setString('default_account', id);
  }

  static Future<DateTime?> lastPullAccounts() async {
    final v = (await _prefs()).getInt('last_pull_acc');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  static Future<void> setLastPullAccounts(DateTime t) async =>
      (await _prefs()).setInt('last_pull_acc', t.millisecondsSinceEpoch);

  /// Server memakai schema.sql lama (belum ada tabel rekening).
  static Future<bool> serverOutdated() async =>
      (await _prefs()).getBool('server_outdated') ?? false;
  static Future<void> setServerOutdated(bool v) async =>
      (await _prefs()).setBool('server_outdated', v);

  /// Server belum punya tabel riwayat pindah saldo (schema.sql lama).
  static Future<bool> transfersLocal() async =>
      (await _prefs()).getBool('transfers_local') ?? false;
  static Future<void> setTransfersLocal(bool v) async =>
      (await _prefs()).setBool('transfers_local', v);

  /// Server punya tabel utang piutang? null = belum pernah dicek.
  static Future<bool?> debtsInCloud() async =>
      (await _prefs()).getBool('debts_cloud');
  static Future<void> setDebtsInCloud(bool v) async =>
      (await _prefs()).setBool('debts_cloud', v);

  /// Server punya tabel fleksibel (user_items)? null = belum pernah dicek.
  static Future<bool?> itemsInCloud() async =>
      (await _prefs()).getBool('items_cloud');
  static Future<void> setItemsInCloud(bool v) async {
    final p = await _prefs();
    if (p.getBool('items_cloud') == v) return;
    await p.setBool('items_cloud', v);
    if (v) await p.setBool('profile_dirty', true); // kosongkan salinannya
  }

  /// Selama server belum punya tabelnya, perubahan dikirim lewat profil akun.
  static Future<void> itemsChanged() async {
    final p = await _prefs();
    if (p.getBool('items_cloud') != true) await p.setBool('profile_dirty', true);
  }

  static Future<String?> lastPullItems() async =>
      (await _prefs()).getString('last_pull_items');
  static Future<void> setLastPullItems(String t) async =>
      (await _prefs()).setString('last_pull_items', t);

  static Future<String?> lastPullDebts() async =>
      (await _prefs()).getString('last_pull_debt');
  static Future<void> setLastPullDebts(String t) async =>
      (await _prefs()).setString('last_pull_debt', t);

  static Future<List<Debt>> legacyDebts() async =>
      _debts((await _prefs()).getString('debts'));

  /// Semua sudah di tabel server: kosongkan salinan di profil akun.
  static Future<void> clearLegacyDebts() async {
    final p = await _prefs();
    await p.remove('debts');
    await p.setBool('profile_dirty', true);
  }

  static Future<String?> lastPullTransfers() async =>
      (await _prefs()).getString('last_pull_tr');
  static Future<void> setLastPullTransfers(String t) async =>
      (await _prefs()).setString('last_pull_tr', t);

  static Future<DateTime?> lastReconcile() async {
    final v = (await _prefs()).getInt('last_reconcile');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  static Future<void> setLastReconcile(DateTime t) async =>
      (await _prefs()).setInt('last_reconcile', t.millisecondsSinceEpoch);

  static Future<DateTime?> lastPull() async {
    final v = (await _prefs()).getString('sb_last_pull');
    return v == null ? null : DateTime.parse(v);
  }

  static Future<void> clearLastPull() async {
    final p = await _prefs();
    await p.remove('sb_last_pull');
    await p.remove('last_pull_acc');
    await p.remove('last_pull_tr');
    await p.remove('last_pull_debt');
    await p.remove('last_pull_items');
  }

  static Future<void> setLastPull(DateTime t) async =>
      (await _prefs()).setString('sb_last_pull', t.toUtc().toIso8601String());

  /// Hapus semua data milik user dari perangkat (logout / ganti akun).
  static Future<void> wipeUserData() async {
    final p = await _prefs();
    Categories.custom = const [];
    for (final k in [
      'name', 'monthlyBudget', 'reminderHour', 'reminderMinute', 'reminderOn',
      'emergencyFund', 'widgetPrivacy', 'profile_dirty', 'onboarded', 'goals', 'obligations', 'obl_notified', 'debts', 'categories',
      'friend_code', 'friend_stats_at', 'shared_goals_cache', 'shared_goal_accounts', 'friends_cache',
      'salaryAuto', 'salaryAmount', 'salaryDay', 'salaryRule', 'salaryAccount',
      'salaryStart', 'salaryLast', 'salaryCuti',
      'sb_refresh', 'sb_email', 'owner_uid', 'sb_last_pull', 'last_sync_at',
      'last_reconcile', 'last_pull_acc', 'last_pull_tr', 'transfers_local', 'last_pull_debt', 'debts_cloud', 'server_outdated', 'default_account',
      'w_last_tx', 'w_last_tx_at', 'learned_words', 'items_cloud', 'last_pull_items', 'last_backup',
    ]) {
      await p.remove(k);
    }
    try {
      await _vault.delete(key: _tokenKey);
    } catch (_) {}
  }
}
