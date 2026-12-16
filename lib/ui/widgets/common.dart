import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/world/game_state.dart';
import '../../models/world.dart';

/// Rounded section card with an optional title and trailing action.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets padding;
  const SectionCard({super.key, this.title, required this.child, this.trailing,
      this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 16)});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(
                    child: Text(title!.toUpperCase(),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            letterSpacing: 1.1, fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary)),
                  ),
                  ?trailing,
                ]),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Label / value row.
class KV extends StatelessWidget {
  final String k;
  final String v;
  final Color? color;
  const KV(this.k, this.v, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
        Flexible(child: Text(v, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w600, color: color))),
      ]),
    );
  }
}

/// Colour for a 1-20 attribute value.
Color attrColor(BuildContext context, int v) {
  if (v >= 16) return const Color(0xFF1B9E5A);
  if (v >= 13) return const Color(0xFF7CB342);
  if (v >= 10) return const Color(0xFFF9A825);
  if (v >= 6) return const Color(0xFFEF6C00);
  return const Color(0xFFD32F2F);
}

/// Star rating (0-5 in halves) from an ability value relative to a reference.
class Stars extends StatelessWidget {
  final double value; // 0-5
  final double size;
  const Stars(this.value, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 1; i <= 5; i++)
        Icon(value >= i ? Icons.star : (value >= i - 0.5 ? Icons.star_half : Icons.star_border), size: size, color: c),
    ]);
  }
}

double starsFor(int ca) => (ca / 200 * 5 * 2).round() / 2;

/// Procedural club crest: shape and colours only (no real logos are used).
class Crest extends StatelessWidget {
  final int color1, color2, shape;
  final String initials;
  final double size;
  const Crest({super.key, required this.color1, required this.color2, required this.shape,
      required this.initials, this.size = 36});

  factory Crest.club(Club c, {double size = 36}) => Crest(
      color1: c.color1, color2: c.color2, shape: c.badgeShape, initials: _initials(c.shortName.isEmpty ? c.name : c.shortName), size: size);

  factory Crest.nation(Nation n, {double size = 36}) {
    final h = n.code.codeUnits.fold(0, (a, b) => a * 31 + b);
    return Crest(color1: 0xFF000000 | (h & 0xFFFFFF), color2: 0xFFFFFFFF, shape: 4, initials: n.code, size: size);
  }

  static String _initials(String s) {
    final parts = s.split(' ').where((w) => w.isNotEmpty && w[0].toUpperCase() == w[0]).toList();
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return s.substring(0, math.min(3, s.length)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CrestPainter(Color(color1), Color(color2), shape),
        child: Center(
          child: Padding(
            padding: EdgeInsets.only(top: shape == 0 ? 0 : size * 0.02),
            child: Text(initials,
                style: TextStyle(color: Color(color2), fontSize: size * (initials.length > 2 ? 0.26 : 0.32),
                    fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}

class _CrestPainter extends CustomPainter {
  final Color c1, c2;
  final int shape;
  _CrestPainter(this.c1, this.c2, this.shape);
  @override
  void paint(Canvas canvas, Size s) {
    final fill = Paint()..color = c1;
    final border = Paint()
      ..color = c2
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.07;
    Path path;
    switch (shape % 5) {
      case 0:
        path = Path()..addOval(Rect.fromLTWH(2, 2, s.width - 4, s.height - 4));
        break;
      case 1:
        path = Path()
          ..moveTo(s.width * 0.1, s.height * 0.08)
          ..lineTo(s.width * 0.9, s.height * 0.08)
          ..lineTo(s.width * 0.9, s.height * 0.55)
          ..quadraticBezierTo(s.width * 0.9, s.height * 0.85, s.width * 0.5, s.height * 0.96)
          ..quadraticBezierTo(s.width * 0.1, s.height * 0.85, s.width * 0.1, s.height * 0.55)
          ..close();
        break;
      case 2:
        path = Path()
          ..moveTo(s.width * 0.5, s.height * 0.04)
          ..lineTo(s.width * 0.96, s.height * 0.5)
          ..lineTo(s.width * 0.5, s.height * 0.96)
          ..lineTo(s.width * 0.04, s.height * 0.5)
          ..close();
        break;
      case 3:
        path = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(3, 3, s.width - 6, s.height - 6), Radius.circular(s.width * 0.22)));
        break;
      default:
        path = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(2, s.height * 0.15, s.width - 4, s.height * 0.7), Radius.circular(s.width * 0.08)));
    }
    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(covariant _CrestPainter old) => old.c1 != c1 || old.c2 != c2 || old.shape != shape;
}

/// Team crest for either clubs or nations.
Widget teamCrest(GameState g, int id, bool national, {double size = 28}) {
  if (national) {
    if (id < 0 || id >= g.nations.length) return SizedBox(width: size, height: size);
    return Crest.nation(g.nations[id], size: size);
  }
  final c = g.clubs[id];
  if (c == null) return SizedBox(width: size, height: size);
  return Crest.club(c, size: size);
}

/// Player avatar with initials in kit colours.
class PlayerAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const PlayerAvatar({super.key, required this.name, required this.color, this.size = 36});
  @override
  Widget build(BuildContext context) {
    final parts = name.split(' ');
    final ini = parts.length >= 2 ? '${parts.first[0]}${parts.last[0]}' : name.substring(0, 1);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: color,
      child: Text(ini, style: TextStyle(color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white,
          fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

/// Simple horizontal bar (0..1).
class Bar extends StatelessWidget {
  final double value;
  final Color? color;
  final double height;
  const Bar(this.value, {super.key, this.color, this.height = 6});
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        color: color ?? Theme.of(context).colorScheme.primary,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ]),
      ),
    );
  }
}

/// Small coloured result pill (W/D/L).
class FormPill extends StatelessWidget {
  final int r; // 3 win, 1 draw, 0 loss
  const FormPill(this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = r == 3 ? const Color(0xFF2E9E5B) : (r == 1 ? const Color(0xFF9E9E9E) : const Color(0xFFD84343));
    return Container(
      width: 20,
      height: 20,
      margin: const EdgeInsets.only(right: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5)),
      child: Text(r == 3 ? 'W' : (r == 1 ? 'D' : 'L'),
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Confirm'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}
