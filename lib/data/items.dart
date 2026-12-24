import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'categories.dart';
import 'db.dart';
import 'goals.dart';
import 'obligations.dart';

/// Satu catatan fleksibel: target, cicilan, kategori, kata yang diingat.
///
/// Isinya JSON di satu tabel yang sama (`items` di HP, `user_items` di
/// server), jadi jenis baru di versi berikutnya tidak perlu mengubah server.
class Item {
  static const goal = 'target',
      obligation = 'kewajiban',
      category = 'kategori',
      word = 'kata';

  final String kind;
  final String key;
  final Map<String, Object?> data;

  /// Urutan tampil: waktu dibuat, bukan waktu diubah.
  final int sort;

  const Item(this.kind, this.key, this.data, {this.sort = 0});

  static String idOf(String kind, String key) => '$kind:$key';
  String get id => idOf(kind, key);

  static final _kind = RegExp(r'^[a-z_]{1,24}$');

  /// Batas yang sama dengan server; yang melanggar tidak pernah dikirim.
  static bool valid(String id, String kind, String data) =>
      _kind.hasMatch(kind) &&
      id.startsWith('$kind:') &&
      id.length > kind.length + 1 &&
      id.length <= 200 &&
      data.length <= 6000;

  static Map<String, Object?> decode(Object? raw) {
    try {
      final o = raw is String ? jsonDecode(raw) : raw;
      return o is Map ? o.cast<String, Object?>() : const {};
    } catch (_) {
      return const {};
    }
  }

  Map<String, Object?> toDb(DateTime updatedAt) => {
    'id': id,
    'kind': kind,
    'data': jsonEncode(data),
    'sort': sort,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'deleted': 0,
    'synced': 0,
  };

  factory Item.fromDb(Map<String, Object?> m) {
    final kind = m['kind'] as String;
    return Item(
      kind,
      (m['id'] as String).substring(kind.length + 1),
      decode(m['data']),
      sort: m['sort'] as int,
    );
  }

  /// Baris database HP <-> baris server.
  static Map<String, Object?> rowToRemote(Map<String, Object?> m) => {
    'id': m['id'],
    'kind': m['kind'],
    'data': decode(m['data']),
    'sort': m['sort'],
    'updated_at': DateTime.fromMillisecondsSinceEpoch(
      m['updated_at'] as int,
    ).toUtc().toIso8601String(),
    'deleted': m['deleted'] == 1,
  };

  static Map<String, Object?> rowFromRemote(Map<String, dynamic> m) => {
    'id': m['id'] as String,
    'kind': m['kind'] as String,
    'data': jsonEncode(decode(m['data'])),
    'sort': (m['sort'] as num?)?.toInt() ?? 0,
    'updated_at': DateTime.parse(
      m['updated_at'] as String,
    ).millisecondsSinceEpoch,
    'deleted': m['deleted'] == true ? 1 : 0,
    'synced': 1,
  };
}

/// Tempat menyimpan [Item]. Di aplikasi: database HP; di test: memori.
abstract class ItemStore {
  /// Yang belum dihapus, urut [Item.sort].
  Future<List<Item>> all();

  /// Simpan atau perbarui. Urutan yang sudah ada dipertahankan, kecuali
  /// [toEnd].
  Future<void> put(Item item, {bool toEnd = false});
  Future<void> remove(Iterable<String> ids);

  /// Masukkan data dari penyimpanan lama; yang sudah ada tidak disentuh.
  Future<void> importOld(List<Item> items);
}

class DbItemStore implements ItemStore {
  const DbItemStore();
  @override
  Future<List<Item>> all() => LocalDb.instance.items();
  @override
  Future<void> put(Item item, {bool toEnd = false}) =>
      LocalDb.instance.putItem(item, toEnd: toEnd);
  @override
  Future<void> remove(Iterable<String> ids) => LocalDb.instance.removeItems(ids);
  @override
  Future<void> importOld(List<Item> items) => LocalDb.instance.importItems(items);
}

class Items {
  static ItemStore store = const DbItemStore();

  static Future<List<Item>> of(String kind) async => [
    for (final i in await store.all())
      if (i.kind == kind) i,
  ];

  /// Dulu daftar ini disimpan utuh di pengaturan HP. Pindahkan sekali, lalu
  /// buang salinan lamanya setelah tersimpan di tabel.
  static Future<void> migrate(SharedPreferences p) async {
    const old = ['goals', 'obligations', 'categories', 'learned_words'];
    if (!old.any(p.containsKey)) return;
    Object? read(String k) {
      try {
        return jsonDecode(p.getString(k) ?? 'null');
      } catch (_) {
        return null;
      }
    }

    await store.importOld([
      ...fromLists(read('goals'), read('obligations'), read('categories')),
      if (read('learned_words') case final List l)
        for (final (i, o) in l.indexed)
          if (o is Map && o['k'] is String && (o['k'] as String).isNotEmpty)
            Item(
              Item.word,
              o['k'] as String,
              {'c': o['c'], 't': o['t'] == true},
              sort: i,
            ),
    ]);
    for (final k in old) {
      await p.remove(k);
    }
  }

  /// Dari bentuk lama (daftar JSON di pengaturan atau profil akun).
  static List<Item> fromLists(Object? goals, Object? obligations, Object? categories) => [
    for (final (i, g) in Goal.listFromJson(goals).indexed)
      Item(Item.goal, g.id, g.toJson(), sort: i),
    for (final (i, o) in Obligation.listFromJson(obligations).indexed)
      Item(Item.obligation, o.id, o.toJson(), sort: i),
    for (final (i, c) in Categories.fromJson(categories).indexed)
      Item(Item.category, c.key, Categories.toJson([c]).first, sort: i),
  ];
}
