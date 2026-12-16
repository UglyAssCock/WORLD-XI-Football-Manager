import 'dart:math' as math;

import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import 'match_engine.dart';
import 'team_sheet.dart';

/// Statistical match simulation for matches the user is not watching.
/// Level 2 attributes goals, assists, cards and ratings to players;
/// Level 3 is identical but skips secondary statistics for speed.
class QuickSim {
  /// Tactical matchup multiplier on a side's expected goals.
  static double tacticalEdge(Tactic a, Tactic b, Map<String, double> ra, Map<String, double> rb) {
    var m = 1.0;
    // Mentality: more attacking creates and concedes more.
    m *= 1 + 0.06 * (a.mentality - 2);
    m *= 1 + 0.04 * (b.mentality - 2);
    // High defensive line vs fast forwards.
    final paceGap = (ra['pace']! - rb['defPace']!) / 20;
    m *= 1 + paceGap * 0.25 * (0.5 + b.defLine * 0.25);
    // Pressing vs build-up quality.
    final pressing = (b.pressing + b.engagement) / 8;
    final buildQ = (ra['pass']! - 10) / 10;
    m *= 1 - pressing * 0.08 + pressing * buildQ * 0.06 * (a.passing <= 1 ? 1 : 0.5);
    // Width vs narrow defending.
    m *= 1 + 0.025 * (a.width - b.defWidth) * (ra['aerial']! / 12);
    // Low block reduces chances but invites pressure.
    if (b.defLine <= 1 && b.engagement <= 1) m *= 0.9;
    // Counter-attacking against an attacking opponent.
    if (a.counter && b.mentality >= 3) m *= 1.07;
    return m;
  }

  static MatchResult simulate({
    required TeamSheet home,
    required TeamSheet away,
    required Rng r,
    bool neutral = false,
    bool knockout = false,
    int aggHome = 0,
    int aggAway = 0,
    bool secondLeg = false,
    double homeMorale = 65,
    double awayMorale = 65,
    double randomness = 1.0,
    double homeTalent = 1.0,
    double awayTalent = 1.0,
    int level = 2,
  }) {
    final rh = Selector.ratings(home);
    final ra = Selector.ratings(away);
    final hAtt = rh['att']! * homeTalent, hMid = rh['mid']! * homeTalent, hDef = rh['def']! * homeTalent, hGk = rh['gk']! * homeTalent;
    final aAtt = ra['att']! * awayTalent, aMid = ra['mid']! * awayTalent, aDef = ra['def']! * awayTalent, aGk = ra['gk']! * awayTalent;
    final homeAdv = neutral ? 1.0 : 1.12;
    final awayAdv = neutral ? 1.0 : 0.9;
    final midH = math.pow((hMid + 20) / (aMid + 20), 0.6);
    double lamH = 1.36 * math.pow((hAtt + 15) / ((aDef * 0.75 + aGk * 0.25) + 15), 1.7) * midH * homeAdv;
    double lamA = 1.36 * math.pow((aAtt + 15) / ((hDef * 0.75 + hGk * 0.25) + 15), 1.7) / midH * awayAdv;
    lamH *= tacticalEdge(home.tactic, away.tactic, rh, ra) * (0.95 + homeMorale / 1300);
    lamA *= tacticalEdge(away.tactic, home.tactic, ra, rh) * (0.95 + awayMorale / 1300);
    // Day-to-day variance.
    lamH *= math.exp(r.gaussian(0, 0.18 * randomness));
    lamA *= math.exp(r.gaussian(0, 0.18 * randomness));
    lamH = lamH.clamp(0.08, 5.5);
    lamA = lamA.clamp(0.08, 5.5);
    var hg = r.poisson(lamH);
    var ag = r.poisson(lamA);
    final res = MatchResult();
    var et = false;
    if (knockout) {
      final levelNow = secondLeg ? (hg + aggHome == ag + aggAway) : hg == ag;
      if (levelNow) {
        et = true;
        hg += r.poisson(lamH / 3);
        ag += r.poisson(lamA / 3);
        final stillLevel = secondLeg ? (hg + aggHome == ag + aggAway) : hg == ag;
        if (stillLevel) {
          var ph = 0, pa = 0;
          for (var i = 0; i < 5; i++) {
            if (r.chance(0.76)) ph++;
            if (r.chance(0.76)) pa++;
          }
          while (ph == pa) {
            if (r.chance(0.76)) ph++;
            if (r.chance(0.76)) pa++;
          }
          res.pensH = ph;
          res.pensA = pa;
        }
      }
    }
    res.hg = hg;
    res.ag = ag;
    res.extraTime = et;
    res.xgH = double.parse((lamH * (0.85 + r.nextDouble() * 0.3)).toStringAsFixed(2));
    res.xgA = double.parse((lamA * (0.85 + r.nextDouble() * 0.3)).toStringAsFixed(2));
    final possH = (50 + (hMid - aMid) * 0.45 + (home.tactic.passing <= 1 ? 4 : 0) - (away.tactic.passing <= 1 ? 4 : 0) + r.gaussian(0, 3)).clamp(25, 75).round();
    final shotsH = math.max(hg, (lamH * 8.5 + r.gaussian(0, 2.5)).round());
    final shotsA = math.max(ag, (lamA * 8.5 + r.gaussian(0, 2.5)).round());
    res.statsH = _stats(possH, shotsH, hg, res.xgH, r);
    res.statsA = _stats(100 - possH, shotsA, ag, res.xgA, r);
    final minutes = et ? 120 : 90;
    _attribute(res, home, 0, hg, ag, r, minutes, level);
    _attribute(res, away, 1, ag, hg, r, minutes, level);
    return res;
  }

