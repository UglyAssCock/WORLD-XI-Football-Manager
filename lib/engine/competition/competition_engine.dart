import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/rng.dart';
import '../../models/competition.dart';
import '../world/game_state.dart';

/// Generic competition machinery: schedules, tables, knockouts and draws.
class CompetitionEngine {
  final GameState g;
  CompetitionEngine(this.g);

  /// Called when a competition finishes (set by the world simulator).
  void Function(Competition c)? onFinished;

  /// Called when a stage completes so that format-specific logic can
  /// create the next stage. Returns true if it handled progression.
  bool Function(Competition c, Stage s)? onStageDone;

  Rng rng(Competition c, [int salt = 0]) => Rng.derive(g.seed, c.id, c.season * 31 + c.stageIndex, salt);

  // ------------------------------------------------------------ calendar
  /// International windows (month, day of first match).
  static const windows = [[3, 19], [6, 4], [9, 3], [10, 8], [11, 12]];

  static List<int> windowDays(int year) {
    final out = <int>[];
    for (final w in windows) {
      final start = GameDate.nextWeekday(GameDate.fromYmd(year, w[0], w[1]), 4); // Thursday
      out.add(start);
      out.add(start + 3);
    }
    return out;
  }

  static bool inWindow(int day) {
    final y = GameDate.year(day);
    for (final w in windows) {
      final start = GameDate.nextWeekday(GameDate.fromYmd(y, w[0], w[1]), 4);
      if (day >= start - 1 && day <= start + 4) return true;
    }
    return false;
  }

  /// Weekend (Saturday) dates for league rounds; adds midweek dates if needed.
  static List<int> leagueDates(int start, int end, int rounds) {
    final sats = <int>[];
    var d = GameDate.nextWeekday(start, 6);
    while (d <= end) {
      if (!inWindow(d)) sats.add(d);
      d += 7;
    }
    if (sats.length >= rounds) {
      // Spread evenly across the available weekends.
      final out = <int>[];
      for (var i = 0; i < rounds; i++) {
        out.add(sats[(i * sats.length / rounds).floor()]);
      }
      return out;
    }
    final mids = <int>[];
    var m = GameDate.nextWeekday(start + 7, 3);
    while (m <= end && sats.length + mids.length < rounds) {
      if (!inWindow(m)) mids.add(m);
      m += 14;
    }
    if (sats.length + mids.length < rounds) {
      var m2 = GameDate.nextWeekday(start + 14, 3);
      while (sats.length + mids.length < rounds) {
        if (!mids.contains(m2) && !inWindow(m2)) mids.add(m2);
        m2 += 7;
      }
    }
    final all = [...sats, ...mids]..sort();
    return all.take(rounds).toList();
  }

  /// Evenly spaced dates on a given weekday between start and end.
  static List<int> spreadDates(int start, int end, int count, int weekday, {bool avoidWindows = true}) {
    if (count <= 0) return [];
    final out = <int>[];
    final span = math.max(7, end - start);
    for (var i = 0; i < count; i++) {
      var d = start + (span * i / math.max(1, count)).floor();
      d = GameDate.nextWeekday(d, weekday);
      while (avoidWindows && inWindow(d)) {
        d += 7;
      }
      while (out.isNotEmpty && d <= out.last) {
        d += 7;
      }
      out.add(d);
    }
    return out;
  }

  // -------------------------------------------------------- round robin
  /// Circle-method round robin. Returns rounds of [home, away] pairs.
  static List<List<List<int>>> roundRobin(List<int> teams, int legs, Rng r) {
    final t = List<int>.from(teams);
    r.shuffle(t);
    if (t.length.isOdd) t.add(-1);
    final n = t.length;
    final rounds = <List<List<int>>>[];
    final arr = List<int>.from(t);
    for (var round = 0; round < n - 1; round++) {
      final pairs = <List<int>>[];
      for (var i = 0; i < n ~/ 2; i++) {
        final a = arr[i], b = arr[n - 1 - i];
        if (a < 0 || b < 0) continue;
        pairs.add(round.isEven == (i.isEven) ? [a, b] : [b, a]);
      }
      rounds.add(pairs);
      // rotate all but first
      final last = arr.removeLast();
      arr.insert(1, last);
    }
    final out = <List<List<int>>>[];
    for (var leg = 0; leg < legs; leg++) {
      for (final rd in rounds) {
        out.add(rd.map((p) => leg.isEven ? p : [p[1], p[0]]).toList());
      }
    }
    return out;
  }

