import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'backup.dart';
import 'debts.dart';
import 'items.dart';
import 'models.dart';
import 'transfers.dart';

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
      version: 6,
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
        await _createTransfers(db);
        await _createDebts(db);
        await _createItems(db);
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
        if (from < 4) await _createTransfers(db);
        if (from < 5) await _createDebts(db);
        if (from < 6) await _createItems(db);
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

  static Future<void> _createTransfers(Database db) => db.execute('''
        CREATE TABLE IF NOT EXISTS transfers(
          id TEXT PRIMARY KEY,
          from_id TEXT NOT NULL,
          to_id TEXT NOT NULL,
          amount INTEGER NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          occurred_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0,
          synced INTEGER NOT NULL DEFAULT 0
        )''');

  static Future<void> _createDebts(Database db) => db.execute('''
        CREATE TABLE IF NOT EXISTS debts(
          id TEXT PRIMARY KEY,
          person TEXT NOT NULL,
          kind TEXT NOT NULL,
          amount INTEGER NOT NULL,
          manual_paid INTEGER NOT NULL DEFAULT 0,
          pay_count INTEGER NOT NULL DEFAULT 0,
          note TEXT NOT NULL DEFAULT '',
          date TEXT NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0,
          synced INTEGER NOT NULL DEFAULT 0
        )''');

  static Future<void> _createItems(Database db) => db.execute('''
        CREATE TABLE IF NOT EXISTS items(
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          data TEXT NOT NULL,
          sort INTEGER NOT NULL DEFAULT 0,
          updated_at INTEGER NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0,
          synced INTEGER NOT NULL DEFAULT 0
        )''');

  // ---------- Target, cicilan, kategori, kata yang diingat ----------

  Future<List<Item>> items() async => [
    for (final r in await (await db).query(
      'items',
      where: 'deleted = 0',
      orderBy: 'sort, id',
    ))
      Item.fromDb(r),
  ];

  Future<void> putItem(Item item, {bool toEnd = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await db).transaction((t) async {
      final old = (await t.query(
        'items',
        where: 'id = ?',
        whereArgs: [item.id],
      )).firstOrNull;
      final keep = old != null && !toEnd && old['deleted'] == 0;
      final row = Item(
        item.kind,
        item.key,
        item.data,
        sort: keep ? old['sort'] as int : now,
      ).toDb(DateTime.fromMillisecondsSinceEpoch(_after(old, now)));
      await t.insert('items', row, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Waktu ubah yang pasti lebih baru dari isinya sekarang, walau jam HP lain
  /// yang terakhir mengubahnya lebih cepat.
  static int _after(Map<String, Object?>? old, int now) =>
      max(now, ((old?['updated_at'] as int?) ?? 0) + 1);

  Future<void> removeItems(Iterable<String> ids) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.rawUpdate(
        'UPDATE items SET deleted = 1, synced = 0, '
        'updated_at = MAX(?, updated_at + 1) WHERE id = ? AND deleted = 0',
        [DateTime.now().millisecondsSinceEpoch, id],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Data dari penyimpanan lama: waktunya dibuat paling tua, supaya perubahan
  /// dari HP lain selalu menang. Yang sudah ada atau dihapus tidak disentuh.
  Future<void> importItems(List<Item> old) async {
    if (old.isEmpty) return;
    final batch = (await db).batch();
    for (final i in old) {
      batch.insert(
        'items',
        i.toDb(DateTime.fromMillisecondsSinceEpoch(1)),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, Object?>>> unsyncedItems() async =>
      (await db).query('items', where: 'synced = 0');

  Future<void> markItemsSynced(List<Map<String, Object?>> rows) => _markSynced(
    'items',
    [for (final r in rows) (r['id'] as String, r['updated_at'] as int)],
  );

  Future<void> mergeRemoteItems(List<Map<String, Object?>> remote) =>
      _merge('items', remote);

  // ---------- Utang & piutang ----------

  Future<List<Debt>> debts() async {
    final rows = await (await db).query(
      'debts',
      where: 'deleted = 0',
      orderBy: 'date, updated_at',
    );
    return rows.map(Debt.fromDb).toList();
  }

  /// Simpan utang beserta transaksinya: semuanya atau tidak sama sekali.
  Future<void> saveDebts(List<Debt> list, [List<Txn> txns = const []]) async {
    final now = DateTime.now();
    final batch = (await db).batch();
    for (final t in txns) {
      batch.insert(
        'transactions',
        t.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    for (final d in list) {
      batch.insert(
        'debts',
        d.toDb(now),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Hapus catatan utang; [txnId] = transaksi asalnya yang ikut dihapus.
  Future<void> removeDebt(String id, {String? txnId}) async {
    final gone = {
      'deleted': 1,
      'synced': 0,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };
    final batch = (await db).batch();
    batch.update('debts', gone, where: 'id = ?', whereArgs: [id]);
    if (txnId != null) {
      batch.update('transactions', gone, where: 'id = ?', whereArgs: [txnId]);
    }
    await batch.commit(noResult: true);
  }

  /// Pindahkan catatan dari penyimpanan lama (pengaturan/profil akun). Yang
  /// sudah ada atau sudah dihapus tidak disentuh. Waktunya dibuat paling tua
  /// supaya perubahan dari HP lain selalu menang.
  Future<void> importDebts(List<Debt> old) async {
    if (old.isEmpty) return;
    final batch = (await db).batch();
    for (final d in old) {
      batch.insert(
        'debts',
        d.toDb(DateTime.fromMillisecondsSinceEpoch(1)),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, Object?>>> unsyncedDebts() async =>
      (await db).query('debts', where: 'synced = 0');

  /// Tandai terkirim, kecuali yang berubah lagi selagi dikirim.
  Future<void> markDebtsSynced(List<Map<String, Object?>> rows) async {
    final batch = (await db).batch();
    for (final r in rows) {
      batch.update(
        'debts',
        {'synced': 1},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [r['id'], r['updated_at']],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> mergeRemoteDebts(List<Map<String, Object?>> remote) =>
      _merge('debts', remote);

  /// Gabungkan baris dari server: menang yang `updated_at`-nya paling baru.
  /// Satu transaksi, jadi ribuan baris tetap cepat dan tidak bentrok dengan
  /// perubahan dari widget.
  Future<int> _merge(String table, List<Map<String, Object?>> remote) async =>
      (await db).transaction((t) async {
        var changed = 0;
        for (var i = 0; i < remote.length; i += 500) {
          final chunk = remote.skip(i).take(500).toList();
          final local = {
            for (final r in await t.query(
              table,
              columns: ['id', 'updated_at'],
              where: 'id IN (${List.filled(chunk.length, '?').join(',')})',
              whereArgs: [for (final r in chunk) r['id']],
            ))
              r['id']: r['updated_at'] as int,
          };
          final batch = t.batch();
          for (final r in chunk) {
            if ((r['updated_at'] as int) <= (local[r['id']] ?? -1)) continue;
            batch.insert(table, r, conflictAlgorithm: ConflictAlgorithm.replace);
            changed++;
          }
          await batch.commit(noResult: true);
        }
        return changed;
      });

  /// Tandai terkirim, kecuali yang berubah lagi selagi dikirim: perubahan itu
  /// dikirim di sinkron berikutnya.
  Future<void> _markSynced(String table, Iterable<(String, int)> sent) async {
    final batch = (await db).batch();
    for (final (id, updated) in sent) {
      batch.update(
        table,
        {'synced': 1},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [id, updated],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Id baris yang sudah terkirim. Diambil sebelum daftar server diminta,
  /// supaya catatan yang baru masuk selagi mengecek tidak ikut terbuang.
  Future<Set<String>> syncedIds(String table) async => {
    for (final r in await (await db).query(
      table,
      columns: ['id'],
      where: 'synced = 1',
    ))
      r['id'] as String,
  };

  Future<Set<String>> allIds(String table) async => {
    for (final r in await (await db).query(table, columns: ['id']))
      r['id'] as String,
  };

  /// Buang baris yang sudah dihapus langsung di server.
  Future<void> purge(String table, Iterable<String> ids) async {
    final batch = (await db).batch();
    for (final id in ids) {
      batch.delete(table, where: 'id = ? AND synced = 1', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  // ---------- Pindah saldo ----------

  /// Ubah saldo dua rekening sekaligus. false bila salah satunya sudah tidak
  /// ada (tidak ada yang diubah: [DatabaseExecutor] dibatalkan pemanggil).
  static Future<bool> _shift(
    DatabaseExecutor t,
    String from,
    String to,
    int amount,
    DateTime now,
  ) async {
    var n = 0;
    for (final (id, change) in [(from, -amount), (to, amount)]) {
      n += await t.rawUpdate(
        'UPDATE accounts SET opening = opening + ?, updated_at = ?, synced = 0 '
        'WHERE id = ? AND deleted = 0',
        [change, now.millisecondsSinceEpoch, id],
      );
    }
    return n == 2;
  }

  /// Pindahkan saldo dan simpan catatannya: semuanya atau tidak sama sekali,
  /// supaya uang tidak berkurang di satu rekening tanpa bertambah di yang lain.
  Future<bool> saveTransfer(Transfer x) => _all((t) async {
    await t.insert('transfers', x.toDb());
    return _shift(t, x.fromId, x.toId, x.amount, x.updatedAt);
  });

  /// Kembalikan saldo dan tandai batal. false bila sudah pernah dibatalkan
  /// atau salah satu rekeningnya sudah dihapus.
  Future<bool> cancelTransfer(Transfer x) => _all((t) async {
    final now = DateTime.now();
    final n = await t.update(
      'transfers',
      {'deleted': 1, 'synced': 0, 'updated_at': now.millisecondsSinceEpoch},
      where: 'id = ? AND deleted = 0',
      whereArgs: [x.id],
    );
    return n == 1 && await _shift(t, x.toId, x.fromId, x.amount, now);
  });

  /// Jalankan [fn] sebagai satu kesatuan; dibatalkan seluruhnya bila false.
  Future<bool> _all(Future<bool> Function(Transaction t) fn) async {
    try {
      return await (await db).transaction((t) async {
        if (!await fn(t)) throw const _Undo();
        return true;
      });
    } on _Undo {
      return false;
    }
  }

  Future<List<Transfer>> transfers() async {
    final rows = await (await db).query(
      'transfers',
      where: 'deleted = 0',
      orderBy: 'occurred_at DESC',
    );
    return rows.map(Transfer.fromDb).toList();
  }

  Future<List<Transfer>> unsyncedTransfers() async {
    final rows = await (await db).query('transfers', where: 'synced = 0');
    return rows.map(Transfer.fromDb).toList();
  }

  /// Tandai terkirim, kecuali yang berubah lagi selagi dikirim.
  Future<void> markTransfersSynced(List<Transfer> list) async {
    final batch = (await db).batch();
    for (final x in list) {
      batch.update(
        'transfers',
        {'synced': 1},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [x.id, x.updatedAt.millisecondsSinceEpoch],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Gabungkan catatan dari HP lain. Saldonya ikut lewat tabel rekening.
  Future<void> mergeRemoteTransfers(List<Transfer> remote) => _merge(
    'transfers',
    [for (final r in remote) r.copyWith(synced: true).toDb()],
  );

  /// Nama semua rekening, termasuk yang sudah dihapus (untuk riwayat).
  Future<Map<String, String>> accountNames() async => {
    for (final r in await (await db).query('accounts', columns: ['id', 'name']))
      r['id'] as String: r['name'] as String,
  };

  // ---------- Rekening ----------

  Future<void> upsertAccount(Account a) async => (await db).insert(
    'accounts',
    a.toDb(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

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

  Future<void> markAccountsSynced(List<Account> sent) => _markSynced(
    'accounts',
    [for (final a in sent) (a.id, a.updatedAt.millisecondsSinceEpoch)],
  );

  Future<void> mergeRemoteAccounts(List<Account> remote) => _merge(
    'accounts',
    [for (final r in remote) r.copyWith(synced: true).toDb()],
  );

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

  // ---------- Cadangan ----------

  /// Isi tabel apa adanya, termasuk penanda yang sudah dihapus: tanpa itu,
  /// bunga atau cicilan otomatis yang dihapus user akan dicatat lagi.
  /// Satu transaksi, supaya saldo dan riwayatnya dari saat yang sama.
  Future<Map<String, List<Map<String, Object?>>>> dump(List<String> tables) async =>
      (await db).transaction((t) async => {
        for (final name in tables)
          name: [for (final r in await t.query(name)) Map.of(r)],
      });

  static Future<Map<String, bool>> _deletedById(
    DatabaseExecutor t,
    String table,
  ) async => {
    for (final r in await t.query(table, columns: ['id', 'deleted']))
      r['id'] as String: r['deleted'] == 1,
  };

  /// Pindah saldo yang dibatalkan tidak dihidupkan lagi: saldonya sudah
  /// dikembalikan, jadi catatannya tidak boleh muncul sendiri.
  static bool _canUndelete(String table) => table != 'transfers';

  Future<RestorePlan> planRestore(Backup b) async {
    final d = await db;
    final missing = <String, int>{};
    var removed = 0;
    for (final name in Backup.tables) {
      final have = await _deletedById(d, name);
      for (final r in b.rows[name]!) {
        if (r['deleted'] == 1) continue;
        final gone = have[r['id']];
        if (gone == null) {
          missing[name] = (missing[name] ?? 0) + 1;
        } else if (gone && _canUndelete(name)) {
          removed++;
        }
      }
    }
    return RestorePlan(missing, removed);
  }

  /// Tambahkan baris yang belum ada; semuanya atau tidak sama sekali.
  /// Kembalikan banyaknya baris aktif yang muncul.
  Future<int> restore(Backup b, {required bool undelete}) async =>
      (await db).transaction((t) async {
        var n = 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final name in Backup.tables) {
          final have = await _deletedById(t, name);
          final batch = t.batch();
          for (final r in b.rows[name]!) {
            final gone = have[r['id']];
            if (gone == null) {
              batch.insert(name, r);
              if (r['deleted'] == 0) n++;
            } else if (undelete && gone && r['deleted'] == 0 && _canUndelete(name)) {
              // Isi terakhir sebelum dihapus lebih baru daripada cadangan.
              batch.rawUpdate(
                'UPDATE $name SET deleted = 0, synced = 0, '
                'updated_at = MAX(?, updated_at + 1) WHERE id = ?',
                [now, r['id']],
              );
              n++;
            }
          }
          await batch.commit(noResult: true);
        }
        return n;
      });

  /// Hapus semua data lokal (dipakai saat logout / ganti akun).
  Future<void> wipe() async {
    final d = await db;
    await d.delete('transactions');
    await d.delete('accounts');
    await d.delete('transfers');
    await d.delete('debts');
    await d.delete('items');
  }

  /// [debts], [items]: ikut dihitung hanya bila server punya tabelnya.
  Future<int> pendingCount({bool debts = false, bool items = false}) async {
    final r = await (await db).rawQuery(
      'SELECT (SELECT COUNT(*) FROM transactions WHERE synced = 0) + '
      '(SELECT COUNT(*) FROM accounts WHERE synced = 0)'
      '${debts ? ' + (SELECT COUNT(*) FROM debts WHERE synced = 0)' : ''}'
      '${items ? ' + (SELECT COUNT(*) FROM items WHERE synced = 0)' : ''} AS n',
    );
    return (r.first['n'] as int?) ?? 0;
  }

  Future<void> markAllUnsynced() async {
    final d = await db;
    await d.update('transactions', {'synced': 0});
    await d.update('accounts', {'synced': 0});
    await d.update('transfers', {'synced': 0});
    await d.update('debts', {'synced': 0});
    await d.update('items', {'synced': 0});
  }

  Future<void> markSynced(List<Txn> sent) => _markSynced(
    'transactions',
    [for (final t in sent) (t.id, t.updatedAt.millisecondsSinceEpoch)],
  );

  Future<int> mergeRemote(List<Txn> remote) => _merge(
    'transactions',
    [for (final r in remote) r.copyWith(synced: true).toDb()],
  );
}

/// Penanda internal untuk membatalkan transaksi database.
class _Undo implements Exception {
  const _Undo();
}