  static List<int> _stats(int poss, int shots, int goals, double xg, Rng r) {
    final onT = math.max(goals, (shots * (0.32 + r.nextDouble() * 0.12)).round());
    final passes = (poss * 9.5 + r.gaussian(0, 30)).round();
    return [poss, shots, onT, (shots * 0.22).round(), (xg * 100).round(),
      (xg / 0.35).round(), passes, (74 + poss * 0.2 + r.gaussian(0, 3)).round().clamp(55, 93),
      (shots * 0.7).round(), r.range(8, 24), r.range(18, 36), r.range(10, 22),
      r.range(6, 16), r.range(7, 16), r.range(2, 9), r.range(0, 4), 0, 0, 0];
  }

  static void _attribute(MatchResult res, TeamSheet sheet, int side, int goals,
      int conceded, Rng r, int minutes, int level) {
    final slots = sheet.tactic.slots;
    final starters = <Player>[];
    final posOf = <int, Pos>{};
    for (var i = 0; i < 11; i++) {
      final p = sheet.starters[i];
      if (p != null) {
        starters.add(p);
        posOf[p.id] = slots[i].pos;
      }
    }
    if (starters.isEmpty) return;
    // Substitutes: replace tired players around the hour mark.
    final subs = <Player>[];
    final subFor = <int, int>{};
    final benchAvail = sheet.bench.where((b) => b.pos != Pos.gk).toList();
    final nSubs = math.min(benchAvail.length, r.range(2, 4));
    final outfield = starters.where((p) => posOf[p.id] != Pos.gk).toList()
      ..sort((a, b) => a.condition.compareTo(b.condition));
    for (var i = 0; i < nSubs && i < outfield.length; i++) {
      final out = outfield[i];
      final inc = benchAvail[i];
      subs.add(inc);
      posOf[inc.id] = posOf[out.id]!;
      subFor[out.id] = inc.id;
    }
    final subMinute = <int, int>{};
    for (final s in subFor.keys) {
      subMinute[s] = r.range(55, 85);
    }
    final everyone = [...starters, ...subs];
    double shootW(Player p) {
      final pos = posOf[p.id]!;
      final base = const [0.0, 0.12, 0.55, 1.7][pos.line];
      return base * (0.4 + p.attrs[A.finishing] / 14) * (subs.contains(p) ? 0.35 : 1);
    }

    double assistW(Player p) {
      final pos = posOf[p.id]!;
      final base = const [0.02, 0.35, 1.0, 1.0][pos.line];
      return base * (0.4 + (p.attrs[A.passing] + p.attrs[A.vision] + p.attrs[A.crossing]) / 40) * (subs.contains(p) ? 0.35 : 1);
    }

    final goalsBy = <int, int>{};
    final assistsBy = <int, int>{};
    final sw = everyone.map(shootW).toList();
    final aw = everyone.map(assistW).toList();
    for (var g = 0; g < goals; g++) {
      final minute = r.range(1, minutes);
      if (r.chance(0.03)) {
        res.goals.addAll([-1, minute, side]);
        continue; // own goal by the opposition
      }
      final scorer = everyone[r.weighted(sw)];
      goalsBy[scorer.id] = (goalsBy[scorer.id] ?? 0) + 1;
      res.goals.addAll([scorer.id, minute, side]);
      if (r.chance(0.72)) {
        final idx = r.weighted(aw);
        final a = everyone[idx];
        if (a.id != scorer.id) assistsBy[a.id] = (assistsBy[a.id] ?? 0) + 1;
      }
    }
    final win = goals > conceded, draw = goals == conceded;
    var best = -1.0;
    for (final p in everyone) {
      final isSub = subs.contains(p);
      final replaced = subFor.entries.where((e) => e.value == p.id).map((e) => e.key).toList();
      int mins;
      if (isSub) {
        mins = minutes - (subMinute[replaced.isNotEmpty ? replaced.first : -1] ?? 70);
      } else {
        mins = subFor.containsKey(p.id) ? subMinute[p.id]! : minutes;
      }
      final g = goalsBy[p.id] ?? 0;
      final a = assistsBy[p.id] ?? 0;
      final pos = posOf[p.id]!;
      var rating = 6.3 + r.gaussian(0, 0.45) + g * 0.9 + a * 0.5 + (win ? 0.3 : draw ? 0.05 : -0.25);
      if (pos.line <= 1) rating += conceded == 0 ? 0.45 : -0.12 * conceded;
      rating += (p.ca - 100) / 400;
      rating = rating.clamp(4.0, 10.0);
      var yellow = 0;
      var red = false;
      final aggr = p.attrs[A.aggression];
      if (r.chance(0.07 + aggr / 250)) yellow = 1;
      if (r.chance(0.0035 + aggr / 9000)) red = true;
      if (red) rating -= 1.2;
      final injured = r.chance(0.0045 * (p.attrs[A.injuryProneness] / 9) * (p.condition < 70 ? 1.6 : 1));
      final shots = level >= 3 ? g : g + r.poisson(shootW(p) * 0.8);
      final passes = level >= 3 ? 0 : (mins / 90 * (pos.line == 2 ? 48 : pos.line == 1 ? 40 : 22) * (0.7 + r.nextDouble() * 0.6)).round();
      res.lines.add(PlayerLine(p.id, side, mins.clamp(1, 120), g, a, shots,
          math.min(shots, g + r.poisson(shots * 0.25)), passes,
          (passes * (0.7 + p.attrs[A.passing] / 80)).round(), level >= 3 ? 0 : r.poisson(assistW(p) * 0.8),
          level >= 3 ? 0 : r.poisson(pos.line == 1 ? 2.2 : 1.0),
          level >= 3 ? 0 : r.poisson(pos.line <= 2 ? 1.2 : 0.4),
          pos == Pos.gk ? math.max(0, (conceded * 1.8 + r.poisson(2.2)).round() - conceded) : 0,
          yellow, red, injured, !isSub, double.parse(rating.toStringAsFixed(1)),
          shots * 0.11, a * 0.25));
      if (injured) res.injuredIds.add(p.id);
      if (rating > best) {
        best = rating;
        res.motm = p.id;
      }
    }
  }
}
