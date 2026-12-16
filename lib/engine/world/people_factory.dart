import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/dates.dart';
import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import 'game_state.dart';

/// Generates believable people: players, youth intakes and staff.
class PeopleFactory {
  final Map<String, List<List<String>>> names;
  PeopleFactory(this.names);

  String pickPool(String pools, Rng r) {
    final parts = pools.split(',');
    if (parts.length == 1) return parts[0].split(':')[0];
    final keys = <String>[];
    final w = <double>[];
    for (final p in parts) {
      final kv = p.split(':');
      keys.add(kv[0]);
      w.add(kv.length > 1 ? double.parse(kv[1]) : 1);
    }
    return keys[r.weighted(w)];
  }

  List<String> name(String pool, Rng r) {
    final p = names[pool] ?? names['en'] ?? names.values.first;
    return [r.pick(p[0]), r.pick(p[1])];
  }

  static const Map<Pos, Map<Pos, int>> _related = {
    Pos.gk: {},
    Pos.dc: {Pos.dm: 9, Pos.dr: 7, Pos.dl: 7},
    Pos.dr: {Pos.wbr: 16, Pos.dc: 9, Pos.mr: 9, Pos.dl: 7},
    Pos.dl: {Pos.wbl: 16, Pos.dc: 9, Pos.ml: 9, Pos.dr: 7},
    Pos.wbr: {Pos.dr: 16, Pos.mr: 13, Pos.amr: 8},
    Pos.wbl: {Pos.dl: 16, Pos.ml: 13, Pos.aml: 8},
    Pos.dm: {Pos.mc: 14, Pos.dc: 9},
    Pos.mc: {Pos.dm: 13, Pos.amc: 12, Pos.mr: 7, Pos.ml: 7},
    Pos.mr: {Pos.amr: 15, Pos.wbr: 11, Pos.mc: 8, Pos.ml: 8},
    Pos.ml: {Pos.aml: 15, Pos.wbl: 11, Pos.mc: 8, Pos.mr: 8},
    Pos.amr: {Pos.mr: 15, Pos.aml: 11, Pos.st: 9, Pos.amc: 9},
    Pos.aml: {Pos.ml: 15, Pos.amr: 11, Pos.st: 9, Pos.amc: 9},
    Pos.amc: {Pos.mc: 13, Pos.st: 11, Pos.amr: 8, Pos.aml: 8},
    Pos.st: {Pos.amc: 10, Pos.amr: 8, Pos.aml: 8},
  };

  Uint8List positionRatings(Pos pos, Rng r) {
    final pr = Uint8List(Pos.values.length);
    for (var i = 0; i < pr.length; i++) {
      pr[i] = 1;
    }
    if (pos != Pos.gk) {
      for (var i = 1; i < pr.length; i++) {
        pr[i] = r.range(1, 4);
      }
    }
    pr[pos.index] = 20;
    _related[pos]!.forEach((Pos p, int v) {
      final val = (v + r.gaussian(0, 3)).round().clamp(1, 19);
      pr[p.index] = val;
    });
    // Some players are genuinely versatile.
    if (pos != Pos.gk && r.chance(0.15)) {
      final rel = _related[pos]!.keys.toList();
      if (rel.isNotEmpty) pr[r.pick(rel).index] = r.range(15, 19);
    }
    return pr;
  }

