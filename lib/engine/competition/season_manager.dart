import 'dart:math' as math;

import '../../core/dates.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/world.dart';
import '../world/game_state.dart';
import 'competition_engine.dart';

/// Hooks other systems implement to react to season events.
abstract class SeasonHooks {
  void nationSeasonEnded(Nation n, int season);
  void nationSeasonStarted(Nation n, int season);
  void competitionFinished(Competition c);
}

/// Drives domestic seasons and club competitions.
class SeasonManager {
  final GameState g;
  final CompetitionEngine ce;
  SeasonHooks? hooks;

  SeasonManager(this.g, this.ce);

  Nation nationOfComp(Competition c) => g.nations[c.nationId];

  // ======================================================= DOMESTIC SEASONS
  int seasonStartDay(Nation n, int season) {
    final d = GameDate.fromYmd(season, n.seasonMonth, 7);
    return GameDate.nextWeekday(d, 6);
  }

  int seasonLength(Nation n) => n.calendarYear ? 278 : 285;

  void startNationSeason(Nation n, int season) {
    final start = seasonStartDay(n, season);
    final end = start + seasonLength(n);
    n.currentSeason = season;
    n.seasonActive = true;
    n.seasonStartDay = start;
    n.seasonEndDay = end;
    for (final lid in n.leagueIds) {
      final c = g.comps[lid]!;
      ce.purgeOldFixtures(c);
      ce.reset(c, season);
      c.startDay = start;
      c.config['poState'] = 0;
      c.config['rpoState'] = 0;
      final rounds = (c.participants.length.isOdd ? c.participants.length : c.participants.length - 1) * c.rules!.legs;
      final dates = CompetitionEngine.leagueDates(start, end - 14, rounds);
      ce.addTableStage(c, c.name, [List<int>.from(c.participants)], c.rules!.legs, dates);
      c.endDay = dates.isEmpty ? end : dates.last;
      for (final t in c.participants) {
        final club = g.clubs[t];
        if (club != null && club.pointsDeduction > 0) {
          c.stages.first.groups.first.rows[t]!.deduction = club.pointsDeduction;
          club.pointsDeduction = 0;
        }
      }
    }
    // Remove stale play-off competitions from the previous season.
    for (final key in ['po_${n.code}_', 'rpo_${n.code}_']) {
      for (final c in g.comps.values.where((c) => c.key.startsWith(key)).toList()) {
        ce.purgeOldFixtures(c);
        c.stages = [];
        c.finished = true;
        c.active = false;
      }
    }
    _startCup(n, season, start, end);
    _startSuperCup(n, season, start);
    hooks?.nationSeasonStarted(n, season);
    g.logLine('Season $season started in ${n.name}');
  }

  List<int> _leagueOrder(Competition league) {
    final last = league.config['last'];
    if (last is List && last.isNotEmpty) {
      return last.cast<int>().where((id) => g.clubs.containsKey(id)).toList();
    }
    final l = List<int>.from(league.participants)
      ..sort((a, b) => g.clubs[b]!.reputation.compareTo(g.clubs[a]!.reputation));
    return l;
  }

  void _startCup(Nation n, int season, int start, int end) {
    final cup = g.comps[n.cupId];
    if (cup == null) return;
    ce.purgeOldFixtures(cup);
    ce.reset(cup, season);
    final tiers = (cup.config['tiers'] ?? 0) as int;
    final teams = <int>[];
    for (var i = 0; i < n.leagueIds.length; i++) {
      if (tiers > 0 && i >= tiers) break;
      teams.addAll(g.comps[n.leagueIds[i]]!.participants);
    }
    if (teams.length < 2) {
      cup.finished = true;
      cup.active = false;
      return;
    }
    // Seeding by reputation (byes go to the strongest).
    teams.sort((a, b) => g.clubs[b]!.reputation.compareTo(g.clubs[a]!.reputation));
    final nRounds = (math.log(teams.length) / math.ln2).ceil();
    final rd = CompetitionEngine.spreadDates(start + 21, end - 10, nRounds, 3);
    rd[rd.length - 1] = GameDate.nextWeekday(end - 2, 6); // final on a Saturday
    cup.config['rd'] = rd;
    cup.config['pairing'] = 'draw';
    cup.config['koLegs'] = 1;
    cup.config['finalLegs'] = 1;
    cup.startDay = rd.first;
    cup.endDay = rd.last;
    knockoutWithByes(cup, teams, rd, randomDraw: true);
  }