  // ------------------------------------------------------------ stages
  Stage addTableStage(Competition c, String name, List<List<int>> groups, int legs,
      List<int> dates, {int advance = 0, int bestOthers = 0, bool neutral = false}) {
    final st = Stage(name, StageType.table, legs: legs, advancePerGroup: advance, bestOthers: bestOthers);
    final r = rng(c, 7);
    for (var gi = 0; gi < groups.length; gi++) {
      final grp = Group(groups.length == 1 ? name : 'Group ${String.fromCharCode(65 + gi)}', groups[gi]);
      st.groups.add(grp);
      final rounds = roundRobin(groups[gi], legs, r);
      for (var ri = 0; ri < rounds.length; ri++) {
        final day = ri < dates.length ? dates[ri] : (dates.isEmpty ? g.day + 7 * (ri + 1) : dates.last + 7 * (ri - dates.length + 1));
        for (final pair in rounds[ri]) {
          final f = Fixture(id: g.newId(), compId: c.id, stage: c.stages.length,
              group: gi, round: ri + 1, day: day, home: pair[0], away: pair[1], neutral: neutral);
          g.addFixture(f);
          st.fixtureIds.add(f.id);
        }
      }
    }
    c.stages.add(st);
    return st;
  }

  /// Knockout stage; [teams] are paired consecutively (0 v 1, 2 v 3 ...).
  Stage addKnockoutStage(Competition c, String name, List<int> teams, int legs,
      List<int> dates, {bool neutral = false}) {
    final st = Stage(name, StageType.knockout, legs: legs);
    final stageIdx = c.stages.length;
    for (var i = 0; i + 1 < teams.length; i += 2) {
      final tie = Tie(teams[i], teams[i + 1], legs, neutral: neutral);
      final ti = st.ties.length;
      st.ties.add(tie);
      for (var leg = 0; leg < legs; leg++) {
        final home = leg == 0 ? teams[i] : teams[i + 1];
        final away = leg == 0 ? teams[i + 1] : teams[i];
        final day = leg < dates.length ? dates[leg] : (dates.isEmpty ? g.day + 7 : dates.last + 7 * leg);
        final f = Fixture(id: g.newId(), compId: c.id, stage: stageIdx, round: leg + 1,
            tie: ti, leg: leg, day: day, home: home, away: away, neutral: neutral);
        g.addFixture(f);
        st.fixtureIds.add(f.id);
        tie.fixtures.add(f.id);
      }
    }
    if (teams.length.isOdd) {
      // Bye: the last team advances automatically.
      final tie = Tie(teams.last, -1, 0);
      tie.winner = teams.last;
      st.ties.add(tie);
    }
    c.stages.add(st);
    return st;
  }

  static String roundName(int teams) {
    switch (teams) {
      case 2: return 'Final';
      case 4: return 'Semi-finals';
      case 8: return 'Quarter-finals';
      case 16: return 'Round of 16';
      case 32: return 'Round of 32';
      case 64: return 'Round of 64';
      default: return 'Round of $teams';
    }
  }

  // ------------------------------------------------------------- tables
  List<TableRow> sorted(Competition c, Group grp) {
    final rows = grp.rows.values.toList();
    final h2hFirst = c.config['tb'] == 'h2h';
    int cmp(TableRow a, TableRow b) {
      final pa = a.pts - a.deduction, pb = b.pts - b.deduction;
      if (pa != pb) return pb.compareTo(pa);
      if (h2hFirst) {
        final h = _h2h(c, grp, a.team, b.team);
        if (h != 0) return h;
      }
      if (a.gd != b.gd) return b.gd.compareTo(a.gd);
      if (a.gf != b.gf) return b.gf.compareTo(a.gf);
      if (!h2hFirst) {
        final h = _h2h(c, grp, a.team, b.team);
        if (h != 0) return h;
      }
      if (a.w != b.w) return b.w.compareTo(a.w);
      return a.team.compareTo(b.team);
    }

    rows.sort(cmp);
    return rows;
  }

