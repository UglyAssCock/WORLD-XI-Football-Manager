import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';

/// A selected team for a match.
class TeamSheet {
  final List<Player?> starters; // by slot
  final List<Player> bench;
  final Tactic tactic;
  TeamSheet(this.starters, this.bench, this.tactic);
}

/// Picks lineups and evaluates team strength.
class Selector {
  /// Selection score of [p] in [pos] considering fitness and sharpness.
  static double score(Player p, Pos pos, {bool rotate = true}) {
    var s = p.abilityAt(pos).toDouble();
    if (rotate) {
      if (p.condition < 80) s *= 0.65 + p.condition / 230;
      s *= 0.94 + p.sharpness / 1100;
    }
    s *= 0.97 + p.morale / 2000;
    return s;
  }

  static const _slotOrder = [0, 10, 9, 1, 2, 3, 4, 5, 6, 7, 8];

  /// Greedy best-XI selection for [tactic]'s formation from [pool].
  static TeamSheet select(List<Player> pool, Tactic tactic,
      {bool rotate = true, Rng? rng, int benchSize = 9, Set<int>? exclude}) {
    final slots = tactic.slots;
    final avail = pool.where((p) => p.available && !(exclude?.contains(p.id) ?? false)).toList();
    final used = <int>{};
    final starters = List<Player?>.filled(11, null);
    // Respect a fixed lineup if one is set and players are available.
    for (var i = 0; i < 11; i++) {
      final id = tactic.lineup.length > i ? tactic.lineup[i] : -1;
      if (id < 0) continue;
      final p = avail.where((x) => x.id == id).toList();
      if (p.isNotEmpty && !used.contains(id)) {
        starters[i] = p.first;
        used.add(id);
      }
    }
    final order = [for (final i in _slotOrder) if (i < slots.length) i];
    for (final i in order) {
      if (starters[i] != null) continue;
      Player? best;
      var bestScore = -1.0;
      for (final p in avail) {
        if (used.contains(p.id)) continue;
        var sc = score(p, slots[i].pos, rotate: rotate);
        if (slots[i].pos == Pos.gk && p.pos != Pos.gk) sc *= 0.2;
        if (slots[i].pos != Pos.gk && p.pos == Pos.gk) sc *= 0.1;
        if (rng != null) sc *= 0.98 + rng.nextDouble() * 0.04;
        if (sc > bestScore) {
          bestScore = sc;
          best = p;
        }
      }
      if (best != null) {
        starters[i] = best;
        used.add(best.id);
      }
    }
    final rest = avail.where((p) => !used.contains(p.id)).toList()
      ..sort((a, b) => b.ca.compareTo(a.ca));
    final bench = <Player>[];
    final gk = rest.where((p) => p.pos == Pos.gk).toList();
    if (gk.isNotEmpty) bench.add(gk.first);
    for (final p in rest) {
      if (bench.length >= benchSize) break;
      if (!bench.contains(p)) bench.add(p);
    }
    return TeamSheet(starters, bench, tactic);
  }

  /// Aggregated team ratings used by the quick simulator and AI.
  static Map<String, double> ratings(TeamSheet sheet) {
    final slots = sheet.tactic.slots;
    double att = 0, mid = 0, def = 0, gk = 0, pace = 0, defPace = 0, aerial = 0, press = 0, pass = 0;
    int na = 0, nm = 0, nd = 0;
    for (var i = 0; i < 11; i++) {
      final p = sheet.starters[i];
      final pos = slots[i].pos;
      final ab = p == null ? 10.0 : p.abilityAt(pos).toDouble() * (0.82 + (p.condition / 100) * 0.18);
      switch (pos.line) {
        case 0:
          gk = ab;
          break;
        case 1:
          def += ab;
          nd++;
          if (p != null) defPace += (p.attrs[A.pace] + p.attrs[A.acceleration]) / 2;
          break;
        case 2:
          mid += ab;
          nm++;
          if (p != null) pass += (p.attrs[A.passing] + p.attrs[A.vision] + p.attrs[A.firstTouch]) / 3;
          break;
        default:
          att += ab;
          na++;
          if (p != null) {
            pace += (p.attrs[A.pace] + p.attrs[A.acceleration]) / 2;
            aerial += (p.attrs[A.heading] + p.attrs[A.jumping]) / 2;
          }
      }
      if (p != null) press += (p.attrs[A.workRate] + p.attrs[A.stamina]) / 2;
    }
    // Lines with few players still matter: blend with overall average.
    final all = (att + mid + def) / ((na + nm + nd) == 0 ? 1 : (na + nm + nd));
    return {
      'att': na == 0 ? all * 0.85 : (att / na) * 0.8 + all * 0.2,
      'mid': nm == 0 ? all * 0.85 : (mid / nm) * 0.8 + all * 0.2,
      'def': nd == 0 ? all * 0.85 : (def / nd) * 0.8 + all * 0.2,
      'gk': gk,
      'pace': na == 0 ? 10 : pace / na,
      'defPace': nd == 0 ? 10 : defPace / nd,
      'aerial': na == 0 ? 10 : aerial / na,
      'press': press / 11,
      'pass': nm == 0 ? 10 : pass / nm,
      'overall': (all * 10 + gk) / 11,
      'nd': nd.toDouble(), 'na': na.toDouble(),
    };
  }
}
