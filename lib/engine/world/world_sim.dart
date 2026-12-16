import 'dart:math' as math;

import '../../core/dates.dart';
import '../../models/attributes.dart';
import '../../core/rng.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import '../../models/world.dart';
import '../competition/competition_engine.dart';
import '../competition/international_manager.dart';
import '../competition/season_manager.dart';
import '../match/match_engine.dart';
import '../match/quick_sim.dart';
import '../match/team_sheet.dart';
import '../systems/awards.dart';
import '../systems/careers.dart';
import '../systems/club_ops.dart';
import '../systems/development.dart';
import '../systems/medical.dart';
import '../systems/national_teams.dart';
import '../systems/transfers.dart';
import 'game_state.dart';

/// Advances the football world one day at a time and connects all systems.
class WorldSim implements SeasonHooks {
  final GameState g;
  late final CompetitionEngine ce;
  late final SeasonManager seasons;
  late final InternationalManager intl;
  late final Development dev;
  late final ClubOps ops;
  late final TransferMarket market;
  late final NationalTeams nts;
  late final Careers careers;
  late final Awards awards;
  late final Medical medical;

  /// Player ids away on international tournament duty (transient).
  final Set<int> ntDuty = {};
  int _ntDutyDay = -1;

  WorldSim(this.g) {
    ce = CompetitionEngine(g);
    seasons = SeasonManager(g, ce)..hooks = this;
    intl = InternationalManager(g, ce);
    dev = Development(g);
    medical = Medical(g);
    ops = ClubOps(g, this);
    market = TransferMarket(g, this);
    nts = NationalTeams(g, this);
    careers = Careers(g, this);
    awards = Awards(g, this);
    ce.onStageDone = (c, st) {
      if (c.national) return intl.onStageDone(c, st);
      return seasons.onStageDone(c, st);
    };
    ce.onFinished = (c) {
      if (c.national) {
        intl.onFinished(c);
        competitionFinished(c);
      } else {
        seasons.onCompetitionFinished(c);
      }
    };
  }

  // ======================================================= SET-UP
  /// Prepares a freshly generated world: season calendars and first editions.
  void initNewWorld() {
    for (final n in g.nations) {
      n.currentSeason = GameDate.year(g.day);
      n.seasonActive = false;
      n.seasonStartDay = seasons.seasonStartDay(n, n.currentSeason);
    }
    seasons.scheduleFirstEditions();
    for (final c in g.clubs.values) {
      ops.setSeasonBudgets(c);
      ops.setObjectives(c);
    }
    nts.selectAll(force: true);
    g.startDay = g.day;
  }

  /// Fast-forwards the world (used before a career starts).
  void simulateUntil(int day, {void Function(double)? progress}) {
    final start = g.day;
    while (g.day < day) {
      advanceDay(userMatchesAuto: true);
      if (progress != null && (g.day - start) % 7 == 0) progress((g.day - start) / math.max(1, day - start));
    }
  }

  // ======================================================= TEAMS & SHEETS
  bool isNationalFixture(Fixture f) => g.comps[f.compId]?.national ?? false;

  List<Player> poolFor(int team, bool national) {
    if (national) {
      final n = g.nations[team];
      if (n.ntSquad.isEmpty) nts.select(n);
      return n.ntSquad.map((id) => g.players[id]).whereType<Player>().toList();
    }
    final all = g.squadOf(team);
    final first = all.where((p) => p.squad <= 1 && !ntDuty.contains(p.id)).toList();
    if (first.length >= 16) return first;
    return all.where((p) => !ntDuty.contains(p.id)).toList();
  }

  Tactic tacticFor(int team, bool national) {
    if (national) return g.nations[team].ntTactic;
    return g.clubs[team]?.tactic ?? Tactic();
  }

  TeamSheet sheetFor(int team, bool national, {Rng? rng, bool important = false}) {
    final pool = poolFor(team, national);
    final user = g.isUserTeam(team, national);
    final t = tacticFor(team, national);
    return Selector.select(pool, t, rotate: !important || user, rng: user ? null : rng);
  }

  double moraleOf(int team, bool national) {
    final pool = poolFor(team, national);
    if (pool.isEmpty) return 60;
    return pool.map((p) => p.morale).reduce((a, b) => a + b) / pool.length;
  }