  /// Head-to-head comparison between two teams within a group.
  int _h2h(Competition c, Group grp, int a, int b) {
    final st = c.stages.isEmpty ? null : c.stages.firstWhere((s) => s.groups.contains(grp), orElse: () => c.stages.first);
    if (st == null) return 0;
    var pa = 0, pb = 0, ga = 0, gb = 0;
    for (final id in st.fixtureIds) {
      final f = g.fixtures[id];
      if (f == null || !f.played) continue;
      if ((f.home == a && f.away == b) || (f.home == b && f.away == a)) {
        final aGoals = f.home == a ? f.hg : f.ag;
        final bGoals = f.home == a ? f.ag : f.hg;
        ga += aGoals;
        gb += bGoals;
        if (aGoals > bGoals) {
          pa += 3;
        } else if (aGoals == bGoals) {
          pa++;
          pb++;
        } else {
          pb += 3;
        }
      }
    }
    if (pa != pb) return pb.compareTo(pa);
    return (gb - ga).compareTo(0) == 0 ? 0 : (gb > ga ? 1 : -1);
  }

  void _applyToTable(Competition c, Fixture f) {
    final st = c.stages[f.stage];
    if (f.group < 0 || f.group >= st.groups.length) return;
    final grp = st.groups[f.group];
    final h = grp.rows[f.home], a = grp.rows[f.away];
    if (h == null || a == null) return;
    final win = c.rules?.winPts ?? 3, draw = c.rules?.drawPts ?? 1;
    h.p++;
    a.p++;
    h.gf += f.hg;
    h.ga += f.ag;
    a.gf += f.ag;
    a.ga += f.hg;
    if (f.hg > f.ag) {
      h.w++; a.l++; h.pts += win; h.hw++; a.al++;
      h.form.add(3); a.form.add(0);
    } else if (f.hg < f.ag) {
      a.w++; h.l++; a.pts += win; a.aw++; h.hl++;
      h.form.add(0); a.form.add(3);
    } else {
      h.d++; a.d++; h.pts += draw; a.pts += draw; h.hd++; a.ad++;
      h.form.add(1); a.form.add(1);
    }
    if (h.form.length > 5) h.form.removeAt(0);
    if (a.form.length > 5) a.form.removeAt(0);
  }

  // ------------------------------------------------------------ results
  void recordResult(Fixture f) {
    final c = g.comps[f.compId];
    if (c == null || f.stage >= c.stages.length) return;
    final st = c.stages[f.stage];
    if (st.type == StageType.table) {
      _applyToTable(c, f);
    } else if (f.tie >= 0 && f.tie < st.ties.length) {
      final tie = st.ties[f.tie];
      if (tie.fixtures.every((id) => g.fixtures[id]?.played ?? true)) {
        tie.winner = tieWinner(tie);
      }
    }
    for (var i = 0; i < f.goals.length; i += 3) {
      final pid = f.goals[i];
      if (pid >= 0) c.scorers[pid] = (c.scorers[pid] ?? 0) + 1;
    }
    checkStage(c);
  }

  /// Winner of a completed tie (aggregate, then penalties of the last leg).
  int tieWinner(Tie t) {
    if (t.b < 0) return t.a;
    var a = 0, b = 0;
    Fixture? last;
    for (final id in t.fixtures) {
      final f = g.fixtures[id];
      if (f == null) continue;
      last = f;
      if (f.home == t.a) {
        a += f.hg;
        b += f.ag;
      } else {
        a += f.ag;
        b += f.hg;
      }
    }
    if (a > b) return t.a;
    if (b > a) return t.b;
    if (last != null && last.pensH >= 0) {
      final homeWon = last.pensH > last.pensA;
      return homeWon ? last.home : last.away;
    }
    // Should not happen (knockout matches resolve draws), fall back deterministically.
    return t.a;
  }

  /// Aggregate before [f] for a second leg, from the perspective of f.home.
  List<int> aggregateBefore(Fixture f) {
    final c = g.comps[f.compId];
    if (c == null || f.tie < 0 || f.leg == 0) return [0, 0];
    final tie = c.stages[f.stage].ties[f.tie];
    var h = 0, a = 0;
    for (final id in tie.fixtures) {
      if (id == f.id) continue;
      final o = g.fixtures[id];
      if (o == null || !o.played) continue;
      if (o.home == f.home) {
        h += o.hg;
        a += o.ag;
      } else {
        h += o.ag;
        a += o.hg;
      }
    }
    return [h, a];
  }