  /// Generates attributes so that the ability at [pos] is close to [targetCa].
  Uint8List attributes(Pos pos, int targetCa, int age, Rng r) {
    final a = Uint8List(A.count);
    final b = 1 + targetCa / 200 * 19;
    final w = positionWeights[pos]!;
    final values = List<double>.filled(A.count, 0);
    for (var i = 0; i < A.reflexes; i++) {
      final wi = w[i] ?? 0;
      double v;
      if (pos == Pos.gk) {
        if (A.mental.contains(i)) {
          v = b - 1 + wi * 0.4 + r.gaussian(0, 1.6);
        } else if (A.physical.contains(i)) {
          v = b - 2 + wi * 0.4 + r.gaussian(0, 1.8);
        } else {
          v = 3 + r.gaussian(0, 2) + (i == A.passing || i == A.firstTouch ? b * 0.3 : 0);
        }
      } else {
        final bonus = wi >= 2 ? 1.2 : (wi >= 1 ? 0.3 : -2.0);
        v = b + bonus + r.gaussian(0, 1.8);
        if (A.mental.contains(i) && wi == 0) v = b - 0.8 + r.gaussian(0, 1.8);
      }
      values[i] = v;
    }
    for (var i = A.reflexes; i <= A.communication; i++) {
      values[i] = pos == Pos.gk ? b + (w[i] ?? 0) * 0.3 + r.gaussian(0, 1.5) : r.range(1, 4).toDouble();
    }
    // Age shaping: young players are raw physically/mentally, veterans lose pace.
    if (age <= 19) {
      for (final i in [A.strength, A.composure, A.decisions, A.positioning, A.concentration]) {
        values[i] -= 1.2;
      }
    } else if (age >= 31) {
      final drop = (age - 30) * 0.6;
      for (final i in [A.pace, A.acceleration, A.agility, A.stamina]) {
        values[i] -= drop;
      }
      for (final i in [A.decisions, A.positioning, A.anticipation, A.composure, A.leadership]) {
        values[i] += 0.8;
      }
    }
    for (var i = 0; i <= A.communication; i++) {
      a[i] = values[i].round().clamp(1, 20);
    }
    // Iteratively match the target ability.
    final keys = w.keys.toList();
    for (var it = 0; it < 8; it++) {
      final ca = abilityFor(a, pos);
      final diff = targetCa - ca;
      if (diff.abs() <= 1) break;
      final step = diff / 200 * 19;
      for (var i = 0; i <= A.communication; i++) {
        final relevant = keys.contains(i) || A.mental.contains(i);
        final s = relevant ? step : step * 0.5;
        final nv = a[i] + s + (r.nextDouble() - 0.5) * 0.6;
        a[i] = nv.round().clamp(1, 20);
      }
    }
    // Hidden attributes.
    for (final i in A.hidden) {
      a[i] = (11 + r.gaussian(0, 4)).round().clamp(1, 20);
    }
    a[A.injuryProneness] = (8 + r.gaussian(0, 4)).round().clamp(1, 20);
    a[A.naturalFitness] = a[A.naturalFitness].clamp(4, 20);
    return a;
  }

  int potentialFor(int age, int ca, Rng r) {
    if (age >= 29) return ca;
    final headroom = age <= 17 ? 70 : age <= 19 ? 55 : age <= 21 ? 38 : age <= 23 ? 24 : age <= 25 ? 12 : 5;
    // Skewed: most players gain much less than the maximum.
    final u = r.nextDouble();
    final gain = (headroom * math.pow(u, 1.6) + r.gaussian(0, 4)).round();
    return (ca + math.max(0, gain)).clamp(ca, 200).toInt();
  }

  Player player({
    required GameState g,
    required Nation nation,
    required Pos pos,
    required int ca,
    required int age,
    required Rng r,
    int clubId = -1,
    int? pa,
    String? pool,
  }) {
    final poolKey = pool ?? pickPool(nation.namePools, r);
    final nm = name(poolKey, r);
    final birth = g.day - age * 365 - r.nextInt(365);
    final pr = positionRatings(pos, r);
    final attrs = attributes(pos, ca.clamp(1, 200), age, r);
    final h = pos == Pos.gk
        ? r.range(183, 198)
        : pos == Pos.dc
            ? r.range(178, 196)
            : pos == Pos.st
                ? r.range(170, 194)
                : r.range(164, 188);
    final wgt = (h - 105 + r.gaussian(0, 5)).round();
    int foot;
    if (pos == Pos.dl || pos == Pos.wbl || pos == Pos.ml) {
      foot = r.chance(0.7) ? 1 : (r.chance(0.5) ? 0 : 2);
    } else if (pos == Pos.aml) {
      foot = r.chance(0.45) ? 1 : (r.chance(0.85) ? 0 : 2);
    } else {
      foot = r.chance(0.78) ? 0 : (r.chance(0.8) ? 1 : 2);
    }
    final p = Player(
      id: g.newId(), first: nm[0], last: nm[1], nationId: nation.id,
      birthDay: birth, height: h, weight: wgt, foot: foot, pos: pos,
      posRatings: pr, attrs: attrs, pa: 1, clubId: clubId,
    );
    p.pa = pa ?? potentialFor(age, p.ca, r);
    if (p.pa < p.ca) p.pa = p.ca;
    p.reputation = (p.ca / 2).clamp(1, 100).toDouble();
    p.morale = 60 + r.range(0, 25).toDouble();
    p.condition = 90 + r.range(0, 10).toDouble();
    return p;
  }

