import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// SQLite lokal = sumber kebenaran (offline-first).
/// Dipakai oleh app utama DAN isolate background widget.
class LocalDb {
  LocalDb._();
  static final instance = LocalDb._();
  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'dompetku.db'),
      version: 3,
      onConfigure: (db) async {
        // WAL: aman dibaca/ditulis dari app & isolate widget bersamaan.
        await db.rawQuery('PRAGMA journal_mode=WAL');
      },
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE transactions(
            id TEXT PRIMARY KEY,
            type TEXT NOT NULL,
            amount INTEGER NOT NULL,
            category TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            occurred_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0,
            synced INTEGER NOT NULL DEFAULT 0,
            account_id TEXT
          )''');
        await db.execute(
          'CREATE INDEX idx_tx_occurred ON transactions(occurred_at)',
        );
        await _createAccounts(db);
      },
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          await db.execute(
            'ALTER TABLE transactions ADD COLUMN account_id TEXT',
          );
          await _createAccounts(db);
        }
        if (from == 2) {
          // v1 sudah dibuat dengan kolom auto di atas
          await db.execute(
            "ALTER TABLE accounts ADD COLUMN auto TEXT NOT NULL DEFAULT ''",
          );
        }
      },
    );
  }

  static Future<void> _createAccounts(Database db) => db.execute('''
        CREATE TABLE IF NOT EXISTS accounts(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '',
          opening INTEGER NOT NULL DEFAULT 0,
          sort INTEGER NOT NULL DEFAULT 0,
          auto TEXT NOT NULL DEFAULT '',
          updated_at INTEGER NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0,
          synced INTEGER NOT NULL DEFAULT 0
        )''');

  // ---------- Rekening ----------

  Future<void> upsertAccount(Account a) async => (await db).insert(
    'accounts',
    a.toDb(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  /// Simpan keduanya atau tidak sama sekali: uang yang dipindah tidak boleh
  /// berkurang di satu rekening tanpa bertambah di rekening lain.
  Future<void> upsertAccounts(List<Account> list) async {
    final batch = (await db).batch();
    for (final a in list) {
      batch.insert(
        'accounts',
        a.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Account>> accounts() async {
    final rows = await (await db).query(
      'accounts',
      where: 'deleted = 0',
      orderBy: 'sort, name',
    );
    return rows.map(Account.fromDb).toList();
  }

  Future<List<Account>> unsyncedAccounts() async {
    final rows = await (await db).query('accounts', where: 'synced = 0');
    return rows.map(Account.fromDb).toList();
  }

  Future<void> markAccountsSynced(Iterable<String> ids) async {
    final d = await db;
    final batch = d.batch();
    for (final id in ids) {
      batch.update('accounts', {'synced': 1}, where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> mergeRemoteAccounts(List<Account> remote) async {
    final d = await db;
    for (final r in remote) {
      final local = await d.query(
        'accounts',
        columns: ['updated_at'],
        where: 'id = ?',
        whereArgs: [r.id],
      );
      final localUpdated = local.isEmpty
          ? -1
          : local.first['updated_at'] as int;
      if (r.updatedAt.millisecondsSinceEpoch > localUpdated) {
        await upsertAccount(r.copyWith(synced: true));
      }
    }
  }

  Future<void> removeSyncedAccountsNotIn(Set<String> remoteIds) async {
    final d = await db;
    final local = await d.query(
      'accounts',
      columns: ['id'],
      where: 'synced = 1',
    );
    final batch = d.batch();
    for (final r in local) {
      final id = r['id'] as String;
      if (!remoteIds.contains(id)) {
        batch.delete('accounts', where: 'id = ?', whereArgs: [id]);
      }
    }
    await batch.commit(noResult: true);
  }

  Future<void> upsert(Txn t) async => (await db).insert(
    'transactions',
    t.toDb(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  /// Termasuk yang sudah dihapus (soft delete).
  Future<bool> exists(String id) async => (await (await db).query(
    'transactions',
    columns: ['id'],
    where: 'id = ?',
    whereArgs: [id],
    limit: 1,
  )).isNotEmpty;

  Future<void> softDelete(String id) async => (await db).update(
    'transactions',
    {
      'deleted': 1,
      'synced': 0,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    },
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<List<Txn>> all() async {
    final rows = await (await db).query(
      'transactions',
      where: 'deleted = 0',
      orderBy: 'occurred_at DESC',
    );
    return rows.map(Txn.fromDb).toList();
  }

  Future<List<Txn>> between(DateTime from, DateTime to) async {
    final rows = await (await db).query(
      'transactions',
      where: 'deleted = 0 AND occurred_at >= ? AND occurred_at < ?',
      whereArgs: [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
      orderBy: 'occurred_at DESC',
    );
    return rows.map(Txn.fromDb).toList();
  }

  Future<List<Txn>> unsynced() async {
    final rows = await (await db).query('transactions', where: 'synced = 0');
    return rows.map(Txn.fromDb).toList();
  }

  /// Hapus permanen baris lokal yang sudah tersinkron tapi tidak ada lagi
  /// di server. Baris yang belum terkirim (synced = 0) tidak disentuh.
  Future<int> removeSyncedNotIn(Set<String> remoteIds) async {
    final d = await db;
    final local = await d.query(
      'transactions',
      columns: ['id'],
      where: 'synced = 1',
    );
    final gone = local
        .map((r) => r['id'] as String)
        .where((id) => !remoteIds.contains(id))
        .toList();
    final batch = d.batch();
    for (final id in gone) {
      batch.delete('transactions', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
    return gone.length;
  }

  /// Hapus semua data lokal (dipakai saat logout / ganti akun).
  Future<void> wipe() async {
    final d = await db;
    await d.delete('transactions');
    await d.delete('accounts');
  }

  Future<int> pendingCount() async {
    final r = await (await db).rawQuery(
      'SELECT (SELECT COUNT(*) FROM transactions WHERE synced = 0) + '
      '(SELECT COUNT(*) FROM accounts WHERE synced = 0) AS n',
    );
    return (r.first['n'] as int?) ?? 0;
  }

  Future<void> markAllUnsynced() async {
    final d = await db;
    await d.update('transactions', {'synced': 0});
    await d.update('accounts', {'synced': 0});
  }

  Future<void> markSynced(Iterable<String> ids) async {
    final d = await db;
    final batch = d.batch();
    for (final id in ids) {
      batch.update(
        'transactions',
        {'synced': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Gabungkan data dari server: menang yang `updated_at`-nya paling baru.
  Future<int> mergeRemote(List<Txn> remote) async {
    final d = await db;
    var changed = 0;
    for (final r in remote) {
      final local = await d.query(
        'transactions',
        columns: ['updated_at'],
        where: 'id = ?',
        whereArgs: [r.id],
      );
      final localUpdated = local.isEmpty
          ? -1
          : local.first['updated_at'] as int;
      if (r.updatedAt.millisecondsSinceEpoch > localUpdated) {
        await upsert(r.copyWith(synced: true));
        changed++;
      }
    }
    return changed;
  }
}
