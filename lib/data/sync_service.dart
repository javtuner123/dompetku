import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';

import '../core/env.dart';
import 'db.dart';
import 'models.dart';
import 'debts.dart';
import 'items.dart';
import 'settings_store.dart';
import 'transfers.dart';

enum SyncResult { notConfigured, notLoggedIn, ok, failed }

/// Hasil langkah auth. [error] null = sukses.
class AuthOutcome {
  final String? error;
  final bool needsCode; // daftar: perlu kode verifikasi dari email
  const AuthOutcome({this.error, this.needsCode = false});
  bool get ok => error == null;
}

/// Auth + sinkronisasi dua arah SQLite <-> Supabase (Postgres).
///
/// Sesi disimpan sebagai refresh token agar isolate background shortcut
/// juga bisa sync tanpa membuka aplikasi. Semua operasi sesi dijalankan
/// berurutan (lock) supaya rotasi refresh token tidak bertabrakan.
class SyncService {
  static Future<void> _tail = Future.value();

  /// Jalankan [fn] secara berurutan dengan operasi sesi lain di isolate ini.
  static Future<T> _locked<T>(Future<T> Function() fn) {
    final c = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        c.complete(await fn());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  static SupabaseClient _client() => SupabaseClient(
    Env.supabaseUrl,
    Env.supabaseAnonKey,
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
  );

  static String? _configProblem() {
    if (Env.hasSupabase) return null;
    return Env.configError == 'not-configured'
        ? 'Aplikasi belum terhubung ke server (env.json kosong).'
        : Env.configError;
  }

  static String _friendly(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login') || m.contains('invalid credentials')) {
      return 'Email atau password salah.';
    }
    if (m.contains('email not confirmed')) {
      return 'Email belum diverifikasi. Daftar ulang untuk kirim kode baru.';
    }
    if (m.contains('already registered') ||
        m.contains('already been registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (m.contains('expired') ||
        m.contains('invalid') && m.contains('otp') ||
        m.contains('token has expired')) {
      return 'Kode salah atau kedaluwarsa.';
    }
    if (m.contains('error sending') || m.contains('unexpected_failure')) {
      return 'Email gagal dikirim oleh server. Coba lagi beberapa saat lagi '
          'atau hubungi admin aplikasi.';
    }
    if (m.contains('rate limit') || e.statusCode == '429') {
      return 'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.';
    }
    if (m.contains('password')) return e.message;
    if (m.contains('signups not allowed')) {
      return 'Pendaftaran sedang ditutup oleh admin.';
    }
    // Jangan tampilkan pesan teknis/JSON mentah ke pengguna.
    if (e.message.trim().startsWith('{') || e.message.length > 120) {
      debugPrint('auth error: ${e.message}');
      return 'Terjadi kesalahan di server. Coba lagi nanti.';
    }
    return e.message;
  }

  static Future<AuthOutcome> _guard(
    Future<AuthOutcome> Function(SupabaseClient c) fn,
  ) async {
    final problem = _configProblem();
    if (problem != null) return AuthOutcome(error: problem);
    final c = _client();
    try {
      return await fn(c);
    } on AuthException catch (e) {
      return AuthOutcome(error: _friendly(e));
    } catch (e) {
      debugPrint('auth error: $e');
      return const AuthOutcome(
        error: 'Tidak bisa terhubung. Cek koneksi internet.',
      );
    } finally {
      await c.dispose();
    }
  }

  // ---------------- AUTH ----------------

  static Future<AuthOutcome> signIn(String email, String password) => _locked(
    () => _guard((c) async {
      final res = await c.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      await _onAuthenticated(c, res.session);
      return const AuthOutcome();
    }),
  );

  static Future<AuthOutcome> signUp(
    String name,
    String email,
    String password,
  ) => _locked(
    () => _guard((c) async {
      final res = await c.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        data: {'name': name.trim()},
      );
      if (res.session != null) {
        // Konfirmasi email dimatikan di Supabase -> langsung masuk.
        await _onAuthenticated(c, res.session);
        return const AuthOutcome();
      }
      // Supabase tidak memberi tahu jika email sudah dipakai (anti enumerasi):
      // identities kosong = email sudah terdaftar.
      if (res.user?.identities?.isEmpty ?? false) {
        return const AuthOutcome(
          error: 'Email ini sudah terdaftar. Silakan masuk.',
        );
      }
      return const AuthOutcome(needsCode: true);
    }),
  );