  double talentFor(int team, bool national) {
    if (g.isUserTeam(team, national)) return 1.0;
    return g.settings.aiStrength;
  }

  MatchContext contextFor(Fixture f) {
    final c = g.comps[f.compId]!;
    final national = c.national;
    final r = Rng.derive(g.seed, f.id, 11, 0);
    final month = GameDate.month(f.day);
    int weather = 0;
    final w = r.nextDouble();
    if (month == 12 || month <= 2) {
      weather = w < 0.25 ? 1 : (w < 0.33 ? 3 : (w < 0.4 ? 5 : 0));
    } else if (month >= 6 && month <= 8) {
      weather = w < 0.2 ? 4 : (w < 0.3 ? 1 : 0);
    } else {
      weather = w < 0.3 ? 1 : (w < 0.36 ? 2 : (w < 0.45 ? 5 : 0));
    }
    final homeClub = national ? null : g.clubs[f.home];
    final derby = !national && (homeClub?.rivals.contains(f.away) ?? false);
    final importance = _importance(c, f);
    final ctx = MatchContext(
      seed: Rng.derive(g.seed, f.id, f.day, 5).nextInt(1 << 30),
      homeName: g.teamName(f.home, national),
      awayName: g.teamName(f.away, national),
      weather: weather,
      pitch: homeClub?.pitch ?? 85,
      refStrictness: 0.8 + r.nextDouble() * 0.4,
      varOn: c.reputation >= 55 || c.kind == CompKind.international,
      importance: importance,
      neutral: f.neutral,
      knockout: ce.isKnockoutFixture(f),
      derby: derby,
      homeMorale: moraleOf(f.home, national),
      awayMorale: moraleOf(f.away, national),
      homeCohesion: national ? 55 : (homeClub?.cohesion ?? 60),
      awayCohesion: national ? 55 : (g.clubs[f.away]?.cohesion ?? 60),
      crowd: f.neutral ? 0.3 : (homeClub?.atmosphere ?? 60) / 100,
    );
    if (ctx.knockout && f.leg > 0) {
      final agg = ce.aggregateBefore(f);
      ctx.aggHome = agg[0];
      ctx.aggAway = agg[1];
      ctx.secondLeg = true;
    }
    ctx.homeAi = !g.isUserTeam(f.home, national);
    ctx.awayAi = !g.isUserTeam(f.away, national);
    ctx.homeTalent = talentFor(f.home, national);
    ctx.awayTalent = talentFor(f.away, national);
    return ctx;
  }

  double _importance(Competition c, Fixture f) {
    var imp = 0.4;
    if (c.kind == CompKind.friendly) imp = 0.1;
    if (c.kind == CompKind.cup || c.kind == CompKind.continental) imp = 0.6;
    if (c.kind == CompKind.international) imp = 0.85;
    final st = f.stage < c.stages.length ? c.stages[f.stage] : null;
    if (st != null && st.type == StageType.knockout && st.ties.length <= 2) imp = 1.0;
    return imp;
  }

  // ======================================================= DAY LOOP
  /// Fixture of the user's team today that has not been played yet.
  Fixture? userFixtureToday() {
    for (final f in g.fixturesOn(g.day)) {
      if (f.played) continue;
      final nat = isNationalFixture(f);
      if (g.isUserTeam(f.home, nat) || g.isUserTeam(f.away, nat)) return f;
    }
    return null;
  }

  Fixture? nextUserFixture() {
    Fixture? best;
    for (final f in g.fixtures.values) {
      if (f.played || f.day < g.day) continue;
      final nat = isNationalFixture(f);
      if (!(g.isUserTeam(f.home, nat) || g.isUserTeam(f.away, nat))) continue;
      if (best == null || f.day < best.day) best = f;
    }
    return best;
  }