  void _startSuperCup(Nation n, int season, int start) {
    final sc = g.comps[n.superCupId];
    if (sc == null || n.leagueIds.isEmpty) return;
    ce.purgeOldFixtures(sc);
    ce.reset(sc, season);
    final league = g.comps[n.leagueIds.first]!;
    final cup = g.comps[n.cupId];
    final order = _leagueOrder(league);
    if (order.length < 2) return;
    var a = order[0];
    var b = (cup != null && cup.config['lastWinner'] is int) ? cup.config['lastWinner'] as int : order[1];
    if (b == a || !g.clubs.containsKey(b)) b = order[1];
    final day = start - 7;
    sc.config['koLegs'] = 1;
    sc.config['finalLegs'] = 1;
    ce.addKnockoutStage(sc, 'Final', [a, b], 1, [math.max(day, g.day + 1)], neutral: true);
    sc.startDay = sc.endDay = day;
  }

  /// Knockout with byes for the top seeds; later rounds are drawn or seeded.
  void knockoutWithByes(Competition c, List<int> seeded, List<int> dates, {bool randomDraw = false}) {
    final n = seeded.length;
    var p = 1;
    while (p < n) {
      p *= 2;
    }
    final byes = p - n;
    final playing = seeded.sublist(byes);
    final r = ce.rng(c, 3);
    final pairs = <int>[];
    if (randomDraw) {
      final list = List<int>.from(playing);
      r.shuffle(list);
      pairs.addAll(list);
    } else {
      for (var i = 0; i < playing.length ~/ 2; i++) {
        pairs..add(playing[i])..add(playing[playing.length - 1 - i]);
      }
    }
    c.config['byes'] = seeded.sublist(0, byes);
    c.config['seedOrder'] = seeded;
    final legs = playing.length == 2 && byes == 0 ? ((c.config['finalLegs'] ?? 1) as int) : ((c.config['koLegs'] ?? 1) as int);
    final isFinal = playing.length == 2 && byes == 0;
    final name = byes > 0 ? 'Preliminary Round' : CompetitionEngine.roundName(playing.length);
    final d = dates.isEmpty ? [g.day + 7] : [dates.first, if (legs > 1) dates.first + 7];
    ce.addKnockoutStage(c, name, pairs, legs, d, neutral: isFinal && (c.config['neutralFinal'] ?? true) == true);
  }

  /// Generic knockout progression. Returns false when the competition is over.
  bool nextKnockout(Competition c, Stage st) {
    final winners = st.ties.map((t) => t.winner).where((w) => w >= 0).toList();
    final byes = ((c.config['byes'] ?? []) as List).cast<int>();
    c.config['byes'] = <int>[];
    var teams = [...byes, ...winners];
    if (teams.length < 2) return false;
    final pairing = c.config['pairing'] ?? 'bracket';
    final r = ce.rng(c, 5);
    if (pairing == 'draw') {
      r.shuffle(teams);
    } else if (pairing == 'seeded') {
      final order = ((c.config['seedOrder'] ?? []) as List).cast<int>();
      teams.sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
      final paired = <int>[];
      for (var i = 0; i < teams.length ~/ 2; i++) {
        paired..add(teams[i])..add(teams[teams.length - 1 - i]);
      }
      teams = paired;
    }
    final isFinal = teams.length == 2;
    final legs = isFinal ? ((c.config['finalLegs'] ?? 1) as int) : ((c.config['koLegs'] ?? 1) as int);
    final rd = ((c.config['rd'] ?? []) as List).cast<int>();
    int day;
    if (c.stageIndex < rd.length) {
      day = rd[c.stageIndex];
    } else if (isFinal && c.config['finalDay'] is int) {
      day = c.config['finalDay'] as int;
    } else {
      day = GameDate.nextWeekday(g.day + 7, (c.config['weekday'] ?? 3) as int);
    }
    if (day <= g.day) day = GameDate.nextWeekday(g.day + 3, (c.config['weekday'] ?? 3) as int);
    ce.addKnockoutStage(c, CompetitionEngine.roundName(teams.length), teams, legs,
        [day, if (legs > 1) day + 14], neutral: isFinal && (c.config['neutralFinal'] ?? true) == true);
    return true;
  }

  // ======================================================= STAGE DISPATCH
  bool onStageDone(Competition c, Stage st) {
    switch (c.kind) {
      case CompKind.league:
        return false;
      case CompKind.cup:
      case CompKind.superCup:
      case CompKind.playoff:
      case CompKind.relegationPlayoff:
      case CompKind.continentalSuper:
        return nextKnockout(c, st);
      case CompKind.continental:
        return _continentalProgress(c, st);
      case CompKind.worldClub:
        if (st.type == StageType.table) {
          final pairs = ce.bracketFromGroups(c, st);
          c.config['pairing'] = 'bracket';
          final day = GameDate.nextWeekday(g.day + 3, 6);
          ce.addKnockoutStage(c, CompetitionEngine.roundName(pairs.length), pairs, 1, [day], neutral: true);
          return true;
        }
        return nextKnockout(c, st);
      default:
        return false; // international handled elsewhere
    }
  }

