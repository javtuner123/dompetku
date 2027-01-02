import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/env.dart';
import '../core/theme.dart';
import '../data/categories.dart';
import '../data/db.dart';
import '../services/holiday_service.dart';
import '../data/bank_presets.dart';
import '../data/backup.dart';
import '../services/backup_service.dart';
import '../services/bank_auto_service.dart';
import '../services/salary_service.dart';
import '../services/update_service.dart';
import '../data/goals.dart';
import '../data/items.dart';
import '../data/debts.dart';
import '../data/obligations.dart';
import '../services/obligation_service.dart';
import '../services/extra_words.dart';
import '../services/friends_service.dart';
import '../data/models.dart';
import '../data/settings_store.dart';
import '../data/sync_service.dart';
import '../data/transfers.dart';
import '../services/insights.dart';
import '../services/learned_words.dart';
import '../services/lock_service.dart';
import '../services/notification_service.dart';
import '../services/widget_service.dart';

enum SyncState { idle, syncing, offline, error }

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  List<Txn> txns = [];
  List<Account> accounts = [];

  /// Saldo per rekening (id -> rupiah), dihitung dari transaksi.
  Map<String, int> balances = {};
  ObligationSummary obligations = ObligationSummary(const []);

  /// Jumlah transaksi terakhir di Beranda: 5, 10, 15, atau 0 (= semua).
  int recentLimit = 5;

  /// Tabungan bersama (cache dari server) untuk Beranda.
  List<SharedGoal> sharedGoals = const [];

  Map<String, String> _goalAccounts = {};

  /// Rekeningku untuk tabungan bersama [g] (mode bank masing-masing).
  /// Di HP lain dicocokkan lewat nama bank yang tersimpan di server.
  Account? sharedGoalAccount(SharedGoal g) {
    final linked = accountById(_goalAccounts[g.id]);
    final bank = g.myself?.bank ?? '';
    if (linked != null || bank.isEmpty) return linked;
    return accounts
        .where((a) => a.name.toLowerCase() == bank.toLowerCase())
        .firstOrNull;
  }

  Future<void> setSharedGoalAccount(String goalId, Account a) async {
    await FriendsService.setMyBank(goalId, a.name);
    _goalAccounts = {..._goalAccounts, goalId: a.id};
    await FriendsService.saveGoalAccounts(_goalAccounts);
    notifyListeners();
  }

  /// Ambil ulang tabungan bersama dari server (diam saat offline).
  Future<void> refreshShared() async {
    if (!requiresLogin || await FriendsService.cachedCode() == null) return;
    final ask = ++_sharedAsk;
    try {
      final raw = await FriendsService.fetchShared();
      if (ask != _sharedAsk) return; // ada setoran/permintaan yang lebih baru
      sharedGoals = await FriendsService.cacheShared(raw);
      notifyListeners();
    } on OnlineError {
      // offline: pakai cache
    }
  }

  int _sharedAsk = 0;

  /// Setoranku sudah diterima server: tampilkan langsung, lalu cek ulang.
  Future<void> sharedDeposited(String goal, int amount) async {
    _sharedAsk++;
    sharedGoals = await FriendsService.applyDeposit(goal, amount);
    notifyListeners();
    unawaited(refreshShared());
  }
  AppMode themeMode = AppMode.dark;
  AppAccent themeAccent = AppAccent.sage;

  Future<void> setTheme({AppMode? mode, AppAccent? accent}) async {
    themeMode = mode ?? themeMode;
    themeAccent = accent ?? themeAccent;
    notifyListeners(); // DompetkuApp yang menerapkan warnanya
    await SettingsStore.setTheme(themeMode.name, themeAccent.name);
    await WidgetService.saveTheme(themeMode, themeAccent);
  }

  static const recentLimits = [5, 10, 15, 0];

  Future<void> setRecentLimit(int n) async {
    if (!recentLimits.contains(n)) return;
    recentLimit = n;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('recent_limit', n);
  }
  int get totalBalance => balances.values.fold(0, (a, b) => a + b);

  /// Rekening yang dipilih otomatis saat mencatat (pengaturan HP ini).
  String? defaultAccountId;

  /// Server masih memakai schema.sql lama (tabel rekening belum ada).
  bool serverOutdated = false;

  /// Riwayat pindah saldo, terbaru dulu.
  List<Transfer> transfers = [];

  /// Riwayat pindah saldo baru tersimpan di HP ini (schema.sql lama).
  bool transfersLocal = false;

  Map<String, String> accountNames = {};

  /// Nama rekening untuk riwayat, termasuk yang sudah dihapus.
  String accountName(String? id) =>
      accountById(id)?.name ?? accountNames[id] ?? 'Rekening terhapus';

  Account? accountById(String? id) {
    if (id == null) return null;
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Rekening default yang masih ada (atau rekening pertama).
  String? get activeDefaultAccountId =>
      accountById(defaultAccountId)?.id ??
      (accounts.isEmpty ? null : accounts.first.id);
  AppSettings settings = const AppSettings();
  late Insights insights = Insights(const [], settings);

  /// Mode offline (tanpa env.json) tidak memerlukan login.
  bool get requiresLogin => Env.hasSupabase;
  bool loggedIn = false;
  bool onboarded = false;
  String? email;

  SyncState syncState = SyncState.idle;
  DateTime? lastSyncAt;
  int pending = 0;
  bool widgetInstalled = true;

  // ---------- Keamanan perangkat ----------
  /// Kunci aplikasi (sidik jari / wajah / PIN layar HP).
  bool appLock = false;
  bool _locked = false;

  /// Sembunyikan dari recent apps & blok screenshot.
  bool secureScreen = true;

  /// Layar kunci tampil hanya bila ada data yang perlu dilindungi.
  bool get locked => _locked && appLock && (loggedIn || !requiresLogin);

  /// Kunci lagi bila app di background lebih lama dari ini.
  static const lockAfter = Duration(seconds: 30);
  DateTime? _pausedAt;
  bool _authenticating = false;
  bool _observing = false;

  StreamSubscription<List<ConnectivityResult>>? _net;
  Timer? _retry;
  bool _online = true;

  Future<void> load() async {
    loggedIn = await SyncService.isLoggedIn;
    onboarded = await SettingsStore.isOnboarded();
    email = await SettingsStore.syncEmail();
    lastSyncAt = await SettingsStore.lastSyncAt();
    appLock = await SettingsStore.appLock();
    secureScreen = await SettingsStore.secureScreen();
    final (mode, accent) = await SettingsStore.theme();
    themeMode = AppMode.of(mode);
    themeAccent = AppAccent.of(accent);
    _locked = appLock; // selalu terkunci saat app baru dibuka
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    await reload();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) return; // dialog sidik jari/PIN memicu pause-resume
    if (state == AppLifecycleState.paused) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      if (appLock && at != null && DateTime.now().difference(at) >= lockAfter) {
        _locked = true;
        notifyListeners();
      }
    }
  }

  /// Minta sidik jari / PIN. Kembalikan null bila berhasil, atau pesan error.
  Future<String?> unlock() async {
    if (_authenticating) return null;
    _authenticating = true;
    final r = await LockService.authenticate(
      'Buka Dompetku untuk melihat keuanganmu',
    );
    _authenticating = false;
    _pausedAt = null;
    if (r == LockResult.ok) {
      _locked = false;
      notifyListeners();
      return null;
    }
    return LockService.message(r);
  }

  /// Aktifkan kunci perlu verifikasi dulu (memastikan kunci layar HP ada
  /// dan pemiliknya yang mengaktifkan). Kembalikan pesan error atau null.
  Future<String?> setAppLock(bool on) async {
    if (on == appLock) return null;
    if (!await LockService.available()) {
      return 'HP ini tidak mendukung kunci sidik jari/PIN.';
    }
    _authenticating = true;
    final r = await LockService.authenticate(
      on
          ? 'Verifikasi untuk mengaktifkan kunci'
          : 'Verifikasi untuk mematikan kunci',
    );
    _authenticating = false;
    _pausedAt = null;
    if (r != LockResult.ok) return LockService.message(r);
    appLock = on;
    _locked = false;
    await SettingsStore.setAppLock(on);
    notifyListeners();
    return null;
  }

  Future<void> setSecureScreen(bool on) async {
    secureScreen = on;
    await SettingsStore.setSecureScreen(on);
    await LockService.setSecureScreen(on);
    notifyListeners();
  }

  // ---------- Update aplikasi (GitHub Releases) ----------
  UpdateInfo? update;
  AppVersion? version;
  double? updateProgress; // null = tidak sedang mengunduh
  bool updateWaiting = false; // unduhan tertahan
  bool updateHere = false; // diunduh aplikasi sendiri: jangan ditutup dulu
  int _readyBuild = 0;
  bool _updateCleaned = false;
  bool updateReady = false; // sudah diunduh & diperiksa, tinggal dipasang
  String? updateError;

  Future<void> checkUpdate({bool force = false}) async {
    version ??= await UpdateService.current();
    if (force) unawaited(refreshWords(force: true));
    try {
      update = await UpdateService.check(force: force);
      updateError = null;
    } catch (_) {
      if (force) updateError = 'Tidak bisa cek update. Periksa internet.';
      notifyListeners();
      return;
    }
    notifyListeners();
    final u = update;
    if (updateProgress != null) return;
    if (u == null) {
      updateReady = false;
      if (!_updateCleaned) await UpdateService.cleanUp();
      _updateCleaned = true;
      return;
    }
    if (updateReady && _readyBuild == u.build) return;
    updateReady = await UpdateService.ready(u) != null;
    if (updateReady) _readyBuild = u.build;
    notifyListeners();
    // Unduhan tetap jalan selagi aplikasi ditutup: tampilkan lagi.
    if (!updateReady && await UpdateService.pending(u)) {
      unawaited(_fetchUpdate(u, install: false));
    }
  }

  /// Unduh, verifikasi, lalu buka pemasang Android.
  Future<void> applyUpdate() async {
    final u = update;
    if (u != null) await _fetchUpdate(u, install: true);
  }

  Future<void> _fetchUpdate(UpdateInfo u, {required bool install}) async {
    if (updateProgress != null) return;
    updateError = null;
    updateProgress = 0;
    notifyListeners();
    try {
      final path = await UpdateService.download(u, (v) {
        updateWaiting = v == null;
        updateProgress = v ?? updateProgress ?? 0;
        notifyListeners();
      }, foreground: () {
        final s = WidgetsBinding.instance.lifecycleState;
        return s == null || s == AppLifecycleState.resumed;
      }, onHere: () => updateHere = true);
      updateReady = true;
      _readyBuild = u.build;
      // Android menolak pemasang dibuka selagi aplikasi tidak di layar.
      final shown = WidgetsBinding.instance.lifecycleState;
      if (!install || (shown != null && shown != AppLifecycleState.resumed)) {
        return;
      }
      final r = await UpdateService.install(path);
      if (r == InstallResult.needsPermission) {
        updateError =
            'Izinkan "Instal aplikasi tak dikenal" untuk Dompetku, '
            'lalu ketuk Pasang sekarang.';
      } else if (r == InstallResult.failed) {
        updateError = 'Pemasang tidak bisa dibuka. Coba lagi.';
      }
    } on UpdateException catch (e) {
      updateError = e.message;
    } catch (_) {
      updateError = 'Unduhan gagal. Periksa internet lalu coba lagi.';
    } finally {
      updateProgress = null;
      updateWaiting = false;
      updateHere = false;
      notifyListeners();
    }
  }

  /// Libur nasional (bawaan + unduhan kalender Google).
  Map<String, Holiday> holidays = const {};

  /// Tarif bank (bawaan + unduhan dari GitHub), untuk usulan di form rekening.
  BankRates bankRates = BankRates.empty;

  /// Kata tambahan untuk kamus, seminggu sekali.
  Future<void> refreshWords({bool force = false}) async {
    if (!await ExtraWords.refreshIfStale(force: force)) return;
    await LearnedWords.load();
    notifyListeners();
    WidgetService.refresh();
  }

  Future<void> refreshBankRates() async {
    if (bankRates.products.isEmpty) bankRates = await BankRatesService.load();
    if (await BankRatesService.refreshIfStale()) {
      bankRates = await BankRatesService.load();
    }
    notifyListeners();
  }

  /// Perbarui data libur seminggu sekali (bila ada internet).
  Future<void> refreshHolidays() async {
    if (await HolidayService.refreshIfStale()) {
      holidays = await HolidayService.load();
      if (bankRates.products.isEmpty) bankRates = await BankRatesService.load();
      if (await SalaryService.runDue(userKey: email ?? 'local') > 0) {
        await reload();
      }
      notifyListeners();
    }
  }

  Future<void> reload() async {
    // Gaji otomatis yang sudah jatuh tempo dicatat dulu.
    holidays = await HolidayService.load();
    final user = email ?? 'local';
    if (await SalaryService.runDue(userKey: user) +
            await BankAutoService.runDue(userKey: user) +
            await ObligationService.runDue() >
        0) {
      WidgetService.refresh();
      if (requiresLogin) Future.microtask(sync);
    }
    txns = await LocalDb.instance.all();
    final rl = (await SharedPreferences.getInstance()).getInt('recent_limit');
    if (rl != null && recentLimits.contains(rl)) recentLimit = rl;
    accounts = await LocalDb.instance.accounts();
    transfers = await LocalDb.instance.transfers();
    accountNames = await LocalDb.instance.accountNames();
    transfersLocal = await SettingsStore.transfersLocal();
    settings = await SettingsStore.load(); // sebelum kata: memuat kategori
    await ExtraWords.load();
    await LearnedWords.load();
    defaultAccountId = await SettingsStore.defaultAccount();
    serverOutdated = await SettingsStore.serverOutdated();
    await LocalDb.instance.importDebts(settings.debts);
    debtRows = await LocalDb.instance.debts();
    final cloudDebts = await SettingsStore.debtsInCloud();
    debtsLocal = cloudDebts == false;
    pending = await LocalDb.instance.pendingCount(
      debts: cloudDebts == true,
      items: await SettingsStore.itemsInCloud() == true,
    );
    _recompute();
    // Statistik untuk teman (tanpa nominal), dibatasi tiap 3 jam.
    if (requiresLogin) {
      unawaited(FriendsService.pushStats(FriendStats.of(insights)));
    }
    sharedGoals = await FriendsService.cachedShared();
    _goalAccounts = await FriendsService.goalAccounts();
    notifyListeners();
  }

  void _recompute() {
    balances = computeBalances(accounts, txns);
    obligations = ObligationSummary.of(
      settings.obligations,
      txns.map((t) => t.id),
    );
    insights = Insights(
      txns,
      settings,
      obligations: obligations,
      balances: balances,
    );
    notifyListeners();
  }

  // ---------- Sync otomatis ----------

  /// Pantau koneksi: begitu internet tersambung, langsung sync.
  void startAutoSync() {
    if (!requiresLogin) return;
    _net ??= Connectivity().onConnectivityChanged.listen((r) {
      final wasOnline = _online;
      _online = r.any((e) => e != ConnectivityResult.none);
      if (_online && !wasOnline) sync();
      if (!_online) {
        syncState = SyncState.offline;
        notifyListeners();
      }
    });
    // Coba ulang berkala selama masih ada data yang belum terkirim.
    _retry ??= Timer.periodic(const Duration(minutes: 2), (_) {
      if (pending > 0 && _online) sync();
    });
    sync(full: true);
    refreshHolidays();
    refreshBankRates();
    refreshWords();
  }

  /// [full] = cocokkan juga data yang dihapus di server (tarik-untuk-refresh,
  /// saat app dibuka).
  Future<void> sync({bool full = false}) async {
    if (!loggedIn || syncState == SyncState.syncing) return;
    syncState = SyncState.syncing;
    notifyListeners();
    final r = await SyncService.sync(forceReconcile: full);
    switch (r) {
      case SyncResult.ok:
        syncState = SyncState.idle;
        lastSyncAt = DateTime.now();
      case SyncResult.notLoggedIn:
        // Sesi dicabut/kedaluwarsa -> kembali ke halaman login.
        loggedIn = false;
        syncState = SyncState.idle;
      case SyncResult.failed:
        syncState = _online ? SyncState.error : SyncState.offline;
        WidgetService.scheduleSyncWhenOnline();
      case SyncResult.notConfigured:
        syncState = SyncState.idle;
    }
    await reload();
    WidgetService.refresh();
  }

  /// Dipanggil saat app ke background.
  Future<void> onPaused() async {
    if (requiresLogin &&
        await LocalDb.instance.pendingCount(
              debts: await SettingsStore.debtsInCloud() == true,
              items: await SettingsStore.itemsInCloud() == true,
            ) >
            0) {
      await WidgetService.scheduleSyncWhenOnline();
    }
  }

  // ---------- Auth ----------

  Future<void> afterAuthenticated() async {
    loggedIn = true;
    email = await SettingsStore.syncEmail();
    onboarded = await SettingsStore.isOnboarded();
    await reload();
    notifyListeners();
    await sync();
    await NotificationService.schedule(settings);
  }

  Future<void> completeOnboarding(AppSettings s) async {
    await SettingsStore.setOnboarded();
    onboarded = true;
    await updateSettings(s);
  }

  Future<void> signOut() async {
    await SyncService.signOut();
    LearnedWords.items = const []; // tabelnya sudah dikosongkan signOut
    await WidgetService.clear();
    await NotificationService.cancelAll();
    txns = [];
    settings = const AppSettings();
    loggedIn = false;
    onboarded = false;
    email = null;
    lastSyncAt = null;
    pending = 0;
    _locked = false;
    _recompute();
  }

  // ---------- Transaksi ----------

  Future<Txn> add({
    required TxType type,
    required int amount,
    required String category,
    String note = '',
    DateTime? at,
    String? accountId,
    String? id,
  }) async {
    final now = DateTime.now();
    final t = Txn(
      id: id ?? const Uuid().v4(),
      type: type,
      amount: amount,
      category: category,
      note: note,
      occurredAt: at ?? now,
      updatedAt: now,
      accountId: accountById(accountId)?.id,
    );
    await LocalDb.instance.upsert(t);
    await _afterChange();
    return t;
  }

  /// Ubah transaksi (mis. salah nominal).
  Future<void> edit(
    Txn old, {
    required TxType type,
    required int amount,
    required String category,
    required String note,
    required DateTime at,
    String? accountId,
  }) async {
    await LocalDb.instance.upsert(
      old.copyWith(
        type: type,
        amount: amount,
        category: category,
        note: note,
        occurredAt: at,
        accountId: accountById(accountId)?.id,
        updatedAt: DateTime.now(),
        synced: false,
      ),
    );
    await _afterChange();
  }

  // ---------- Kata yang diingat ----------

  List<LearnedWord> get learned => LearnedWords.items;

  /// Ingat koreksi kategori; null bila tidak ada yang perlu diingat.
  Future<LearnedWord?> learnWord(String note, TxType type, String category,
      {String? said}) async {
    final w = await LearnedWords.learn(note, type, category, said: said);
    _learnedChanged();
    return w;
  }

  Future<void> forgetWord(String key) async {
    await LearnedWords.forget(key);
    _learnedChanged();
  }

  Future<void> forgetAllWords() async {
    await LearnedWords.clear();
    _learnedChanged();
  }

  void _learnedChanged() {
    notifyListeners();
    WidgetService.refresh();
    sync();
  }

  Future<void> remove(Txn t) async {
    await LocalDb.instance.softDelete(t.id);
    await _afterChange();
  }

  Future<void> restore(Txn t) async {
    await LocalDb.instance.upsert(
      t.copyWith(deleted: false, synced: false, updatedAt: DateTime.now()),
    );
    await _afterChange();
  }

  Future<void> _afterChange() async {
    await reload();
    WidgetService.refresh();
    sync();
  }

  // ---------- Rekening ----------

  /// Jadwal baru/berubah berlaku mulai hari ini (bulan lalu tidak ditagih).
  static AccountAuto _withStart(AccountAuto old, AccountAuto next) {
    if (!next.active) return AccountAuto.none;
    if (old.active && old.sameRules(next) && old.start.isNotEmpty) {
      return next.copyWith(start: old.start);
    }
    final t = DateTime.now();
    return next.copyWith(
      start:
          '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}',
    );
  }

  Future<Account> addAccount(
    String name,
    String icon,
    int balance, {
    AccountAuto auto = AccountAuto.none,
  }) async {
    final a = Account(
      id: const Uuid().v4(),
      name: name.trim(),
      icon: icon,
      opening: balance,
      auto: _withStart(AccountAuto.none, auto),
      sort: accounts.length,
      updatedAt: DateTime.now(),
    );
    await LocalDb.instance.upsertAccount(a);
    if (accounts.isEmpty) await setDefaultAccount(a.id);
    await _afterChange();
    return a;
  }

  Future<void> updateAccount(
    Account a, {
    String? name,
    String? icon,
    AccountAuto? auto,
  }) async {
    await LocalDb.instance.upsertAccount(
      a.copyWith(
        name: name?.trim(),
        icon: icon,
        auto: auto == null ? null : _withStart(a.auto, auto),
        updatedAt: DateTime.now(),
        synced: false,
      ),
    );
    await _afterChange();
  }

  /// Cocokkan dengan saldo asli di aplikasi bank. Mengembalikan selisihnya
  /// (positif = ternyata lebih banyak dari catatan).
  Future<int> setActualBalance(Account a, int actual) async {
    final diff = actual - (balances[a.id] ?? a.opening);
    if (diff != 0) {
      await LocalDb.instance.upsertAccount(
        a.copyWith(
          opening: a.opening + diff,
          updatedAt: DateTime.now(),
          synced: false,
        ),
      );
      await _afterChange();
    }
    return diff;
  }

  /// Pindah saldo antar rekening (top up e-wallet, tarik tunai, dll.).
  /// Bukan pemasukan/pengeluaran, jadi statistik tidak berubah.
  /// null bila tidak jadi dipindah (mis. rekeningnya baru saja dihapus).
  Future<Transfer?> transfer(
    Account from,
    Account to,
    int amount, {
    DateTime? at,
    String note = '',
  }) async {
    if (from.id == to.id || amount <= 0) return null;
    final now = DateTime.now();
    final x = Transfer(
      id: const Uuid().v4(),
      fromId: from.id,
      toId: to.id,
      amount: amount,
      note: note.length > Transfer.maxNote
          ? note.substring(0, Transfer.maxNote)
          : note,
      at: at ?? now,
      updatedAt: now,
    );
    final ok = await LocalDb.instance.saveTransfer(x);
    await _afterChange();
    return ok ? x : null;
  }

  /// Kembalikan saldo kedua rekening. false bila tidak bisa dibatalkan.
  Future<bool> cancelTransfer(Transfer x) async {
    final ok = await LocalDb.instance.cancelTransfer(x);
    await _afterChange();
    return ok;
  }

  /// Hapus rekening. Transaksinya tetap ada, hanya tidak terikat rekening.
  Future<void> deleteAccount(Account a) async {
    await LocalDb.instance.upsertAccount(
      a.copyWith(deleted: true, updatedAt: DateTime.now(), synced: false),
    );
    await _afterChange();
  }

  // ---------- Target ----------

  /// (rata-rata sisa uang per bulan, jumlah bulan dasar hitungan).
  (int, int) get savingHabit => GoalPlan.savingHabit([
    for (final m in insights.lastMonths(7)) (m.income, m.expense),
  ]);

  /// Dana terkumpul: saldo kantong tertaut, atau isian manual.
  int goalSaved(Goal g) {
    final acc = accountById(g.accountId);
    return acc == null
        ? g.saved
        : (balances[acc.id] ?? 0).clamp(0, Goal.maxAmount);
  }

  GoalPlan planFor(Goal g) {
    final (habit, basis) = savingHabit;
    return GoalPlan(
      saved: goalSaved(g),
      target: g.target,
      monthlySaving: habit,
      basisMonths: basis,
      now: DateTime.now(),
      deadline: g.deadline,
    );
  }

  /// Simpan target/cicilan/kategori, lalu muat ulang dari penyimpanannya.
  Future<void> _putItem(String kind, String key, Map<String, Object?> data) async {
    await Items.store.put(Item(kind, key, data));
    await _itemsChanged();
  }

  Future<void> _removeItem(String kind, String key) async {
    await Items.store.remove([Item.idOf(kind, key)]);
    await _itemsChanged();
  }

  Future<void> _itemsChanged() async {
    await SettingsStore.itemsChanged();
    settings = await SettingsStore.load();
    _recompute();
    await NotificationService.schedule(settings);
    WidgetService.refresh();
    sync();
  }

  Future<void> saveGoal(Goal g) => _putItem(Item.goal, g.id, g.toJson());

  Future<void> deleteGoal(Goal g) => _removeItem(Item.goal, g.id);

  // ---------- Cicilan & kewajiban ----------

  Future<void> saveObligation(Obligation o) async {
    await _putItem(Item.obligation, o.id, o.toJson());
    // Autodebet yang baru dinyalakan bisa langsung mencatat bulan ini.
    if (await ObligationService.runDue() > 0) await _afterChange();
  }

  // ---------- Kategori buatan sendiri ----------

  /// Tambah kategori, atau ubah [old].
  Future<Category> saveCategory(String name, String icon, TxType type,
      {Category? old}) async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final c = old == null
        ? Categories.added(clean, icon, type).$2
        : old.copyWith(name: clean, iconKey: icon);
    await _putItem(Item.category, c.key, Categories.toJson([c]).first);
    return c;
  }

  /// Yang masih dipakai transaksi hanya disembunyikan, supaya namanya tetap ada.
  Future<void> deleteCategory(Category c) async {
    final used = txns.any((t) => t.category == c.key);
    if (used) {
      await _putItem(
        Item.category,
        c.key,
        Categories.toJson([c.copyWith(hidden: true)]).first,
      );
    } else {
      await _removeItem(Item.category, c.key);
    }
    await LearnedWords.load(); // buang ingatan ke kategori ini
    notifyListeners();
  }

  // ---------- Cadangan ----------

  Future<int> restoreBackup(Backup b, {required bool undelete}) async {
    final n = await BackupService.restore(b, undelete: undelete);
    await _afterChange();
    await NotificationService.schedule(settings);
    return n;
  }

  // ---------- Utang & piutang ----------

  /// Isi tabel utang piutang, tanpa transaksinya (lihat [debts]).
  List<Debt> debtRows = const [];

  /// Server belum punya tabel debts: hanya sebagian yang tersimpan di cloud.
  bool debtsLocal = false;
  List<Debt> _debtsFor = const [];
  List<Txn> _debtTxns = const [];
  List<Debt> _debts = const [];

  /// Utang & piutang beserta transaksi pembayarannya.
  List<Debt> get debts {
    if (!identical(_debtsFor, debtRows) || !identical(_debtTxns, txns)) {
      _debtsFor = debtRows;
      _debtTxns = txns;
      _debts = attachDebtPayments(debtRows, txns);
    }
    return _debts;
  }

  /// Muat ulang & kirim; salin ke profil akun bila server belum punya tabelnya.
  Future<void> _debtsChanged() async {
    if (await SettingsStore.debtsInCloud() != true) {
      final all = attachDebtPayments(
        await LocalDb.instance.debts(),
        await LocalDb.instance.all(),
      );
      settings = settings.copyWith(debts: debtsForProfile(all));
      await SettingsStore.save(settings);
    }
    await _afterChange();
  }

  /// Dengan [accountId], saldo rekening itu ikut berubah: bertambah bila aku
  /// yang berutang, berkurang bila orang yang berutang.
  Future<void> saveDebt(Debt d, {String? accountId, DateTime? at}) async {
    final acc = accountById(accountId);
    await LocalDb.instance.saveDebts([d], [
      if (acc != null) buildDebtOrigin(d, acc.id, at ?? DateTime.now()),
    ]);
    await _debtsChanged();
  }

  /// Betulkan nominal/keterangan; saldo rekening asalnya ikut menyesuaikan.
  /// [moveAccount]: ganti rekening asalnya (null = saldo tidak ikut berubah).
  Future<bool> updateDebt(Debt d, int amount, String note,
      {bool moveAccount = false, String? accountId}) async {
    // Pakai catatan terbaru: pembayarannya bisa baru masuk dari HP lain.
    final cur = debts.where((x) => x.id == d.id).firstOrNull;
    if (cur == null) return false;
    final e = editDebt(cur, amount, note, DateTime.now(),
        moveAccount: moveAccount, accountId: accountId);
    if (e == null) return false;
    await LocalDb.instance.saveDebts([e.debt], e.txns);
    await _debtsChanged();
    return true;
  }

  /// [undoBalance]: hapus juga transaksi asalnya, jadi saldonya kembali.
  Future<void> deleteDebt(Debt d, {bool undoBalance = false}) async {
    await LocalDb.instance.removeDebt(
      d.id,
      txnId: undoBalance ? d.origin?.id : null,
    );
    await _debtsChanged();
  }

  /// Catat pembayaran/cicilan; kembalikan jumlah yang benar-benar terpakai.
  /// Dengan [accountId], saldo rekening itu ikut berubah.
  Future<int> payDebt(String person, DebtKind kind, int amount,
      {String? accountId, DateTime? at}) async {
    final before = debts;
    final r = buildDebtPayment(before, person, kind, amount,
        accountId: accountById(accountId)?.id,
        at: at ?? DateTime.now(),
        usedIds: {for (final t in txns) t.id});
    if (r.used == 0) return 0;
    await LocalDb.instance.saveDebts([
      for (final (i, d) in r.debts.indexed)
        if (!identical(d, before[i])) d,
    ], r.txns);
    await _debtsChanged();
    return r.used;
  }

  /// Hapus kewajiban. Riwayat pembayarannya tetap ada sebagai transaksi.
  Future<void> deleteObligation(Obligation o) =>
      _removeItem(Item.obligation, o.id);

  /// Tandai bulan [month] sudah dibayar (dicatat sebagai pengeluaran).
  Future<Txn> payObligation(
    Obligation o,
    DateTime month, {
    required int amount,
    required DateTime at,
    String? accountId,
  }) async {
    final t = ObligationService.payment(
      o,
      month,
      amount: amount,
      at: at,
      accountId: accountById(accountId)?.id,
    );
    await LocalDb.instance.upsert(t);
    await _afterChange();
    return t;
  }

  Future<void> setDefaultAccount(String? id) async {
    defaultAccountId = id;
    await SettingsStore.setDefaultAccount(id);
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings s) async {
    settings = s;
    await SettingsStore.save(s);
    _recompute();
    await NotificationService.schedule(s);
    WidgetService.refresh();
    sync();
  }

  Future<void> checkWidget() async {
    widgetInstalled = await WidgetService.hasInstalledWidget();
    notifyListeners();
  }

  @override
  void dispose() {
    _net?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
