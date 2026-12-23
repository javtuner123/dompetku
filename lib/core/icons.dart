import 'package:material_ui/material_ui.dart';

/// Semua ikon aplikasi di satu tempat (pengganti emoji).
///
/// Data disimpan sebagai kunci teks (mis. 'bank'), bukan IconData, agar
/// aman disinkronkan. Data lama yang masih berisi emoji dipetakan otomatis.
class AppIcons {
  static const Map<String, IconData> _icons = {
    // Kategori pengeluaran
    'makan': Icons.restaurant_rounded,
    'kopi': Icons.local_cafe_rounded,
    'transport': Icons.two_wheeler_rounded,
    'belanja': Icons.shopping_bag_rounded,
    'tagihan': Icons.receipt_long_rounded,
    'hiburan': Icons.sports_esports_rounded,
    'kesehatan': Icons.medication_rounded,
    'pendidikan': Icons.menu_book_rounded,
    'keluarga': Icons.family_restroom_rounded,
    'lainnya': Icons.category_rounded,
    // Pilihan ikon untuk kategori buatan sendiri
    'clothes': Icons.checkroom_rounded,
    'beauty': Icons.brush_rounded,
    'pet': Icons.pets_rounded,
    'kid': Icons.toys_rounded,
    'tools': Icons.build_rounded,
    'fuel': Icons.local_gas_station_rounded,
    'internet': Icons.wifi_rounded,
    'movie': Icons.movie_rounded,
    'music': Icons.music_note_rounded,
    'sport': Icons.fitness_center_rounded,
    'donation': Icons.volunteer_activism_rounded,
    'store': Icons.storefront_rounded,
    // Kategori pemasukan
    'gaji': Icons.work_rounded,
    'freelance': Icons.laptop_mac_rounded,
    'bonus': Icons.card_giftcard_rounded,
    'investasi': Icons.trending_up_rounded,
    'masuk_lain': Icons.payments_rounded,
    'meminjamkan': Icons.handshake_rounded,
    'terima_pinjaman': Icons.handshake_rounded,
    'bayar_utang': Icons.handshake_rounded,
    'piutang_kembali': Icons.handshake_rounded,
    // Rekening / kantong
    'bank': Icons.account_balance_rounded,
    'card': Icons.credit_card_rounded,
    'ewallet': Icons.account_balance_wallet_rounded,
    'cash': Icons.payments_rounded,
    'coin': Icons.toll_rounded,
    'savings': Icons.savings_rounded,
    'work': Icons.work_rounded,
    'atm': Icons.local_atm_rounded,
    // Target
    'house': Icons.home_rounded,
    'car': Icons.directions_car_rounded,
    'motor': Icons.two_wheeler_rounded,
    'ring': Icons.diamond_rounded,
    'grad': Icons.school_rounded,
    'travel': Icons.flight_rounded,
    'phone': Icons.smartphone_rounded,
    'laptop': Icons.laptop_mac_rounded,
    'emergency': Icons.health_and_safety_rounded,
    'hajj': Icons.mosque_rounded,
    'baby': Icons.child_friendly_rounded,
    'target': Icons.flag_rounded,
    // Kewajiban
    'obl_cicilan': Icons.shopping_cart_checkout_rounded,
    'obl_kendaraan': Icons.directions_car_rounded,
    'obl_rumah': Icons.home_work_rounded,
    'obl_pinjaman': Icons.request_quote_rounded,
    'obl_kartu': Icons.credit_card_rounded,
    'obl_paylater': Icons.schedule_send_rounded,
    'obl_sewa': Icons.key_rounded,
    'obl_asuransi': Icons.health_and_safety_rounded,
    'obl_langganan': Icons.autorenew_rounded,
    'obl_lainnya': Icons.event_repeat_rounded,
    // Saran & status
    'wave': Icons.waving_hand_rounded,
    'alert': Icons.warning_amber_rounded,
    'trend_down': Icons.trending_down_rounded,
    'leak': Icons.water_drop_rounded,
    'weekend': Icons.weekend_rounded,
    'streak': Icons.local_fire_department_rounded,
    'growth': Icons.eco_rounded,
    'check': Icons.check_circle_rounded,
    'tip': Icons.lightbulb_rounded,
    'empty': Icons.inbox_rounded,
    'calendar': Icons.calendar_today_rounded,
    'chart': Icons.donut_large_rounded,
    'widget': Icons.widgets_rounded,
    'plant': Icons.spa_rounded,
    'receipt': Icons.receipt_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
  };

  static const _legacyAccount = {
    '🏦': 'bank', '💳': 'card', '📱': 'ewallet', '💵': 'cash',
    '🪙': 'coin', '🐷': 'savings', '💼': 'work', '🏧': 'atm',
  };
  static const _legacyGoal = {
    '🏠': 'house', '🚗': 'car', '🏍️': 'motor', '🏍': 'motor', '💍': 'ring',
    '🎓': 'grad', '✈️': 'travel', '✈': 'travel', '📱': 'phone', '💻': 'laptop',
    '🛟': 'emergency', '🕋': 'hajj', '👶': 'baby', '🎯': 'target',
  };

  static const accountKeys = ['bank', 'ewallet', 'card', 'cash', 'savings', 'coin', 'work', 'atm'];
  static const goalKeys = [
    'house', 'car', 'motor', 'ring', 'grad', 'travel',
    'phone', 'laptop', 'emergency', 'hajj', 'baby', 'target',
  ];

  static IconData of(String key) => _icons[key] ?? Icons.circle_outlined;

  /// Kunci ikon rekening; emoji lama -> kunci baru.
  static String account(String? v) =>
      v != null && _icons.containsKey(v) ? v : (_legacyAccount[v] ?? 'bank');

  /// Kunci ikon target; emoji lama -> kunci baru.
  static String goal(String? v) =>
      v != null && _icons.containsKey(v) ? v : (_legacyGoal[v] ?? 'target');
}

/// Ikon + teks sebaris (pengganti "emoji + nama").
class IconLabel extends StatelessWidget {
  final IconData icon;
  final String text;
  final TextStyle style;
  final double gap;
  const IconLabel(this.icon, this.text, {super.key, required this.style, this.gap = 6});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: (style.fontSize ?? 14) * 1.15, color: style.color),
        SizedBox(width: gap),
        Flexible(child: Text(text, style: style, overflow: TextOverflow.ellipsis)),
      ]);
}