  void onCompetitionFinished(Competition c) {
    if (c.winnerId >= 0) {
      c.history.insert(0, CompHistory(c.season, c.winnerId, c.runnerUpId,
          g.compTeamName(c, c.winnerId), c.runnerUpId >= 0 ? g.compTeamName(c, c.runnerUpId) : '-',
          _topScorerText(c)));
      if (c.history.length > 120) c.history.removeLast();
    }
    switch (c.kind) {
      case CompKind.league:
        final rows = ce.sorted(c, c.stages.first.groups.first);
        c.config['last'] = rows.map((r) => r.team).toList();
        _progressNation(nationOfComp(c));
        break;
      case CompKind.cup:
        c.config['lastWinner'] = c.winnerId;
        _progressNation(nationOfComp(c));
        break;
      case CompKind.playoff:
      case CompKind.relegationPlayoff:
        _progressNation(nationOfComp(c));
        break;
      case CompKind.continental:
        _continentalFinished(c);
        break;
      default:
        break;
    }
    hooks?.competitionFinished(c);
  }

  String _topScorerText(Competition c) {
    if (c.scorers.isEmpty) return '';
    final e = c.scorers.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final p = g.players[e.key];
    return p == null ? '' : 'Top scorer: ${p.name} (${e.value})';
  }

  // ============================================ PLAY-OFFS AND SEASON END
  Competition _shell(Nation n, String key, String name, CompKind kind, int tier) {
    final existing = g.comps.values.where((c) => c.key == key);
    if (existing.isNotEmpty) return existing.first;
    final c = Competition(id: g.newId(), key: key, name: name, shortName: name,
        kind: kind, nationId: n.id, tier: tier, reputation: n.clubStrength * 0.5);
    c.calendarYear = n.calendarYear;
    g.comps[c.id] = c;
    return c;
  }

  void _progressNation(Nation n) {
    if (!n.seasonActive) return;
    final leagues = n.leagueIds.map((id) => g.comps[id]!).toList();
    // Promotion play-offs.
    for (var t = 1; t < leagues.length; t++) {
      final lg = leagues[t];
      if (!lg.finished || lg.season != n.currentSeason) continue;
      final rules = lg.rules!;
      if (rules.playoffTeams >= 2 && lg.config['poState'] == 0) {
        final order = (lg.config['last'] as List).cast<int>();
        final teams = order.skip(rules.autoPromo).take(rules.playoffTeams).toList();
        final po = _shell(n, 'po_${n.code}_${t + 1}', '${lg.name} Play-offs', CompKind.playoff, t + 1);
        ce.reset(po, n.currentSeason);
        po.config['pairing'] = 'seeded';
        po.config['koLegs'] = 2;
        po.config['finalLegs'] = 1;
        po.config['weekday'] = 3;
        final d1 = GameDate.nextWeekday(g.day + 3, 3);
        po.config['rd'] = [d1, d1 + 17, d1 + 31];
        po.startDay = d1;
        knockoutWithByes(po, teams, [d1]);
        lg.config['poState'] = 1;
      } else if (rules.playoffTeams < 2 && lg.config['poState'] == 0) {
        lg.config['poState'] = 2;
        final order = (lg.config['last'] as List).cast<int>();
        lg.config['poWinner'] = rules.playoffTeams == 1 && order.length > rules.autoPromo ? order[rules.autoPromo] : -1;
      }
      if (lg.config['poState'] == 1) {
        final po = g.comps.values.firstWhere((c) => c.key == 'po_${n.code}_${t + 1}');
        if (po.finished && po.season == n.currentSeason) {
          lg.config['poState'] = 2;
          lg.config['poWinner'] = po.winnerId;
        }
      }
    }
    // Relegation play-offs between tiers.
    for (var t = 0; t + 1 < leagues.length; t++) {
      final up = leagues[t], low = leagues[t + 1];
      if (!up.rules!.relPlayoff) {
        up.config['rpoState'] = 2;
        continue;
      }
      if (!up.finished || !low.finished || low.config['poState'] != 2) continue;
      if (up.config['rpoState'] == 0) {
        final order = (up.config['last'] as List).cast<int>();
        final upTeam = order[order.length - up.rules!.releg - 1];
        var lowTeam = (low.config['poWinner'] ?? -1) as int;
        if (lowTeam < 0) {
          final lo = (low.config['last'] as List).cast<int>();
          lowTeam = lo[low.rules!.autoPromo];
        }
        final rpo = _shell(n, 'rpo_${n.code}_${t + 1}', '${up.name} Relegation Play-off', CompKind.relegationPlayoff, t + 1);
        ce.reset(rpo, n.currentSeason);
        rpo.config['koLegs'] = 2;
        rpo.config['finalLegs'] = 2;
        rpo.config['neutralFinal'] = false;
        final d1 = GameDate.nextWeekday(g.day + 3, 4);
        ce.addKnockoutStage(rpo, 'Relegation Play-off', [lowTeam, upTeam], 2, [d1, d1 + 4]);
        up.config['rpoState'] = 1;
        up.config['rpoTeams'] = [upTeam, lowTeam];
      } else if (up.config['rpoState'] == 1) {
        final rpo = g.comps.values.firstWhere((c) => c.key == 'rpo_${n.code}_${t + 1}');
        if (rpo.finished && rpo.season == n.currentSeason) {
          up.config['rpoState'] = 2;
          up.config['rpoWinner'] = rpo.winnerId;
        }
      }
    }
    // Season complete?
    final allLeagues = leagues.every((l) => l.finished && l.season == n.currentSeason);
    final poDone = leagues.every((l) => l.config['poState'] == 2 || l.tier == 1 || l.rules!.playoffTeams == 0);
    final rpoDone = leagues.every((l) => l.config['rpoState'] == 2 || !l.rules!.relPlayoff || l == leagues.last);
    final cup = g.comps[n.cupId];
    final cupDone = cup == null || cup.finished;
    if (allLeagues && poDone && rpoDone && cupDone) {
      endNationSeason(n);
    }
  }

