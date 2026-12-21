import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/sync_service.dart';
import '../services/friends_service.dart';
import '../state/app_state.dart';
import 'accounts.dart' show RupiahFormatter;
import 'components.dart';

/// Teman: kode teman, permintaan, saling pantau (tanpa nominal), dan
/// tabungan bersama. Semuanya butuh internet.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  String? code;
  bool shareStats = true;
  List<Friend> friends = const [];
  List<SharedGoal> goals = const [];
  bool loading = true;
  String? error;
  final codeInput = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    codeInput.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    final st = context.read<AppState>();
    try {
      final c = await FriendsService.cachedCode();
      if (c != null) {
        final (fresh, share) = await FriendsService.ensureProfile(_myName(st));
        final f = await FriendsService.friends();
        await st.refreshShared();
        final g = st.sharedGoals;
        await FriendsService.pushStats(FriendStats.of(st.insights), force: true);
        if (!mounted) return;
        setState(() {
          code = fresh;
          shareStats = share;
          friends = f;
          goals = g;
        });
      }
    } on OnlineError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _myName(AppState st) {
    final n = st.settings.name.trim();
    return n.isEmpty ? 'Teman' : n;
  }

  Future<void> _run(Future<void> Function() fn) async {
    try {
      await fn();
    } on OnlineError catch (e) {
      _toast(e.message);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _start() => _run(() async {
    final st = context.read<AppState>();
    final (c, share) = await FriendsService.ensureProfile(_myName(st));
    setState(() {
      code = c;
      shareStats = share;
    });
    await _load();
  });

  Future<void> _add() => _run(() async {
    final code = FriendsService.cleanCode(codeInput.text);
    if (code.length != 8) {
      _toast('Kode teman terdiri dari 8 huruf/angka.');
      return;
    }
    final who = await FriendsService.lookup(code);
    if (!mounted) return;
    if (who == null) {
      _toast('Kode tidak ditemukan. Cek lagi hurufnya.');
      return;
    }
    if (who.self) {
      _toast('Itu kode milikmu sendiri.');
      return;
    }
    if (who.friend) {
      _toast('Kamu sudah berteman dengan ${who.name}.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        icon: const IconTile(Icons.person_add_rounded, color: C.lavender, size: 52),
        title: Text(who.name, style: T.display(22), textAlign: TextAlign.center),
        content: Text(
          'Kirim permintaan pertemanan ke ${who.name}? Pastikan ini memang '
          'orang yang kamu kenal.',
          style: T.body(14, color: C.muted),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: C.lime, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Tambah teman'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final msg = await FriendsService.request(code);
    _toast(msg);
    codeInput.clear();
    await _load();
  });

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final incoming = friends.where((f) => !f.accepted && f.incoming).toList();
    final outgoing = friends.where((f) => !f.accepted && !f.incoming).toList();
    final accepted = friends.where((f) => f.accepted).toList();
    final mine = FriendStats.of(st.insights);

    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: C.lime,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Row(
                children: [
                  _BackButton(),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Teman', style: T.display(26))),
                  if (loading)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: C.lime),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (!st.requiresLogin)
                const _Note(
                  Icons.cloud_off_rounded,
                  'Fitur Teman butuh akun online. Aplikasi ini belum terhubung ke server.',
                )
              else ...[
                if (error != null) ...[
                  _Note(Icons.wifi_off_rounded, error!, color: C.coral),
                  const SizedBox(height: 10),
                ],
                if (code == null && !loading)
                  _intro()
                else if (code != null) ...[
                  _myCodeCard(),
                  const SizedBox(height: 10),
                  _addCard(),
                  if (incoming.isNotEmpty) ...[
                    const SectionTitle('Permintaan pertemanan'),
                    for (final f in incoming) _requestTile(f),
                  ],
                  SectionTitle('Teman (${accepted.length})'),
                  if (accepted.isEmpty)
                    const _Note(
                      Icons.group_add_rounded,
                      'Belum ada teman. Bagikan kodemu atau masukkan kode teman.',
                    ),
                  for (final f in accepted) _friendTile(f, mine),
                  if (outgoing.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    for (final f in outgoing)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconLabel(
                          Icons.hourglass_top_rounded,
                          'Menunggu ${f.name} menerima',
                          style: T.body(13, color: C.muted),
                        ),
                      ),
                  ],
                  SectionTitle(
                    'Tabungan bersama',
                    action: accepted.isEmpty ? null : 'Buat +',
                    onAction: () => _createShared(accepted),
                  ),
                  if (goals.isEmpty)
                    _Note(
                      Icons.savings_rounded,
                      accepted.isEmpty
                          ? 'Tambah teman dulu, lalu buat tabungan bersama (mis. liburan bareng).'
                          : 'Belum ada. Ketuk "Buat +" untuk menabung bareng teman.',
                    ),
                  for (final g in goals) _sharedTile(g, accepted),
                  const SizedBox(height: 16),
                  Text(
                    'Yang dilihat teman hanya nama panggilan, persen sisa uang, '
                    'jumlah hari hemat, dan hari mencatat. Saldo, transaksi, '
                    'dan email tidak pernah dibagikan. Di tabungan bersama, '
                    'setoran tiap anggota terlihat oleh anggota lain.',
                    style: T.body(12.5, color: C.muted),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _intro() => Bento(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(Icons.group_rounded, color: C.lavender),
        const SizedBox(height: 12),
        Text('Menabung bareng teman', style: T.display(19)),
        const SizedBox(height: 6),
        Text(
          'Dapatkan kode teman, saling semangati lewat statistik hemat (tanpa '
          'nominal), dan buat tabungan bersama untuk liburan atau patungan.',
          style: T.body(13.5, color: C.muted),
        ),
        const SizedBox(height: 14),
        _Primary('Buat kode temanku', _start),
      ],
    ),
  );

  Widget _myCodeCard() => Bento(
    gradient: LinearGradient(
      colors: [C.lavender.withValues(alpha: 0.22), C.surface],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Kode temanku', style: T.label(12.5)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                '${code!.substring(0, 4)} ${code!.substring(4)}',
                style: T.display(30, color: C.lavender),
              ),
            ),
            IconButton(
              tooltip: 'Salin',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code!));
                _toast('Kode disalin. Kirim ke temanmu.');
              },
              icon: const Icon(Icons.copy_rounded, color: C.text),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: shareStats,
          activeThumbColor: C.lime,
          onChanged: (v) => _run(() async {
            await FriendsService.setShareStats(v);
            setState(() => shareStats = v);
          }),
          title: Text('Bagikan statistik hemat', style: T.body(14.5, weight: FontWeight.w600)),
          subtitle: Text(
            'Persen sisa uang, hari hemat, dan hari mencatat. Tanpa nominal.',
            style: T.body(12, color: C.muted),
          ),
        ),
      ],
    ),
  );

  Widget _addCard() => Bento(
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: codeInput,
            maxLength: 9,
            textCapitalization: TextCapitalization.characters,
            style: T.body(16),
            decoration: const InputDecoration(
              hintText: 'Masukkan kode teman',
              counterText: '',
            ),
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.lime,
            foregroundColor: Colors.black,
          ),
          onPressed: _add,
          child: const Text('Tambah'),
        ),
      ],
    ),
  );

  Widget _requestTile(Friend f) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Bento(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          const IconTile(Icons.person_add_rounded, color: C.peach, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(f.name, style: T.body(15, weight: FontWeight.w600))),
          TextButton(
            onPressed: () => _run(() async {
              await FriendsService.respond(f.link, false);
              await _load();
            }),
            child: const Text('Tolak'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: C.lime,
              foregroundColor: Colors.black,
            ),
            onPressed: () => _run(() async {
              await FriendsService.respond(f.link, true);
              await _load();
            }),
            child: const Text('Terima'),
          ),
        ],
      ),
    ),
  );

  Widget _friendTile(Friend f, FriendStats mine) {
    final s = f.stats;
    final fresh = s != null && s.month == mine.month;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Bento(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(Icons.person_rounded, color: C.sky, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(f.name, style: T.display(17)),
                ),
                if (s != null && s.streak > 0)
                  Chip2('${s.streak} hari beruntun',
                      icon: Icons.local_fire_department_rounded, fg: C.peach),
                PopupMenuButton<String>(
                  color: C.surface,
                  icon: const Icon(Icons.more_vert_rounded, color: C.muted),
                  onSelected: (_) => _confirmRemove(f),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'remove', child: Text('Hapus teman')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!fresh)
              Text(
                s == null
                    ? '${f.name} tidak membagikan statistik.'
                    : 'Belum ada data bulan ini.',
                style: T.body(13, color: C.muted),
              )
            else ...[
              _compare('Sisa uang', '${mine.savingPct}%', '${s.savingPct}%',
                  mine.savingPct, s.savingPct),
              _compare('Hari hemat', '${mine.hematDays}', '${s.hematDays}',
                  mine.hematDays, s.hematDays),
              _compare('Hari mencatat', '${mine.recordedDays}', '${s.recordedDays}',
                  mine.recordedDays, s.recordedDays),
            ],
          ],
        ),
      ),
    );
  }

  Widget _compare(String label, String me, String them, int a, int b) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Expanded(child: Text(label, style: T.body(13.5, color: C.muted))),
        SizedBox(
          width: 74,
          child: Text('Aku $me',
              textAlign: TextAlign.right,
              style: T.body(13.5,
                  weight: FontWeight.w600, color: a >= b ? C.mint : C.text)),
        ),
        SizedBox(
          width: 84,
          child: Text('Dia $them',
              textAlign: TextAlign.right,
              style: T.body(13.5,
                  weight: FontWeight.w600, color: b > a ? C.mint : C.text)),
        ),
      ],
    ),
  );

  Future<void> _confirmRemove(Friend f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        title: Text('Hapus ${f.name}?', style: T.display(20)),
        content: Text(
          'Kalian tidak lagi bisa saling melihat statistik. Tabungan bersama tetap ada.',
          style: T.body(14, color: C.muted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.coral, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await FriendsService.remove(f.link);
      await _load();
    });
  }

  Widget _sharedTile(SharedGoal g, List<Friend> accepted) {
    final members = [...g.members]..sort((a, b) => b.total.compareTo(a.total));
    final notMembers = accepted
        .where((f) => !g.members.any((m) => m.user == f.user))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Bento(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(AppIcons.of(g.icon), color: C.lavender, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.name, style: T.display(17)),
                      Text('${rp(g.collected)} dari ${rp(g.target)}',
                          style: T.label(12.5)),
                    ],
                  ),
                ),
                Text('${(g.progress * 100).floor()}%',
                    style: T.display(18, color: C.lavender)),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: g.progress,
                minHeight: 8,
                backgroundColor: C.surface2,
                color: C.lavender,
              ),
            ),
            const SizedBox(height: 8),
            if (g.remaining > 0)
              Text(
                'Kurang ${rp(g.remaining)} · ${rp(g.sharePerMember)} per orang'
                '${g.deadline != null ? ' · tenggat ${DateFormat('d MMM yyyy', 'id_ID').format(g.deadline!)}' : ''}',
                style: T.body(12.5, color: C.muted),
              )
            else
              Text('Tercapai!', style: T.body(13, color: C.mint, weight: FontWeight.w600)),
            const SizedBox(height: 4),
            _bankLine(g),
            const SizedBox(height: 6),
            for (final m in members)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(m.me ? '${m.name} (aku)' : m.name,
                          style: T.body(13.5)),
                    ),
                    Text(rp(m.total), style: T.body(13.5, weight: FontWeight.w600)),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: C.lime,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => _deposit(g),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Setor'),
                  ),
                ),
                PopupMenuButton<String>(
                  color: C.surface,
                  icon: const Icon(Icons.more_vert_rounded, color: C.muted),
                  onSelected: (v) async {
                    if (v == 'leave') {
                      await _run(() => FriendsService.leave(g.id));
                    } else if (v == 'delete') {
                      await _run(() => FriendsService.deleteShared(g.id));
                    } else if (v == 'bank') {
                      await _editBank(g);
                    } else if (v.startsWith('add:')) {
                      await _run(() => FriendsService.addMember(g.id, v.substring(4)));
                    }
                    await _load();
                  },
                  itemBuilder: (_) => [
                    if (g.mine)
                      for (final f in notMembers)
                        PopupMenuItem(value: 'add:${f.user}', child: Text('Ajak ${f.name}')),
                    if (g.mine)
                      const PopupMenuItem(value: 'bank', child: Text('Atur rekening tujuan')),
                    if (g.mine)
                      const PopupMenuItem(value: 'delete', child: Text('Hapus tabungan'))
                    else
                      const PopupMenuItem(value: 'leave', child: Text('Keluar dari tabungan')),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deposit(SharedGoal g) async {
    final st = context.read<AppState>();
    final amount = TextEditingController();
    var record = true;
    var take = false;
    String? accountId = st.defaultAccountId;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${take ? 'Ambil dari' : 'Setor ke'} ${g.name}', style: T.display(20)),
              const SizedBox(height: 6),
              _bankLine(g),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                ChoiceChip(
                  label: const Text('Setor'),
                  selected: !take,
                  onSelected: (_) => set(() => take = false),
                ),
                ChoiceChip(
                  label: const Text('Ambil kembali'),
                  selected: take,
                  onSelected: (_) => set(() => take = true),
                ),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahFormatter()],
                style: T.display(22),
                decoration: const InputDecoration(prefixText: 'Rp '),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: record,
                activeThumbColor: C.lime,
                onChanged: (v) => set(() => record = v),
                title: Text(
                  take ? 'Catat juga sebagai pemasukan' : 'Catat juga sebagai pengeluaran',
                  style: T.body(14.5),
                ),
                subtitle: Text(
                  'Supaya saldo rekeningmu ikut menyesuaikan.',
                  style: T.body(12, color: C.muted),
                ),
              ),
              if (record && st.accounts.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in st.accounts)
                      ChoiceChip(
                        label: Text(a.name),
                        selected: accountId == a.id,
                        onSelected: (_) => set(() => accountId = a.id),
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              _Primary(take ? 'Ambil' : 'Setor', () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    final v = int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    amount.dispose();
    if (ok != true || v == null || v <= 0 || v > 1000000000000) return;
    await _run(() async {
      await FriendsService.deposit(g.id, take ? -v : v, '');
      if (record) {
        await st.add(
          type: take ? TxType.income : TxType.expense,
          amount: v,
          category: take ? 'masuk_lain' : 'keluarga',
          note: 'Tabungan bersama: ${g.name}',
          accountId: accountId,
        );
      }
      _toast(take ? 'Diambil ${rp(v)}' : 'Disetor ${rp(v)}');
      await _load();
    });
  }

  Widget _bankLine(SharedGoal g) {
    final where = g.bank.isEmpty && g.holderName == null
        ? (g.mine
            ? 'Rekening tujuan belum diatur (menu titik tiga)'
            : 'Rekening tujuan belum diatur pemilik')
        : 'Setor ke: ${g.bank.isEmpty ? 'rekening' : g.bank}'
            '${g.holderName == null ? '' : ' a.n. ${g.holder != null && g.members.any((m) => m.me && m.user == g.holder) ? '${g.holderName} (aku)' : g.holderName}'}';
    return IconLabel(Icons.account_balance_rounded, where,
        style: T.body(12.5, color: C.muted));
  }

  /// Pilih pemegang rekening (anggota) & nama bank.
  Future<(String?, String)?> _pickBank(
      List<(String, String)> people, String? holder, String bank) async {
    final bankCtl = TextEditingController(text: bank);
    var h = holder ?? (people.isEmpty ? null : people.first.$1);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rekening tujuan setoran', style: T.display(20)),
              const SizedBox(height: 6),
              Text('Uang tabungan disimpan di rekening siapa?',
                  style: T.body(13, color: C.muted)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (id, n) in people)
                  ChoiceChip(
                    label: Text(n),
                    selected: h == id,
                    onSelected: (_) => set(() => h = id),
                  ),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: bankCtl,
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Bank / e-wallet, mis. BCA, Jago, GoPay',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 6),
              Text('Nomor rekening cukup dibagikan langsung ke teman; tidak disimpan di sini.',
                  style: T.body(11.5, color: C.muted)),
              const SizedBox(height: 14),
              _Primary('Simpan', () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    final b = bankCtl.text.trim();
    bankCtl.dispose();
    return ok == true ? (h, b) : null;
  }

  Future<void> _editBank(SharedGoal g) async {
    final r = await _pickBank(
        [for (final m in g.members) (m.user, m.me ? '${m.name} (aku)' : m.name)],
        g.holder,
        g.bank);
    if (r == null) return;
    await _run(() => FriendsService.setBank(g.id, r.$1, r.$2));
  }

  Future<void> _createShared(List<Friend> accepted) async {
    final name = TextEditingController();
    final target = TextEditingController();
    final bank = TextEditingController();
    String? holder; // null = aku
    final picked = <String>{};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tabungan bersama baru', style: T.display(20)),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Nama, mis. Liburan Bali',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: target,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahFormatter()],
                decoration: const InputDecoration(hintText: 'Target', prefixText: 'Rp '),
              ),
              const SizedBox(height: 14),
              Text('Ajak teman', style: T.label(12.5)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in accepted)
                    FilterChip(
                      label: Text(f.name),
                      selected: picked.contains(f.user),
                      onSelected: (v) => set(() => v ? picked.add(f.user) : picked.remove(f.user)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Setor ke rekening siapa?', style: T.label(12.5)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(
                  label: const Text('Aku'),
                  selected: holder == null,
                  onSelected: (_) => set(() => holder = null),
                ),
                for (final f in accepted.where((f) => picked.contains(f.user)))
                  ChoiceChip(
                    label: Text(f.name),
                    selected: holder == f.user,
                    onSelected: (_) => set(() => holder = f.user),
                  ),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: bank,
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Bank / e-wallet, mis. BCA',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              _Primary('Buat', () => Navigator.pop(c, true)),
            ],
          ),
        ),
      ),
    );
    final n = name.text.trim();
    final t = int.tryParse(target.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final b = bank.text.trim();
    name.dispose();
    target.dispose();
    bank.dispose();
    if (holder != null && !picked.contains(holder)) holder = null;
    if (ok != true) return;
    if (n.isEmpty || t == null || t <= 0 || t > 1000000000000) {
      _toast('Isi nama dan target tabungan.');
      return;
    }
    await _run(() async {
      await FriendsService.createShared(
        name: n,
        icon: 'travel',
        target: t,
        members: picked.toList(),
        holder: holder,
        bank: b,
      );
      await _load();
    });
  }
}