  bool isKnockoutFixture(Fixture f) {
    final c = g.comps[f.compId];
    if (c == null || f.stage >= c.stages.length) return false;
    final st = c.stages[f.stage];
    if (st.type != StageType.knockout) return false;
    final tie = st.ties[f.tie];
    return f.leg == tie.legs - 1; // only the deciding leg goes to extra time
  }

  void checkStage(Competition c) {
    final st = c.currentStage;
    if (st == null || st.done) return;
    for (final id in st.fixtureIds) {
      final f = g.fixtures[id];
      if (f != null && !f.played) return;
    }
    st.done = true;
    if (st.type == StageType.knockout) {
      for (final t in st.ties) {
        if (t.winner < 0) t.winner = tieWinner(t);
      }
    }
    c.stageIndex++;
    final handled = onStageDone?.call(c, st) ?? false;
    if (!handled) finish(c);
  }

  /// Teams that advance from a table stage (group winners etc.), best first.
  List<int> advancers(Competition c, Stage st) {
    final firsts = <List<TableRow>>[];
    for (final grp in st.groups) {
      firsts.add(sorted(c, grp));
    }
    final out = <int>[];
    for (var pos = 0; pos < st.advancePerGroup; pos++) {
      final rows = <TableRow>[for (final s in firsts) if (s.length > pos) s[pos]];
      rows.sort((a, b) => b.pts != a.pts ? b.pts.compareTo(a.pts) : b.gd.compareTo(a.gd));
      out.addAll(rows.map((r) => r.team));
    }
    if (st.bestOthers > 0) {
      final pos = st.advancePerGroup;
      final rows = <TableRow>[for (final s in firsts) if (s.length > pos) s[pos]];
      rows.sort((a, b) => b.pts != a.pts ? b.pts.compareTo(a.pts) : (b.gd != a.gd ? b.gd.compareTo(a.gd) : b.gf.compareTo(a.gf)));
      out.addAll(rows.take(st.bestOthers).map((r) => r.team));
    }
    return out;
  }

  /// Group winners vs runners-up of other groups; seeds play lowest qualifiers.
  List<int> bracketFromGroups(Competition c, Stage st) {
    final tables = st.groups.map((grp) => sorted(c, grp)).toList();
    final winners = <int>[], runners = <int>[], others = <int>[];
    for (final t in tables) {
      if (t.isNotEmpty) winners.add(t[0].team);
      if (t.length > 1 && st.advancePerGroup >= 2) runners.add(t[1].team);
    }
    if (st.bestOthers > 0) {
      final pos = st.advancePerGroup;
      final rows = <TableRow>[for (final t in tables) if (t.length > pos) t[pos]];
      rows.sort((a, b) => b.pts != a.pts ? b.pts.compareTo(a.pts) : b.gd.compareTo(a.gd));
      others.addAll(rows.take(st.bestOthers).map((r) => r.team));
    }
    final pairs = <int>[];
    if (st.advancePerGroup == 1 && others.isEmpty) {
      for (var i = 0; i + 1 < winners.length; i += 2) {
        pairs..add(winners[i])..add(winners[i + 1]);
      }
      return pairs;
    }
    final lower = [...runners.reversed, ...others];
    // Rotate so that teams from the same group do not meet immediately.
    if (lower.length == winners.length && lower.length > 1) {
      final rotated = [...lower.sublist(1), lower.first];
      for (var i = 0; i < winners.length; i++) {
        pairs..add(winners[i])..add(rotated[i]);
      }
      return pairs;
    }
    final all = [...winners, ...lower];
    final n = all.length;
    for (var i = 0; i < n ~/ 2; i++) {
      pairs..add(all[i])..add(all[n - 1 - i]);
    }
    return pairs;
  }