  /// Applies promotion/relegation and schedules the next season.
  void endNationSeason(Nation n) {
    if (!n.seasonActive) return;
    n.seasonActive = false;
    final leagues = n.leagueIds.map((id) => g.comps[id]!).toList();
    final newParts = leagues.map((l) => List<int>.from(l.participants)).toList();
    final cup = g.comps[n.cupId];
    for (var t = 0; t + 1 < leagues.length; t++) {
      final up = leagues[t], low = leagues[t + 1];
      final upOrder = (up.config['last'] as List).cast<int>();
      final lowOrder = (low.config['last'] as List).cast<int>();
      final down = <int>[];
      final upward = <int>[];
      final nDown = up.rules!.releg;
      down.addAll(upOrder.sublist(upOrder.length - nDown));
      upward.addAll(lowOrder.take(low.rules!.autoPromo));
      if (up.rules!.relPlayoff) {
        final teams = ((up.config['rpoTeams'] ?? []) as List).cast<int>();
        final w = (up.config['rpoWinner'] ?? -1) as int;
        if (teams.length == 2 && w == teams[1]) {
          down.add(teams[0]);
          upward.add(teams[1]);
        }
      } else {
        final pw = (low.config['poWinner'] ?? -1) as int;
        if (pw >= 0 && !upward.contains(pw)) upward.add(pw);
      }
      // Keep division sizes stable.
      while (upward.length > down.length && upward.isNotEmpty) {
        upward.removeLast();
      }
      while (down.length > upward.length && down.isNotEmpty) {
        down.removeAt(0);
      }
      for (final id in down) {
        newParts[t].remove(id);
        newParts[t + 1].add(id);
      }
      for (final id in upward) {
        newParts[t + 1].remove(id);
        newParts[t].add(id);
      }
      up.config['relegated'] = down;
      low.config['promoted'] = upward;
      for (final id in upward) {
        final c = g.clubs[id];
        if (c != null) {
          g.addNews(NewsCat.club, '${c.name} promoted to the ${up.name}',
              '${c.name} will play in the ${up.name} next season.', nationId: n.id, clubs: [id]);
        }
      }
    }
    // Season records for every club.
    for (var t = 0; t < leagues.length; t++) {
      final l = leagues[t];
      final order = (l.config['last'] as List).cast<int>();
      final rows = l.stages.isNotEmpty ? l.stages.first.groups.first.rows : <int, TableRow>{};
      for (var i = 0; i < order.length; i++) {
        final c = g.clubs[order[i]];
        if (c == null) continue;
        var cupRes = '-';
        if (cup != null && cup.winnerId == c.id) cupRes = 'Winners';
        c.history.add(SeasonRecord(n.currentSeason, l.name, l.tier, i + 1, rows[c.id]?.pts ?? 0, cupRes));
        if (c.history.length > 60) c.history.removeAt(0);
      }
    }
    for (var t = 0; t < leagues.length; t++) {
      leagues[t].participants = newParts[t];
      for (final id in newParts[t]) {
        g.clubs[id]?.leagueId = leagues[t].id;
      }
    }
    final season = n.currentSeason;
    hooks?.nationSeasonEnded(n, season);
    // Next season.
    n.currentSeason = season + 1;
    final nextStart = seasonStartDay(n, season + 1);
    n.seasonStartDay = nextStart;
    g.logLine('${n.name} season $season complete; next starts ${GameDate.format(nextStart)}');
  }

