import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/settings_store.dart';
import '../services/holiday_service.dart';
import '../services/salary_service.dart';
import '../state/app_state.dart';
import 'accounts.dart' show RupiahFormatter, dotsRp;
import 'components.dart';

/// Pengaturan "Gaji otomatis" (opsional).
class SalarySettingsCard extends StatelessWidget {
  const SalarySettingsCard({super.key});

  /// Jadwal berubah -> hitung mulai dari hari ini, supaya gajian yang sudah
  /// lewat (mungkin sudah dicatat manual) tidak ikut tercatat.
  static String _today() => Payday.dayKey(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final s = st.settings;
    final rule = PaydayRule.of(s.salaryRule);
    final acc = st.accountById(s.salaryAccountId);
    final (next, nominal) = Payday.next(
      today: DateTime.now(),
      day: s.salaryDay,
      rule: rule,
      start: s.salaryStart,
      last: s.salaryLast,
      isHoliday: holidayCheck(st.holidays, cutiBersama: s.salaryCuti),
    );
    final fmt = DateFormat('EEEE, d MMMM yyyy', 'id_ID');
    final moved = next != nominal;
    final reason = st.holidays[HolidayService.key(nominal)]?.name;
    void save(AppSettings n) => st.updateSettings(n);

    return Bento(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            value: s.salaryAuto,
            activeThumbColor: Colors.black,
            activeTrackColor: C.accent,
            title: Text(
              'Catat gaji otomatis',
              style: T.body(15, weight: FontWeight.w600),
            ),
            subtitle: Text(
              s.salaryAuto ? 'Gaji masuk sebagai pemasukan tiap bulan' : 'Untuk gaji tetap. Biarkan mati bila tanggal gajian tidak menentu.',
              style: T.label(12),
            ),
            onChanged: (on) async {
              if (!on) return save(s.copyWith(salaryAuto: false));
              var amount = s.salaryAmount;
              if (amount <= 0) {
                final v = await _amountDialog(context, 0);
                if (v == null || v <= 0) return;
                amount = v;
              }
              save(
                s.copyWith(
                  salaryAuto: true,
                  salaryAmount: amount,
                  salaryStart: _today(),
                ),
              );
            },
          ),
          if (s.salaryAuto) ...[
            _row(Icons.payments_rounded, 'Nominal gaji', rp(s.salaryAmount), () async {
              final v = await _amountDialog(context, s.salaryAmount);
              if (v != null && v > 0) save(s.copyWith(salaryAmount: v));
            }),
            _row(Icons.event_rounded, 'Tanggal gajian', 'Tanggal ${s.salaryDay}', () async {
              final d = await _pickDay(context, s.salaryDay);
              if (d != null && d != s.salaryDay) {
                save(s.copyWith(salaryDay: d, salaryStart: _today()));
              }
            }),
            _row(Icons.event_busy_rounded, 'Jika jatuh di hari libur', rule.label, () async {
              final r = await _pickRule(context, rule);
              if (r != null && r != rule) {
                save(s.copyWith(salaryRule: r.id, salaryStart: _today()));
              }
            }),
            if (rule != PaydayRule.exact)
              SwitchListTile(
                value: s.salaryCuti,
                activeThumbColor: Colors.black,
                activeTrackColor: C.accent,
                title: Text('Kantor ikut cuti bersama',
                    style: T.body(15, weight: FontWeight.w600)),
                subtitle: Text(
                    'Tanggal merah nasional selalu dihitung. Nyalakan bila kantormu '
                    'juga libur saat cuti bersama.',
                    style: T.label(12)),
                onChanged: (v) =>
                    save(s.copyWith(salaryCuti: v, salaryStart: _today())),
              ),
            if (st.accounts.isNotEmpty)
              _row(
                Icons.account_balance_rounded,
                'Masuk ke rekening',
                acc?.name ?? 'Tanpa rekening',
                () async {
                  final id = await _pickAccount(context, st, s.salaryAccountId);
                  if (id != null) {
                    save(s.copyWith(salaryAccountId: id.isEmpty ? null : id));
                  }
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Text(
                'Dicatat berikutnya: ${fmt.format(next)}'
                '${moved ? ' (dimajukan dari ${DateFormat('d MMM', 'id_ID').format(nominal)}'
                    '${reason != null ? ', $reason' : ', hari libur'})' : ''}. '
                'Kamu akan dapat notifikasi; kalau nominal bulan itu berbeda, ketuk '
                'notifikasinya atau transaksinya untuk mengubah.',
                style: T.body(12.5, color: C.muted),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, String value, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 22, color: C.muted),
              const SizedBox(width: 14),
              Expanded(
                child: Text(title, style: T.body(15, weight: FontWeight.w600)),
              ),
              Text(value, style: T.label(13)),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, size: 22, color: C.faint),
            ],
          ),
        ),
      );
}