  /// Processes the current day (matches and systems) and moves to the next.
  /// When [userMatchesAuto] is false, the caller must play the user's match first.
  void advanceDay({bool userMatchesAuto = true}) {
    final day = g.day;
    seasons.dailyNationCheck();
    seasons.dailyContinentalCheck();
    seasons.dailyWorldClubCheck();
    intl.daily();
    _maybeFriendlies(day);
    nts.daily();
    _updateNtDuty();
    _resolveClashes(day);
    // Matches.
    final todays = g.fixturesOn(day).where((f) => !f.played).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    for (final f in todays) {
      if (f.played) continue;
      final c = g.comps[f.compId];
      if (c == null) {
        g.removeFixture(f.id);
        continue;
      }
      playFixture(f);
    }
    // Daily systems.
    medical.daily();
    ops.daily();
    market.daily();
    careers.daily();
    if (GameDate.weekday(day) == 1) {
      ops.weekly();
      market.weekly();
    }
    final dt = GameDate.toDate(day);
    if (dt.day == 1) {
      _monthly();
    }
    if (dt.month == 12 && dt.day == 20) awards.yearEnd(dt.year);
    g.day = day + 1;
    if (g.settings.mode == GameMode.challenge) careers.checkChallenge();
  }

  void _monthly() {
    final r = g.rngFor(4242);
    final coachQ = <int, double>{};
    for (final p in g.players.values) {
      final club = p.clubId >= 0 ? g.clubs[p.clubId] : null;
      double cq = 8;
      if (club != null) cq = coachQ[club.id] ??= ops.coachingQuality(club);
      final share = (p.stats.mins / math.max(1.0, p.stats.apps * 90 + 270)).clamp(0.0, 1.0).toDouble();
      dev.develop(p, club, r, coachQuality: cq, minutesShare: share > 0 ? share : (p.squad == 2 ? 0.35 : 0.1));
    }
    ops.monthly();
    careers.monthly();
    awards.monthly();
  }

  void _maybeFriendlies(int day) {
    // Arrange friendlies a week before each international window day.
    final target = day + 7;
    final wd = CompetitionEngine.windowDays(GameDate.year(target));
    if (wd.contains(target)) intl.arrangeFriendlies(target);
  }

  void _updateNtDuty() {
    if (_ntDutyDay == g.day) return;
    _ntDutyDay = g.day;
    ntDuty.clear();
    for (final c in intl.tournaments) {
      if (!c.active || c.stages.isEmpty) continue;
      if (g.day < c.startDay - 10 || g.day > c.endDay + 1) continue;
      for (final nid in c.participants) {
        // Only teams still in the competition are away with their squads.
        ntDuty.addAll(g.nations[nid].ntSquad);
      }
    }
  }

  /// A club cannot play twice on one day: postpone the lower priority match.
  void _resolveClashes(int day) {
    final seen = <int, Fixture>{};
    for (final f in g.fixturesOn(day)) {
      if (f.played || isNationalFixture(f)) continue;
      for (final team in [f.home, f.away]) {
        final other = seen[team];
        if (other == null) {
          seen[team] = f;
          continue;
        }
        final a = g.comps[other.compId]!, b = g.comps[f.compId]!;
        final moveF = _priority(b) <= _priority(a) ? f : other;
        _postpone(moveF);
        if (moveF == other) seen[team] = f;
        break;
      }
    }
  }

  int _priority(Competition c) {
    switch (c.kind) {
      case CompKind.worldClub:
      case CompKind.continental:
      case CompKind.continentalSuper:
        return 5;
      case CompKind.playoff:
      case CompKind.relegationPlayoff:
        return 4;
      case CompKind.cup:
      case CompKind.superCup:
        return 3;
      case CompKind.league:
        return 2;
      default:
        return 1;
    }
  }

  void _postpone(Fixture f) {
    for (var d = f.day + 1; d < f.day + 30; d++) {
      final busy = g.fixturesOn(d).any((o) => !o.played && (o.involves(f.home) || o.involves(f.away))) ||
          g.fixturesOn(d - 1).any((o) => o.id != f.id && (o.involves(f.home) || o.involves(f.away))) ||
          g.fixturesOn(d + 1).any((o) => !o.played && (o.involves(f.home) || o.involves(f.away)));
      if (!busy) {
        g.moveFixture(f, d);
        return;
      }
    }
    g.moveFixture(f, f.day + 1);
  }