  static Future<AuthOutcome> verifySignup(String email, String code) => _locked(
    () => _guard((c) async {
      final res = await c.auth.verifyOTP(
        email: email.trim().toLowerCase(),
        token: code.trim(),
        type: OtpType.signup,
      );
      await _onAuthenticated(c, res.session);
      return const AuthOutcome();
    }),
  );

  static Future<AuthOutcome> sendResetCode(String email) => _locked(
    () => _guard((c) async {
      await c.auth.resetPasswordForEmail(email.trim().toLowerCase());
      return const AuthOutcome();
    }),
  );

  static Future<AuthOutcome> resetPassword(
    String email,
    String code,
    String newPassword,
  ) => _locked(
    () => _guard((c) async {
      final res = await c.auth.verifyOTP(
        email: email.trim().toLowerCase(),
        token: code.trim(),
        type: OtpType.recovery,
      );
      if (res.session == null) {
        return const AuthOutcome(error: 'Kode salah atau kedaluwarsa.');
      }
      final up = await c.auth.updateUser(UserAttributes(password: newPassword));
      await _onAuthenticated(
        c,
        c.auth.currentSession ?? res.session,
        user: up.user,
      );
      return const AuthOutcome();
    }),
  );

  /// Simpan sesi, pastikan data lokal milik user ini, tarik profil.
  static Future<void> _onAuthenticated(
    SupabaseClient c,
    Session? session, {
    User? user,
  }) async {
    if (session == null) throw const AuthException('Sesi tidak valid');
    final u = user ?? session.user;
    final prevOwner = await SettingsStore.ownerId();
    if (prevOwner != null && prevOwner != u.id) {
      // HP dipakai akun lain sebelumnya -> jangan campur data.
      await LocalDb.instance.wipe();
      await SettingsStore.wipeUserData();
    }
    _forgetAccess();
    _remember(session);
    await SettingsStore.setRefreshToken(session.refreshToken);
    await SettingsStore.setSyncEmail(u.email);
    await SettingsStore.setOwnerId(u.id);

    final meta = u.userMetadata ?? const {};
    final settings = AppSettings.fromProfile(meta, await SettingsStore.load());
    await SettingsStore.save(settings, markDirty: false);
    // Salinan lama di profil; begitu server punya tabelnya, ini kosong.
    await Items.store.importOld(
      Items.fromLists(meta['goals'], meta['obligations'], meta['categories']),
    );
    if (meta['onboarded'] == true) await SettingsStore.setOnboarded();
  }

  /// Logout: sync terakhir, cabut sesi di server, hapus data dari HP.
  static Future<void> signOut() => _locked(() async {
    final refresh = await SettingsStore.refreshToken();
    if (refresh != null && Env.hasSupabase) {
      final c = _client();
      try {
        await _syncWith(c, refresh);
        final s = await SettingsStore.refreshToken();
        if (s != null) {
          await c.auth.setSession(s);
          await c.auth.signOut();
        }
      } catch (_) {
        /* offline: tetap hapus lokal */
      } finally {
        await c.dispose();
      }
    }
    _forgetAccess();
    await LocalDb.instance.wipe();
    await SettingsStore.wipeUserData();
  });

  static Future<bool> get isLoggedIn async =>
      (await SettingsStore.refreshToken()) != null;

  // ---------------- SYNC ----------------

  /// Aman dipanggil kapan saja; berjalan berurutan, tidak dobel.
  static bool _queued = false;
  static Future<SyncResult> sync({bool forceReconcile = false}) async {
    if (!Env.hasSupabase) return SyncResult.notConfigured;
    if (_queued) return SyncResult.ok; // sudah ada sync yang menunggu giliran
    _queued = true;
    return _locked(() async {
      _queued = false;
      final refresh = await SettingsStore.refreshToken();
      if (refresh == null) return SyncResult.notLoggedIn;
      final c = _client();
      try {
        return await _syncWith(c, refresh, forceReconcile: forceReconcile);
      } finally {
        await c.dispose();
      }
    });
  }

  /// Token akses dari sesi terakhir. Selama masih berlaku, fitur online tidak
  /// perlu masuk ulang ke server dan tidak mengantre di belakang sinkronisasi.
  static ({String token, String uid, DateTime until})? _access;
  static SupabaseClient? _fast; // dipakai ulang supaya koneksinya tetap terbuka

