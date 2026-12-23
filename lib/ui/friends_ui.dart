import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/settings_store.dart';
import '../data/sync_service.dart';
import '../services/friends_service.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField, RupiahFormatter, showAccountEditor;
import 'components.dart';

/// Setor ke / ambil dari tabungan bersama. true bila tersimpan.
Future<bool> showSharedDeposit(
  BuildContext context,
  SharedGoal g, {
  bool take = false,
  int? startAmount,
  String? fromId,
  String heard = '',
}) async {
  final m = ScaffoldMessenger.maybeOf(context);
  void toast(String t) => m?.showSnackBar(SnackBar(content: Text(t)));
  final st = context.read<AppState>();
  final amount = TextEditingController(
      text: (startAmount ?? 0) > 0 ? rp(startAmount!).replaceFirst('Rp ', '') : '');
  // Bank masing-masing: uang hanya pindah antar rekeningku sendiri.
  final mine = g.ownBanks ? st.sharedGoalAccount(g) : null;
  if (g.ownBanks && mine == null) {
    toast('Pilih dulu bankmu di tabungan ${g.name}, lewat menu Teman.');
    return false;
  }
  String? accountId = fromId ?? st.activeDefaultAccountId;
  if (accountId == mine?.id) accountId = null;
  final myTotal = g.myself?.total ?? 0;
  int value() => int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final v = value();
      final tooMuch = take && v > myTotal;
      final other = st.accountById(accountId);
      final moves = mine != null && other != null && other.id != mine.id;
      final String hint;
      if (tooMuch) {
        hint = 'Setoranmu hanya ${rp(myTotal)}.';
      } else if (moves) {
        hint = take
            ? 'Dipindah dari ${mine.name} ke ${other.name}. Bukan pemasukan.'
            : 'Dipindah dari ${other.name} ke ${mine.name}. Bukan pengeluaran.';
      } else if (mine != null) {
        hint = 'Uangnya tetap di ${mine.name}, saldo tidak berubah.';
      } else if (other != null) {
        hint = take
            ? 'Dicatat sebagai pemasukan ke ${other.name}.'
            : 'Dicatat sebagai pengeluaran dari ${other.name}.';
      } else {
        hint = 'Hanya dicatat di tabungan bersama.';
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(take ? 'Ambil dari ${g.name}' : 'Setor ke ${g.name}', style: T.display(20)),
        if (heard.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Kamu bilang: "$heard"', style: T.body(13.5, color: C.muted)),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: amount,
          autofocus: (startAmount ?? 0) <= 0,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahFormatter()],
          onChanged: (_) => set(() {}),
          style: T.display(24),
          decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
        ),
        const SizedBox(height: 12),
        AccountField(
          label: take ? 'Masuk ke rekening' : 'Ambil dari rekening',
          selected: accountId,
          noneLabel: mine == null ? 'Jangan ubah saldo' : 'Biarkan di ${mine.name}',
          onChanged: (id) => set(() => accountId = id == mine?.id ? null : id),
        ),
        const SizedBox(height: 10),
        Text(hint, style: T.body(13.5, color: tooMuch ? C.coral : C.muted)),
        const SizedBox(height: 18),
        PrimaryButton(take ? 'Ambil' : 'Setor',
            v <= 0 || tooMuch ? null : () => Navigator.pop(c, true)),
      ]);
    }),
  );
  final v = value();
  if (ok != true || v <= 0 || v > 1000000000000) return false;
  try {
    await FriendsService.deposit(g.id, take ? -v : v, '');
    await st.sharedDeposited(g.id, take ? -v : v);
    final other = st.accountById(accountId);
    if (mine != null) {
      if (other != null) {
        await st.transfer(take ? mine : other, take ? other : mine, v,
            note: 'Tabungan bersama: ${g.name}');
      }
    } else if (other != null) {
      await st.add(
        type: take ? TxType.income : TxType.expense,
        amount: v,
        category: take ? 'masuk_lain' : 'keluarga',
        note: 'Tabungan bersama: ${g.name}',
        accountId: other.id,
      );
    }
    toast(take ? 'Diambil ${rp(v)}' : 'Disetor ${rp(v)}');
    return true;
  } on OnlineError catch (e) {
    toast(e.message);
    return false;
  }
}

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
  bool loading = true;
  int busy = 0; // permintaan yang sedang dikirim
  Timer? _timer;
  String? error;
  final codeInput = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    // Setoran teman muncul sendiri selagi layar ini terbuka.
    final st = context.read<AppState>();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        st.refreshShared();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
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
        // Tampilkan data tersimpan dulu; tetap terlihat saat offline.
        final saved = await FriendsService.cachedFriends();
        if (mounted && code == null) {
          setState(() {
            code = c;
            friends = saved;
          });
        }
        final (profile, f, _) = await (
          FriendsService.ensureProfile(_myName(st)),
          FriendsService.friends(),
          st.refreshShared(),
        ).wait;
        unawaited(FriendsService.pushStats(FriendStats.of(st.insights), force: true));
        if (!mounted) return;
        setState(() {
          code = profile.$1;
          shareStats = profile.$2;
          friends = f;
        });
      }
    } on ParallelWaitError catch (e) {
      final (a, b, _) = e.errors as (AsyncError?, AsyncError?, AsyncError?);
      final first = (a ?? b)?.error;
      if (mounted) {
        setState(() => error = first is OnlineError
            ? first.message
            : 'Tidak ada koneksi internet. Coba lagi nanti.');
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
    setState(() => busy++);
    try {
      await fn();
    } on OnlineError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => busy--);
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
        icon: IconTile(Icons.person_add_rounded, color: C.lavender, size: 52),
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
                backgroundColor: C.accent, foregroundColor: C.on),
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
    final goals = st.sharedGoals;
    final incoming = friends.where((f) => !f.accepted && f.incoming).toList();
    final outgoing = friends.where((f) => !f.accepted && !f.incoming).toList();
    final accepted = friends.where((f) => f.accepted).toList();
    final mine = FriendStats.of(st.insights);

    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: C.accent,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              BackHeader(
                'Teman & tabungan',
                trailing: loading || busy > 0
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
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
                  if (incoming.isNotEmpty) ...[
                    const SectionTitle('Permintaan pertemanan'),
                    for (final f in incoming) _requestTile(f),
                  ],
                  SectionTitle(
                    'Tabungan bersama',
                    action: accepted.isEmpty ? null : 'Buat baru',
                    onAction: () => _createShared(accepted),
                  ),
                  if (goals.isEmpty)
                    _Note(
                      Icons.savings_rounded,
                      accepted.isEmpty
                          ? 'Tambah teman dulu, lalu buat tabungan bersama (mis. liburan bareng).'
                          : 'Belum ada. Ketuk "Buat baru" untuk menabung bareng teman.',
                    ),
                  for (final g in goals) _sharedTile(g, accepted),
                  SectionTitle('Teman (${accepted.length})'),
                  if (accepted.isEmpty)
                    const _Note(
                      Icons.group_add_rounded,
                      'Belum ada teman. Kirim kodemu atau masukkan kode teman di bawah.',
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
                  const SectionTitle('Tambah teman'),
                  _addCard(),
                  const SizedBox(height: 10),
                  _myCodeCard(),
                  const SizedBox(height: 16),
                  Text(
                    'Yang dilihat teman hanya nama panggilan, persen sisa uang, '
                    'jumlah hari hemat, dan hari mencatat. Saldo, transaksi, '
                    'dan email tidak pernah dibagikan. Di tabungan bersama, '
                    'setoran dan nama bank tiap anggota terlihat oleh anggota lain.',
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
        IconTile(Icons.group_rounded, color: C.lavender),
        const SizedBox(height: 12),
        Text('Menabung bareng teman', style: T.display(19)),
        const SizedBox(height: 6),
        Text(
          'Dapatkan kode teman, saling semangati lewat statistik hemat (tanpa '
          'nominal), dan buat tabungan bersama untuk liburan atau patungan.',
          style: T.body(13.5, color: C.muted),
        ),
        const SizedBox(height: 14),
        PrimaryButton('Buat kode temanku', _start),
      ],
    ),
  );

  Widget _myCodeCard() => Bento(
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
                style: T.display(28),
              ),
            ),
            IconButton(
              tooltip: 'Salin',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code!));
                _toast('Kode disalin. Kirim ke temanmu.');
              },
              icon: Icon(Icons.copy_rounded, color: C.text),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: shareStats,
          activeThumbColor: C.on,
            activeTrackColor: C.accent,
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
              hintText: 'Kode teman',
              counterText: '',
            ),
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.accent,
            foregroundColor: C.on,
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
          IconTile(Icons.person_add_rounded, color: C.peach, size: 40),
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
              backgroundColor: C.accent,
              foregroundColor: C.on,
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
                IconTile(Icons.person_rounded, color: C.sky, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(f.name, style: T.display(17)),
                ),
                if (s != null && s.streak > 0)
                  Chip2('${s.streak} hari beruntun',
                      icon: Icons.local_fire_department_rounded, fg: C.peach),
                PopupMenuButton<String>(
                  color: C.surface,
                  icon: Icon(Icons.more_vert_rounded, color: C.muted),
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

  Future<void> _reloadGoals() => context.read<AppState>().refreshShared();

  /// Teman hanya bisa dihapus bila tidak ada lagi tabungan bersama berdua.
  Future<void> _confirmRemove(Friend f) async {
    final st = context.read<AppState>();
    final together = [
      for (final g in st.sharedGoals)
        if (g.members.any((m) => m.user == f.user)) g,
    ];
    if (together.isNotEmpty) return _stillShared(f, together);
    final ok = await confirmDelete(
      context,
      title: 'Hapus ${f.name}?',
      body: 'Kalian tidak lagi bisa saling melihat statistik atau membuat '
          'tabungan bersama.',
    );
    if (!ok) return;
    await _run(() async {
      final removed = await FriendsService.remove(f.link);
      await _load();
      if (!removed && mounted) {
        await _stillShared(f, [
          for (final g in st.sharedGoals)
            if (g.members.any((m) => m.user == f.user)) g,
        ]);
      }
    });
  }

  Future<void> _stillShared(Friend f, List<SharedGoal> goals) => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('${f.name} belum bisa dihapus', style: T.display(19)),
          content: Text(
            'Kalian masih punya tabungan bersama'
            '${goals.isEmpty ? '' : ': ${goals.map((g) => g.name).join(', ')}'}.\n\n'
            'Hapus tabungannya dulu lewat menu di pojok kartunya. Kalau bukan '
            'kamu pembuatnya, minta pembuatnya menghapus atau pilih "Keluar dari tabungan".',
            style: T.body(14, color: C.muted),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );

  Future<void> _rename(SharedGoal g) async {
    final name = TextEditingController(text: g.name);
    final ok = await showAppSheet<bool>(
      context,
      (_) => StatefulBuilder(
        builder: (c, set) {
          final v = name.text.trim();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ubah judul tabungan', style: T.display(20)),
            const SizedBox(height: 4),
            Text('Semua anggota melihat judul yang sama.',
                style: T.body(13.5, color: C.muted)),
            const SizedBox(height: 14),
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => set(() {}),
              decoration: const InputDecoration(
                labelText: 'Judul',
                hintText: 'Liburan ke Bali',
                counterText: '',
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton('Simpan judul',
                v.isEmpty || v == g.name ? null : () => Navigator.pop(c, true)),
          ]);
        },
      ),
    );
    final v = name.text.trim();
    if (ok != true || v.isEmpty) return;
    await _run(() async {
      await FriendsService.rename(g.id, v);
      await _reloadGoals();
    });
  }

  Widget _sharedTile(SharedGoal g, List<Friend> accepted) {
    final st = context.read<AppState>();
    final members = [...g.members]..sort((a, b) => b.total.compareTo(a.total));
    final notMembers = accepted
        .where((f) => !g.members.any((m) => m.user == f.user))
        .toList();
    final needBank = g.ownBanks && st.sharedGoalAccount(g) == null;
    final deadline = g.deadline == null
        ? ''
        : ' sebelum ${DateFormat('d MMM yyyy', 'id_ID').format(g.deadline!)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Bento(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(g.name, style: T.display(18))),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Pilihan lain',
                icon: Icon(Icons.more_horiz_rounded, color: C.muted),
                onSelected: (f) => f(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: () => _rename(g), child: const Text('Ubah judul')),
                  if ((g.myself?.total ?? 0) > 0)
                    PopupMenuItem(
                      value: () => _deposit(g, take: true),
                      child: const Text('Ambil uangku kembali'),
                    ),
                  if (g.ownBanks && !needBank)
                    PopupMenuItem(value: () => _pickMyBank(g), child: const Text('Ganti bankku')),
                  if (g.mine) ...[
                    PopupMenuItem(
                      value: () => _editBank(g),
                      child: const Text('Ubah tempat menyimpan'),
                    ),
                    for (final f in notMembers)
                      PopupMenuItem(
                        value: () => _run(() async {
                          await FriendsService.addMember(g.id, f.user);
                          await _reloadGoals();
                        }),
                        child: Text('Ajak ${f.name}'),
                      ),
                  ],
                  PopupMenuItem(
                    value: () => _leaveOrDelete(g),
                    child: Text(g.mine ? 'Hapus tabungan' : 'Keluar dari tabungan',
                        style: T.body(15, color: C.coral)),
                  ),
                ],
              ),
            ]),
            Text.rich(TextSpan(children: [
              TextSpan(text: rp(g.collected), style: T.display(24)),
              TextSpan(text: '  dari ${rp(g.target)}', style: T.body(14, color: C.muted)),
            ])),
            const SizedBox(height: 10),
            ProgressLine(g.progress, color: g.remaining == 0 ? C.mint : C.accent),
            const SizedBox(height: 8),
            Text(
              g.remaining == 0
                  ? 'Target tercapai'
                  : 'Kurang ${rp(g.remaining)}$deadline, atau ${rp(g.sharePerMember)} per orang',
              style: T.body(13.5, color: g.remaining == 0 ? C.mint : C.muted),
            ),
            const SizedBox(height: 16),
            _bankLine(g),
            const SizedBox(height: 4),
            for (final m in members)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: m.me ? 'Aku' : m.name, style: T.body(14.5)),
                        if (g.ownBanks)
                          TextSpan(
                            text: m.bank.isEmpty ? '  belum pilih bank' : '  ${m.bank}',
                            style: T.body(13.5, color: m.bank.isEmpty ? C.peach : C.muted),
                          ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(rp(m.total), style: T.body(14.5, weight: FontWeight.w600)),
                ]),
              ),
            const SizedBox(height: 16),
            if (needBank)
              PrimaryButton('Pilih bankku dulu', () => _pickMyBank(g))
            else
              PrimaryButton('Setor', () => _deposit(g)),
          ],
        ),
      ),
    );
  }

  /// Uangnya disimpan di mana.
  Widget _bankLine(SharedGoal g) {
    final style = T.body(13.5, color: C.muted);
    if (g.ownBanks) return Text('Disimpan di bank masing-masing', style: style);
    if (g.bank.isEmpty && g.holderName == null) {
      return Text(
        g.mine
            ? 'Rekening bersama belum diisi. Atur lewat menu di kanan atas.'
            : 'Rekening bersama belum diisi pembuat tabungan.',
        style: style,
      );
    }
    final bank = g.bank.isEmpty ? 'rekening' : g.bank;
    final name = g.holderName == null
        ? 'atas nama bersama'
        : 'atas nama ${g.myself?.user == g.holder ? 'aku' : g.holderName}';
    if (g.bankOpen) return Text('Rekening bersama di $bank, $name', style: style);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Rekening di $bank belum dibuka, rencananya $name',
          style: T.body(13.5, color: C.peach)),
      if (g.mine)
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => _run(() async {
            await FriendsService.setBank(
                g.id, GoalBank.joint(bank: g.bank, holder: g.holder));
            await _reloadGoals();
          }),
          child: const Text('Tandai sudah dibuka'),
        ),
    ]);
  }

  Future<void> _leaveOrDelete(SharedGoal g) async {
    final ok = await confirmDelete(
      context,
      title: g.mine ? 'Hapus ${g.name}?' : 'Keluar dari ${g.name}?',
      body: g.mine
          ? 'Tabungan dan catatan setoran semua anggota dihapus. '
              'Uang di rekening tidak berubah.'
          : 'Kamu tidak lagi melihat tabungan ini. Uang di rekening tidak berubah.',
      action: g.mine ? 'Hapus' : 'Keluar',
    );
    if (!ok) return;
    await _run(() async {
      g.mine ? await FriendsService.deleteShared(g.id) : await FriendsService.leave(g.id);
      await _reloadGoals();
    });
  }

  /// Pilih rekeningku sendiri untuk tabungan ini.
  Future<bool> _pickMyBank(SharedGoal g) async {
    final st = context.read<AppState>();
    if (st.accounts.isEmpty) {
      _toast('Tambah rekeningmu dulu, lalu pilih untuk tabungan ini.');
      await showAccountEditor(context);
      if (!mounted || st.accounts.isEmpty) return false;
    }
    String? id = st.sharedGoalAccount(g)?.id;
    final ok = await showAppSheet<bool>(
      context,
      (_) => StatefulBuilder(
        builder: (c, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bankku untuk ${g.name}', style: T.display(20)),
            const SizedBox(height: 6),
            Text(
              'Bagianmu disimpan di sini. Anggota lain hanya melihat nama banknya.',
              style: T.body(14, color: C.muted),
            ),
            const SizedBox(height: 16),
            AccountField(
              label: 'Simpan di',
              selected: id,
              onChanged: (v) => set(() => id = v),
            ),
            const SizedBox(height: 18),
            PrimaryButton('Simpan', id == null ? null : () => Navigator.pop(c, true)),
          ],
        ),
      ),
    );
    final acc = st.accountById(id);
    if (ok != true || acc == null) return false;
    var saved = false;
    await _run(() async {
      await st.setSharedGoalAccount(g.id, acc);
      saved = true;
      await _reloadGoals();
    });
    return saved;
  }

  Future<void> _deposit(SharedGoal g, {bool take = false}) async {
    await showSharedDeposit(context, g, take: take);
  }

  Future<void> _editBank(SharedGoal g) async {
    final draft = _BankDraft.of(g);
    final ok = await showAppSheet<bool>(
      context,
      (_) => StatefulBuilder(
        builder: (c, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Uangnya disimpan di mana?', style: T.display(20)),
            const SizedBox(height: 14),
            _BankForm(
              draft: draft,
              people: [for (final m in g.members) (m.user, m.me ? 'Aku' : m.name)],
              onChanged: () => set(() {}),
            ),
            const SizedBox(height: 18),
            PrimaryButton('Simpan', draft.ready ? () => Navigator.pop(c, true) : null),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await FriendsService.setBank(g.id, draft.value);
      await _reloadGoals();
    });
  }

  Future<void> _createShared(List<Friend> accepted) async {
    final st = context.read<AppState>();
    final name = TextEditingController();
    final target = TextEditingController();
    final picked = <String>{if (accepted.length == 1) accepted.first.user};
    final draft = _BankDraft();
    String? myAccount = st.activeDefaultAccountId;
    final myId = await SettingsStore.ownerId();
    if (!mounted) return;
    int value() => int.tryParse(target.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    final ok = await showAppSheet<bool>(
      context,
      (_) => StatefulBuilder(builder: (c, set) {
        if (draft.holder != null && draft.holder != myId && !picked.contains(draft.holder)) {
          draft.holder = null;
        }
        final ready = name.text.trim().isNotEmpty &&
            value() > 0 &&
            value() <= 1000000000000 &&
            picked.isNotEmpty &&
            draft.ready;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tabungan bersama baru', style: T.display(20)),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => set(() {}),
            decoration: const InputDecoration(
              labelText: 'Judul tabungan',
              hintText: 'Liburan ke Bali',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: target,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahFormatter()],
            onChanged: (_) => set(() {}),
            decoration: const InputDecoration(labelText: 'Target', prefixText: 'Rp '),
          ),
          const SizedBox(height: 18),
          Text('Bersama siapa', style: T.body(15, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final f in accepted)
              FilterChip(
                label: Text(f.name,
                    style: T.body(13.5,
                        color: picked.contains(f.user) ? C.on : C.text)),
                selected: picked.contains(f.user),
                onSelected: (v) => set(() => v ? picked.add(f.user) : picked.remove(f.user)),
              ),
          ]),
          const SizedBox(height: 18),
          Text('Uangnya disimpan di mana', style: T.body(15, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          _BankForm(
            draft: draft,
            people: [
              if (myId != null) (myId, 'Aku'),
              for (final f in accepted)
                if (picked.contains(f.user)) (f.user, f.name),
            ],
            onChanged: () => set(() {}),
            ownField: AccountField(
              label: 'Bankku',
              selected: myAccount,
              onChanged: (id) => set(() => myAccount = id),
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton('Buat tabungan', ready ? () => Navigator.pop(c, true) : null),
        ]);
      }),
    );
    if (ok != true) return;
    await _run(() async {
      final id = await FriendsService.createShared(
        name: name.text.trim(),
        icon: 'travel',
        target: value(),
        members: picked.toList(),
        bank: draft.value,
      );
      final acc = st.accountById(myAccount);
      if (draft.own && acc != null) await st.setSharedGoalAccount(id, acc);
      await _reloadGoals();
    });
  }
}

/// Pilihan tempat menyimpan yang sedang diisi.
class _BankDraft {
  bool own = true;
  bool open = true;
  String? holder;
  final bank = TextEditingController();

  _BankDraft();
  _BankDraft.of(SharedGoal g)
      : own = g.ownBanks,
        open = g.bankOpen,
        holder = g.holder {
    bank.text = g.bank;
  }

  bool get ready => own || bank.text.trim().isNotEmpty;
  GoalBank get value => own
      ? const GoalBank.own()
      : GoalBank.joint(bank: bank.text.trim(), holder: holder, open: open);
}

/// "Bank masing-masing" atau "Satu rekening bersama", beserta rinciannya.
class _BankForm extends StatelessWidget {
  final _BankDraft draft;
  final List<(String, String)> people;
  final VoidCallback onChanged;
  final Widget? ownField;
  const _BankForm({
    required this.draft,
    required this.people,
    required this.onChanged,
    this.ownField,
  });

  Widget _option(bool own, String title, String body) {
    final sel = draft.own == own;
    return Semantics(
      selected: sel,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            draft.own = own;
            onChanged();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: sel ? C.accent : C.faint,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.body(15.5, weight: FontWeight.w600)),
                  Text(body, style: T.body(13.5, color: C.muted)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _option(true, 'Bank masing-masing',
              'Tiap orang menyimpan bagiannya di banknya sendiri.'),
          if (draft.own && ownField != null)
            Padding(padding: const EdgeInsets.only(left: 36, bottom: 8), child: ownField),
          _option(false, 'Satu rekening bersama', 'Semua setor ke rekening yang sama.'),
          if (!draft.own)
            Padding(
              padding: const EdgeInsets.only(left: 36),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: draft.bank,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => onChanged(),
                  decoration: const InputDecoration(
                    labelText: 'Nama bank',
                    hintText: 'BCA, Jago, GoPay',
                    counterText: '',
                    helperText: 'Nomor rekening tidak perlu diisi.',
                  ),
                ),
                const SizedBox(height: 12),
                Text('Atas nama', style: T.label(13.5)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final (id, n) in [(null, 'Bersama'), ...people])
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(n,
                          style: T.body(13.5,
                              color: draft.holder == id ? C.on : C.text)),
                      selected: draft.holder == id,
                      onSelected: (_) {
                        draft.holder = id;
                        onChanged();
                      },
                    ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: !draft.open,
                  activeThumbColor: C.on,
                  activeTrackColor: C.accent,
                  onChanged: (v) {
                    draft.open = !v;
                    onChanged();
                  },
                  title: Text('Rekeningnya belum dibuka', style: T.body(14.5)),
                ),
              ]),
            ),
        ],
      );
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? _color;
  Color get color => _color ?? C.muted;
  const _Note(this.icon, this.text, {this._color});
  @override
  Widget build(BuildContext context) => Bento(
    padding: const EdgeInsets.all(16),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 19, color: color),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: T.body(13.5, color: color))),
    ]),
  );
}
