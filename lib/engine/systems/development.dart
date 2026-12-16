import 'dart:math' as math;

import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../world/game_state.dart';

/// Monthly player development: growth towards potential for young players,
/// plateau in the prime years and decline with age (physical first).
class Development {
  final GameState g;
  Development(this.g);

  /// Expected monthly change in current ability (CA points).
  double monthlyDelta(Player p, Club? club, Rng r, {double coachQuality = 10, double minutesShare = 0.5}) {
    final age = p.age(g.day);
    final facility = (club?.training ?? 8).toDouble();
    final prof = p.attrs[A.professionalism].toDouble();
    final det = p.attrs[A.determination].toDouble();
    final gap = (p.pa - p.ca).toDouble();
    double d;
    if (age <= 23 && gap > 0) {
      final rate = 0.008 + facility * 0.0007 + coachQuality * 0.0006 + prof * 0.0006 + det * 0.0002 +
          minutesShare * 0.012 - (age - 16).clamp(0, 7) * 0.0004;
      d = gap * rate;
    } else if (age <= 28) {
      d = gap > 0 ? gap * (0.008 + prof * 0.0005 + minutesShare * 0.006) : 0.0;
    } else if (age <= 31) {
      d = -0.15 - (age - 29) * 0.12 + prof * 0.01 + p.attrs[A.naturalFitness] * 0.006;
      if (p.isGk) d *= 0.5;
    } else {
      d = -0.55 - (age - 32) * 0.22 + prof * 0.012 + p.attrs[A.naturalFitness] * 0.01;
      if (p.isGk) d *= 0.55;
    }
    // Serious injuries slow development.
    if (p.injury != null && p.injury!.severity >= 2) d -= 0.4;
    d += r.gaussian(0, 0.35);
    return d;
  }

  void develop(Player p, Club? club, Rng r, {double coachQuality = 10, double minutesShare = 0.5}) {
    p.devAccum += monthlyDelta(p, club, r, coachQuality: coachQuality, minutesShare: minutesShare);
    if (p.devAccum >= 1) {
      final target = math.min(p.pa, p.ca + p.devAccum.floor());
      final before = p.ca;
      _shift(p, r, target, true);
      p.devAccum -= math.max(1, p.ca - before);
      if (p.ca >= p.pa) p.devAccum = math.min(p.devAccum, 0);
    } else if (p.devAccum <= -1) {
      final target = math.max(1, p.ca + p.devAccum.ceil());
      final before = p.ca;
      _shift(p, r, target, false);
      p.devAccum += math.max(1, before - p.ca);
    }
    if (p.pa < p.ca) p.pa = p.ca;
  }

  void _shift(Player p, Rng r, int target, bool up) {
    final age = p.age(g.day);
    final w = positionWeights[p.pos]!;
    final keys = <int>[];
    final weights = <double>[];
    for (var i = 0; i < A.hidden.first; i++) {
      final isGkAttr = i >= A.reflexes && i <= A.communication;
      if (isGkAttr != p.isGk && (w[i] ?? 0) == 0) continue;
      var wt = (w[i] ?? 0.15) + 0.1;
      if (up) {
        if (age >= 24 && A.physical.contains(i)) wt *= 0.3;
        if (age >= 24 && A.mental.contains(i)) wt *= 1.6;
        if (p.trainingFocus == i) wt *= 3;
        if (p.attrs[i] >= 20) continue;
      } else {
        if (A.physical.contains(i)) wt *= 3.2;
        if (A.mental.contains(i)) wt *= 0.25;
        if (p.attrs[i] <= 1) continue;
      }
      keys.add(i);
      weights.add(wt);
    }
    if (keys.isEmpty) return;
    for (var it = 0; it < 40; it++) {
      if (up ? p.ca >= target : p.ca <= target) break;
      final k = keys[r.weighted(weights)];
      if (up && p.attrs[k] >= 20) continue;
      if (!up && p.attrs[k] <= 1) continue;
      p.attrs[k] = p.attrs[k] + (up ? 1 : -1);
      p.recalc();
    }
    if (up && p.retrainPos >= 0) {
      final cur = p.posRatings[p.retrainPos];
      if (cur < 20 && r.chance(0.35)) p.posRatings[p.retrainPos] = cur + 1;
      if (p.posRatings[p.retrainPos] >= 18) p.retrainPos = -1;
    }
  }
}
