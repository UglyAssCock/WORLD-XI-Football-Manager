import 'dart:math' as math;

import '../../core/dates.dart';
import '../../models/competition.dart';
import '../../models/world.dart';
import '../world/game_state.dart';
import 'competition_engine.dart';

/// International football: qualification cycles, final tournaments,
/// friendlies in the international windows and Elo ratings.
class InternationalManager {
  final GameState g;
  final CompetitionEngine ce;
  InternationalManager(this.g, this.ce);

  Competition? get friendlyComp {
    for (final c in g.comps.values) {
      if (c.key == 'friendly') return c;
    }
    return null;
  }

  Iterable<Competition> get tournaments =>
      g.comps.values.where((c) => c.kind == CompKind.international);

  int nextFinalsYear(Competition c, int fromYear) {
    final period = c.config['period'] as int;
    final first = c.config['first'] as int;
    if (fromYear <= first) return first;
    final k = ((fromYear - first) / period).ceil();
    return first + k * period;
  }

  int finalsStart(Competition c, int year) =>
      GameDate.nextWeekday(GameDate.fromYmd(year, c.config['month'] as int, 10), 4);

  /// Called daily. Opens qualification and final tournaments when due.
  void daily() {
    for (final c in tournaments.toList()) {
      final st = (c.config['state'] ?? 'idle') as String;
      final year = (c.config['year'] ?? nextFinalsYear(c, GameDate.year(g.day))) as int;
      c.config['year'] = year;
      if (st == 'idle') {
        final qy = c.config['qy'] as int;
        final qm = c.config['qm'] as int;
        final qual = c.config['qual'] as String;
        final qualStart = qual == 'groups' ? GameDate.fromYmd(year - qy, qm, 1) - 21 : -1;
        if (qual == 'groups' && g.day >= qualStart) {
          final ok = qualStart >= g.day - 30 && _startQualifiers(c, year);
          c.config['state'] = ok ? 'qual' : 'await';
        } else if (qual != 'groups') {
          c.config['state'] = 'await';
        }
      } else if (st == 'await' || st == 'qual') {
        if (g.day >= finalsStart(c, year) - 45) _startFinals(c, year);
      }
    }
  }

  // ------------------------------------------------------------ qualifiers
  List<Nation> confedTeams(String confed) {
    final l = g.nations.where((n) => confed == 'WORLD' || n.confed == confed).toList()
      ..sort((a, b) => b.elo.compareTo(a.elo));
    return l;
  }

  Set<int> _busyDays(String confed, Competition except) {
    final busy = <int>{};
    for (final f in g.fixtures.values) {
      if (f.played || f.compId == except.id) continue;
      final c = g.comps[f.compId];
      if (c == null || !c.national || c.key == 'friendly') continue;
      final n = g.nations[f.home];
      if (confed == 'WORLD' || n.confed == confed || c.confed == 'WORLD') busy.add(f.day);
    }
    return busy;
  }

  bool _startQualifiers(Competition c, int year) {
    final slots = (c.config['slots'] as Map).cast<String, int>();
    final qy = c.config['qy'] as int, qm = c.config['qm'] as int;
    final start = GameDate.fromYmd(year - qy, qm, 1);
    final end = finalsStart(c, year) - 40;
    final qualId = <String, int>{};
    final plans = <String, List<List<int>>>{};
    final daysByConf = <String, List<int>>{};
    for (final e in slots.entries) {
      final teams = confedTeams(e.key);
      if (teams.length <= e.value) continue; // everyone qualifies
      final s = e.value;
      final nGroups = math.max(1, (s / 2).ceil());
      final busy = _busyDays(e.key, c);
      final days = <int>[];
      for (var y = GameDate.year(start); y <= year; y++) {
        for (final d in CompetitionEngine.windowDays(y)) {
          if (d >= start && d <= end && d > g.day && !busy.contains(d)) days.add(d);
        }
      }
      days.sort();
      // Largest group whose double round-robin fits in the available days.
      var maxSize = 2;
      while (maxSize < 7) {
        final next = maxSize + 1;
        final rounds = (next.isOdd ? next : next - 1) * 2;
        if (rounds > days.length) break;
        maxSize = next;
      }
      final needRounds = (maxSize.isOdd ? maxSize : maxSize - 1) * 2;
      if (days.length < needRounds || maxSize < 3) return false;
      final take = math.min(teams.length, nGroups * maxSize);
      final entrants = teams.take(take).map((n) => n.id).toList();
      final groups = ce.drawGroups(entrants, (entrants.length / nGroups).ceil(), ce.rng(c, e.key.hashCode));
      plans[e.key] = groups;
      daysByConf[e.key] = days;
      qualId[e.key] = s;
    }
    // Create one qualifier competition per confederation.
    final ids = <int>[];
    for (final e in plans.entries) {
      final key = '${c.key}_q_${e.key}';
      var q = g.comps.values.where((x) => x.key == key).firstOrNull;
      if (q == null) {
        q = Competition(id: g.newId(), key: key,
            name: '${c.name} Qualifying${c.confed == 'WORLD' ? ' (${e.key})' : ''}',
            shortName: '${c.shortName} Q', kind: CompKind.qualifier, confed: e.key,
            reputation: c.reputation * 0.6, national: true, prizePool: 0, config: {});
        g.comps[q.id] = q;
      }
      ce.purgeOldFixtures(q);
      ce.reset(q, year);
      q.config['parent'] = c.id;
      q.config['slots'] = qualId[e.key];
      q.participants = e.value.expand((x) => x).toList();
      final st = ce.addTableStage(q, 'Group Stage', e.value, 2, daysByConf[e.key]!);
      st.advancePerGroup = 2;
      q.startDay = daysByConf[e.key]!.first;
      q.endDay = daysByConf[e.key]!.last;
      ids.add(q.id);
    }
    c.config['quals'] = ids;
    return true;
  }

