import '../core/theme.dart';
import 'models.dart';

/// Kategori bawaan dan buatan user.
///
/// Kunci kategori buatan user memuat jenis dan namanya ("ue_makanan_kucing"),
/// jadi transaksinya tetap terbaca di HP yang belum punya daftarnya.
class Categories {
  static const maxCustom = 30;
  static const maxName = 24;
  static const _out = 'ue_', _in = 'ui_';

  /// Diisi SettingsStore saat pengaturan dimuat atau disimpan.
  static List<Category> custom = const [];

  static const iconKeys = [
    'lainnya', 'makan', 'kopi', 'belanja', 'clothes', 'beauty', 'pet', 'kid',
    'keluarga', 'house', 'tools', 'transport', 'car', 'fuel', 'travel', 'phone',
    'internet', 'laptop', 'movie', 'music', 'hiburan', 'sport', 'kesehatan',
    'pendidikan', 'bonus', 'donation', 'hajj', 'store', 'investasi', 'cash',
  ];
  static const _hues = [
    Hue.sky, Hue.pink, Hue.mint, Hue.lavender, Hue.peach, Hue.cyan, Hue.yellow,
    Hue.coral, Hue.brown,
  ];

  /// Yang ditawarkan saat mencatat; "Lainnya" tetap paling akhir.
  static List<Category> of(TxType type) {
    final base = type == TxType.expense ? expenseCategories : incomeCategories;
    return [
      ...base.take(base.length - 1),
      for (final c in custom)
        if (c.type == type && !c.hidden) c,
      base.last,
    ];
  }

  static bool isCustom(String key) => key.startsWith(_out) || key.startsWith(_in);

  /// Kategori buatan user yang tidak ada di daftar HP ini.
  static Category fromKey(String key) {
    final words = key.substring(3).replaceAll('_', ' ').trim();
    return Category(
      key,
      words.isEmpty ? 'Kategori lain' : words[0].toUpperCase() + words.substring(1),
      Hue.muted,
      key.startsWith(_in) ? TxType.income : TxType.expense,
      iconKey: 'lainnya',
      hidden: true,
    );
  }

  static String _same(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Kategori lain dengan nama yang sama, bila ada.
  static Category? named(String name, TxType type, {String? except}) => of(type)
      .where((c) => c.key != except && _same(c.name) == _same(name))
      .firstOrNull;

  /// Daftar baru setelah [name] ditambahkan, beserta kategorinya.
  static (List<Category>, Category) added(String name, String icon, TxType type) {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Pernah dihapus: hidupkan lagi, supaya transaksi lamanya ikut menyatu.
    final old = custom
        .where((c) => c.hidden && c.type == type && _same(c.name) == _same(clean))
        .firstOrNull;
    if (old != null) {
      final c = old.copyWith(name: clean, iconKey: icon, hidden: false);
      return ([for (final x in custom) x.key == c.key ? c : x], c);
    }
    var slug = clean
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (slug.isEmpty) slug = 'kategori';
    final base = '${type == TxType.income ? _in : _out}$slug';
    var key = base;
    for (var n = 2; custom.any((c) => c.key == key); n++) {
      key = '${base}_$n';
    }
    final c = Category(key, clean, _hues[custom.length % _hues.length], type, iconKey: icon);
    return ([...custom, c], c);
  }

  static List<Map<String, Object>> toJson(List<Category> l) => [
        for (final c in l)
          {
            'k': c.key,
            'n': c.name,
            'i': c.iconKey ?? 'lainnya',
            'h': c.hue.name,
            if (c.hidden) 'x': true,
          },
      ];

  static List<Category> fromJson(Object? o) {
    if (o is! List) return const [];
    final out = <String, Category>{};
    for (final m in o) {
      if (m is! Map || m['k'] is! String || m['n'] is! String) continue;
      final key = m['k'] as String, name = (m['n'] as String).trim();
      if (!isCustom(key) || key.length > 40 || name.isEmpty) continue;
      out[key] = Category(
        key,
        name.length > maxName ? name.substring(0, maxName) : name,
        Hue.values.where((h) => h.name == m['h']).firstOrNull ?? Hue.sky,
        key.startsWith(_in) ? TxType.income : TxType.expense,
        iconKey: iconKeys.contains(m['i']) ? m['i'] as String : 'lainnya',
        hidden: m['x'] == true,
      );
    }
    return out.values.toList();
  }
}
