import 'holiday_service.dart';
import 'extra_words.dart';
import 'learned_words.dart';
import 'bank_auto_service.dart';
import 'obligation_service.dart';
import 'update_service.dart';
import 'salary_service.dart';

import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/env.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/db.dart';
import '../data/categories.dart';
import '../data/models.dart';
import '../data/settings_store.dart';
import '../data/sync_service.dart';
import 'insights.dart';

/// Jembatan ke shortcut (widget) home screen Android.
///
/// Input dari shortcut memakai pop-up native (QuickInputActivity.kt) dengan
/// keyboard HP. Saat "Simpan" ditekan, Kotlin mengirim URI ke Dart:
///   dompetku://save?type=expense&amount=25000&cat=makan&note=...
///   dompetku://undo   -> batalkan catatan terakhir dari shortcut
///   dompetku://sync   -> sinkron (dipicu WorkManager saat internet kembali)
///   dompetku://daily  -> cek harian (gaji otomatis), walau app ditutup
class WidgetService {
  static const androidProvider = 'DompetWidgetProvider';
  static const undoWindow = Duration(minutes: 10);
  static const _native = MethodChannel('dompetku/native');

  static Future<void> registerCallback() =>
      HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);

  static Future<bool> hasInstalledWidget() async {
    try {
      return (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    } catch (_) {
      return true;
    }
  }

  /// Minta Android menjalankan sync begitu ada internet, walau app ditutup.
  static Future<void> scheduleSyncWhenOnline() async {
    try {
      await _native.invokeMethod('scheduleSync');
    } catch (_) {}
  }

  static Timer? _debounce;

  /// Dari app: gabungkan beberapa permintaan beruntun jadi satu update
  /// (mencegah shortcut berkedip).
  static void refresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () => refreshNow());
  }

  static Future<void> refreshNow({String? lastAction}) async {
    final settings = await SettingsStore.load();
    final loggedIn = await SyncService.isLoggedIn;
    final now = DateTime.now();
    final tx = await LocalDb.instance.between(
      DateTime(now.year, now.month - 3),
      nextMonth(now),
    );
    final hide = settings.widgetPrivacy;
    String money(int v) => hide ? 'Rp •••' : rp(v);

    // Saldo rekening untuk shortcut & pop-up input.
    final accounts = await LocalDb.instance.accounts();
    final bal = computeBalances(accounts, await LocalDb.instance.all());
    final ins = Insights(tx, settings, now: now, balances: bal);
    final total = bal.values.fold<int>(0, (a, b) => a + b);
    final balanceLine = accounts.isEmpty
        ? ''
        : 'Saldo ${money(total)}  ·  ${accounts.map((a) => '${a.name} ${money(bal[a.id] ?? 0)}').join('  ·  ')}';
    final defAcc = await SettingsStore.defaultAccount();
    final accJson = jsonEncode([
      for (final a in accounts) {'id': a.id, 'name': a.name},
    ]);

    await LearnedWords.load();
    final data = <String, String>{
      'balance_line': balanceLine,
      'accounts_json': accJson,
      'categories_json': jsonEncode([
        for (final t in TxType.values)
          for (final c in Categories.of(t))
            if (Categories.isCustom(c.key))
              {'k': c.key, 'n': c.name, 'i': t == TxType.income},
      ]),
      'learned_json': LearnedWords.encode(forWidget: true),
      'words_json': ExtraWords.current.encode(),
      'default_account': accounts.any((a) => a.id == defAcc)
          ? defAcc!
          : (accounts.isEmpty ? '' : accounts.first.id),
      'data_date': _ymd(now),
      'logged_in': (loggedIn || !Env.hasSupabase) ? 'true' : 'false',
      'today_spent': hide ? 'Rp •••' : rp(ins.todayExpense),
      'safe_daily': ins.safeDaily > 0
          ? 'Batas aman ${money(ins.safeDaily)}'
          : (settings.monthlyBudget == 0 && ins.monthIncome == 0
                ? 'Atur budget di app'
                : 'Batas hari ini habis'),
      'progress': '${(ins.todayProgress * 100).clamp(0, 100).round()}',
      'over': ins.todayProgress > 1 ? 'true' : 'false',
    };
    if (lastAction != null) {
      data['last_action'] = lastAction;
      data['last_action_at'] = '${now.millisecondsSinceEpoch}';
      data['last_action_until'] =
          '${now.add(undoWindow).millisecondsSinceEpoch}';
    }

    // Hanya tulis yang berubah -> lebih sedikit redraw.
    final prefs = await SharedPreferences.getInstance();
    var changed = false;
    for (final e in data.entries) {
      final cacheKey = 'wcache_${e.key}';
      if (prefs.getString(cacheKey) != e.value) {
        await HomeWidget.saveWidgetData(e.key, e.value);
        await prefs.setString(cacheKey, e.value);
        changed = true;
      }
    }
    if (changed) await HomeWidget.updateWidget(androidName: androidProvider);

    // Jadwalkan redraw tepat lewat tengah malam (sekali per hari).
    final today = _ymd(now);
    if (prefs.getString('w_sched') != today) {
      try {
        await HomeWidget.scheduleWidgetUpdates([
          DateTime(now.year, now.month, now.day + 1, 0, 1),
        ], androidName: androidProvider);
        await prefs.setString('w_sched', today);
      } catch (_) {}
    }
  }

  /// Kirim tema ke shortcut & pop-up input. Dua palet dikirim supaya mode
  /// "Ikuti HP" bisa dipilih sisi Android tanpa membuka aplikasi.
  static Future<void> saveTheme(AppMode mode, AppAccent accent) async {
    try {
      await HomeWidget.saveWidgetData('theme_mode', mode.name);
      await HomeWidget.saveWidgetData('theme_dark', Palette.dark(accent.dark).forWidget);
      await HomeWidget.saveWidgetData('theme_light', Palette.light(accent.light).forWidget);
      await HomeWidget.updateWidget(androidName: androidProvider);
    } catch (e) {
      debugPrint('widget theme: $e');
    }
  }

  /// Bersihkan semua angka di shortcut (dipakai saat logout).
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k
        in prefs.getKeys().where((k) => k.startsWith('wcache_')).toList()) {
      await prefs.remove(k);
    }
    for (final k in [
      'today_spent',
      'safe_daily',
      'progress',
      'over',
      'last_action',
      'last_action_at',
      'last_action_until',
      'data_date',
      'balance_line',
      'accounts_json',
      'learned_json',
      'categories_json',
      'default_account',
    ]) {
      await HomeWidget.saveWidgetData<String>(k, null);
    }
    await HomeWidget.saveWidgetData('logged_in', 'false');
    await HomeWidget.updateWidget(androidName: androidProvider);
  }

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Dijalankan di isolate background saat shortcut mengirim aksi.
@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null || uri.scheme != 'dompetku') return;
  await initializeDateFormatting('id_ID');
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  await SettingsStore.load(); // kategori buatan user
  await ExtraWords.load();
  final now = DateTime.now();

  switch (uri.host) {
    case 'save':
      // Validasi ketat: data datang dari luar isolate utama.
      final type = switch (uri.queryParameters['type']) {
        'expense' => TxType.expense,
        'income' => TxType.income,
        _ => null,
      };
      final amount = int.tryParse(uri.queryParameters['amount'] ?? '');
      final cat = uri.queryParameters['cat'] ?? '';
      // Rekening harus milik user (ada di DB lokal), selain itu diabaikan.
      final accParam = uri.queryParameters['acc'];
      final accountId = accParam == null
          ? null
          : (await LocalDb.instance.accounts())
                .where((a) => a.id == accParam)
                .map((a) => a.id)
                .firstOrNull;
      var note = (uri.queryParameters['note'] ?? '').trim();
      if (note.length > 60) note = note.substring(0, 60);
      if (type == null ||
          amount == null ||
          amount <= 0 ||
          amount > 1000000000000 ||
          !isValidCategory(cat, type)) {
        return;
      }
      if (Env.hasSupabase && !await SyncService.isLoggedIn) return;

      final id = const Uuid().v4();
      await LocalDb.instance.upsert(
        Txn(
          id: id,
          type: type,
          amount: amount,
          category: cat,
          note: note,
          occurredAt: now,
          updatedAt: now,
          accountId: accountId,
        ),
      );
      if (uri.queryParameters['fix'] == '1') {
        await LearnedWords.learn(note, type, cat,
            said: uri.queryParameters['said']);
      }
      await prefs.setString('w_last_tx', id);
      await prefs.setInt('w_last_tx_at', now.millisecondsSinceEpoch);
      final c = categoryOf(cat);
      await WidgetService.refreshNow(
        lastAction:
            'Tersimpan: ${c.name} ${type == TxType.income ? '+' : '−'}${rp(amount)}',
      );
      break;

    case 'undo':
      final id = prefs.getString('w_last_tx');
      final at = prefs.getInt('w_last_tx_at') ?? 0;
      if (id == null ||
          now.millisecondsSinceEpoch - at >
              WidgetService.undoWindow.inMilliseconds) {
        return;
      }
      await LocalDb.instance.softDelete(id);
      await prefs.remove('w_last_tx');
      await prefs.remove('w_last_tx_at');
      await WidgetService.refreshNow(
        lastAction: '↺ Catatan terakhir dibatalkan',
      );
      break;

    case 'sync':
      break;

    case 'daily': // WorkManager, sekali sehari: gaji otomatis
      await HolidayService.refreshIfStale();
      await ExtraWords.refreshIfStale();
      final user = await SettingsStore.syncEmail() ?? 'local';
      await SalaryService.runDue(userKey: user, now: now);
      await BankAutoService.runDue(userKey: user, now: now);
      await ObligationService.runDue(now: now);
      try {
        await UpdateService.check(); // notifikasi bila ada versi baru
      } catch (_) {}
      break;

    default:
      return;
  }
  await SyncService.sync();
  await WidgetService.refreshNow();
}
