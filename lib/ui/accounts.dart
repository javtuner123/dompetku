import '../data/bank_presets.dart';
import '../services/bank_auto_service.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/account_words.dart';
import '../state/app_state.dart';
import 'components.dart';
import 'transfers_ui.dart';
import 'voice_sheets.dart' show showTransferSheet;

/// Kartu "Rekening" di Beranda: saldo per rekening.
class AccountsCard extends StatelessWidget {
  const AccountsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    if (st.accounts.isEmpty) {
      return Bento(
        onTap: () => showAccountEditor(context),
        child: Row(
          children: [
            IconTile(Icons.account_balance_rounded, color: C.lavender),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tambah rekening', style: T.display(16)),
                  const SizedBox(height: 2),
                  Text(
                    'Lihat sisa saldo BCA, GoPay, tunai, dll. tanpa buka aplikasi bank.',
                    style: T.body(12.5, color: C.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.add_rounded, size: 26, color: C.accent),
          ],
        ),
      );
    }
    // Rekening utama di atas; sisanya lewat "Kelola".
    final main = st.activeDefaultAccountId;
    final list = [
      ...st.accounts.where((a) => a.id == main),
      ...st.accounts.where((a) => a.id != main),
    ];
    return Bento(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, a) in list.take(4).indexed) ...[
            if (i > 0)
              Divider(height: 1, indent: 52, endIndent: 16, color: C.stroke),
            InkWell(
              onTap: () => showAccountEditor(context, account: a),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(AppIcons.of(a.icon), size: 22, color: C.muted),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(15),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      rp(st.balances[a.id] ?? 0),
                      style: T.body(
                        15,
                        weight: FontWeight.w600,
                        color: (st.balances[a.id] ?? 0) < 0 ? C.coral : C.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (list.length > 4)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${list.length - 4} rekening lain',
                  style: T.label(13),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu baris pilihan rekening beserta saldonya; ketuk untuk mengganti.
/// [noneLabel] = pilihan "tanpa rekening" (tidak ditampilkan bila null).
class AccountField extends StatelessWidget {
  final String label;
  final String? selected;
  final String? noneLabel;
  final ValueChanged<String?> onChanged;

  /// Tawarkan "Tunai (baru)": user menyebut cash, rekeningnya belum ada.
  final bool newCash;
  const AccountField({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.noneLabel,
    this.newCash = false,
    this.showBalance = true,
  });

  final bool showBalance;

  /// Belum dipilih: user harus memilih dulu, tidak ditebak diam-diam.
  static const unset = '__pilih';
  static const _newCashLabel = 'Tunai (dibuatkan baru)';
  static const _none = '';

  Future<void> _pick(BuildContext context, AppState st) async {
    Widget row(
      BuildContext c,
      String id,
      IconData icon,
      String name, [
      int? balance,
    ]) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: C.muted),
      title: Text(name, style: T.body(15.5, weight: FontWeight.w600)),
      subtitle: balance == null ? null : Text(rp(balance), style: T.label(13)),
      trailing: (selected ?? _none) == id
          ? Icon(Icons.check_rounded, color: C.accent)
          : null,
      onTap: () => Navigator.pop(c, id),
    );
    final id = await showAppSheet<String>(
      context,
      (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: T.display(19)),
          const SizedBox(height: 8),
          for (final a in st.accounts)
            row(c, a.id, AppIcons.of(a.icon), a.name, st.balances[a.id] ?? 0),
          if (newCash)
            row(
              c,
              AccountWords.newCashId,
              AppIcons.of('cash'),
              _newCashLabel,
            ),
          if (noneLabel != null) row(c, _none, Icons.block_rounded, noneLabel!),
        ],
      ),
    );
    if (id != null) onChanged(id == _none ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    if (st.accounts.isEmpty) {
      return Text(
        'Belum ada rekening, jadi hanya dicatat tanpa mengubah saldo.',
        style: T.body(13, color: C.muted),
      );
    }
    final a = st.accountById(selected);
    return Semantics(
      button: true,
      child: Material(
        color: C.surface2,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _pick(context, st),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: T.label(12.5)),
                      const SizedBox(height: 2),
                      Text(
                        a?.name ??
                            (newCash && selected == AccountWords.newCashId
                                ? _newCashLabel
                                : selected == unset
                                ? 'Pilih dulu'
                                : noneLabel ?? 'Pilih rekening'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(
                          15.5,
                          weight: FontWeight.w600,
                          color: selected == unset ? C.accent : null,
                        ),
                      ),
                    ],
                  ),
                ),
                if (a != null && showBalance)
                  Text(
                    rp(st.balances[a.id] ?? 0),
                    style: T.body(14, color: C.muted),
                  ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, color: C.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Baris pilihan rekening (dipakai di form transaksi).
class AccountPicker extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;

  /// Tawarkan "Tunai (baru)": user menyebut cash, rekeningnya belum ada.
  final bool newCash;
  const AccountPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.newCash = false,
  });

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    if (st.accounts.isEmpty) return const SizedBox.shrink();
    Widget chip(String label, String? id, [IconData? icon]) {
      final sel = id == selected;
      return GestureDetector(
        onTap: () => onChanged(id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? C.text : C.surface2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: icon == null
              ? Text(label, style: T.label(13, color: sel ? C.on : C.text))
              : IconLabel(
                  icon,
                  label,
                  style: T.label(13, color: sel ? C.on : C.text),
                ),
        ),
      );
    }