  /// A youth intake prospect aged 15-17.
  Player youthProspect({
    required GameState g,
    required Club club,
    required Nation nation,
    required Rng r,
    Pos? pos,
  }) {
    const posPool = [Pos.gk, Pos.dc, Pos.dc, Pos.dr, Pos.dl, Pos.dm, Pos.mc,
      Pos.mc, Pos.mr, Pos.ml, Pos.amc, Pos.amr, Pos.aml, Pos.st, Pos.st];
    final Pos ps = pos ?? r.pick<Pos>(posPool);
    final age = r.range(15, 17);
    final quality = (club.youthFac + club.youthRecruit) / 2; // 1-20
    final levelBase = 14 + quality * 1.8 + nation.youthRating * 0.8 + club.reputation * 0.22;
    final ca = (levelBase + r.gaussian(0, 9)).round().clamp(10, 110);
    // Potential: most moderate, few special. Golden generations raise the odds.
    var pa = (ca + 12 + quality * 1.8 + nation.youthRating * 1.0 + r.gaussian(0, 16)).round();
    final wonderChance = 0.006 + quality * 0.0012 + nation.youthRating * 0.0008;
    if (r.chance(wonderChance)) pa = r.range(160, 198);
    pa = pa.clamp(ca + 5, 200);
    final p = player(g: g, nation: nation, pos: ps, ca: ca, age: age, r: r,
        clubId: club.id, pa: pa);
    p.squad = 2;
    // Personality shaped slightly by the academy's coaching.
    if (r.chance(0.3)) {
      p.attrs[A.professionalism] = (p.attrs[A.professionalism] + 3).clamp(1, 20);
    }
    return p;
  }

  Staff staffMember({
    required GameState g,
    required Nation nation,
    required StaffRole role,
    required double quality, // 1-20
    required Rng r,
    int clubId = -1,
  }) {
    final nm = name(pickPool(nation.namePools, r), r);
    final attrs = Uint8List(SA.count);
    final keys = SA.keyFor(role);
    for (var i = 0; i < SA.count; i++) {
      final base = keys.contains(i) ? quality : quality - 4;
      attrs[i] = (base + r.gaussian(0, 2.5)).round().clamp(1, 20);
    }
    final age = role == StaffRole.manager ? r.range(36, 66) : r.range(28, 64);
    final s = Staff(
      id: g.newId(), first: nm[0], last: nm[1], nationId: nation.id,
      birthDay: g.day - age * 365 - r.nextInt(365), role: role, attrs: attrs,
      reputation: (quality * 5 + r.gaussian(0, 6)).clamp(1, 100),
      clubId: clubId, formation: r.nextInt(11), style: r.nextInt(11),
    );
    s.wage = staffWage(s);
    return s;
  }

  static int staffWage(Staff s) {
    final q = s.quality;
    final base = 150 * math.pow(1.36, q);
    final mult = s.role == StaffRole.manager
        ? 3.0
        : (s.role == StaffRole.directorOfFootball || s.role == StaffRole.sportingDirector)
            ? 2.0
            : s.role == StaffRole.assistant
                ? 1.5
                : 1.0;
    return (base * mult * (0.5 + s.reputation / 100)).round();
  }

  static int ageOf(Player p, int day) => GameDate.ageOn(p.birthDay, day);
}
