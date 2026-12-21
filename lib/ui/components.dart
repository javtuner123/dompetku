import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../data/models.dart';

export '../core/icons.dart';

/// Kartu "bento" membulat — elemen dasar seluruh UI.
class Bento extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  final double radius;
  final VoidCallback? onTap;
  final Gradient? gradient;
  const Bento({
    super.key,
    required this.child,
    this.color = C.surface,
    this.padding = const EdgeInsets.all(18),
    this.radius = 28,
    this.onTap,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: color == C.surface || color == C.surface2
            ? Border.all(color: C.stroke)
            : null,
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap!, child: card);
  }
}

/// Efek "squish" saat ditekan — terasa hidup seperti app fintech modern.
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
          scale: _down ? 0.96 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  const Glass(
      {super.key,
      required this.child,
      this.radius = 32,
      this.padding = const EdgeInsets.all(8)});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: C.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: child,
          ),
        ),
      );
}

/// Latar dengan "aurora blob" blur — tren mesh-gradient.
class AuroraBackground extends StatelessWidget {
  final Widget child;
  final List<Color> colors;
  const AuroraBackground(
      {super.key,
      required this.child,
      this.colors = const [C.lime, C.lavender]});
  @override
  Widget build(BuildContext context) => Stack(children: [
        const Positioned.fill(child: ColoredBox(color: C.bg)),
        Positioned(
          top: -140,
          right: -90,
          child: _blob(colors[0].withValues(alpha: 0.16), 320),
        ),
        Positioned(
          top: 120,
          left: -140,
          child: _blob(colors[1].withValues(alpha: 0.13), 300),
        ),
        Positioned.fill(child: child),
      ]);

  Widget _blob(Color c, double size) => ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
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
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
        child: Row(children: [
          Expanded(child: Text(title, style: T.display(20))),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: T.label(13, color: C.lime)),
            ),
        ]),
      );
}

class Chip2 extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final IconData? icon;
  const Chip2(this.text,
      {super.key, this.bg = C.surface2, this.fg = C.text, this.icon});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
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
          color: cat.color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(size * 0.34),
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
                  '${cat.name} · ${showDate ? '${t.occurredAt.day}/${t.occurredAt.month} ' : ''}${timeLabel(t.occurredAt)}',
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

/// Cincin progres dengan ujung membulat & glow.
class Ring extends StatelessWidget {
  final double value; // 0..1 (bisa >1)
  final double size;
  final double stroke;
  final Color color;
  final Widget? center;
  const Ring(
      {super.key,
      required this.value,
      this.size = 120,
      this.stroke = 12,
      this.color = C.lime,
      this.center});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(v, stroke, v > 1 ? C.coral : color),
            child: Center(child: center),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double v, stroke;
  final Color color;
  _RingPainter(this.v, this.stroke, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.shortestSide - stroke) / 2;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.white.withValues(alpha: 0.07));
    final sweep = 2 * pi * v.clamp(0, 1);
    if (sweep <= 0) return;
    canvas.drawArc(
        rect,
        -pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 6
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawArc(
        rect,
        -pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

/// Ikon dalam kotak membulat (pengganti emoji besar di kartu).
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconTile(this.icon, {super.key, this.color = C.lime, this.size = 46});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(size * 0.34),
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
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(22)),
            child: Icon(icon, size: 30, color: C.muted),
          ),
          const SizedBox(height: 10),
          Text(title, style: T.display(17)),
          const SizedBox(height: 4),
          Text(body, textAlign: TextAlign.center, style: T.body(13, color: C.muted)),
        ]),
      );
}