    final ids = <String?>[
      if (newCash) AccountWords.newCashId,
      for (final a in st.accounts) a.id,
    ];
    return ChipStrip(
      height: 38,
      selected: ids.indexOf(selected),
      children: [
        if (newCash)
          chip('Tunai (baru)', AccountWords.newCashId, AppIcons.of('cash')),
        for (final a in st.accounts) chip(a.name, a.id, AppIcons.of(a.icon)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

Future<void> showAccountEditor(BuildContext context, {Account? account}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _AccountSheet(account: account),
    );

class _AccountSheet extends StatefulWidget {
  final Account? account;
  const _AccountSheet({this.account});
  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  late final name = TextEditingController(text: widget.account?.name ?? '');
  final balance = TextEditingController();
  late String icon = widget.account?.icon ?? AppIcons.accountKeys.first;
  String? error;
  bool busy = false;

  bool get isNew => widget.account == null;

  // Biaya admin & bunga otomatis
  late final AccountAuto _oldAuto = widget.account?.auto ?? AccountAuto.none;
  late final fee = TextEditingController(
    text: _oldAuto.fee > 0 ? rp(_oldAuto.fee).replaceFirst('Rp ', '') : '',
  );
  late final rate = TextEditingController(
    text: _oldAuto.tiers.isEmpty && _oldAuto.rateBp > 0
        ? _fmtRate(_oldAuto.rateBp)
        : '',
  );
  late int feeDay = _oldAuto.feeDay;
  late int waive = _oldAuto.waive;
  late int rateDay = _oldAuto.rateDay;
  late bool tax = _oldAuto.tax;
  late List<(int, int)> tiers = _oldAuto.tiers;
  late bool progressive = _oldAuto.progressive;
  late String bank = _oldAuto.bank;
  late bool deposit = _oldAuto.deposit;
  late int every = _oldAuto.every;
  BankPreset? _preset;

  static String _fmtRate(int bp) {
    final v = bp / 100;
    return (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString())
        .replaceAll('.', ',');
  }

  /// null = tidak valid.
  static int? _parseRate(String s) {
    final t = s.trim().replaceAll('%', '').replaceAll(',', '.');
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    if (v == null || v < 0) return null;
    final bp = (v * 100).round();
    return bp > AccountAuto.maxRateBp ? null : bp;
  }

  AccountAuto _current() => AccountAuto(
    fee: (_parse(fee.text) ?? 0).clamp(0, AccountAuto.maxFee),
    feeDay: feeDay,
    waive: waive,
    rateBp: tiers.isEmpty ? (_parseRate(rate.text) ?? 0) : 0,
    tiers: tiers,
    progressive: tiers.isNotEmpty && progressive,
    rateDay: rateDay,
    tax: tax,
    bank: bank,
    deposit: deposit,
    every: deposit ? every : 1,
  );

  /// Hasil isian admin & bunga; null + [error] bila tidak valid.
  AccountAuto? _readAuto() {
    final f = fee.text.trim().isEmpty ? 0 : _parse(fee.text);
    if (f == null || f < 0 || f > AccountAuto.maxFee) {
      setState(() => error = 'Biaya admin tidak valid (maks. Rp 1 juta)');
      return null;
    }
    if (tiers.isEmpty && _parseRate(rate.text) == null) {
      setState(() => error = 'Bunga tidak valid (0–20% per tahun)');
      return null;
    }
    return _current();
  }

  void _applyPreset(BankPreset p) {
    HapticFeedback.selectionClick();
    setState(() {
      _preset = p;
      bank = p.bank;
      fee.text = p.fee > 0 ? rp(p.fee).replaceFirst('Rp ', '') : '';
      feeDay = p.feeDay;
      waive = p.waive;
      deposit = p.deposit;
      if (p.deposit) {
        // Deposito: jatuh tempo di tanggal penempatan (hari ini).
        every = p.tenors.isEmpty
            ? 1
            : p.tenors.keys.reduce((a, b) => a < b ? a : b);
        tiers = const [];
        final bp = p.tenors[every] ?? 0;
        rate.text = bp > 0 ? _fmtRate(bp) : '';
        rateDay = DateTime.now().day;
      } else {
        every = 1;
        rateDay = p.payDay;
        // Satu tingkat = cukup ditulis sebagai satu angka.
        if (p.tiers.length == 1) {
          tiers = const [];
          rate.text = p.tiers.first.$2 > 0 ? _fmtRate(p.tiers.first.$2) : '';
        } else {
          tiers = p.tiers;
          progressive = p.progressive;
          rate.text = '';
        }
      }
      error = null;
    });
  }

  void _setTenor(int m) {
    setState(() {
      every = m;
      final bp = _preset?.tenors[m];
      if (bp != null) rate.text = bp > 0 ? _fmtRate(bp) : '';
    });
  }

  static String _dayLabel(int d) => d == 0 ? 'Akhir bulan' : 'Tgl $d';

  static String _tierText((int, int) t) =>
      '${t.$1 == 0 ? 'mulai Rp 0' : '≥ ${rpShort(t.$1)}'}: ${_fmtRate(t.$2)}%';

  Future<void> _pickDay(int current, ValueChanged<int> onPick) async {
    final v = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Pilih tanggal', style: T.display(18)),
              const SizedBox(height: 4),
              Text(
                'Kebanyakan bank memotong admin & membayar bunga di akhir bulan',
                textAlign: TextAlign.center,
                style: T.body(13, color: C.muted),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: current == 0 ? C.accent : C.surface2,
                    foregroundColor: current == 0 ? C.on : C.text,
                  ),
                  onPressed: () => Navigator.pop(c, 0),
                  child: const Text('Akhir bulan'),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 31; d++)
                    GestureDetector(
                      onTap: () => Navigator.pop(c, d),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: d == current ? C.accent : C.surface2,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$d',
                          style: T.label(
                            14,
                            color: d == current ? C.on : C.text,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (v != null) setState(() => onPick(v));
  }

  Widget _chip(String label, bool sel, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: sel ? C.accent : C.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label, style: T.label(12.5, color: sel ? C.on : C.text)),
    ),
  );

  /// Perkiraan bunga bersih dari saldo sekarang.
  Widget _estimate(AppState st, AccountAuto cfg) {
    final a = widget.account;
    final bal = a == null
        ? (_parse(balance.text) ?? 0)
        : (st.balances[a.id] ?? 0);
    var bankBal = bal;
    if (cfg.bank.isNotEmpty) {
      for (final o in st.accounts) {
        if (o.id != a?.id &&
            o.auto.bank.toLowerCase() == cfg.bank.toLowerCase()) {
          bankBal += st.balances[o.id] ?? 0;
        }
      }
    }
    final r = BankAutoService.interest(bal, cfg, bankBalance: bankBal);
    final per = cfg.deposit
        ? (cfg.every == 1 ? 'per bulan' : 'tiap ${cfg.every} bulan')
        : 'per bulan';
    final String text;
    if (bal <= 0) {
      text = 'Isi saldo untuk melihat perkiraan bunga.';
    } else if (r.gross <= 0) {
      text = 'Dengan saldo ${rp(bal)}, bunganya Rp 0 (di bawah tingkat bunga).';
    } else {
      text =
          'Bunga bersih sekitar ${rp(r.net)} $per'
          '${r.tax > 0 ? '\n(kotor ${rp(r.gross)} − pajak 20% ${rp(r.tax)})' : '\n(tanpa pajak: saldo di bank ini ≤ Rp 7,5 jt)'}';
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.mint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: IconLabel(
        Icons.calculate_rounded,
        text,
        style: T.body(13, color: C.text),
      ),
    );
  }

  Widget _sourceLine(BankPreset p) {
    final host = Uri.tryParse(p.source)?.host.replaceFirst('www.', '') ?? '';
    final strong = p.verified && p.confidence == 'high';
    final weak = !p.verified || p.confidence == 'low';
    final (IconData icon, String text, Color color) = strong
        ? (
            Icons.verified_rounded,
            'Bukti kuat${host.isEmpty ? '' : ' · sumber $host'} · dicek ${p.checked}',
            C.mint,
          )
        : weak
        ? (
            Icons.help_outline_rounded,
            'Bukti lemah · pastikan angka & tanggalnya di aplikasi bank',
            C.coral,
          )
        : (
            Icons.info_outline_rounded,
            'Cukup yakin${host.isEmpty ? '' : ' · sumber $host'} · cocokkan dengan mutasi pertama',
            C.accent,
          );
    return IconLabel(icon, text, style: T.body(12, color: color));
  }

  Widget _autoSection() {
    final st = context.watch<AppState>();
    final presets = st.bankRates.suggest(name.text);
    final cfg = _current();
    final hint = _preset?.hint;
    Widget dayBtn(int d, ValueChanged<int> onPick, {String? label}) => Material(
      color: C.surface2,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pickDay(d, onPick),
        child: Container(
          width: 128,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
          child: IconLabel(
            Icons.event_rounded,
            label ?? _dayLabel(d),
            style: T.label(13, color: C.text),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        IconLabel(
          Icons.autorenew_rounded,
          'Biaya admin & bunga otomatis',
          style: T.label(14, color: C.text),
        ),
        const SizedBox(height: 2),
        Text(
          'Dicatat sendiri sesuai jadwal. Kosongkan bila tidak ada.',
          style: T.body(12.5, color: C.muted),
        ),
        if (presets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                _chip(
                  '${p.label} · ${p.fee > 0 ? 'admin ${rp(p.fee)}' : 'gratis admin'}'
                  '${p.headlineBp > 0 ? ' · ${p.deposit || p.tiers.length > 1 ? 's.d. ' : ''}${_fmtRate(p.headlineBp)}%' : ''}',
                  identical(p, _preset),
                  () => _applyPreset(p),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            _chip(
              'Tabungan',
              !deposit,
              () => setState(() {
                deposit = false;
                every = 1;
              }),
            ),
            const SizedBox(width: 8),
            _chip(
              'Deposito',
              deposit,
              () => setState(() {
                deposit = true;
                tiers = const [];
                if (rateDay == 0) rateDay = DateTime.now().day;
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: fee,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahFormatter()],
                style: T.body(15.5),
                onChanged: (_) => setState(() => error = null),
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  hintText: 'Admin / bulan',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            dayBtn(feeDay, (v) => feeDay = v),
          ],
        ),
        if (waive > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: IconLabel(
                    Icons.money_off_rounded,
                    'Gratis bila saldo akhir bulan minimal ${rp(waive)}',
                    style: T.body(12.5, color: C.muted),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => waive = 0),
                  child: Text('Hapus', style: T.label(12.5, color: C.accent)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        if (tiers.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  progressive
                      ? 'Bunga progresif: tiap bagian saldo dapat bunganya sendiri'
                      : 'Bunga bertingkat menurut saldo (per tahun)',
                  style: T.label(12.5, color: C.muted),
                ),
                const SizedBox(height: 4),
                for (final t in tiers) Text(_tierText(t), style: T.body(13.5)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Dibayar ${_dayLabel(rateDay).toLowerCase()}',
                        style: T.label(12, color: C.muted),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => tiers = const []),
                      child: Text(
                        'Ganti jadi satu angka',
                        style: T.label(12.5, color: C.accent),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    LengthLimitingTextInputFormatter(5),
                  ],
                  style: T.body(15.5),
                  onChanged: (_) => setState(() => error = null),
                  decoration: const InputDecoration(
                    suffixText: '% / tahun',
                    hintText: 'Bunga',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              deposit
                  ? dayBtn(
                      rateDay,
                      (v) => rateDay = v == 0 ? 28 : v,
                      label:
                          'Tempo tgl ${rateDay == 0 ? DateTime.now().day : rateDay}',
                    )
                  : dayBtn(rateDay, (v) => rateDay = v),
            ],
          ),
        if (deposit) ...[
          const SizedBox(height: 10),
          Text(
            'Tenor (bunga dibayar saat jatuh tempo & ditambahkan ke pokok)',
            style: T.label(12, color: C.muted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final m in const [1, 3, 6, 12])
                _chip(
                  '$m bulan${_preset?.tenors[m] != null ? ' · ${_fmtRate(_preset!.tenors[m]!)}%' : ''}',
                  every == m,
                  () => _setTenor(m),
                ),
            ],
          ),
        ],
        if (cfg.hasRate) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: tax,
            activeThumbColor: C.on,
            activeTrackColor: C.accent,
            onChanged: (v) => setState(() => tax = v),
            title: Text('Potong pajak bunga 20%', style: T.body(14)),
            subtitle: Text(
              bank.isEmpty
                  ? 'Bila saldo di atas Rp 7,5 juta'
                  : 'Bila total saldo di $bank (semua kantong) di atas Rp 7,5 juta',
              style: T.body(12, color: C.muted),
            ),
          ),
          _estimate(st, cfg),
        ],
        if (_preset != null) ...[
          const SizedBox(height: 8),
          _sourceLine(_preset!),
        ],
        if (hint != null) ...[
          const SizedBox(height: 6),
          IconLabel(
            Icons.info_outline_rounded,
            hint,
            style: T.body(12.5, color: C.muted),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          cfg.active
              ? 'Mulai dicatat sejak hari ini. Bunga dihitung dari saldo tercatat, '
                    'jadi bisa sedikit beda dari bank.'
              : 'Ketuk usulan di atas atau isi sendiri.',
          style: T.body(12, color: C.faint),
        ),
      ],
    );
  }

  @override
  void dispose() {
    name.dispose();
    balance.dispose();
    fee.dispose();
    rate.dispose();
    super.dispose();
  }

  static int? _parse(String s) {
    final neg = s.trim().startsWith('-');
    final d = s.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return null;
    final v = int.tryParse(d);
    if (v == null || v > Account.maxAbs) return null;
    return neg ? -v : v;
  }

  Future<void> _saveNew() async {
    final n = name.text.trim();
    final b = balance.text.trim().isEmpty ? 0 : _parse(balance.text);
    if (n.isEmpty) {
      return setState(() => error = 'Isi nama rekening, mis. BCA atau GoPay');
    }
    if (b == null) return setState(() => error = 'Saldo tidak valid');
    final st = context.read<AppState>();
    if (st.accounts.any((a) => a.name.toLowerCase() == n.toLowerCase())) {
      return setState(() => error = 'Nama rekening sudah dipakai');
    }
    final auto = _readAuto();
    if (auto == null) return;
    setState(() => busy = true);
    await st.addAccount(n, icon, b, auto: auto);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _saveEdit() async {
    final n = name.text.trim();
    if (n.isEmpty) return setState(() => error = 'Nama tidak boleh kosong');
    final st = context.read<AppState>();
    final a = widget.account!;
    if (st.accounts.any(
      (x) => x.id != a.id && x.name.toLowerCase() == n.toLowerCase(),
    )) {
      return setState(() => error = 'Nama rekening sudah dipakai');
    }
    final auto = _readAuto();
    if (auto == null) return;
    final autoChanged = !auto.sameRules(a.auto);
    if (n != a.name || icon != a.icon || autoChanged) {
      await st.updateAccount(
        a,
        name: n,
        icon: icon,
        auto: autoChanged ? auto : null,
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _reconcile() async {
    final st = context.read<AppState>();
    final a = widget.account!;
    final m = ScaffoldMessenger.of(context);
    final v = await _amountDialog(
      context,
      title: 'Saldo asli ${a.name}',
      hint: 'Lihat di aplikasi bank, lalu ketik di sini',
      initial: st.balances[a.id] ?? 0,
      allowNegative: true,
    );
    if (v == null || !mounted) return;
    final now = st.balances[a.id] ?? 0;
    if (v != now && !await _confirmBalance(a, now, v)) return;
    final diff = await st.setActualBalance(a, v);
    if (!mounted) return;
    Navigator.pop(context);
    m.showSnackBar(
      SnackBar(
        content: Text(
          diff == 0
              ? 'Saldo sudah cocok'
              : 'Disesuaikan ${diff > 0 ? '+' : '−'}${rp(diff.abs())} '
                    '(${diff > 0 ? 'lebih' : 'kurang'} dari catatan)',
        ),
      ),
    );
  }

  /// Peringatan sebelum saldo ditimpa.
  Future<bool> _confirmBalance(Account a, int now, int next) async {
    final diff = next - now;
    Widget row(String label, String value, {Color? color, bool strong = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: T.body(14, color: C.muted))),
              const SizedBox(width: 12),
              Text(
                value,
                style: T.body(
                  15,
                  weight: strong ? FontWeight.w700 : FontWeight.w500,
                  color: color ?? C.text,
                ),
              ),
            ],
          ),
        );
    return await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            icon: Icon(Icons.warning_amber_rounded, color: C.peach, size: 32),
            title: Text('Ganti saldo ${a.name}?', style: T.display(20)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row('Saldo di aplikasi', rp(now)),
                row('Saldo baru', rp(next), strong: true),
                row(
                  'Selisih',
                  '${diff > 0 ? '+' : '−'}${rp(diff.abs())}',
                  color: diff > 0 ? C.mint : C.coral,
                ),
                const SizedBox(height: 12),
                Text(
                  'Selisihnya tidak dicatat sebagai transaksi. Kalau ada '
                  'transaksi yang lupa dicatat, lebih baik catat itu dulu.',
                  style: T.body(14, color: C.muted),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Ya, ganti saldo'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _transfer() async {
    final st = context.read<AppState>();
    final from = widget.account!;
    final others = st.accounts.where((a) => a.id != from.id).toList();
    if (others.isEmpty) {
      return setState(
        () => error = 'Tambah rekening lain dulu untuk memindah saldo',
      );
    }
    // Layar konfirmasi yang sama dengan pindah saldo lewat suara.
    final nav = Navigator.of(context);
    if (await showTransferSheet(context, fromId: from.id) && mounted) nav.pop();
  }

  Future<void> _delete() async {
    final st = context.read<AppState>();
    final a = widget.account!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Hapus ${a.name}?', style: T.display(20)),
        content: Text(
          'Transaksinya tetap tersimpan, hanya tidak lagi terhubung ke rekening ini.',
          style: T.body(14.5, color: C.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: C.coral,
              foregroundColor: C.on,
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await st.deleteAccount(a);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final a = widget.account;
    final bal = a == null ? 0 : (st.balances[a.id] ?? 0);
    final isDefault = a != null && a.id == st.activeDefaultAccountId;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: C.faint,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    a == null ? 'Rekening / kantong baru' : a.name,
                    style: T.display(22),
                  ),
                  if (a != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Saldo tercatat ${rp(bal)}',
                      style: T.body(14, color: C.muted),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 46,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: AppIcons.accountKeys.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final e = AppIcons.accountKeys[i];
                        final sel = e == icon;
                        return GestureDetector(
                          onTap: () => setState(() => icon = e),
                          child: Container(
                            width: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel ? C.accent : C.surface2,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              AppIcons.of(e),
                              size: 22,
                              color: sel ? C.on : C.text,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: name,
                    maxLength: Account.maxName,
                    textCapitalization: TextCapitalization.words,
                    style: T.body(16),
                    onChanged: (_) => setState(() => error = null),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'Nama, mis. BCA, GoPay, Tunai',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                    ),
                  ),
                  if (isNew) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: balance,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                      ),
                      inputFormatters: [RupiahFormatter()],
                      style: T.body(16),
                      onChanged: (_) => setState(() => error = null),
                      decoration: const InputDecoration(
                        prefixText: 'Rp ',
                        hintText: 'Saldo saat ini (lihat di aplikasi bank)',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ],
                  _autoSection(),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: T.body(13, color: C.coral)),
                  ],
                  if (a != null) ...[
                    const SizedBox(height: 14),
                    _action(
                      Icons.tune_rounded,
                      'Cocokkan dengan saldo asli',
                      'Ketik saldo di aplikasi bank; selisihnya disesuaikan',
                      _reconcile,
                    ),
                    _action(
                      Icons.swap_horiz_rounded,
                      'Pindah saldo',
                      'Top up e-wallet, tarik tunai, transfer antar rekening',
                      _transfer,
                    ),
                    if (!isDefault)
                      _action(
                        Icons.star_rounded,
                        'Jadikan rekening utama',
                        'Dipilih otomatis saat mencatat transaksi',
                        () async {
                          await st.setDefaultAccount(a.id);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    _action(
                      Icons.delete_outline_rounded,
                      'Hapus rekening',
                      null,
                      _delete,
                      danger: true,
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: C.accent,
                        foregroundColor: C.on,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onPressed: busy ? null : (isNew ? _saveNew : _saveEdit),
                      child: Text(
                        isNew ? 'Tambah rekening' : 'Simpan',
                        style: T.display(17, color: C.on),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(
    IconData icon,
    String title,
    String? sub,
    VoidCallback onTap, {
    bool danger = false,
  }) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 22, color: danger ? C.coral : C.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: T.body(
                    15,
                    weight: FontWeight.w600,
                    color: danger ? C.coral : C.text,
                  ),
                ),
                if (sub != null) Text(sub, style: T.label(12)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<int?> _amountDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required int initial,
  bool allowNegative = false,
}) {
  final c = TextEditingController(
    text: initial == 0
        ? ''
        : '${initial < 0 ? '-' : ''}${dotsRp(initial.abs())}',
  );
  return showDialog<int>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: T.display(20)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hint, style: T.body(13.5, color: C.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(
              signed: allowNegative,
            ),
            inputFormatters: [RupiahFormatter()],
            style: T.display(22),
            decoration: const InputDecoration(prefixText: 'Rp '),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.accent,
            foregroundColor: C.on,
          ),
          onPressed: () => Navigator.pop(d, _AccountSheetState._parse(c.text)),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
}

String dotsRp(int v) {
  final s = '$v';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Format 2500000 -> 2.500.000 saat mengetik (boleh diawali "-").
class RupiahFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final neg = v.text.trim().startsWith('-');
    final digits = v.text
        .replaceAll(RegExp(r'[^0-9]'), '')
        .replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.length > 13) return old;
    final t =
        (neg ? '-' : '') + (digits.isEmpty ? '' : dotsRp(int.parse(digits)));
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Daftar semua rekening & kantong + tombol tambah.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const BackHeader('Rekening & kantong'),
            const SizedBox(height: 18),
            if (st.serverOutdated) ...[
              Bento(
                color: C.coral.withValues(alpha: 0.14),
                child: Text(
                  'Rekening belum tersinkron ke cloud: server masih memakai '
                  'skema lama. Jalankan ulang supabase/schema.sql di SQL Editor '
                  'Supabase (aman, data tidak hilang).',
                  style: T.body(13.5, color: C.coral),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Bento(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total saldo', style: T.label(12.5)),
                        const SizedBox(height: 4),
                        FittedBox(
                          child: Text(
                            rp(st.totalBalance),
                            style: T.display(28),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text('${st.accounts.length} rekening', style: T.label(12.5)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final a in st.accounts) ...[
              Bento(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                onTap: () => showAccountEditor(context, account: a),
                child: Row(
                  children: [
                    IconTile(AppIcons.of(a.icon), color: C.lavender, size: 42),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.name,
                            style: T.body(15.5, weight: FontWeight.w600),
                          ),
                          if (a.id == st.activeDefaultAccountId)
                            IconLabel(
                              Icons.star_rounded,
                              'Rekening utama',
                              gap: 4,
                              style: T.label(12, color: C.accent),
                            ),
                          if (a.auto.active)
                            Text(
                              [
                                if (a.auto.fee > 0) 'Admin ${rp(a.auto.fee)}',
                                if (a.auto.hasRate)
                                  '${a.auto.deposit ? 'Deposito' : 'Bunga'} ${a.auto.tiers.isEmpty ? '${_AccountSheetState._fmtRate(a.auto.rateBp)}%' : 'bertingkat'}',
                              ].join(' · '),
                              style: T.label(12, color: C.muted),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      rp(st.balances[a.id] ?? 0),
                      style: T.display(
                        16,
                        color: (st.balances[a.id] ?? 0) < 0 ? C.coral : C.text,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (st.accounts.length > 1 || st.transfers.isNotEmpty) ...[
              Bento(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const TransfersScreen()),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Riwayat pindah saldo',
                        style: T.body(15.5, weight: FontWeight.w600),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: C.faint),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: C.accent,
                  foregroundColor: C.on,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => showAccountEditor(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Tambah rekening / kantong',
                  style: T.display(16, color: C.on),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Kantong bisa apa saja: rekening bank, e-wallet, tunai, atau '
              'tabungan khusus (mis. "Dana darurat", "Liburan"). Saldo berubah '
              'otomatis setiap kamu mencatat transaksi dengan rekening itu.',
              style: T.body(13, color: C.muted),
            ),
          ],
        ),
      ),
    );
  }
}
