import 'package:dompetku/data/items.dart';

/// Pengganti database HP untuk test.
class MemoryItems implements ItemStore {
  final rows = <String, Item>{};
  final removed = <String>{};
  var _n = 1000;

  @override
  Future<List<Item>> all() async =>
      rows.values.toList()..sort((a, b) => a.sort.compareTo(b.sort));

  @override
  Future<void> put(Item item, {bool toEnd = false}) async {
    final old = toEnd ? null : rows[item.id];
    rows[item.id] =
        Item(item.kind, item.key, item.data, sort: old?.sort ?? _n++);
    removed.remove(item.id);
  }

  @override
  Future<void> remove(Iterable<String> ids) async {
    for (final id in ids) {
      if (rows.remove(id) != null) removed.add(id);
    }
  }

  @override
  Future<void> importOld(List<Item> items) async {
    for (final i in items) {
      if (!removed.contains(i.id)) rows.putIfAbsent(i.id, () => i);
    }
  }
}