  /// Starts any domestic season whose start date is near.
  void dailyNationCheck() {
    for (final n in g.nations) {
      if (n.seasonActive) continue;
      // Schedule fixtures three weeks before kick-off.
      if (g.day >= n.seasonStartDay - 21) {
        startNationSeason(n, n.currentSeason);
      }
    }
  }

  // ======================================================= CONTINENTAL
  int editionSeason(Competition c, int day) {
    final month = c.config['month'] as int;
    final y = GameDate.year(day);
    if (month >= 7) {
      // Season label = year in which it starts.
      return y;
    }
    return GameDate.month(day) >= 10 ? y + 1 : y;
  }

  int drawDayFor(Competition c, int season) {
    final month = c.config['month'] as int;
    final start = GameDate.fromYmd(season, month, 1);
    return GameDate.addMonths(start, -2);
  }

  List<Nation> rankedNations(String confed) {
    final l = g.nations.where((n) => n.confed == confed && n.leagueIds.isNotEmpty).toList()
      ..sort((a, b) => b.coefficient.compareTo(a.coefficient));
    return l;
  }

  void scheduleFirstEditions() {
    for (final c in g.comps.values) {
      if (c.kind != CompKind.continental) continue;
      final month = c.config['month'] as int;
      final season = month >= 7 ? GameDate.year(g.day) : GameDate.year(g.day);
      c.season = season - 1;
      c.nextEditionDay = math.max(g.day, drawDayFor(c, season));
      c.config['nextSeason'] = season;
    }
  }

  void dailyContinentalCheck() {
    final due = g.comps.values.where((c) => c.kind == CompKind.continental && c.nextEditionDay >= 0 && c.nextEditionDay <= g.day).toList()
      ..sort((a, b) => a.tier.compareTo(b.tier));
    if (due.isEmpty) return;
    final byConfed = <String, List<Competition>>{};
    for (final c in due) {
      (byConfed[c.confed] ??= []).add(c);
    }
    byConfed.forEach((confed, comps) => _startConfedEditions(confed, comps));
  }

  void _startConfedEditions(String confed, List<Competition> comps) {
    final ranked = rankedNations(confed);
    final used = <int>{};
    // Clubs already in another tier of the same confederation this season.
    for (final c in g.comps.values) {
      if (c.kind == CompKind.continental && c.confed == confed && c.active && !comps.contains(c)) {
        used.addAll(c.participants);
      }
    }
    comps.sort((a, b) => a.tier.compareTo(b.tier));
    final allComps = g.comps.values.where((c) => c.kind == CompKind.continental && c.confed == confed).toList()
      ..sort((a, b) => a.tier.compareTo(b.tier));
    for (final c in comps) {
      final season = (c.config['nextSeason'] ?? GameDate.year(g.day)) as int;
      ce.purgeOldFixtures(c);
      ce.reset(c, season);
      c.config['pts'] = <String, dynamic>{};
      final bands = (c.config['bands'] as List).cast<int>();
      final entrants = <int>[];
      for (var ni = 0; ni < ranked.length; ni++) {
        final n = ranked[ni];
        final slots = ni < bands.length ? bands[ni] : 0;
        if (slots <= 0) continue;
        // Offset by slots used in higher tiers for this nation.
        var offset = 0;
        for (final hc in allComps) {
          if (hc.tier >= c.tier) break;
          final hb = (hc.config['bands'] as List).cast<int>();
          offset += ni < hb.length ? hb[ni] : 0;
        }
        final order = _leagueOrder(g.comps[n.leagueIds.first]!);
        final cupComp = g.comps[n.cupId];
        final cupWinner = cupComp?.config['lastWinner'];
        var picked = 0;
        var idx = offset;
        if (c.tier == 2 && cupWinner is int && !used.contains(cupWinner) && g.clubs.containsKey(cupWinner)) {
          entrants.add(cupWinner);
          used.add(cupWinner);
          picked++;
        }
        while (picked < slots && idx < order.length) {
          final id = order[idx++];
          if (used.contains(id)) continue;
          entrants.add(id);
          used.add(id);
          picked++;
        }
      }
      c.participants = entrants;
      _scheduleEdition(c, season);
      c.nextEditionDay = drawDayFor(c, season + 1);
      c.config['nextSeason'] = season + 1;
      if (entrants.length < 4) {
        c.finished = true;
        c.active = false;
      }
    }
  }