  static void _remember(Session? s) {
    final exp = s?.expiresAt;
    if (s == null || exp == null) return;
    _access = (
      token: s.accessToken,
      uid: s.user.id,
      until: DateTime.fromMillisecondsSinceEpoch(
        exp * 1000,
      ).subtract(const Duration(minutes: 1)),
    );
    if (!_ready.isCompleted) _ready.complete();
    _ready = Completer<void>();
  }

  static Completer<void> _ready = Completer<void>();

  static void _forgetAccess() {
    _access = null;
    final c = _fast;
    _fast = null;
    c?.dispose();
  }

  static ({String token, String uid, DateTime until})? get _validAccess {
    final a = _access;
    return a != null && DateTime.now().isBefore(a.until) ? a : null;
  }

  /// Token yang masih berlaku; masuk ulang bila perlu.
  static Future<String> _ensureAccess() async {
    final ready = _validAccess;
    if (ready != null) return ready.uid;
    // Sinkron yang sedang berjalan juga membawa token baru: pakai yang lebih
    // dulu siap, tidak perlu menunggu seluruh sinkron selesai.
    final fresh = _ready.future.then((_) => _access?.uid ?? '');
    final uid = await Future.any([_refreshAccess(), fresh]);
    if (uid.isEmpty) throw const OnlineError('Sesi berakhir. Masuk lagi.');
    return uid;
  }

  static Future<String> _refreshAccess() => _locked(() async {
      final again = _validAccess; // sudah diperbarui selagi menunggu giliran
      if (again != null) return again.uid;
      final refresh = await SettingsStore.refreshToken();
      if (refresh == null) {
        throw const OnlineError('Masuk ke akun dulu untuk memakai fitur ini.');
      }
      final c = _client();
      try {
        final auth = await c.auth.setSession(refresh);
        await SettingsStore.setRefreshToken(auth.session?.refreshToken ?? refresh);
        _remember(auth.session);
        final uid = auth.user?.id;
        if (uid == null || _access == null) {
          throw const OnlineError('Sesi berakhir. Masuk lagi.');
        }
        return uid;
      } finally {
        await c.dispose();
      }
    });

  /// Jalankan [fn] dengan sesi login yang aktif (fitur online seperti Teman).
  /// Melempar [OnlineError] bila belum login / server belum diatur.
  static Future<T> online<T>(
    Future<T> Function(SupabaseClient c, String userId) fn,
  ) async {
    final problem = _configProblem();
    if (problem != null) throw OnlineError(problem);
    try {
      for (var retry = false; ; retry = true) {
        final uid = await _ensureAccess();
        final c = _fast ??= SupabaseClient(
          Env.supabaseUrl,
          Env.supabaseAnonKey,
          accessToken: () async => _access?.token,
        );
        try {
          return await fn(c, uid).timeout(const Duration(seconds: 25));
        } on PostgrestException catch (e) {
          // Token ditolak (mis. jam HP salah): masuk ulang sekali.
          if (retry || !const {'PGRST301', 'PGRST303'}.contains(e.code)) rethrow;
          _access = null;
        }
      }
    } on OnlineError {
      rethrow;
    } on PostgrestException catch (e) {
      if (_isMissingSchema(e) || e.code == 'PGRST202') {
        throw const OnlineError(
          'Server belum diperbarui. Jalankan ulang supabase/schema.sql di Supabase.',
        );
      }
      throw OnlineError('Server menolak permintaan (${e.code ?? 'error'}).');
    } on AuthRetryableFetchException {
      throw const OnlineError('Tidak ada koneksi internet. Coba lagi nanti.');
    } on AuthException {
      throw const OnlineError('Sesi berakhir. Masuk lagi.');
    } on TimeoutException {
      throw const OnlineError(
        'Koneksi lambat. Muat ulang dulu untuk melihat apakah sudah tersimpan.',
      );
    } catch (_) {
      throw const OnlineError('Tidak ada koneksi internet. Coba lagi nanti.');
    }
  }

  /// Tabel/kolom belum ada di server (schema.sql versi lama).
  static bool _isMissingSchema(PostgrestException e) {
    const codes = {'PGRST204', 'PGRST205', '42P01', '42703'};
    return codes.contains(e.code) ||
        e.message.contains('account') && e.message.contains('schema cache');
  }

  /// Server belum punya kolom accounts.auto (schema.sql lama).
  static bool _accountsAutoMissing = false;

  static const _page = 1000;

