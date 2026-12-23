import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';

import '../core/env.dart';
import 'db.dart';
import 'models.dart';
import 'debts.dart';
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
    await SettingsStore.setRefreshToken(session.refreshToken);
    await SettingsStore.setSyncEmail(u.email);
    await SettingsStore.setOwnerId(u.id);

    final meta = u.userMetadata ?? const {};
    final settings = AppSettings.fromProfile(meta, await SettingsStore.load());
    await SettingsStore.save(settings, markDirty: false);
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

  /// Jalankan [fn] dengan sesi login yang aktif (fitur online seperti Teman).
  /// Melempar [OnlineError] bila belum login / server belum diatur.
  static Future<T> online<T>(
    Future<T> Function(SupabaseClient c, String userId) fn,
  ) => _locked(() async {
    final problem = _configProblem();
    if (problem != null) throw OnlineError(problem);
    final refresh = await SettingsStore.refreshToken();
    if (refresh == null) throw const OnlineError('Masuk ke akun dulu untuk memakai fitur ini.');
    final c = _client();
    try {
      final auth = await c.auth.setSession(refresh);
      await SettingsStore.setRefreshToken(auth.session?.refreshToken ?? refresh);
      final uid = auth.user?.id;
      if (uid == null) throw const OnlineError('Sesi berakhir. Masuk lagi.');
      final out = await fn(c, uid);
      final rotated = c.auth.currentSession?.refreshToken;
      if (rotated != null) await SettingsStore.setRefreshToken(rotated);
      return out;
    } on OnlineError {
      rethrow;
    } on PostgrestException catch (e) {
      if (_isMissingSchema(e) || e.code == 'PGRST202') {
        throw const OnlineError(
          'Server belum diperbarui. Jalankan ulang supabase/schema.sql di Supabase.',
        );
      }
      throw OnlineError('Server menolak permintaan (${e.code ?? 'error'}).');
    } on AuthException {
      throw const OnlineError('Sesi berakhir. Masuk lagi.');
    } catch (_) {
      throw const OnlineError('Tidak ada koneksi internet. Coba lagi nanti.');
    } finally {
      await c.dispose();
    }
  });

  /// Tabel/kolom belum ada di server (schema.sql versi lama).
  static bool _isMissingSchema(PostgrestException e) {
    const codes = {'PGRST204', 'PGRST205', '42P01', '42703'};
    return codes.contains(e.code) ||
        e.message.contains('account') && e.message.contains('schema cache');
  }

  /// Server belum punya kolom accounts.auto (schema.sql lama).
  static bool _accountsAutoMissing = false;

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
        await LocalDb.instance.markAccountsSynced(pending.map((a) => a.id));
      }
      final since = await SettingsStore.lastPullAccounts();
      var q = c.from('accounts').select();
      if (since != null) q = q.gt('synced_at', since.toUtc().toIso8601String());
      final rows = await q.order('synced_at').limit(1000);
      if (rows.isNotEmpty) {
        await LocalDb.instance.mergeRemoteAccounts(
          rows.map<Account>((r) => Account.fromRemote(r)).toList(),
        );
        await SettingsStore.setLastPullAccounts(
          DateTime.parse(rows.last['synced_at'] as String),
        );
      }
      if (forceReconcile) {
        final all = await c.from('accounts').select('id').limit(10000);
        await LocalDb.instance.removeSyncedAccountsNotIn(
          all.map((r) => r['id'] as String).toSet(),
        );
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
      while (true) {
        final since = await SettingsStore.lastPullDebts();
        var q = c.from('debts').select();
        if (since != null) q = q.gt('synced_at', since);
        final rows = await q.order('synced_at').limit(1000);
        if (rows.isEmpty) break;
        await LocalDb.instance.mergeRemoteDebts(
          rows.map((r) => Debt.rowFromRemote(r)).toList(),
        );
        await SettingsStore.setLastPullDebts(
          DateTime.parse(
            rows.last['synced_at'] as String,
          ).toUtc().toIso8601String(),
        );
        if (rows.length < 1000) break;
      }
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
      while (true) {
        final since = await SettingsStore.lastPullTransfers();
        var q = c.from('transfers').select();
        if (since != null) q = q.gt('synced_at', since);
        final rows = await q.order('synced_at').limit(1000);
        if (rows.isEmpty) break;
        await LocalDb.instance.mergeRemoteTransfers(
          rows.map<Transfer>((r) => Transfer.fromRemote(r)).toList(),
        );
        await SettingsStore.setLastPullTransfers(
          DateTime.parse(
            rows.last['synced_at'] as String,
          ).toUtc().toIso8601String(),
        );
        if (rows.length < 1000) break;
      }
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
      final userId = auth.user?.id;
      if (userId == null) return SyncResult.notLoggedIn;

      // 0) Utang piutang (sebelum profil: salinan lamanya ada di sana)
      await _syncDebts(c, userId);

      // 0a) Profil (budget, nama, dll.)
      if (await SettingsStore.profileDirty()) {
        final s = await SettingsStore.load();
        await c.auth.updateUser(
          UserAttributes(
            data: {
              ...s.toProfile(),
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
        await LocalDb.instance.markSynced(chunk.map((t) => t.id));
      }

      // 2) PULL perubahan dari perangkat lain.
      //    `synced_at` diisi server (trigger), jadi kebal beda jam HP.
      while (true) {
        final since = await SettingsStore.lastPull();
        var q = c.from('transactions').select();
        if (since != null) {
          q = q.gt('synced_at', since.toUtc().toIso8601String());
        }
        final rows = await q.order('synced_at').limit(1000);
        if (rows.isEmpty) break;
        await LocalDb.instance.mergeRemote(
          rows.map<Txn>((r) => Txn.fromRemote(r)).toList(),
        );
        await SettingsStore.setLastPull(
          DateTime.parse(rows.last['synced_at'] as String),
        );
        if (rows.length < 1000) break;
      }

      // 3) REKONSILIASI: baris yang dihapus langsung di server (mis. lewat
      //    Table Editor) tidak punya jejak "perubahan", jadi sesekali kita
      //    cocokkan daftar id lengkap dan buang yang sudah tidak ada.
      final lastRec = await SettingsStore.lastReconcile();
      if (forceReconcile ||
          lastRec == null ||
          DateTime.now().difference(lastRec) > const Duration(minutes: 10)) {
        final remoteIds = <String>{};
        const page = 1000;
        for (var from = 0; ; from += page) {
          final rows = await c
              .from('transactions')
              .select('id')
              .order('id')
              .range(from, from + page - 1);
          remoteIds.addAll(rows.map((r) => r['id'] as String));
          if (rows.length < page) break;
        }
        await LocalDb.instance.removeSyncedNotIn(remoteIds);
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