  void _scheduleEdition(Competition c, int season) {
    final size = c.config['size'] as int;
    final month = c.config['month'] as int;
    final weekday = c.tier == 1 ? 2 : 4;
    c.config['weekday'] = weekday;
    final mainStart = GameDate.nextWeekday(GameDate.fromYmd(season, month, 14), weekday);
    final finalDay = GameDate.nextWeekday(GameDate.addMonths(mainStart, month >= 7 ? 8 : 9) + 14, 6);
    c.startDay = mainStart;
    c.endDay = finalDay;
    c.config['finalDay'] = finalDay;
    c.config['koLegs'] = (c.config['format'] == 'knockout' || c.confed != 'OFC') ? 2 : 1;
    c.config['finalLegs'] = 1;
    c.config['pairing'] = 'bracket';
    c.config['mainStart'] = mainStart;
    final direct = c.config['direct'] as int;
    final entrants = c.participants;
    if (entrants.length > size) {
      final protected = entrants.take(math.min(direct, size)).toList();
      final rest = entrants.skip(protected.length).toList();
      c.config['qualified'] = protected;
      c.config['need'] = size - protected.length;
      _qualifyingRound(c, rest);
    } else {
      c.config['qualified'] = <int>[];
      _mainStage(c, entrants);
    }
  }

  void _qualifyingRound(Competition c, List<int> remaining) {
    final need = c.config['need'] as int;
    if (remaining.length <= need) {
      final q = (c.config['qualified'] as List).cast<int>();
      _mainStage(c, [...q, ...remaining]);
      return;
    }
    final e = remaining.length - need;
    final m = math.min(e, remaining.length ~/ 2);
    final playing = remaining.sublist(remaining.length - 2 * m);
    final byes = remaining.sublist(0, remaining.length - 2 * m);
    c.config['qbye'] = byes;
    final pairs = <int>[];
    for (var i = 0; i < m; i++) {
      pairs..add(playing[i])..add(playing[playing.length - 1 - i]);
    }
    final qNum = c.stages.where((s) => s.name.startsWith('Qualifying')).length + 1;
    final mainStart = c.config['mainStart'] as int;
    var d = GameDate.nextWeekday(math.max(g.day + 7, mainStart - 70 + qNum * 14), c.config['weekday'] as int);
    if (d + 7 >= mainStart) d = GameDate.nextWeekday(g.day + 4, c.config['weekday'] as int);
    ce.addKnockoutStage(c, 'Qualifying Round $qNum', pairs, 2, [d, d + 7]);
  }

  void _mainStage(Competition c, List<int> teams) {
    final format = c.config['format'] as String;
    final seeded = List<int>.from(teams)
      ..sort((a, b) => g.clubs[b]!.reputation.compareTo(g.clubs[a]!.reputation));
    final mainStart = math.max(c.config['mainStart'] as int, GameDate.nextWeekday(g.day + 5, c.config['weekday'] as int));
    final finalDay = c.config['finalDay'] as int;
    int nat(int id) => g.clubs[id]?.nationId ?? -1;
    final r = ce.rng(c, 9);
    if (format == 'swiss' && seeded.length >= 8) {
      if (seeded.length.isOdd) seeded.removeLast();
      final matches = math.min(c.config['swiss'] as int, seeded.length - 1);
      final dates = CompetitionEngine.spreadDates(mainStart, mainStart + 130, matches, c.config['weekday'] as int);
      ce.addSwissStage(c, 'League Phase', seeded, matches, dates, nat);
      c.config['rd'] = <int>[];
    } else if (format == 'groups' && seeded.length >= 6) {
      final groups = ce.drawGroups(seeded, 4, r, nationOf: nat);
      final dates = CompetitionEngine.spreadDates(mainStart, mainStart + 100, 6, c.config['weekday'] as int);
      final st = ce.addTableStage(c, 'Group Stage', groups, 2, dates, advance: 2);
      st.advancePerGroup = 2;
    } else {
      c.config['pairing'] = 'bracket';
      final ko = <int>[];
      var p = 1;
      while (p * 2 <= seeded.length) {
        p *= 2;
      }
      final top = seeded.take(p).toList();
      for (var i = 0; i < p ~/ 2; i++) {
        ko..add(top[i])..add(top[p - 1 - i]);
      }
      final legs = p == 2 ? 1 : 2;
      ce.addKnockoutStage(c, CompetitionEngine.roundName(p), ko, legs, [mainStart, mainStart + 14], neutral: p == 2);
    }
    // Knock-out dates spread between the end of the main stage and the final.
    final koStart = mainStart + 150;
    c.config['koDates'] = CompetitionEngine.spreadDates(koStart, finalDay - 21, 4, c.config['weekday'] as int);
    _participationPrize(c, [...teams]);
  }

