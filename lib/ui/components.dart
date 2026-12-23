import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';

export '../core/icons.dart';

/// Kartu: dipakai hanya untuk mengelompokkan isi yang berkaitan.
class Bento extends StatelessWidget {
  final Widget child;
  final Color? _color;
  Color get color => _color ?? C.surface;
  final EdgeInsets padding;
  final double radius;
  final VoidCallback? onTap;
  const Bento({
    super.key,
    required this.child,
    this._color,
    this.padding = const EdgeInsets.all(18),
    this.radius = 20,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: padding,
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
}

/// Judul halaman dengan tombol kembali.
class BackHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const BackHeader(this.title, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(
          tooltip: 'Kembali',
          padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back_rounded, color: C.text),
        ),
        Expanded(child: Text(title, style: T.display(22))),
        ?trailing,
      ]);
}

/// Tombol aksi utama selebar layar (satu per layar/sheet).
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? _color;
  Color get color => _color ?? C.accent;
  const PrimaryButton(this.label, this.onPressed, {super.key, this._color});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            disabledBackgroundColor: C.surface2,
          ),
          onPressed: onPressed,
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
}

/// Batang kemajuan polos.
class ProgressLine extends StatelessWidget {
  final double value;
  final Color? _color;
  Color get color => _color ?? C.accent;
  final Color? track;
  const ProgressLine(this.value, {super.key, this._color, this.track});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: 6,
          backgroundColor: track ?? C.surface2,
          color: color,
        ),
      );
}

/// Sheet bawah standar: pegangan, jarak keyboard, dan bisa digulir.
Future<R?> showAppSheet<R>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<R>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
          child: SingleChildScrollView(child: Builder(builder: builder)),
        ),
      ),
    );

/// Konfirmasi tindakan yang menghapus sesuatu.
Future<bool> confirmDelete(BuildContext context,
        {required String title, required String body, String action = 'Hapus'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title, style: T.display(19)),
        content: Text(body, style: T.body(14, color: C.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.coral),
            onPressed: () => Navigator.pop(d, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Sedikit mengecil saat ditekan, sebagai tanda sentuhan diterima.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const Pressable(
      {super.key, required this.child, required this.onTap, this.onLongPress});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _down ? 0.98 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(children: [
            Expanded(child: Text(title, style: T.display(17))),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action!)),
          ]),
        ),
      );
}

class Chip2 extends StatelessWidget {
  final String text;
  final Color? _bg;
  Color get bg => _bg ?? C.surface2;
  final Color? _fg;
  Color get fg => _fg ?? C.text;
  final IconData? icon;
  const Chip2(this.text,
      {super.key, this._bg, this._fg, this.icon});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: icon == null
            ? Text(text, style: T.label(11.5, color: fg))
            : IconLabel(icon!, text, gap: 4, style: T.label(11.5, color: fg)),
      );
}

class EmojiBadge extends StatelessWidget {
  final Category cat;
  final double size;
  const EmojiBadge(this.cat, {super.key, this.size = 46});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(cat.icon, size: size * 0.5, color: cat.color),
      );
}

class TxTile extends StatelessWidget {
  final Txn t;
  final VoidCallback? onTap;
  final bool showDate;
  const TxTile(this.t, {super.key, this.onTap, this.showDate = false});
  @override
  Widget build(BuildContext context) {
    final cat = t.cat;
    // Sumber atau tujuan uangnya: Tunai, BCA, Krom, ...
    final account = t.accountId == null
        ? null
        : context.select<AppState, String>((st) => st.accountName(t.accountId));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          EmojiBadge(cat),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.note.isEmpty ? cat.name : t.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(15, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                  [
                    cat.name,
                    ?account,
                    '${showDate ? '${t.occurredAt.day}/${t.occurredAt.month} ' : ''}${timeLabel(t.occurredAt)}',
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: T.label(12)),
            ]),
          ),
          Text(
            '${t.isExpense ? '−' : '+'}${rp(t.amount).replaceFirst('Rp ', '')}',
            style: T.display(16,
                color: t.isExpense ? C.text : C.mint, weight: FontWeight.w600),
          ),
        ]),
      ),
    );
  }
}

/// Ikon dalam kotak membulat (pengganti emoji besar di kartu).
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color? _color;
  Color get color => _color ?? C.accent;
  final double size;
  const IconTile(this.icon, {super.key, this._color, this.size = 46});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, size: size * 0.52, color: color),
      );
}

/// Angka yang "berhitung" saat muncul.
class CountUp extends StatelessWidget {
  final int value;
  final TextStyle style;
  final String Function(num) format;
  const CountUp(this.value,
      {super.key, required this.style, this.format = rp});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutExpo,
        builder: (_, v, _) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(format(v), style: style),
        ),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, body;
  const EmptyState(this.icon, this.title, this.body, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, size: 30, color: C.muted),
          ),
          const SizedBox(height: 10),
          Text(title, style: T.display(17)),
          const SizedBox(height: 4),
          Text(body, textAlign: TextAlign.center, style: T.body(13, color: C.muted)),
        ]),
      );
}

/// Deretan pilihan mendatar yang menggulir sendiri ke pilihan aktif, supaya
/// hasil tebakan selalu kelihatan.
class ChipStrip extends StatefulWidget {
  final int selected; // -1 = tidak ada
  final double height;
  final List<Widget> children;
  const ChipStrip({
    super.key,
    required this.selected,
    required this.height,
    required this.children,
  });
  @override
  State<ChipStrip> createState() => _ChipStripState();
}

class _ChipStripState extends State<ChipStrip> {
  final _scroll = ScrollController();
  final _active = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(ChipStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  void _reveal({bool animate = true}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _active.currentContext?.findRenderObject();
        if (!mounted || box == null || !_scroll.hasClients) return;
        // Hanya deretan ini yang digulir, bukan seluruh form.
        _scroll.position.ensureVisible(
          box,
          alignment: 0.3,
          duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOut,
        );
      });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.height,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, c) in widget.children.indexed)
                Padding(
                  key: i == widget.selected ? _active : null,
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                  child: c,
                ),
            ],
          ),
        ),
      );
}
