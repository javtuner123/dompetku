import 'dart:convert';

import 'package:dompetku/data/goals.dart';
import 'package:dompetku/data/items.dart';
import 'package:dompetku/data/obligations.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/learned_words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_items.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryItems store;
  setUp(() => Items.store = store = MemoryItems());

  const goal = Goal(id: 'g1', name: 'Rumah', target: 500000000);
  const obl = Obligation(
      id: 'o1', name: 'Motor', amount: 750000, dueDay: 5, start: '2026-01');

  test('data versi lama pindah sekali, urutannya tetap', () async {
    SharedPreferences.setMockInitialValues({
      'goals': jsonEncode([
        goal.toJson(),
        const Goal(id: 'a0', name: 'Liburan', target: 5000000).toJson(),
      ]),
      'obligations': jsonEncode([obl.toJson()]),
      'categories': jsonEncode([
        {'k': 'ue_laundry', 'n': 'Laundry', 'i': 'clothes', 'h': 'sky'},
      ]),
      'learned_words': jsonEncode([
        {'k': 'zebra', 'c': 'makan', 't': false},
        {'k': 'gacoan level', 'c': 'ue_laundry', 't': false},
      ]),
    });
    final s = await SettingsStore.load();
    expect(s.goals.map((g) => g.name), ['Rumah', 'Liburan']);
    expect(s.obligations.single.amount, 750000);
    expect(s.categories.single.name, 'Laundry');
    await LearnedWords.load();
    expect(LearnedWords.items.map((e) => e.key), ['zebra', 'gacoan level']);

    final p = await SharedPreferences.getInstance();
    for (final k in ['goals', 'obligations', 'categories', 'learned_words']) {
      expect(p.containsKey(k), false, reason: k);
    }
    // Yang dihapus sesudahnya tidak muncul lagi.
    await store.remove([Item.idOf(Item.goal, 'g1')]);
    expect((await SettingsStore.load()).goals.single.name, 'Liburan');
  });

  test('data lama yang rusak tidak menghalangi yang lain', () async {
    SharedPreferences.setMockInitialValues({
      'goals': '{rusak',
      'obligations': jsonEncode([obl.toJson(), 5]),
    });
    final s = await SettingsStore.load();
    expect(s.goals, isEmpty);
    expect(s.obligations.single.name, 'Motor');
  });

  test('tidak ada batas 20 target', () async {
    SharedPreferences.setMockInitialValues({});
    for (var i = 0; i < 50; i++) {
      await store.put(
          Item(Item.goal, 'g$i', Goal(id: 'g$i', name: 'T$i', target: 1000).toJson()));
    }
    final s = await SettingsStore.load();
    expect(s.goals.length, 50);
    // Salinan di profil akun tetap kecil, dan kosong bila sudah punya tabel.
    expect((s.toProfile()['goals'] as List).length, AppSettings.profileMax);
    expect(s.toProfile(listsInCloud: true)['goals'], isEmpty);
  });

  test('menyimpan pengaturan tidak menimpa target', () async {
    SharedPreferences.setMockInitialValues({});
    final old = await SettingsStore.load();
    await store.put(Item(Item.goal, 'g1', goal.toJson())); // dari HP lain
    await SettingsStore.save(old.copyWith(name: 'Rina'));
    final s = await SettingsStore.load();
    expect((s.name, s.goals.single.name), ('Rina', 'Rumah'));
  });

  test('baris HP dan server saling cocok', () {
    final row = Item(Item.goal, 'g1', goal.toJson(), sort: 7)
        .toDb(DateTime.fromMillisecondsSinceEpoch(1700000000000));
    final up = Item.rowToRemote(row);
    expect(up['id'], 'target:g1');
    expect((up['data'] as Map)['name'], 'Rumah');
    final back = Item.rowFromRemote(
        jsonDecode(jsonEncode({...up, 'synced_at': 'x'})) as Map<String, dynamic>);
    expect({...back, 'synced': 0}, row);
    expect(Goal.fromJson(Item.fromDb(back).data)!.target, 500000000);
  });

  test('yang akan ditolak server tidak dikirim', () {
    expect(Item.valid('target:g1', 'target', '{}'), true);
    expect(Item.valid('target:', 'target', '{}'), false);
    expect(Item.valid('lain:g1', 'target', '{}'), false);
    expect(Item.valid('target:g1', 'target', 'x' * 7000), false);
  });
}