  /// Tarik semua baris yang berubah sejak [since], halaman demi halaman.
  ///
  /// Baris yang dikirim bersamaan punya `synced_at` yang persis sama, jadi
  /// batas halaman memakai waktu DAN id supaya tidak ada yang terlewat.
  /// Mulainya mundur sedikit untuk menangkap kiriman HP lain yang waktu itu
  /// belum selesai; baris yang sudah ada diabaikan saat digabung.
  static Future<void> _pull(
    SupabaseClient c,
    String table, {
    required String? since,
    required Future<void> Function(List<Map<String, dynamic>>) merge,
    required Future<void> Function(String) done,
  }) async {
    final start = since == null
        ? null
        : DateTime.parse(since)
              .toUtc()
              .subtract(const Duration(seconds: 10))
              .toIso8601String();
    String? at, id;
    while (true) {
      var q = c.from(table).select();
      if (at != null) {
        q = q.or(pageAfter(at, id!));
      } else if (start != null) {
        q = q.gt('synced_at', start);
      }
      final rows = await q
          .order('synced_at', ascending: true)
          .order('id', ascending: true)
          .limit(_page);
      if (rows.isEmpty) return;
      await merge(rows);
      at = rows.last['synced_at'] as String;
      id = rows.last['id'] as String;
      if (rows.length < _page) return done(at);
    }
  }

  static String pageAfter(String at, String id) =>
      'synced_at.gt."$at",and(synced_at.eq."$at",'
      'id.gt."${id.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}")';

  /// Cocokkan daftar id dengan server: buang yang sudah dihapus di sana, dan
  /// ambil lagi ([merge]) yang ternyata belum ada di HP ini.
  static Future<void> _reconcile(
    SupabaseClient c,
    String table, {
    Future<void> Function(List<Map<String, dynamic>>)? merge,
  }) async {
    final before = await LocalDb.instance.syncedIds(table);
    final remote = <String>{};
    for (String? last; ;) {
      var q = c.from(table).select('id');
      if (last != null) q = q.gt('id', last);
      final rows = await q.order('id', ascending: true).limit(_page);
      remote.addAll(rows.map((r) => r['id'] as String));
      if (rows.length < _page) break;
      last = rows.last['id'] as String;
    }
    // Server kosong total lebih mungkin gangguan daripada disengaja: jangan
    // sampai seluruh catatan di HP ikut terhapus.
    if (remote.isEmpty) return;
    await LocalDb.instance.purge(table, before.difference(remote));
    if (merge == null) return;
    final missing = remote.difference(await LocalDb.instance.allIds(table)).toList();
    for (var i = 0; i < missing.length; i += 100) {
      await merge(
        await c
            .from(table)
            .select()
            .inFilter('id', missing.skip(i).take(100).toList()),
      );
    }
  }

  /// Sinkron rekening. false = server belum punya tabel rekening.
  static Future<bool> _syncAccounts(
    SupabaseClient c,
    String userId,
    bool forceReconcile,
  ) async {
    try {
      final pending = await LocalDb.instance.unsyncedAccounts();
      _accountsAutoMissing = false;
      if (pending.isNotEmpty) {
        try {
          await c
              .from('accounts')
              .upsert(
                pending
                    .map((a) => {...a.toRemote(), 'user_id': userId})
                    .toList(),
              );
        } on PostgrestException catch (e) {
          if (!_isMissingSchema(e) || !e.message.contains('auto')) rethrow;
          // Server belum punya kolom admin/bunga: kirim tanpa kolom itu.
          _accountsAutoMissing = true;
          await c
              .from('accounts')
              .upsert(
                pending
                    .map(
                      (a) =>
                          {...a.toRemote(), 'user_id': userId}..remove('auto'),
                    )
                    .toList(),
              );
        }
        await LocalDb.instance.markAccountsSynced(pending);
      }
      await _pull(
        c,
        'accounts',
        since: (await SettingsStore.lastPullAccounts())?.toUtc().toIso8601String(),
        merge: (rows) => LocalDb.instance.mergeRemoteAccounts(
          rows.map<Account>((r) => Account.fromRemote(r)).toList(),
        ),
        done: (t) => SettingsStore.setLastPullAccounts(DateTime.parse(t)),
      );
      if (forceReconcile) {
        await _reconcile(c, 'accounts');
      }
      return true;
    } on PostgrestException catch (e) {
      if (!_isMissingSchema(e)) rethrow;
      debugPrint('server belum punya tabel accounts: ${e.message}');
      await SettingsStore.setServerOutdated(true);
      return false;
    }
  }

