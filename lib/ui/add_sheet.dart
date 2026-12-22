import 'accounts.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/voice_service.dart';
import '../services/learned_words.dart';
import '../services/quick_parser.dart';
import '../services/friends_service.dart' show SharedGoal;
import '../services/voice_reader.dart';
import 'components.dart';
import 'debts_ui.dart';
import '../state/app_state.dart';
import 'friends_ui.dart' show showSharedDeposit;
import 'obligations_ui.dart' show showPaySheet;
import 'voice_sheets.dart';

/// Tambah transaksi baru (tombol +).
Future<void> showAddSheet(
  BuildContext context, {
  TxType type = TxType.expense,
  String? heard, // kalimat dari pop-up home screen
}) => _show(context, AddSheet(initialType: type, heard: heard));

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
  final String? heard;
  const AddSheet({
    super.key,
    this.initialType = TxType.expense,
    this.editing,
    this.heard,
  });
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
  List<VoiceItem> _multi = const [];

  /// Rekening per transaksi di [_multi] (bisa diganti user).
  List<String?> _multiAcc = const [];

  /// Kalimat dengan maksud selain transaksi biasa: pindah saldo, target,
  /// cicilan, tabungan bersama, atau utang.
  VoiceItem? _special;
  bool _plain = false; // user memilih mencatatnya sebagai transaksi biasa
  bool _dateManual = false; // user memilih tanggal sendiri -> jangan ditimpa

  @override
  void initState() {
    super.initState();
    quickFocus.addListener(() => setState(() {}));
    final heard = widget.heard?.trim() ?? '';
    if (heard.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _useSentence(heard);
      });
    }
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
      _plain = false;
      if (_multi.isNotEmpty || _special != null) {
        setState(() {
          _multi = const [];
          _special = null;
        });
      }
      return;
    }
    final st = context.read<AppState>();
    final many = VoiceReader.read(v, _context(st), defaultType: _tabType);
    final r = many.first.txn;
    setState(() {
      _multi = many.length > 1 ? many : const [];
      _special =
          many.length == 1 &&
              many.first.kind != VoiceKind.txn &&
              !isEdit &&
              !_plain
          ? many.first
          : null;
      _multiAcc = [for (final p in _multi) p.txn.accountId];
      if (!_dateManual) date = r.date ?? DateTime.now();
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

  VoiceContext _context(AppState st) => VoiceContext(
    accounts: [for (final a in st.accounts) (a.id, a.name)],
    defaultAccountId: st.activeDefaultAccountId,
    goals: [for (final g in st.settings.goals) (g.id, g.name)],
    shared: [for (final g in st.sharedGoals) (g.id, g.name)],
    obligations: [
      for (final s in st.obligations.items)
        if (s.nextMonth != null) (s.o.id, s.o.name),
    ],
  );

  /// Isi kolom dengan kalimat hasil suara, lalu tampilkan untuk dicek.
  Future<void> _useSentence(String t) async {
    quick.text = t;
    quick.selection = TextSelection.collapsed(offset: t.length);
    _onQuick(t);
    final s = _special;
    if (s != null) await _confirm(s);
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
      await _useSentence(t);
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

  String _nameIn<X>(
    Iterable<X> list,
    bool Function(X) test,
    String Function(X) name,
  ) => list.where(test).map(name).firstOrNull ?? '';

  /// Ringkasan maksud: (ikon, jenis, isi).
  (IconData, String, String) _describe(VoiceItem v) {
    final st = context.read<AppState>();
    String acc(String? id, String none) => st.accountById(id)?.name ?? none;
    final id = v.targetId;
    return switch (v.kind) {
      VoiceKind.transfer => (
        Icons.swap_horiz_rounded,
        'Pindah saldo',
        '${acc(v.fromId, 'Pilih rekening')} ke ${acc(v.toId, v.needsCash ? 'Tunai' : 'pilih rekening')}',
      ),
      VoiceKind.goal => (
        Icons.flag_rounded,
        'Nabung ke target',
        id == null
            ? 'Pilih targetnya'
            : _nameIn(st.settings.goals, (g) => g.id == id, (g) => g.name),
      ),
      VoiceKind.shared => (
        Icons.group_rounded,
        'Setor tabungan bersama',
        id == null
            ? 'Pilih tabungannya'
            : _nameIn(st.sharedGoals, (g) => g.id == id, (g) => g.name),
      ),
      VoiceKind.obligation => (
        Icons.event_available_rounded,
        'Bayar cicilan atau tagihan',
        _nameIn(st.obligations.items, (s) => s.o.id == id, (s) => s.o.name),
      ),
      VoiceKind.debt => (
        Icons.handshake_rounded,
        'Utang dan piutang',
        v.debt!.label,
      ),
      VoiceKind.txn => (Icons.receipt_long_rounded, 'Transaksi', v.txn.note),
    };
  }

  Widget _specialBanner(VoiceItem v) {
    final (icon, kind, what) = _describe(v);
    final amt = v.amount ?? 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconLabel(icon, kind, style: T.label(12.5, color: C.muted)),
          const SizedBox(height: 6),
          Text(
            '$what${amt > 0 ? ' · ${rp(amt)}' : ''}',
            style: T.body(15, weight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  /// Buka layar cek sesuai maksudnya; tutup form bila sudah tersimpan.
  Future<void> _confirm(VoiceItem v) async {
    final nav = Navigator.of(context);
    if (await _openCheck(v, quick.text.trim()) && mounted) nav.pop();
  }

  /// Layar cek untuk satu maksud. true bila disimpan.
  Future<bool> _openCheck(VoiceItem v, String heard) async {
    final st = context.read<AppState>();
    switch (v.kind) {
      case VoiceKind.transfer:
        return showTransferSheet(
          context,
          fromId: v.fromId,
          toId: v.toId,
          amount: v.amount,
          needsCash: v.needsCash,
          heard: heard,
        );
      case VoiceKind.goal:
        return showGoalDepositSheet(
          context,
          goalId: v.targetId,
          fromId: v.fromId,
          amount: v.amount,
          heard: heard,
        );
      case VoiceKind.shared:
        var g = st.sharedGoals.where((x) => x.id == v.targetId).firstOrNull;
        g ??= await _pickShared();
        if (g == null || !mounted) return false;
        return showSharedDeposit(
          context,
          g,
          startAmount: v.amount,
          fromId: v.fromId,
          heard: heard,
        );
      case VoiceKind.obligation:
        final s = st.obligations.items
            .where((x) => x.o.id == v.targetId && x.nextMonth != null)
            .firstOrNull;
        if (s == null) return false;
        return showPaySheet(
          context,
          s,
          amount: v.amount,
          accountId: v.fromId,
          at: _at(v.txn.date),
        );
      case VoiceKind.debt:
        final d = v.debt!;
        return showDebtEditor(
          context,
          kind: d.kind,
          person: d.person,
          amount: (d.amount ?? 0) > 0 ? d.amount : null,
          payment: d.payment,
          accountId: d.accountId,
          heard: heard,
        );
      case VoiceKind.txn:
        return false;
    }
  }

  Future<SharedGoal?> _pickShared() => showAppSheet<SharedGoal>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Setor ke tabungan mana?', style: T.display(20)),
        const SizedBox(height: 8),
        for (final g in context.read<AppState>().sharedGoals)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(g.name, style: T.body(15.5, weight: FontWeight.w600)),
            onTap: () => Navigator.pop(c, g),
          ),
      ],
    ),
  );

  /// Hari ini = jam sekarang; hari lain = tengah hari.
  DateTime _at(DateTime? d) {
    final now = DateTime.now();
    return d == null || sameDay(d, now)
        ? now
        : DateTime(d.year, d.month, d.day, 12);
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (sameDay(d, now)) return 'Hari ini';
    if (sameDay(d, DateTime(now.year, now.month, now.day - 1))) {
      return 'Kemarin';
    }
    return '${d.day}/${d.month}';
  }

  /// Cicilan boleh tanpa nominal: diisi dari tagihannya di layar cek.
  bool get _multiReady =>
      _multi.isNotEmpty &&
      _multi.every(
        (p) => (p.amount ?? 0) > 0 || p.kind == VoiceKind.obligation,
      );

  bool get _canSave =>
      _special != null || (_multi.isEmpty ? amount > 0 : _multiReady);

  Future<void> _saveMulti() async {
    if (!_multiReady || _saving) return;
    _saving = true;
    HapticFeedback.mediumImpact();
    final st = context.read<AppState>();
    final m = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    var saved = 0;
    for (final (i, v) in _multi.indexed) {
      if (v.kind != VoiceKind.txn) continue;
      final p = v.txn;
      await st.add(
        type: p.type,
        amount: p.amount!,
        category: p.category,
        note: p.note,
        at: _at(_dateManual ? date : p.date),
        accountId: _multiAcc[i] ?? accountId,
      );
      saved++;
    }
    // Sisanya dicek satu per satu di layarnya masing-masing.
    for (final v in _multi) {
      if (v.kind == VoiceKind.txn || !mounted) continue;
      if (await _openCheck(v, '')) saved++;
    }
    if (!mounted) return;
    nav.pop();
    m.showSnackBar(
      SnackBar(content: Text('$saved dari ${_multi.length} catatan tersimpan')),
    );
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
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          builder: (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Text('Potong dari rekening', style: T.display(18)),
                for (final a in st.accounts)
                  ListTile(
                    leading: Icon(AppIcons.of(a.icon), color: C.text),
                    title: Text(a.name, style: T.body(15)),
                    trailing: a.id == id
                        ? Icon(Icons.check_rounded, color: C.accent)
                        : null,
                    onTap: () => Navigator.pop(c, a.id),
                  ),
              ],
            ),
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

  Widget _specialRow(VoiceItem v) {
    final (icon, kind, what) = _describe(v);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: C.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  what,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(14.5),
                ),
                Text(
                  '$kind, dicek setelah ini',
                  style: T.label(11.5, color: C.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if ((v.amount ?? 0) > 0) Text(rp(v.amount!), style: T.label(14)),
        ],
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
          '${_multi.length} catatan terbaca',
          style: T.label(12.5, color: C.muted),
        ),
        const SizedBox(height: 8),
        for (final (i, v) in _multi.indexed)
          if (v.kind != VoiceKind.txn)
            _specialRow(v)
          else if (v.txn case final p)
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
                      [
                        p.note.isEmpty ? categoryOf(p.category).name : p.note,
                        if (!_dateManual &&
                            p.date != null &&
                            !sameDay(p.date!, DateTime.now()))
                          _dayLabel(p.date!),
                      ].join(' · '),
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

  /// Kategori atau jenis yang dibetulkan user diingat untuk berikutnya.
  Future<LearnedWord?> _learn(AppState st) async {
    final old = widget.editing;
    final changed = old == null
        ? _catManual || _typeManual
        : old.category != category || old.type != type;
    final text = note.text.trim();
    if (!changed || text.isEmpty) return null;
    return st.learnWord(text, type, category);
  }

  Future<void> _save() async {
    if (_multi.isNotEmpty) return _saveMulti();
    if (_special != null) return _confirm(_special!);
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
    final learned = await _learn(st);
    if (mounted) {
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      final done = isEdit ? 'Perubahan disimpan' : '${rp(amount)} tersimpan';
      m.showSnackBar(
        SnackBar(
          content: Text(
            learned == null
                ? done
                : '$done. "${learned.key}" diingat sebagai ${categoryOf(learned.category).name}.',
          ),
          action: learned == null
              ? null
              : SnackBarAction(
                  label: 'Jangan ingat',
                  textColor: C.accent,
                  onPressed: () => st.forgetWord(learned.key),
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
              foregroundColor: C.on,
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
        decoration: BoxDecoration(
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
              if (_multi.isEmpty && _special == null) ...[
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
              ],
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
                  onSubmitted: (_) => _canSave ? _save() : null,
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
              if (quick.text.trim().isEmpty && !isEdit)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => showVoiceExamples(context),
                    child: const Text('Lihat contoh kalimat'),
                  ),
                ),
              if (_multi.isNotEmpty) ...[
                _multiList(),
                const SizedBox(height: 10),
              ] else if (_special != null)
                _specialBanner(_special!)
              else ...[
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
                            style: T.label(13, color: sel ? C.on : C.text),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_special == null) ...[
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
                      child: _multi.isNotEmpty
                          ? Text(
                              'Tanggal untuk semuanya',
                              style: T.body(14, color: C.muted),
                            )
                          : TextField(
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
                            _multi.isNotEmpty && !_dateManual
                                ? 'Sesuai kalimat'
                                : _dayLabel(date),
                            style: T.label(13, color: C.text),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              // Saat mengetik cepat, numpad disembunyikan (keyboard HP dipakai).
              if (!quickFocus.hasFocus &&
                  _multi.isEmpty &&
                  _special == null) ...[
                _numpad(),
                const SizedBox(height: 14),
              ],
              SizedBox(
                width: double.infinity,
                height: 60,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: C.on,
                    disabledBackgroundColor: C.surface2,
                    disabledForegroundColor: C.faint,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _canSave ? _save : null,
                  child: Text(
                    isEdit
                        ? 'Simpan perubahan'
                        : _special != null
                        ? 'Cek lalu simpan'
                        : (_multi.isNotEmpty
                              ? 'Simpan ${_multi.length} catatan'
                              : 'Simpan'),
                    style: T.display(18, color: _canSave ? C.on : C.faint),
                  ),
                ),
              ),
              if (_special != null && amount > 0)
                TextButton(
                  onPressed: () {
                    _plain = true;
                    _onQuick(quick.text);
                  },
                  child: const Text('Catat sebagai transaksi biasa'),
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
                  style: T.label(13.5, color: type == t ? C.on : C.muted),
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
                    ? Icon(
                        Icons.backspace_outlined,
                        size: 22,
                        color: C.text,
                        semanticLabel: 'Hapus angka',
                      )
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
    );
    if (d != null) {
      setState(() {
        date = d;
        _dateManual = true;
      });
    }
  }
}