Future<R?> _sheet<R>(
  BuildContext context,
  String title,
  List<Widget> Function(BuildContext) items,
) => showModalBottomSheet<R>(
  context: context,
  backgroundColor: C.surface,
  isScrollControlled: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (c) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: T.display(20)),
          const SizedBox(height: 12),
          ...items(c),
        ],
      ),
    ),
  ),
);

Widget _option(
  BuildContext c,
  String title,
  String? sub,
  bool sel,
  VoidCallback onTap,
) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: sel ? C.accent : C.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: T.body(
              15,
              weight: FontWeight.w600,
              color: sel ? Colors.black : C.text,
            ),
          ),
          if (sub != null)
            Text(
              sub,
              style: T.body(12.5, color: sel ? Colors.black87 : C.muted),
            ),
        ],
      ),
    ),
  ),
);

Future<PaydayRule?> _pickRule(BuildContext context, PaydayRule current) =>
    _sheet<PaydayRule>(
      context,
      'Jika gajian jatuh di hari libur',
      (c) => [
        for (final r in PaydayRule.values)
          _option(c, r.label, r.hint, r == current, () => Navigator.pop(c, r)),
        Text(
          'Libur nasional belum diperhitungkan.',
          style: T.body(12, color: C.muted),
        ),
      ],
    );

/// '' = tanpa rekening.
Future<String?> _pickAccount(
  BuildContext context,
  AppState st,
  String? current,
) => _sheet<String>(
  context,
  'Gaji masuk ke',
  (c) => [
    for (final a in st.accounts)
      _option(
        c,
        a.name,
        null,
        a.id == current,
        () => Navigator.pop(c, a.id),
      ),
    _option(
      c,
      'Tanpa rekening',
      null,
      current == null,
      () => Navigator.pop(c, ''),
    ),
  ],
);

Future<int?> _pickDay(BuildContext context, int current) => _sheet<int>(
  context,
  'Tanggal gajian',
  (c) => [
    GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var d = 1; d <= 31; d++)
          GestureDetector(
            onTap: () => Navigator.pop(c, d),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: d == current ? C.accent : C.surface2,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '$d',
                style: T.body(
                  15,
                  weight: FontWeight.w600,
                  color: d == current ? Colors.black : C.text,
                ),
              ),
            ),
          ),
      ],
    ),
    const SizedBox(height: 10),
    Text(
      'Tanggal 29–31 di bulan yang lebih pendek dicatat di tanggal terakhir bulan itu.',
      style: T.body(12, color: C.muted),
    ),
  ],
);

Future<int?> _amountDialog(BuildContext context, int initial) {
  final c = TextEditingController(text: initial == 0 ? '' : dotsRp(initial));
  int? value() {
    final d = c.text.replaceAll(RegExp(r'[^0-9]'), '');
    final v = int.tryParse(d);
    return v == null || v <= 0 || v > 1000000000000 ? null : v;
  }

  return showDialog<int>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text('Nominal gaji per bulan', style: T.display(20)),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [RupiahFormatter()],
        style: T.body(18),
        decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
        onSubmitted: (_) => Navigator.pop(d, value()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.accent,
            foregroundColor: Colors.black,
          ),
          onPressed: () => Navigator.pop(d, value()),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
}