class _BackButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => Navigator.pop(context),
    child: Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: C.surface2, shape: BoxShape.circle),
      child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.text),
    ),
  );
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Note(this.icon, this.text, {this.color = C.muted});
  @override
  Widget build(BuildContext context) => Bento(
    padding: const EdgeInsets.all(16),
    child: IconLabel(icon, text, style: T.body(13.5, color: color)),
  );
}

class _Primary extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const _Primary(this.label, this.onPressed);
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 52,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: C.lime,
        foregroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: onPressed,
      child: Text(label, style: T.display(16, color: Colors.black)),
    ),
  );
}

/// Tabungan bersama di Beranda (dari cache, diperbarui saat aplikasi dibuka).
class SharedGoalsCard extends StatelessWidget {
  const SharedGoalsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final goals = context.watch<AppState>().sharedGoals;
    void open() => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const FriendsScreen()));
    if (goals.isEmpty) {
      return Bento(
        onTap: open,
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const IconTile(Icons.group_rounded, color: C.sky, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Teman & tabungan bersama', style: T.display(15.5)),
              Text('Tambah teman, saling semangat hemat, nabung bareng.',
                  style: T.body(12.5, color: C.muted)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.muted),
        ]),
      );
    }
    return Bento(
      onTap: open,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconTile(Icons.savings_rounded, color: C.lavender, size: 42),
          const SizedBox(width: 12),
          Expanded(child: Text('Tabungan bersama', style: T.display(15.5))),
          const Icon(Icons.chevron_right_rounded, color: C.muted),
        ]),
        for (final g in goals.take(3)) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(g.name, style: T.body(14, weight: FontWeight.w600))),
            Text('${(g.progress * 100).floor()}%', style: T.body(13.5, color: C.lavender)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: g.progress,
              minHeight: 6,
              backgroundColor: C.surface2,
              color: C.lavender,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${rp(g.collected)} dari ${rp(g.target)}'
            '${g.bank.isEmpty ? '' : ' · ${g.bank}${g.holderName == null ? '' : ' a.n. ${g.holderName}'}'}',
            style: T.body(12, color: C.muted),
          ),
        ],
        if (goals.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('+${goals.length - 3} lainnya', style: T.body(12, color: C.muted)),
          ),
      ]),
    );
  }
}
