import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/categories.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Tambah atau ubah kategori. Mengembalikan kategorinya bila disimpan.
Future<Category?> showCategoryEditor(
  BuildContext context, {
  TxType type = TxType.expense,
  Category? old,
}) =>
    showAppSheet<Category>(context, (_) => _Editor(type, old));

class _Editor extends StatefulWidget {
  final TxType type;
  final Category? old;
  const _Editor(this.type, this.old);
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final name = TextEditingController(text: widget.old?.name ?? '');
  late String icon = widget.old?.iconKey ?? Categories.iconKeys.first;
  late TxType type = widget.old?.type ?? widget.type;
  bool saving = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => saving = true);
    final c = await context
        .read<AppState>()
        .saveCategory(name.text, icon, type, old: widget.old);
    if (mounted) Navigator.pop(context, c);
  }

  Future<void> _delete() async {
    final ok = await confirmDelete(
      context,
      title: 'Hapus kategori ${widget.old!.name}?',
      body: 'Transaksi yang sudah tercatat tidak berubah. Kategorinya hanya '
          'tidak ditawarkan lagi.',
    );
    if (!ok || !mounted) return;
    await context.read<AppState>().deleteCategory(widget.old!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final old = widget.old;
    final v = name.text.trim();
    final twin = v.isEmpty ? null : Categories.named(v, type, except: old?.key);
    final full = old == null &&
        Categories.custom.where((c) => !c.hidden).length >= Categories.maxCustom;
    final hint = full
        ? 'Sudah ${Categories.maxCustom} kategori. Hapus yang tidak dipakai dulu.'
        : twin != null
            ? 'Kategori ${twin.name} sudah ada.'
            : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(old == null ? 'Kategori baru' : 'Ubah kategori', style: T.display(20)),
      const SizedBox(height: 14),
      if (old == null) ...[
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<TxType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TxType.expense, label: Text('Pengeluaran')),
              ButtonSegment(value: TxType.income, label: Text('Pemasukan')),
            ],
            selected: {type},
            onSelectionChanged: (s) => setState(() => type = s.first),
          ),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: name,
        maxLength: Categories.maxName,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Nama kategori',
          hintText: type == TxType.expense ? 'Makanan kucing' : 'Jualan',
          counterText: '',
          errorText: hint,
        ),
      ),
      const SizedBox(height: 14),
      Text('Ikon', style: T.label(13.5)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in Categories.iconKeys)
          Semantics(
            button: true,
            selected: k == icon,
            label: 'Ikon $k',
            child: Material(
              color: k == icon ? C.accent : C.surface2,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => icon = k),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(AppIcons.of(k), size: 22, color: k == icon ? C.on : C.text),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 18),
      PrimaryButton(
        old == null ? 'Tambah kategori' : 'Simpan',
        v.isEmpty || hint != null || saving ? null : _save,
      ),
      if (old != null)
        Center(
          child: TextButton(
            onPressed: _delete,
            child: Text('Hapus kategori', style: T.body(14.5, color: C.coral)),
          ),
        ),
    ]);
  }
}

/// Pengaturan > Kategori buatanku.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final items = [
      for (final c in Categories.custom)
        if (!c.hidden) c,
    ];
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const BackHeader('Kategori buatanku'),
            const SizedBox(height: 8),
            Text(
              items.isEmpty
                  ? 'Belum ada. Kategori yang kamu buat muncul saat mencatat, '
                      'dan namanya dikenali lewat ketikan maupun suara.'
                  : 'Ketuk untuk mengubah nama, ikon, atau menghapusnya.',
              style: T.body(14.5, color: C.muted),
            ),
            const SizedBox(height: 16),
            if (items.isNotEmpty) ...[
              Bento(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (final (i, c) in items.indexed) ...[
                    if (i > 0)
                      Divider(height: 1, indent: 66, endIndent: 16, color: C.stroke),
                    ListTile(
                      leading: EmojiBadge(c, size: 38),
                      title: Text(c.name, style: T.body(15.5, weight: FontWeight.w600)),
                      subtitle: Text(
                          c.type == TxType.income ? 'Pemasukan' : 'Pengeluaran',
                          style: T.label(13)),
                      trailing: Icon(Icons.chevron_right_rounded, color: C.muted),
                      onTap: () => showCategoryEditor(context, old: c),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
            ],
            PrimaryButton('Tambah kategori', () => showCategoryEditor(context)),
          ],
        ),
      ),
    );
  }
}
