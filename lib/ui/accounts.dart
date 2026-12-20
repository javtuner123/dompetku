import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Kartu "Rekening" di Beranda: total saldo + saldo per rekening.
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
            const IconTile(Icons.account_balance_rounded, color: C.lavender),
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
            const Icon(Icons.add_rounded, size: 26, color: C.lime),
          ],
        ),
      );
    }
    final total = st.totalBalance;
    return Bento(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total saldo', style: T.label(12.5)),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              rp(total),
              style: T.display(30, color: total < 0 ? C.coral : C.text),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 78,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: st.accounts.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                if (i == st.accounts.length) {
                  return _Tile(
                    onTap: () => showAccountEditor(context),
                    child: Center(
                      child: const Icon(Icons.add_rounded, size: 26, color: C.lime),
                    ),
                  );
                }
                final a = st.accounts[i];
                final bal = st.balances[a.id] ?? 0;
                final isDefault = a.id == st.activeDefaultAccountId;
                return _Tile(
                  onTap: () => showAccountEditor(context, account: a),
                  highlight: isDefault,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconLabel(
                        AppIcons.of(a.icon),
                        a.name,
                        gap: 5,
                        style: T.label(12.5, color: C.muted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rpShort(bal),
                        style: T.display(17, color: bal < 0 ? C.coral : C.text),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool highlight;
  const _Tile({
    required this.child,
    required this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: C.surface2,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: highlight
          ? BorderSide(color: C.lime.withValues(alpha: 0.6), width: 1.2)
          : BorderSide.none,
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 64, maxWidth: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: child,
      ),
    ),
  );
}

/// Baris pilihan rekening (dipakai di form transaksi).
class AccountPicker extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;
  const AccountPicker({
    super.key,
    required this.selected,
    required this.onChanged,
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
            borderRadius: BorderRadius.circular(99),
          ),
          child: icon == null
              ? Text(label, style: T.label(13, color: sel ? Colors.black : C.text))
              : IconLabel(icon, label,
                  style: T.label(13, color: sel ? Colors.black : C.text)),
        ),
      );
    }

    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final a in st.accounts) ...[
            chip(a.name, a.id, AppIcons.of(a.icon)),
            const SizedBox(width: 8),
          ],
          chip('Tanpa rekening', null),
        ],
      ),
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

  @override
  void dispose() {
    name.dispose();
    balance.dispose();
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
    setState(() => busy = true);
    await st.addAccount(n, icon, b);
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
    if (n != a.name || icon != a.icon) {
      await st.updateAccount(a, name: n, icon: icon);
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
    if (v == null) return;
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

  Future<void> _transfer() async {
    final st = context.read<AppState>();
    final from = widget.account!;
    final others = st.accounts.where((a) => a.id != from.id).toList();
    if (others.isEmpty) {
      return setState(
        () => error = 'Tambah rekening lain dulu untuk memindah saldo',
      );
    }
    final m = ScaffoldMessenger.of(context);
    final res = await showDialog<(Account, int)>(
      context: context,
      builder: (_) => _TransferDialog(from: from, options: others),
    );
    if (res == null) return;
    await st.transfer(from, res.$1, res.$2);
    if (!mounted) return;
    Navigator.pop(context);
    m.showSnackBar(
      SnackBar(
        content: Text('${rp(res.$2)} dipindah: ${from.name} → ${res.$1.name}'),
      ),
    );
  }

  Future<void> _delete() async {
    final st = context.read<AppState>();
    final a = widget.account!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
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
              foregroundColor: Colors.black,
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
        decoration: const BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(
          top: false,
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
                          color: sel ? C.lime : C.surface2,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(AppIcons.of(e),
                            size: 22, color: sel ? Colors.black : C.text),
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
                _action(Icons.delete_outline_rounded, 'Hapus rekening', null, _delete, danger: true),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.lime,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  onPressed: busy ? null : (isNew ? _saveNew : _saveEdit),
                  child: Text(
                    isNew ? 'Tambah rekening' : 'Simpan',
                    style: T.display(17, color: Colors.black),
                  ),
                ),
              ),
            ],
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

class _TransferDialog extends StatefulWidget {
  final Account from;
  final List<Account> options;
  const _TransferDialog({required this.from, required this.options});
  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  late Account to = widget.options.first;
  final amount = TextEditingController();
  String? error;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: C.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    title: Text('Pindah dari ${widget.from.name}', style: T.display(20)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ke rekening', style: T.label(12.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in widget.options)
              ChoiceChip(
                label: IconLabel(AppIcons.of(a.icon), a.name,
                    style: T.label(13, color: a.id == to.id ? Colors.black : C.text)),
                selected: a.id == to.id,
                selectedColor: C.lime,
                labelStyle: T.label(
                  13,
                  color: a.id == to.id ? Colors.black : C.text,
                ),
                onSelected: (_) => setState(() => to = a),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: amount,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahFormatter()],
          style: T.body(16),
          decoration: const InputDecoration(
            prefixText: 'Rp ',
            hintText: 'Jumlah',
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: T.body(13, color: C.coral)),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: C.lime,
          foregroundColor: Colors.black,
        ),
        onPressed: () {
          final v = int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
          if (v == null || v <= 0 || v > Account.maxAbs) {
            return setState(() => error = 'Masukkan jumlah yang valid');
          }
          Navigator.pop(context, (to, v));
        },
        child: const Text('Pindahkan'),
      ),
    ],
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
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
            backgroundColor: C.lime,
            foregroundColor: Colors.black,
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
            Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: C.surface2,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.text),
                  ),
                ),
                const SizedBox(width: 14),
                Text('Rekening & kantong', style: T.display(24)),
              ],
            ),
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
                              style: T.label(12, color: C.lime),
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
            const SizedBox(height: 8),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: C.lime,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => showAccountEditor(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Tambah rekening / kantong',
                  style: T.display(16, color: Colors.black),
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