  /// Qualifiers: group winners then best runners-up up to the slot count.
  List<int> qualifiedFrom(Competition q) {
    final st = q.stages.first;
    final slots = q.config['slots'] as int;
    final tables = st.groups.map((grp) => ce.sorted(q, grp)).toList();
    final out = <int>[];
    for (var pos = 0; pos < 3 && out.length < slots; pos++) {
      final rows = <TableRow>[for (final t in tables) if (t.length > pos) t[pos]];
      rows.sort((a, b) => b.pts != a.pts ? b.pts.compareTo(a.pts) : (b.gd != a.gd ? b.gd.compareTo(a.gd) : b.gf.compareTo(a.gf)));
      for (final r in rows) {
        if (out.length < slots) out.add(r.team);
      }
    }
    return out;
  }

  // ------------------------------------------------------------ finals
  void _startFinals(Competition c, int year) {
    final size = c.config['size'] as int;
    final slots = (c.config['slots'] as Map).cast<String, int>();
    final teams = <int>[];
    final quals = ((c.config['quals'] ?? []) as List).cast<int>();
    for (final e in slots.entries) {
      final q = quals.map((id) => g.comps[id]).whereType<Competition>().where((x) => x.confed == e.key && x.finished).firstOrNull;
      if (q != null) {
        teams.addAll(qualifiedFrom(q));
      } else {
        teams.addAll(confedTeams(e.key).take(e.value).map((n) => n.id));
      }
    }
    // Fill up (or trim) with best-ranked teams.
    final seen = <int>{};
    final unique = teams.where(seen.add).toList();
    if (unique.length < size) {
      final extra = confedTeams(c.confed).where((n) => !seen.contains(n.id));
      for (final n in extra) {
        if (unique.length >= size) break;
        if (slots.containsKey(n.confed) || c.confed != 'WORLD') unique.add(n.id);
      }
    }
    final finalists = unique.take(size).toList()
      ..sort((a, b) => g.nations[b].elo.compareTo(g.nations[a].elo));
    ce.purgeOldFixtures(c);
    ce.reset(c, year);
    c.participants = finalists;
    c.config['koLegs'] = 1;
    c.config['finalLegs'] = 1;
    c.config['pairing'] = 'bracket';
    c.config['weekday'] = 0;
    final start = finalsStart(c, year);
    c.startDay = start;
    final nGroups = math.max(1, finalists.length ~/ 4);
    final groups = ce.drawGroups(finalists, 4, ce.rng(c, 1), nationOf: (id) => g.nations[id].confed.hashCode);
    final adv = 2;
    final qualifiedCount = nGroups * adv;
    var target = 1;
    while (target < qualifiedCount) {
      target *= 2;
    }
    final best = target - qualifiedCount;
    final st = ce.addTableStage(c, 'Group Stage', groups, 1, [start, start + 4, start + 8],
        advance: adv, bestOthers: best, neutral: true);
    st.advancePerGroup = adv;
    final koRounds = (math.log(target) / math.ln2).round();
    c.config['rd'] = [for (var i = 0; i < koRounds; i++) start + 13 + i * 4];
    c.endDay = start + 13 + (koRounds - 1) * 4;
    c.config['state'] = 'finals';
  }

