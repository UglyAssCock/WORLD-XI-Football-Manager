import 'package:material_ui/material_ui.dart';

import '../../models/tactics.dart';

/// Striped football pitch with markings.
class PitchBackground extends StatelessWidget {
  final bool vertical;
  const PitchBackground({super.key, this.vertical = false});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PitchPainter(vertical));
}

class _PitchPainter extends CustomPainter {
  final bool vertical;
  _PitchPainter(this.vertical);

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(r);
    const stripes = 10;
    for (var i = 0; i < stripes; i++) {
      final p = Paint()..color = i.isEven ? const Color(0xFF2E8B47) : const Color(0xFF329A4E);
      if (vertical) {
        canvas.drawRect(Rect.fromLTWH(0, s.height * i / stripes, s.width, s.height / stripes + 1), p);
      } else {
        canvas.drawRect(Rect.fromLTWH(s.width * i / stripes, 0, s.width / stripes + 1, s.height), p);
      }
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final m = 8.0;
    final field = Rect.fromLTWH(m, m, s.width - 2 * m, s.height - 2 * m);
    canvas.drawRect(field, line);
    if (vertical) {
      canvas.drawLine(Offset(field.left, field.center.dy), Offset(field.right, field.center.dy), line);
      canvas.drawCircle(field.center, field.width * 0.13, line);
      final bw = field.width * 0.55, bh = field.height * 0.14;
      canvas.drawRect(Rect.fromLTWH(field.center.dx - bw / 2, field.top, bw, bh), line);
      canvas.drawRect(Rect.fromLTWH(field.center.dx - bw / 2, field.bottom - bh, bw, bh), line);
      final gw = field.width * 0.25, gh = field.height * 0.05;
      canvas.drawRect(Rect.fromLTWH(field.center.dx - gw / 2, field.top, gw, gh), line);
      canvas.drawRect(Rect.fromLTWH(field.center.dx - gw / 2, field.bottom - gh, gw, gh), line);
    } else {
      canvas.drawLine(Offset(field.center.dx, field.top), Offset(field.center.dx, field.bottom), line);
      canvas.drawCircle(field.center, field.height * 0.13, line);
      final bw = field.width * 0.14, bh = field.height * 0.55;
      canvas.drawRect(Rect.fromLTWH(field.left, field.center.dy - bh / 2, bw, bh), line);
      canvas.drawRect(Rect.fromLTWH(field.right - bw, field.center.dy - bh / 2, bw, bh), line);
      final gw = field.width * 0.05, gh = field.height * 0.25;
      canvas.drawRect(Rect.fromLTWH(field.left, field.center.dy - gh / 2, gw, gh), line);
      canvas.drawRect(Rect.fromLTWH(field.right - gw, field.center.dy - gh / 2, gw, gh), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PitchPainter old) => old.vertical != vertical;
}

/// 2D match view: both teams' shapes shift with the ball; the ball moves
/// along the engine's frames (x: 0 home goal .. 100 away goal, y: 0..100).
class MatchPitch extends StatelessWidget {
  final List<Slot> home, away;
  final Color homeColor, awayColor;
  final double ballX, ballY;
  final int possession;
  final String? flash;
  const MatchPitch({super.key, required this.home, required this.away, required this.homeColor,
      required this.awayColor, required this.ballX, required this.ballY, required this.possession, this.flash});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.55,
      child: Stack(children: [
        const Positioned.fill(child: PitchBackground()),
        Positioned.fill(child: CustomPaint(painter: _PlayersPainter(this))),
        if (flash != null)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
              child: Text(flash!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
      ]),
    );
  }
}

class _PlayersPainter extends CustomPainter {
  final MatchPitch m;
  _PlayersPainter(this.m);

  @override
  void paint(Canvas canvas, Size s) {
    const margin = 10.0;
    final w = s.width - 2 * margin, h = s.height - 2 * margin;
    final shift = (m.ballX - 50) / 100; // teams push towards the ball
    void team(List<Slot> slots, Color c, bool isHome) {
      final fill = Paint()..color = c;
      final ring = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (final sl in slots) {
        var depth = sl.y; // 0 own goal .. 1 opponent goal
        if (sl.pos.index != 0) depth = (depth * 0.82 + 0.06 + shift * (isHome ? 0.35 : -0.35)).clamp(0.05, 0.97);
        final x = isHome ? depth : 1 - depth;
        final y = isHome ? sl.x : 1 - sl.x;
        final o = Offset(margin + x * w, margin + y * h);
        canvas.drawCircle(o, 6.5, fill);
        canvas.drawCircle(o, 6.5, ring);
      }
    }

    team(m.home, m.homeColor, true);
    team(m.away, m.awayColor, false);
    final ball = Offset(margin + m.ballX / 100 * w, margin + m.ballY / 100 * h);
    canvas.drawCircle(ball.translate(1.5, 1.5), 4.5, Paint()..color = Colors.black38);
    canvas.drawCircle(ball, 4.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _PlayersPainter old) => true;
}