  /// Sinkron utang piutang. Tarik dulu baru kirim, supaya catatan lama yang
  /// baru dipindah dari HP ini tidak menimpa perubahan dari HP lain.
  static Future<void> _syncDebts(SupabaseClient c, String userId) async {
    final legacy = await SettingsStore.legacyDebts();
    await LocalDb.instance.importDebts(legacy);
    try {
      await _pull(
        c,
        'debts',
        since: await SettingsStore.lastPullDebts(),
        merge: (rows) => LocalDb.instance.mergeRemoteDebts(
          rows.map((r) => Debt.rowFromRemote(r)).toList(),
        ),
        done: SettingsStore.setLastPullDebts,
      );
      final pending = await LocalDb.instance.unsyncedDebts();
      for (var i = 0; i < pending.length; i += 500) {
        final chunk = pending.skip(i).take(500).toList();
        await c.from('debts').upsert([
          for (final r in chunk) {...Debt.rowToRemote(r), 'user_id': userId},
        ]);
        await LocalDb.instance.markDebtsSynced(chunk);
      }
      await SettingsStore.setDebtsInCloud(true);
      if (legacy.isNotEmpty) await SettingsStore.clearLegacyDebts();
    } on PostgrestException catch (e) {
      // Ditolak server: catatannya tetap di HP dan dicoba lagi nanti, jangan
      // sampai menahan transaksi lain.
      debugPrint('sinkron debts: ${e.code} ${e.message}');
      if (_isMissingSchema(e)) await SettingsStore.setDebtsInCloud(false);
    }
  }

  /// Sinkron target, cicilan, kategori, dan kata yang diingat. Tarik dulu baru
  /// kirim, seperti utang piutang.
  static Future<void> _syncItems(SupabaseClient c, String userId) async {
    await SettingsStore.load(); // pindahkan dulu dari penyimpanan lama
    try {
      await _pull(
        c,
        'user_items',
        since: await SettingsStore.lastPullItems(),
        merge: (rows) => LocalDb.instance.mergeRemoteItems(
          rows.map((r) => Item.rowFromRemote(r)).toList(),
        ),
        done: SettingsStore.setLastPullItems,
      );
      final pending = [
        for (final r in await LocalDb.instance.unsyncedItems())
          if (Item.valid(
            r['id'] as String,
            r['kind'] as String,
            r['data'] as String,
          ))
            r,
      ];
      for (var i = 0; i < pending.length; i += 500) {
        final chunk = pending.skip(i).take(500).toList();
        await c.from('user_items').upsert([
          for (final r in chunk) {...Item.rowToRemote(r), 'user_id': userId},
        ]);
        await LocalDb.instance.markItemsSynced(chunk);
      }
      await SettingsStore.setItemsInCloud(true);
    } on PostgrestException catch (e) {
      debugPrint('sinkron items: ${e.code} ${e.message}');
      if (_isMissingSchema(e)) await SettingsStore.setItemsInCloud(false);
    }
  }

  /// Sinkron riwayat pindah saldo. Bila tabelnya belum ada di server,
  /// catatannya tetap di HP dan dikirim begitu schema.sql dijalankan ulang.
  static Future<void> _syncTransfers(SupabaseClient c, String userId) async {
    try {
      final pending = await LocalDb.instance.unsyncedTransfers();
      for (var i = 0; i < pending.length; i += 500) {
        final chunk = pending.skip(i).take(500).toList();
        await c.from('transfers').upsert([
          for (final x in chunk) {...x.toRemote(), 'user_id': userId},
        ]);
        await LocalDb.instance.markTransfersSynced(chunk);
      }
      await _pull(
        c,
        'transfers',
        since: await SettingsStore.lastPullTransfers(),
        merge: (rows) => LocalDb.instance.mergeRemoteTransfers(
          rows.map<Transfer>((r) => Transfer.fromRemote(r)).toList(),
        ),
        done: SettingsStore.setLastPullTransfers,
      );
      await SettingsStore.setTransfersLocal(false);
    } on PostgrestException catch (e) {
      if (!_isMissingSchema(e)) rethrow;
      debugPrint('server belum punya tabel transfers: ${e.message}');
      await SettingsStore.setTransfersLocal(true);
    }
  }