  /// Stage progression hook for international competitions.
  bool onStageDone(Competition c, Stage st) {
    if (c.kind == CompKind.qualifier) return false;
    if (c.kind != CompKind.international) return false;
    final rd = ((c.config['rd'] ?? []) as List).cast<int>();
    final koIdx = c.stages.where((s) => s.type == StageType.knockout).length;
    final day = koIdx < rd.length ? math.max(rd[koIdx], g.day + 2) : g.day + 4;
    if (st.type == StageType.table) {
      final pairs = ce.bracketFromGroups(c, st);
      ce.addKnockoutStage(c, CompetitionEngine.roundName(pairs.length), pairs, 1, [day], neutral: true);
      return true;
    }
    final winners = st.ties.map((t) => t.winner).where((w) => w >= 0).toList();
    if (winners.length < 2) return false;
    ce.addKnockoutStage(c, CompetitionEngine.roundName(winners.length), winners, 1, [day], neutral: true);
    return true;
  }

  void onFinished(Competition c) {
    if (c.kind == CompKind.qualifier) return;
    if (c.kind != CompKind.international) return;
    if (c.winnerId >= 0) {
      c.history.insert(0, CompHistory(c.season, c.winnerId, c.runnerUpId,
          g.nations[c.winnerId].name, c.runnerUpId >= 0 ? g.nations[c.runnerUpId].name : '-', ''));
      g.nations[c.winnerId].ntTrophies.add('${c.season} ${c.name}');
    }
    c.config['state'] = 'idle';
    c.config['year'] = nextFinalsYear(c, c.season + 1);
  }

  // ------------------------------------------------------------ friendlies
  /// Arranges friendlies for nations without a competitive match on a window day.
  void arrangeFriendlies(int windowDay) {
    final fc = friendlyComp;
    if (fc == null) return;
    final busy = <int>{};
    for (final f in g.fixturesOn(windowDay)) {
      final c = g.comps[f.compId];
      if (c != null && c.national) {
        busy..add(f.home)..add(f.away);
      }
    }
    // Teams in a final tournament are busy for the whole period.
    for (final t in tournaments) {
      if (t.active && windowDay >= t.startDay - 14 && windowDay <= t.endDay) busy.addAll(t.participants);
    }
    final r = g.rngFor(windowDay, 77);
    final free = g.nations.where((n) => !busy.contains(n.id) && r.chance(0.8)).toList()
      ..sort((a, b) => b.elo.compareTo(a.elo));
    // Pair neighbours in a lightly shuffled ranking, preferring same confederation.
    final pool = List<Nation>.from(free);
    while (pool.length >= 2) {
      final a = pool.removeAt(0);
      var bi = 0;
      for (var i = 0; i < math.min(6, pool.length); i++) {
        if (pool[i].confed == a.confed && r.chance(0.7)) {
          bi = i;
          break;
        }
      }
      if (r.chance(0.25) && pool.length > 3) bi = r.nextInt(math.min(8, pool.length));
      final b = pool.removeAt(bi);
      final homeFirst = r.chance(0.5);
      final f = Fixture(id: g.newId(), compId: fc.id, stage: 0, round: 1, day: windowDay,
          home: homeFirst ? a.id : b.id, away: homeFirst ? b.id : a.id);
      g.addFixture(f);
    }
  }

  // ------------------------------------------------------------ elo
  static double expected(double a, double b) => 1 / (1 + math.pow(10, (b - a) / 400));

  void updateElo(Fixture f, Competition c) {
    final h = g.nations[f.home], a = g.nations[f.away];
    final k = c.key == 'friendly' ? 20.0 : (c.kind == CompKind.qualifier ? 40.0 : 55.0);
    final adv = f.neutral ? 0.0 : 80.0;
    final e = expected(h.elo + adv, a.elo);
    final res = f.hg > f.ag ? 1.0 : (f.hg == f.ag ? 0.5 : 0.0);
    final diff = (f.hg - f.ag).abs();
    final mult = diff <= 1 ? 1.0 : (diff == 2 ? 1.5 : (11 + diff) / 8);
    final delta = k * mult * (res - e);
    h.elo += delta;
    a.elo -= delta;
    h.ntPlayed++;
    a.ntPlayed++;
    if (res == 1) {
      h.ntWon++;
      a.ntLost++;
    } else if (res == 0) {
      a.ntWon++;
      h.ntLost++;
    } else {
      h.ntDrawn++;
      a.ntDrawn++;
    }
  }
}