  // ======================================================= MATCHES
  int levelFor(Fixture f) {
    final c = g.comps[f.compId]!;
    if (g.settings.simDetail >= 2) return 2;
    if (g.settings.simDetail == 0) return 3;
    final userNation = g.userClub?.nationId ?? g.manager.nationalTeamId;
    if (c.national || c.nationId < 0 || c.nationId == userNation) return 2;
    return 3;
  }

  /// Plays [f] with the quick simulator unless a [result] from the detailed
  /// engine is supplied (the user's matches).
  MatchResult playFixture(Fixture f, {MatchResult? result}) {
    final c = g.comps[f.compId]!;
    final national = c.national;
    final userInvolved = g.isUserTeam(f.home, national) || g.isUserTeam(f.away, national);
    MatchResult res;
    final r = Rng.derive(g.seed, f.id, f.day, 9);
    final hs = sheetFor(f.home, national, rng: r, important: _importance(c, f) > 0.7);
    final as = sheetFor(f.away, national, rng: r, important: _importance(c, f) > 0.7);
    if (result != null) {
      res = result;
    } else if (userInvolved) {
      final eng = MatchEngine(contextFor(f), hs, as);
      eng.runToEnd();
      res = eng.result();
    } else {
      final ctx = contextFor(f);
      res = QuickSim.simulate(home: hs, away: as, r: r, neutral: f.neutral,
          knockout: ctx.knockout, aggHome: ctx.aggHome, aggAway: ctx.aggAway,
          secondLeg: ctx.secondLeg, homeMorale: ctx.homeMorale, awayMorale: ctx.awayMorale,
          randomness: g.settings.randomness, homeTalent: ctx.homeTalent,
          awayTalent: ctx.awayTalent, level: levelFor(f));
    }
    applyResult(f, res, hs, as);
    return res;
  }

  void applyResult(Fixture f, MatchResult res, TeamSheet hs, TeamSheet as) {
    final c = g.comps[f.compId]!;
    final national = c.national;
    f.played = true;
    f.hg = res.hg;
    f.ag = res.ag;
    f.extraTime = res.extraTime;
    f.pensH = res.pensH;
    f.pensA = res.pensA;
    f.xgH = res.xgH;
    f.xgA = res.xgA;
    f.goals = List<int>.from(res.goals);
    // Players.
    final lineIds = <int>{};
    for (final l in res.lines) {
      final p = g.players[l.playerId];
      if (p == null) continue;
      lineIds.add(p.id);
      _applyLine(p, l, c, f);
    }
    for (var i = 0; i + 2 < res.goals.length; i += 3) {
      // assists are attributed inside lines; competition scorer table is handled in recordResult
    }
    for (final l in res.lines) {
      if (l.assists > 0) c.assists[l.playerId] = (c.assists[l.playerId] ?? 0) + l.assists;
    }
    for (final id in res.injuredIds) {
      final p = g.players[id];
      if (p != null && p.injury == null) medical.injure(p, matchInjury: true);
    }
    if (!national) {
      for (final team in [f.home, f.away]) {
        for (final p in g.squadOf(team)) {
          if (!lineIds.contains(p.id) && p.suspended > 0 && c.kind != CompKind.friendly) p.suspended--;
          if (!lineIds.contains(p.id)) p.sharpness = math.max(30, p.sharpness - 0.5);
        }
      }
      ops.matchFinances(f, c);
      ops.afterMatch(f, c);
    } else {
      intl.updateElo(f, c);
    }
    if (c.kind == CompKind.continental) seasons.continentalResult(c, f);
    // Store a report for the user's matches and finals.
    final userInvolved = g.isUserTeam(f.home, national) || g.isUserTeam(f.away, national);
    if (userInvolved || _importance(c, f) >= 1.0) {
      g.reports[f.id] = MatchReport(f.id,
          res.events.where((e) => e.type != 'chance' || userInvolved).take(120)
              .map((e) => [e.minute, e.type, e.side, e.text]).toList(),
          res.statsH, res.statsA, {for (final l in res.lines) l.playerId: l.rating}, res.motm);
    }
    if (userInvolved) careers.afterUserMatch(f, c, res);
    ce.recordResult(f);
  }