  bool _continentalProgress(Competition c, Stage st) {
    if (st.name.startsWith('Qualifying')) {
      final winners = st.ties.map((t) => t.winner).where((w) => w >= 0).toList();
      final byes = ((c.config['qbye'] ?? []) as List).cast<int>();
      _qualifyingRound(c, [...byes, ...winners]);
      return true;
    }
    final koDates = ((c.config['koDates'] ?? []) as List).cast<int>();
    int koDay(int idx) {
      final i = idx.clamp(0, math.max(0, koDates.length - 1)).toInt();
      var d = koDates.isEmpty ? g.day + 14 : koDates[i];
      if (d <= g.day + 2) d = GameDate.nextWeekday(g.day + 5, c.config['weekday'] as int);
      return d;
    }

    if (st.type == StageType.table) {
      if (st.name == 'League Phase') {
        final rows = ce.sorted(c, st.groups.first);
        final order = rows.map((r) => r.team).toList();
        if (order.length >= 32) {
          // Top 8 straight to the round of 16, 9-24 play-off.
          final direct = order.take(8).toList();
          final po = order.sublist(8, 24);
          c.config['byes'] = direct;
          c.config['seedOrder'] = order;
          c.config['pairing'] = 'seeded';
          final pairs = <int>[];
          for (var i = 0; i < 8; i++) {
            pairs..add(po[i])..add(po[15 - i]);
          }
          final d = koDay(0);
          ce.addKnockoutStage(c, 'Knockout Play-off', pairs, 2, [d, d + 7]);
          return true;
        }
        var p = 1;
        while (p * 2 <= order.length ~/ 2) {
          p *= 2;
        }
        final top = order.take(p).toList();
        c.config['seedOrder'] = order;
        c.config['pairing'] = 'seeded';
        final pairs = <int>[];
        for (var i = 0; i < p ~/ 2; i++) {
          pairs..add(top[i])..add(top[p - 1 - i]);
        }
        final d = koDay(0);
        ce.addKnockoutStage(c, CompetitionEngine.roundName(p), pairs, 2, [d, d + 14]);
        return true;
      }
      // Group stage.
      final pairs = ce.bracketFromGroups(c, st);
      c.config['pairing'] = 'bracket';
      final d = koDay(0);
      final legs = pairs.length == 2 ? 1 : 2;
      ce.addKnockoutStage(c, CompetitionEngine.roundName(pairs.length), pairs, legs, [d, d + 14], neutral: pairs.length == 2);
      return true;
    }
    // Knockout rounds: award points for coefficients.
    final koCount = c.stages.where((s) => s.type == StageType.knockout && !s.name.startsWith('Qualifying')).length;
    final rd = <int>[];
    for (var i = 0; i < c.stageIndex + 1; i++) {
      rd.add(koDay(koCount));
    }
    c.config['rd'] = rd;
    return nextKnockout(c, st);
  }

  void _participationPrize(Competition c, List<int> teams) {
    if (teams.isEmpty) return;
    final share = (c.prizePool * 0.45 / teams.length).round();
    for (final t in teams) {
      final club = g.clubs[t];
      club?.addIncome(Fin.prize, share);
    }
  }

  /// Coefficient points for a club result in continental competition.
  void continentalResult(Competition c, Fixture f) {
    final pts = (c.config['pts'] ??= <String, dynamic>{}) as Map;
    void add(int club, double v) {
      final k = '$club';
      pts[k] = ((pts[k] ?? 0) as num).toDouble() + v;
    }

    if (f.hg > f.ag) {
      add(f.home, 2);
    } else if (f.hg < f.ag) {
      add(f.away, 2);
    } else {
      add(f.home, 1);
      add(f.away, 1);
    }
    // Win bonus prize money.
    final perWin = (c.prizePool * 0.25 / math.max(1, c.participants.length * 4)).round();
    final winner = f.hg > f.ag ? f.home : (f.ag > f.hg ? f.away : -1);
    if (winner >= 0) g.clubs[winner]?.addIncome(Fin.prize, perWin);
  }

  void _continentalFinished(Competition c) {
    if (c.winnerId >= 0) {
      g.clubs[c.winnerId]?.addIncome(Fin.prize, (c.prizePool * 0.12).round());
      if (c.runnerUpId >= 0) g.clubs[c.runnerUpId]?.addIncome(Fin.prize, (c.prizePool * 0.06).round());
    }
    // Update nation coefficients once the top-tier competition of the season ends.
    if (c.tier != 1) return;
    final confComps = g.comps.values.where((x) => x.kind == CompKind.continental && x.confed == c.confed && x.season == c.season).toList();
    final totals = <int, double>{};
    final counts = <int, int>{};
    for (final cc in confComps) {
      final pts = (cc.config['pts'] ?? {}) as Map;
      for (final id in cc.participants) {
        final club = g.clubs[id];
        if (club == null) continue;
        final p = ((pts['$id'] ?? 0) as num).toDouble() * (1.2 - cc.tier * 0.2);
        totals[club.nationId] = (totals[club.nationId] ?? 0) + p;
        counts[club.nationId] = (counts[club.nationId] ?? 0) + 1;
      }
    }
    for (final n in g.nations.where((n) => n.confed == c.confed)) {
      final v = counts[n.id] == null ? 0.0 : totals[n.id]! / counts[n.id]!;
      // Blend with league strength so that tiny samples do not dominate.
      n.coefficients.add(v * 0.7 + n.clubStrength / 10 * 0.3);
      if (n.coefficients.length > 5) n.coefficients.removeAt(0);
    }
    _scheduleContinentalSuper(c);
  }