  /// Draws groups of [size] from seeded teams (pots), avoiding same-nation
  /// clashes where possible when [nationOf] is supplied.
  List<List<int>> drawGroups(List<int> seeded, int size, Rng r, {int Function(int)? nationOf}) {
    final nGroups = (seeded.length / size).ceil();
    final groups = List.generate(nGroups, (_) => <int>[]);
    for (var pot = 0; pot < size; pot++) {
      final potTeams = seeded.skip(pot * nGroups).take(nGroups).toList();
      r.shuffle(potTeams);
      for (final t in potTeams) {
        // Pick the first group without this pot filled and no same nation.
        final order = List.generate(nGroups, (i) => i)..sort((a, b) => groups[a].length.compareTo(groups[b].length));
        var placed = false;
        for (final gi in order) {
          if (groups[gi].length > pot) continue;
          if (nationOf != null && groups[gi].any((x) => nationOf(x) == nationOf(t))) continue;
          groups[gi].add(t);
          placed = true;
          break;
        }
        if (!placed) {
          final gi = order.firstWhere((i) => groups[i].length <= pot, orElse: () => order.first);
          groups[gi].add(t);
        }
      }
    }
    return groups.where((g) => g.length >= 2).toList();
  }

  /// Swiss-model league phase: each team plays [matches] different opponents.
  Stage addSwissStage(Competition c, String name, List<int> seeded, int matches,
      List<int> dates, int Function(int) nationOf) {
    final st = Stage(name, StageType.table, legs: 1);
    final grp = Group(name, List<int>.from(seeded));
    st.groups.add(grp);
    final stageIdx = c.stages.length;
    final r = rng(c, 11);
    final played = <int, Set<int>>{for (final t in seeded) t: <int>{}};
    final homeCount = <int, int>{for (final t in seeded) t: 0};
    for (var round = 0; round < matches; round++) {
      final pool = List<int>.from(seeded);
      r.shuffle(pool);
      final pairs = <List<int>>[];
      final used = <int>{};
      for (final a in pool) {
        if (used.contains(a)) continue;
        int? best;
        for (final b in pool) {
          if (b == a || used.contains(b) || played[a]!.contains(b)) continue;
          if (nationOf(a) == nationOf(b) && r.chance(0.9)) continue;
          best = b;
          break;
        }
        best ??= pool.firstWhere((b) => b != a && !used.contains(b), orElse: () => -1);
        if (best < 0) continue;
        used..add(a)..add(best);
        played[a]!.add(best);
        played[best]!.add(a);
        if (homeCount[a]! <= homeCount[best]!) {
          pairs.add([a, best]);
          homeCount[a] = homeCount[a]! + 1;
        } else {
          pairs.add([best, a]);
          homeCount[best] = homeCount[best]! + 1;
        }
      }
      final day = round < dates.length ? dates[round] : dates.last + 7 * (round - dates.length + 1);
      for (final p in pairs) {
        final f = Fixture(id: g.newId(), compId: c.id, stage: stageIdx, group: 0,
            round: round + 1, day: day, home: p[0], away: p[1]);
        g.addFixture(f);
        st.fixtureIds.add(f.id);
      }
    }
    c.stages.add(st);
    return st;
  }

  void finish(Competition c) {
    if (c.finished) return;
    c.finished = true;
    c.active = false;
    final last = c.stages.isEmpty ? null : c.stages.last;
    if (last != null) {
      if (last.type == StageType.table && last.groups.isNotEmpty) {
        final rows = sorted(c, last.groups.first);
        if (rows.isNotEmpty) c.winnerId = rows.first.team;
        if (rows.length > 1) c.runnerUpId = rows[1].team;
      } else if (last.ties.isNotEmpty) {
        final t = last.ties.first;
        c.winnerId = t.winner;
        c.runnerUpId = t.winner == t.a ? t.b : t.a;
      }
    }
    onFinished?.call(c);
  }

  /// Resets a competition for a new edition.
  void reset(Competition c, int season) {
    c.season = season;
    c.stages = [];
    c.stageIndex = 0;
    c.finished = false;
    c.active = true;
    c.winnerId = -1;
    c.runnerUpId = -1;
    c.scorers = {};
    c.assists = {};
  }

  /// Removes fixtures of old editions to keep saves compact.
  void purgeOldFixtures(Competition c) {
    for (final st in c.stages) {
      for (final id in st.fixtureIds) {
        final f = g.fixtures[id];
        if (f == null) continue;
        if (g.isUserTeam(f.home, c.national) || g.isUserTeam(f.away, c.national)) {
          // keep the user's fixtures for history only if recent
          if (f.day > g.day - 400) continue;
        }
        g.removeFixture(id);
        g.reports.remove(id);
      }
    }
  }
}