  void _applyLine(Player p, PlayerLine l, Competition c, Fixture f) {
    final friendly = c.kind == CompKind.friendly;
    if (c.national) {
      if (l.minutes > 0) {
        p.caps++;
        p.intGoals += l.goals;
        if (!friendly && !p.capLocked) {
          p.capLocked = true;
          final team = l.side == 0 ? f.home : f.away;
          if (p.nation2 == team) {
            final old = p.nationId;
            p.nationId = p.nation2;
            p.nation2 = old;
          }
        }
      }
    } else if (!friendly) {
      final s = p.stats;
      s.apps++;
      if (l.started) s.starts++;
      s.mins += l.minutes;
      s.goals += l.goals;
      s.assists += l.assists;
      s.shots += l.shots;
      s.shotsOnTarget += l.onTarget;
      s.passes += l.passes;
      s.passesCompleted += l.passOk;
      s.keyPasses += l.keyPasses;
      s.tackles += l.tackles;
      s.interceptions += l.interceptions;
      s.saves += l.saves;
      s.xg += l.xg;
      s.xa += l.xa;
      s.ratingSum += l.rating;
      s.ratingCount++;
      if (c.kind == CompKind.league) {
        s.leagueApps++;
        s.leagueGoals += l.goals;
      }
      if (l.yellow > 0) {
        s.yellows += l.yellow;
        p.yellowAcc += l.yellow;
        if (p.yellowAcc >= 5) {
          p.yellowAcc = 0;
          p.suspended = math.max(p.suspended, 1);
        }
      }
      if (l.red) {
        s.reds++;
        p.suspended = math.max(p.suspended, l.yellow >= 2 ? 1 : 2 + (p.attrs[47] < 6 ? 1 : 0));
      }
      final mine = l.side == 0 ? f.hg : f.ag;
      final theirs = l.side == 0 ? f.ag : f.hg;
      if (theirs == 0 && l.minutes >= 60 && (p.isGk || p.pos.line == 1)) s.cleanSheets++;
      p.morale = (p.morale + (mine > theirs ? 2.5 : (mine == theirs ? 0.3 : -2.0)) + (l.rating - 6.8) * 1.5).clamp(5, 100);
    }
    if (l.minutes > 0) {
      final stam = p.attrs[29] + p.attrs[34];
      p.condition = math.max(25, p.condition - l.minutes * (0.36 - stam * 0.006));
      p.sharpness = math.min(100, p.sharpness + l.minutes / 90 * 8);
      p.lastMatchDay = f.day;
    }
  }

  // ======================================================= HOOKS
  @override
  void nationSeasonStarted(Nation n, int season) {
    for (final lid in n.leagueIds) {
      for (final cid in g.comps[lid]!.participants) {
        final club = g.clubs[cid];
        if (club == null) continue;
        ops.setSeasonBudgets(club);
        ops.setObjectives(club);
      }
    }
    careers.nationSeasonStarted(n, season);
  }

  @override
  void nationSeasonEnded(Nation n, int season) {
    awards.leagueAwards(n, season);
    ops.seasonEnd(n, season);
    careers.nationSeasonEnded(n, season);
  }

  @override
  void competitionFinished(Competition c) {
    if (c.winnerId < 0) return;
    final national = c.national;
    final label = c.kind == CompKind.league ? '${c.name} champions' : '${c.name} winners';
    if (!national) {
      final club = g.clubs[c.winnerId];
      if (club != null) {
        club.trophies.add(Trophy(c.season, c.name));
        for (final p in g.squadOf(club.id)) {
          if (p.stats.apps > 0) {
            p.trophies++;
          }
        }
        final mgr = g.staff[club.managerId];
        mgr?.trophies.add('${c.season} ${c.name}');
        if (c.kind != CompKind.league || c.tier <= 2) {
          g.addNews(NewsCat.club, '${club.name}: $label',
              '${club.name} won the ${c.name} (${GameDate.seasonLabel(c.season, c.calendarYear)}).',
              nationId: club.nationId, clubs: [club.id], importance: c.tier == 1 ? 2 : 1);
        }
        careers.trophyWon(c, club.id);
      }
    } else {
      final n = g.nations[c.winnerId];
      g.addNews(NewsCat.international, '${n.name} win the ${c.name}',
          '${n.name} are ${c.name} winners ${c.season}.', nationId: n.id, importance: 3);
      careers.trophyWon(c, c.winnerId);
    }
  }
}
