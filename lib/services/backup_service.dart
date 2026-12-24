import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../data/backup.dart';
import '../data/db.dart';
import '../data/settings_store.dart';

/// Menyimpan semua catatan ke satu file, dan memulihkannya.
class BackupService {
  static const _native = MethodChannel('dompetku/native');

  static Future<Backup> collect() async => Backup(
    created: DateTime.now(),
    owner: Backup.ownerOf(await SettingsStore.ownerId()),
    user: await SettingsStore.syncEmail() ?? 'local',
    settings: {
      // Tanpa daftar: isinya sudah ada di tabel.
      ...(await SettingsStore.load()).toProfile(listsInCloud: true)
        ..remove('goals')
        ..remove('obligations')
        ..remove('categories')
        ..remove('debts'),
      'default_account': await SettingsStore.defaultAccount() ?? '',
    },
    rows: await LocalDb.instance.dump(Backup.tables),
  );

  static String fileName(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'dompetku-${t.year}-${two(t.month)}-${two(t.day)}.json';
  }

  /// false bila user batal memilih tempat. Hasilnya dibaca ulang oleh sisi
  /// Android untuk memastikan filenya utuh.
  static Future<bool> save() async {
    final b = await collect();
    final bytes = await Isolate.run(() => utf8.encode(b.encode()));
    try {
      final ok = await _native.invokeMethod<bool>('backupSave', {
        'name': fileName(b.created),
        'bytes': bytes,
      });
      if (ok != true) return false;
    } on PlatformException {
      throw const BackupError(
        'File tidak bisa disimpan di sana. Pilih folder lain, lalu coba lagi.',
      );
    } on MissingPluginException {
      throw const BackupError('Cadangan hanya tersedia di HP Android.');
    }
    await SettingsStore.setLastBackup(b.created);
    return true;
  }

  /// Cadangan yang dipilih user, sudah disesuaikan untuk akun ini; null bila
  /// batal.
  static Future<({Backup backup, bool otherAccount})?> open() async {
    final Uint8List? bytes;
    try {
      bytes = await _native.invokeMethod<Uint8List>('backupOpen');
    } on PlatformException catch (e) {
      throw BackupError(
        e.code == 'big'
            ? 'File ini terlalu besar untuk cadangan Dompetku.'
            : 'File tidak bisa dibaca. Coba salin ke HP dulu.',
      );
    } on MissingPluginException {
      throw const BackupError('Cadangan hanya tersedia di HP Android.');
    }
    if (bytes == null) return null;
    return prepare(
      bytes,
      uid: await SettingsStore.ownerId(),
      user: await SettingsStore.syncEmail() ?? 'local',
    );
  }

  static Future<({Backup backup, bool otherAccount})> prepare(
    Uint8List bytes, {
    required String? uid,
    required String user,
  }) => Isolate.run(() {
    final b = Backup.decode(bytes);
    final other = uid != null && b.owner != Backup.ownerOf(uid);
    return (backup: other ? b.forAccount(uid, user) : b, otherAccount: other);
  });

  static Future<RestorePlan> plan(Backup b) => LocalDb.instance.planRestore(b);

  /// Tambahkan yang belum ada. Catatan yang masih ada di HP tidak diubah.
  /// [undelete]: kembalikan juga yang pernah dihapus.
  static Future<int> restore(Backup b, {required bool undelete}) async {
    final n = await LocalDb.instance.restore(b, undelete: undelete);
    await _restoreSettings(b.settings);
    await SettingsStore.itemsChanged();
    return n;
  }

  /// Hanya mengisi yang masih kosong.
  static Future<void> _restoreSettings(Map<String, Object?> m) async {
    final cur = await SettingsStore.load();
    final old = AppSettingsFill.from(m);
    final next = old.into(cur);
    if (!identical(next, cur)) await SettingsStore.save(next);
    final acc = m['default_account'];
    if (await SettingsStore.defaultAccount() == null && acc is String && acc.isNotEmpty) {
      final known = (await LocalDb.instance.accounts()).any((a) => a.id == acc);
      if (known) await SettingsStore.setDefaultAccount(acc);
    }
  }
}

/// Pengaturan dari cadangan, dipakai hanya untuk yang belum diisi di HP ini.
class AppSettingsFill {
  final AppSettings old;
  const AppSettingsFill(this.old);
  factory AppSettingsFill.from(Map<String, Object?> m) =>
      AppSettingsFill(AppSettings.fromProfile(m, const AppSettings()));

  AppSettings into(AppSettings cur) {
    final name = cur.name.isEmpty && old.name.isNotEmpty;
    final budget = cur.monthlyBudget == 0 && old.monthlyBudget > 0;
    final fund = cur.emergencyFund == 0 && old.emergencyFund > 0;
    final salary = !cur.salaryAuto && cur.salaryAmount == 0 && old.salaryAmount > 0;
    if (!name && !budget && !fund && !salary) return cur;
    return cur.copyWith(
      name: name ? old.name : null,
      monthlyBudget: budget ? old.monthlyBudget : null,
      emergencyFund: fund ? old.emergencyFund : null,
      salaryAuto: salary ? old.salaryAuto : null,
      salaryAmount: salary ? old.salaryAmount : null,
      salaryDay: salary ? old.salaryDay : null,
      salaryRule: salary ? old.salaryRule : null,
      salaryAccountId: salary ? old.salaryAccountId : cur.salaryAccountId,
      salaryStart: salary ? old.salaryStart : null,
      salaryLast: salary ? old.salaryLast : null,
      salaryCuti: salary ? old.salaryCuti : null,
    );
  }
}