  void _scheduleContinentalSuper(Competition tier1) {
    for (final sc in g.comps.values.where((x) => x.kind == CompKind.continentalSuper && x.confed == tier1.confed)) {
      final a = g.comps.values.where((x) => x.key == sc.config['a']).toList();
      final b = g.comps.values.where((x) => x.key == sc.config['b']).toList();
      if (a.isEmpty || b.isEmpty) continue;
      final ca = a.first, cb = b.first;
      if (ca.winnerId < 0) continue;
      var t2 = cb.winnerId >= 0 && cb.season == ca.season ? cb.winnerId : ca.runnerUpId;
      if (t2 == ca.winnerId) t2 = ca.runnerUpId;
      if (t2 < 0) continue;
      ce.purgeOldFixtures(sc);
      ce.reset(sc, ca.season + 1);
      final month = sc.config['month'] as int;
      var day = GameDate.nextWeekday(GameDate.fromYmd(GameDate.year(g.day) + (month < GameDate.month(g.day) ? 1 : 0), month, 12), 3);
      if (day <= g.day + 7) day = GameDate.nextWeekday(g.day + 21, 3);
      sc.config['koLegs'] = 1;
      sc.config['finalLegs'] = 1;
      ce.addKnockoutStage(sc, 'Final', [ca.winnerId, t2], 1, [day], neutral: true);
      sc.startDay = sc.endDay = day;
    }
  }

  // ======================================================= WORLD CLUB EVENTS
  void dailyWorldClubCheck() {
    for (final c in g.comps.values.where((c) => c.kind == CompKind.worldClub)) {
      final period = c.config['period'] as int;
      final first = c.config['first'] as int;
      final month = c.config['month'] as int;
      final y = GameDate.year(g.day);
      if ((y - first) % period != 0 || y < first) continue;
      if (c.season == y) continue;
      // Draw one month before.
      final drawDay = GameDate.fromYmd(y, month, 1) - 30;
      if (g.day < drawDay) continue;
      _startWorldClub(c, y);
    }
  }

  void _startWorldClub(Competition c, int year) {
    ce.purgeOldFixtures(c);
    ce.reset(c, year);
    final slots = (c.config['slots'] as Map).cast<String, int>();
    final teams = <int>[];
    final order = ['OFC', 'AFC', 'CAF', 'CONCACAF', 'CONMEBOL', 'UEFA'];
    for (final confed in order) {
      final n = slots[confed] ?? 0;
      if (n <= 0) continue;
      final picked = <int>[];
      // Recent continental champions first.
      final champs = g.comps.values.where((x) => x.kind == CompKind.continental && x.confed == confed && x.tier == 1).toList();
      for (final ch in champs) {
        for (final h in ch.history.take(4)) {
          if (picked.length < n && g.clubs.containsKey(h.winner) && !picked.contains(h.winner)) picked.add(h.winner);
        }
      }
      final best = g.clubs.values.where((cl) => g.nations[cl.nationId].confed == confed).toList()
        ..sort((a, b) => b.reputation.compareTo(a.reputation));
      for (final cl in best) {
        if (picked.length >= n) break;
        final sameNation = picked.where((id) => g.clubs[id]!.nationId == cl.nationId).length;
        if (!picked.contains(cl.id) && sameNation < 2) picked.add(cl.id);
      }
      teams.addAll(picked);
    }
    final month = c.config['month'] as int;
    final start = GameDate.nextWeekday(GameDate.fromYmd(year, month, 12), 6);
    if (teams.length < 2) {
      c.finished = true;
      return;
    }
    c.participants = teams;
    c.config['koLegs'] = 1;
    c.config['finalLegs'] = 1;
    c.config['pairing'] = 'bracket';
    if (teams.length >= 16) {
      final seeded = List<int>.from(teams)..sort((a, b) => g.clubs[b]!.reputation.compareTo(g.clubs[a]!.reputation));
      final groups = ce.drawGroups(seeded, 4, ce.rng(c, 2), nationOf: (id) => g.nations[g.clubs[id]!.nationId].confed.hashCode);
      ce.addTableStage(c, 'Group Stage', groups, 1, [start, start + 4, start + 8], advance: 2, neutral: true);
    } else {
      // Step-ladder: strongest confederations receive byes.
      final seeded = teams.reversed.toList();
      c.config['weekday'] = 3;
      final d = GameDate.nextWeekday(GameDate.fromYmd(year, month, 8), 3);
      c.config['rd'] = [d, d + 4, d + 8];
      knockoutWithByes(c, seeded, [d]);
    }
    c.startDay = start;
  }
}

