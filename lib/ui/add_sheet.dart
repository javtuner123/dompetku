import 'accounts.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/voice_service.dart';
import '../services/quick_parser.dart';
import '../services/debt_parser.dart';
import 'debts_ui.dart';
import '../state/app_state.dart';

/// Tambah transaksi baru (tombol +).
Future<void> showAddSheet(
  BuildContext context, {
  TxType type = TxType.expense,
}) => _show(context, AddSheet(initialType: type));

/// Ubah / hapus transaksi yang sudah ada (ketuk transaksi di daftar).
Future<void> showEditSheet(BuildContext context, Txn t) =>
    _show(context, AddSheet(initialType: t.type, editing: t));

Future<void> _show(BuildContext context, Widget sheet) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: 0.6),
  builder: (_) => sheet,
);

class AddSheet extends StatefulWidget {
  final TxType initialType;
  final Txn? editing;
  const AddSheet({super.key, this.initialType = TxType.expense, this.editing});
  @override
  State<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<AddSheet> {
  late TxType type = widget.initialType;
  late String digits = widget.editing == null
      ? ''
      : '${widget.editing!.amount}';
  late String category =
      widget.editing?.category ??
      (type == TxType.expense
          ? expenseCategories.first.key
          : incomeCategories.first.key);
  late final note = TextEditingController(text: widget.editing?.note ?? '');

  late DateTime date = widget.editing?.occurredAt ?? DateTime.now();
  late String? accountId = widget.editing != null
      ? widget.editing!.accountId
      : context.read<AppState>().activeDefaultAccountId;
  bool _accManual = false;
  bool _saving = false;

  // Ketik cepat: "Isi bensin 500rb" -> nominal + kategori + catatan otomatis.
  final quick = TextEditingController();
  final quickFocus = FocusNode();
  late TxType _tabType = widget.initialType; // tab yang dipilih user
  bool _catManual = false; // user memilih kategori sendiri -> jangan ditimpa
  bool _typeManual = false; // user memilih jenis sendiri -> jangan ditimpa
  /// >1 transaksi dalam satu kalimat (mis. dari suara).
  List<QuickParse> _multi = const [];
  /// Rekening per transaksi di [_multi] (bisa diganti user).
  List<String?> _multiAcc = const [];
  /// Kalimat terbaca sebagai utang/piutang (mis. "utang Budi 50rb").
  DebtIntent? _debt;

  @override
  void initState() {
    super.initState();
    quickFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    quick.dispose();
    quickFocus.dispose();
    note.dispose();
    super.dispose();
  }

  void _onQuick(String v) {
    if (v.trim().isEmpty) {
      if (_multi.isNotEmpty || _debt != null) {
        setState(() {
          _multi = const [];
          _debt = null;
        });
      }
      return;
    }
    final st = context.read<AppState>();
    _debt = isEdit
        ? null
        : DebtParser.parseWithAccounts(
            v, [for (final a in st.accounts) (a.id, a.name)]);
    final many = QuickParser.parseMany(
      v,
      defaultType: _tabType,
      accounts: [for (final a in st.accounts) (a.id, a.name)],
    );
    final r = many.first;
    setState(() {
      _multi = many.length > 1 ? many : const [];
      _multiAcc = [for (final p in _multi) p.accountId];
      if (!_accManual) accountId = r.accountId ?? st.activeDefaultAccountId;
      digits = r.amount == null ? '' : '${r.amount}';
      if (!_typeManual && type != r.type) {
        type = r.type;
        _catManual = false;
      }
      if (!_catManual) category = r.categoryFor(type);
      note.text = r.note;
    });
  }

  /// User mengetuk Pengeluaran/Pemasukan: pilihan dikunci sampai
  /// "Kembali ke otomatis" ditekan.
  void _pickType(TxType t) {
    setState(() {
      _typeManual = quick.text.trim().isNotEmpty;
      _tabType = t;
      _catManual = false;
      type = t;
      category = quick.text.trim().isEmpty
          ? cats.first.key
          : QuickParser.parse(quick.text, defaultType: t).categoryFor(t);
    });
  }

  void _backToAuto() {
    setState(() => _typeManual = false);
    _onQuick(quick.text);
  }

  Widget _typeHint() {
    if (isEdit || quick.text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _typeManual
                  ? 'Jenis kamu pilih sendiri'
                  : 'Jenis ditebak dari kalimatmu. Salah? Ketuk di atas.',
              style: T.label(12, color: C.muted),
            ),
          ),
          if (_typeManual)
            GestureDetector(
              onTap: _backToAuto,
              child: Text(
                'Kembali ke otomatis',
                style: T.label(12, color: accent),
              ),
            ),
        ],
      ),
    );
  }

  bool get isEdit => widget.editing != null;
  int get amount => int.tryParse(digits) ?? 0;
  List<Category> get cats => [
    // Pembayaran utang tetap menampilkan kategorinya saat diubah.
    if (isEdit)
      for (final c in debtCategories)
        if (c.key == widget.editing!.category && c.type == type) c,
    ...(type == TxType.expense ? expenseCategories : incomeCategories),
  ];
  Color get accent => type == TxType.expense ? C.accent : C.mint;

  void _press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '⌫') {
        if (digits.isNotEmpty) digits = digits.substring(0, digits.length - 1);
      } else if (k == '000') {
        if (digits.isNotEmpty && digits.length <= 9) digits += '000';
      } else if (digits.length < 12) {
        if (digits.isEmpty && k == '0') return;
        digits += k;
      }
    });
  }

  Future<void> _listen() async {
    final m = ScaffoldMessenger.of(context);
    try {
      final t = await VoiceService.listen();
      if (t == null || !mounted) return;
      quick.text = t;
      quick.selection = TextSelection.collapsed(offset: t.length);
      _onQuick(t);
      // Kalimat utang/piutang: langsung tampilkan untuk dicek.
      final d = _debt;
      if (d != null && _multi.isEmpty) await _confirmDebt(d, amt: d.amount, heard: t);
    } on VoiceUnavailable {
      m.showSnackBar(
        const SnackBar(
          content: Text('Input suara tidak tersedia di HP ini. Silakan ketik.'),
        ),
      );
    } catch (_) {
      m.showSnackBar(
        const SnackBar(content: Text('Suara gagal dibaca. Coba lagi.')),
      );
    }
  }

  Widget _debtBanner(DebtIntent d) {
    final c = debtColor(d.kind);
    final amt = d.amount ?? amount;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconLabel(Icons.handshake_rounded, 'Terbaca sebagai utang/piutang',
            style: T.label(12, color: c)),
        const SizedBox(height: 6),
        Text('${d.label}${amt > 0 ? ' · ${rp(amt)}' : ''}',
            style: T.body(15, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.black),
            onPressed: () => _confirmDebt(d, amt: amt),
            child: const Text('Cek lalu simpan'),
          ),
        ),
        const SizedBox(height: 4),
        Text('Atau simpan sebagai transaksi biasa di bawah.',
            style: T.body(11.5, color: C.muted)),
      ]),
    );
  }

  /// Tampilkan hasil bacaan untuk dicek (nama, arah, nominal) dulu.
  Future<void> _confirmDebt(DebtIntent d, {int? amt, String? heard}) async {
    final nav = Navigator.of(context);
    final saved = await showDebtEditor(
      context,
      kind: d.kind,
      person: d.person,
      amount: (amt ?? 0) > 0 ? amt : null,
      payment: d.payment,
      accountId: d.accountId,
      heard: heard ?? quick.text.trim(),
    );
    if (saved && mounted) nav.pop();
  }

  bool get _multiReady =>
      _multi.isNotEmpty && _multi.every((p) => (p.amount ?? 0) > 0);

  Future<void> _saveMulti() async {
    if (!_multiReady || _saving) return;
    _saving = true;
    HapticFeedback.mediumImpact();
    final st = context.read<AppState>();
    final now = DateTime.now();
    final at = sameDay(date, now)
        ? now
        : DateTime(date.year, date.month, date.day, 12);
    for (var i = 0; i < _multi.length; i++) {
      final p = _multi[i];
      await st.add(
        type: p.type,
        amount: p.amount!,
        category: p.category,
        note: p.note,
        at: at,
        accountId: _multiAcc[i] ?? accountId,
      );
    }
    if (mounted) {
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      m.showSnackBar(
        SnackBar(content: Text('${_multi.length} transaksi tersimpan')),
      );
    }
  }

  /// Rekening satu baris: hasil suara, atau rekening utama bila tidak disebut.
  Widget _accChip(int i) {
    final st = context.read<AppState>();
    final id = _multiAcc[i] ?? accountId;
    final acc = st.accounts.where((a) => a.id == id).firstOrNull;
    final spoken = _multiAcc[i] != null;
    return GestureDetector(
      onTap: () async {
        final picked = await showModalBottomSheet<String>(
          context: context,
          backgroundColor: C.surface,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          builder: (c) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 12),
              Text('Potong dari rekening', style: T.display(18)),
              for (final a in st.accounts)
                ListTile(
                  leading: Icon(AppIcons.of(a.icon), color: C.text),
                  title: Text(a.name, style: T.body(15)),
                  trailing: a.id == id
                      ? const Icon(Icons.check_rounded, color: C.accent)
                      : null,
                  onTap: () => Navigator.pop(c, a.id),
                ),
            ]),
          ),
        );
        if (picked != null) {
          setState(() => _multiAcc = [..._multiAcc]..[i] = picked);
        }
      },
      child: Container(
        constraints: const BoxConstraints(maxWidth: 96),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: spoken ? C.accent.withValues(alpha: 0.15) : C.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          acc?.name ?? 'Rekening',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.label(11.5, color: spoken ? C.accent : C.muted),
        ),
      ),
    );
  }

  Widget _multiList() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: C.surface2,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_multi.length} transaksi terbaca',
          style: T.label(12.5, color: C.muted),
        ),
        const SizedBox(height: 8),
        for (final (i, p) in _multi.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(
                  categoryOf(p.category).icon,
                  size: 18,
                  color: categoryOf(p.category).color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    p.note.isEmpty ? categoryOf(p.category).name : p.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14.5),
                  ),
                ),
                if (context.read<AppState>().accounts.isNotEmpty) ...[
                  _accChip(i),
                  const SizedBox(width: 8),
                ],
                Text(
                  '${p.type == TxType.income ? '+' : '−'}${rp(p.amount ?? 0)}',
                  style: T.label(
                    14,
                    color: p.type == TxType.income ? C.mint : C.text,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'Ketuk nama rekening untuk menggantinya. Ubah detail lain lewat Riwayat setelah disimpan.',
          style: T.label(11.5, color: C.faint),
        ),
      ],
    ),
  );

  Future<void> _save() async {
    if (_multi.isNotEmpty) return _saveMulti();
    if (amount <= 0 || _saving) return;
    _saving = true;
    HapticFeedback.mediumImpact();
    final st = context.read<AppState>();
    final now = DateTime.now();
    final DateTime at;
    if (isEdit && sameDay(date, widget.editing!.occurredAt)) {
      at = widget.editing!.occurredAt; // jam asli dipertahankan
    } else {
      at = sameDay(date, now)
          ? now
          : DateTime(date.year, date.month, date.day, 12);
    }
    if (isEdit) {
      await st.edit(
        widget.editing!,
        type: type,
        amount: amount,
        category: category,
        note: note.text.trim(),
        at: at,
        accountId: accountId,
      );
    } else {
      await st.add(
        type: type,
        amount: amount,
        category: category,
        note: note.text.trim(),
        at: at,
        accountId: accountId,
      );
    }
    if (mounted) {
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      m.showSnackBar(
        SnackBar(
          content: Text(
            isEdit ? 'Perubahan disimpan' : '${rp(amount)} tersimpan',
          ),
        ),
      );
    }
  }

  Future<void> _delete() async {
    final t = widget.editing!;
    final st = context.read<AppState>();
    final m = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Hapus transaksi?', style: T.display(20)),
        content: IconLabel(
          t.cat.icon,
          '${t.cat.name} · ${rp(t.amount)}',
          style: T.body(15, color: C.muted),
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
    await st.remove(t);
    if (!mounted) return;
    Navigator.pop(context);
    m.showSnackBar(
      SnackBar(
        content: const Text('Transaksi dihapus'),
        action: SnackBarAction(
          label: 'Urungkan',
          textColor: C.accent,
          onPressed: () => st.restore(t),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: C.faint,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _typeToggle()),
                  if (isEdit) ...[
                    const SizedBox(width: 10),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: C.coral.withValues(alpha: 0.15),
                        foregroundColor: C.coral,
                      ),
                      tooltip: 'Hapus',
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ],
              ),
              _typeHint(),
              const SizedBox(height: 18),
              if (isEdit)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('Ubah transaksi', style: T.label(12.5)),
                ),
              if (!isEdit) ...[
                TextField(
                  controller: quick,
                  focusNode: quickFocus,
                  style: T.body(16),
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onChanged: _onQuick,
                  onSubmitted: (_) =>
                      (amount > 0 || _multiReady) ? _save() : null,
                  decoration: InputDecoration(
                    counterText: '',
                    prefixIcon: Icon(
                      Icons.edit_rounded,
                      color: accent,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      tooltip: 'Catat dengan suara',
                      onPressed: _listen,
                      icon: Icon(Icons.mic_rounded, color: accent),
                    ),
                    hintText: 'Ketik atau ucapkan: "kopi 25rb"',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_debt != null) ...[
                _debtBanner(_debt!),
                const SizedBox(height: 10),
              ],
              if (_multi.isNotEmpty) ...[
                _multiList(),
                const SizedBox(height: 10),
              ] else ...[
                // Nominal: angka langsung, tanpa animasi.
                SizedBox(
                  height: 64,
                  child: FittedBox(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Rp ',
                            style: T.display(26, color: C.muted),
                          ),
                          TextSpan(
                            text: amount == 0
                                ? '0'
                                : rp(amount).replaceFirst('Rp ', ''),
                            style: T.display(
                              46,
                              color: amount == 0 ? C.faint : accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: cats.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final c = cats[i];
                      final sel = c.key == category;
                      return GestureDetector(
                        onTap: () => setState(() {
                          category = c.key;
                          _catManual = true;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? c.color : C.surface2,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconLabel(
                            c.icon,
                            c.name,
                            style: T.label(
                              13,
                              color: sel ? Colors.black : C.text,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AccountPicker(
                selected: accountId,
                onChanged: (id) => setState(() {
                  accountId = id;
                  _accManual = true;
                }),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: note,
                      style: T.body(15),
                      maxLength: 60,
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: 'Catatan (opsional)',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: C.surface2,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickDate,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        child: IconLabel(
                          Icons.calendar_today_rounded,
                          sameDay(date, DateTime.now())
                              ? 'Hari ini'
                              : '${date.day}/${date.month}',
                          style: T.label(13, color: C.text),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Saat mengetik cepat, numpad disembunyikan (keyboard HP dipakai).
              if (!quickFocus.hasFocus && _multi.isEmpty) ...[
                _numpad(),
                const SizedBox(height: 14),
              ],
              SizedBox(
                width: double.infinity,
                height: 60,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: C.surface2,
                    disabledForegroundColor: C.faint,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: (amount > 0 || _multiReady) ? _save : null,
                  child: Text(
                    isEdit
                        ? 'Simpan perubahan'
                        : (_multi.isNotEmpty
                              ? 'Simpan ${_multi.length} transaksi'
                              : 'Simpan'),
                    style: T.display(
                      18,
                      color: (amount > 0 || _multiReady)
                          ? Colors.black
                          : C.faint,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _typeToggle() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: C.surface2,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final t in TxType.values)
          Expanded(
            child: GestureDetector(
              onTap: () => _pickType(t),
              child: Container(
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: type == t
                      ? (t == TxType.expense ? C.accent : C.mint)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  t == TxType.expense ? 'Pengeluaran' : 'Pemasukan',
                  style: T.label(
                    13.5,
                    color: type == t ? Colors.black : C.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _numpad() {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '000', '0', '⌫'];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.3,
      children: [
        for (final k in keys)
          Material(
            color: C.surface2,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _press(k),
              onLongPress: k == '⌫' ? () => setState(() => digits = '') : null,
              child: Center(
                child: k == '⌫'
                    ? const Icon(Icons.backspace_outlined,
                        size: 22, color: C.text, semanticLabel: 'Hapus angka')
                    : Text(k, style: T.display(22, weight: FontWeight.w500)),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (c, child) => Theme(
        data: Theme.of(c).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: C.accent,
            onPrimary: Colors.black,
            surface: C.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (d != null) setState(() => date = d);
  }
}