  static Future<SyncResult> _syncWith(
    SupabaseClient c,
    String refresh, {
    bool forceReconcile = false,
  }) async {
    try {
      final auth = await c.auth.setSession(refresh);
      await SettingsStore.setRefreshToken(
        auth.session?.refreshToken ?? refresh,
      );
      _remember(auth.session);
      final userId = auth.user?.id;
      if (userId == null) return SyncResult.notLoggedIn;

      // 0) Utang piutang (sebelum profil: salinan lamanya ada di sana)
      await _syncDebts(c, userId);
      await _syncItems(c, userId);

      // 0a) Profil (budget, nama, dll.)
      if (await SettingsStore.profileDirty()) {
        final s = await SettingsStore.load();
        await c.auth.updateUser(
          UserAttributes(
            data: {
              ...s.toProfile(
                listsInCloud: await SettingsStore.itemsInCloud() == true,
              ),
              'onboarded': await SettingsStore.isOnboarded(),
            },
          ),
        );
        await SettingsStore.setProfileClean();
        final rotated = c.auth.currentSession?.refreshToken;
        if (rotated != null) await SettingsStore.setRefreshToken(rotated);
      }

      // 0b) Rekening (sebelum transaksi, karena transaksi merujuk rekening)
      var serverHasAccounts = await _syncAccounts(c, userId, forceReconcile);

      // 0c) Riwayat pindah saldo
      await _syncTransfers(c, userId);

      // 1) PUSH perubahan lokal
      final pending = await LocalDb.instance.unsynced();
      for (var i = 0; i < pending.length; i += 500) {
        final chunk = pending.skip(i).take(500).toList();
        Map<String, Object?> row(Txn t) {
          final m = {...t.toRemote(), 'user_id': userId};
          if (!serverHasAccounts) m.remove('account_id');
          return m;
        }

        try {
          await c.from('transactions').upsert(chunk.map(row).toList());
        } on PostgrestException catch (e) {
          if (!serverHasAccounts || !_isMissingSchema(e)) rethrow;
          // Skema server belum diperbarui: kirim tanpa kolom rekening.
          serverHasAccounts = false;
          await SettingsStore.setServerOutdated(true);
          await c.from('transactions').upsert(chunk.map(row).toList());
        }
        await LocalDb.instance.markSynced(chunk);
      }

      // 2) PULL perubahan dari perangkat lain.
      //    `synced_at` diisi server (trigger), jadi kebal beda jam HP.
      Future<void> merge(List<Map<String, dynamic>> rows) =>
          LocalDb.instance.mergeRemote(
            rows.map<Txn>((r) => Txn.fromRemote(r)).toList(),
          );
      await _pull(
        c,
        'transactions',
        since: (await SettingsStore.lastPull())?.toUtc().toIso8601String(),
        merge: merge,
        done: (t) => SettingsStore.setLastPull(DateTime.parse(t)),
      );

      // 3) REKONSILIASI: baris yang dihapus langsung di server (mis. lewat
      //    Table Editor) tidak punya jejak "perubahan", jadi sesekali kita
      //    cocokkan daftar id lengkap dan buang yang sudah tidak ada.
      final lastRec = await SettingsStore.lastReconcile();
      if (forceReconcile ||
          lastRec == null ||
          DateTime.now().difference(lastRec) > const Duration(hours: 12)) {
        await _reconcile(c, 'transactions', merge: merge);
        await SettingsStore.setLastReconcile(DateTime.now());
      }

      if (_accountsAutoMissing) {
        await SettingsStore.setServerOutdated(true);
      } else if (serverHasAccounts && await SettingsStore.serverOutdated()) {
        // Server baru diperbarui: kirim ulang semua agar rekening ikut tercatat.
        await SettingsStore.setServerOutdated(false);
        await LocalDb.instance.markAllUnsynced();
      }
      await SettingsStore.setLastSyncAt(DateTime.now());
      return SyncResult.ok;
    } on AuthException catch (e) {
      debugPrint('sync auth: ${e.message}');
      final code = e.statusCode ?? '';
      if (code == '400' || code == '401' || code == '403') {
        // Sesi dicabut / kedaluwarsa permanen -> minta login ulang.
        _forgetAccess();
        await SettingsStore.setRefreshToken(null);
        return SyncResult.notLoggedIn;
      }
      return SyncResult.failed;
    } catch (e) {
      debugPrint('sync error: $e');
      return SyncResult.failed;
    }
  }
}


/// Kesalahan fitur online, pesannya siap ditampilkan ke pengguna.
class OnlineError implements Exception {
  final String message;
  const OnlineError(this.message);
  @override
  String toString() => message;
}
