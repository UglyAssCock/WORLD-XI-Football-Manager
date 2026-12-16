import 'dart:math' as math;

import '../../core/dates.dart';
import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../world/game_state.dart';
import '../world/world_sim.dart';

/// Individual awards: league awards, player of the month and the annual
/// world awards (player, young player, goalkeeper, manager of the year).
class Awards {
  final GameState g;
  final WorldSim sim;
  Awards(this.g, this.sim);

  void _give(int season, String name, String scope, Player? p, String detail) {
    if (p == null) return;
    final team = p.clubId >= 0 ? g.clubs[p.clubId]?.name ?? '' : '';
    g.awards.insert(0, AwardRecord(season, name, scope, p.id, p.name, team, detail));
    if (g.awards.length > 3000) g.awards.removeLast();
    p.awards.add('$season $name');
    p.reputation = math.min(100, p.reputation + 2);
    if (g.isUserTeam(p.clubId, false)) {
      g.addMessage(MsgCat.general, '${p.name}: $name', '${p.name} has won the $name award ($scope).', ref: p.id);
    }
  }

  double _score(Player p) {
    final s = p.stats;
    if (s.apps < 5) return 0;
    return s.avgRating * 10 + s.goals * (p.pos.line == 3 ? 0.9 : 1.4) + s.assists * 0.8 +
        s.cleanSheets * (p.isGk ? 0.9 : 0.3) + p.ca * 0.08 + s.motm * 0.8;
  }

  void leagueAwards(Nation n, int season) {
    if (n.leagueIds.isEmpty) return;
    final lg = g.comps[n.leagueIds.first]!;
    final players = <Player>[];
    for (final cid in lg.participants) {
      players.addAll(g.squadOf(cid).where((p) => p.stats.leagueApps >= 8));
    }
    if (players.isEmpty) return;
    players.sort((a, b) => _score(b).compareTo(_score(a)));
    _give(season, 'Player of the Season', lg.name, players.first,
        '${players.first.stats.goals} goals, avg rating ${players.first.stats.avgRating.toStringAsFixed(2)}');
    final young = players.where((p) => p.age(g.day) <= 21).toList();
    if (young.isNotEmpty) _give(season, 'Young Player of the Season', lg.name, young.first, '');
    final scorers = List<Player>.from(players)..sort((a, b) => b.stats.leagueGoals.compareTo(a.stats.leagueGoals));
    _give(season, 'Golden Boot', lg.name, scorers.first, '${scorers.first.stats.leagueGoals} league goals');
    if (n.clubStrength >= 60) {
      g.addNews(NewsCat.award, '${players.first.name} named ${lg.name} Player of the Season',
          '${players.first.name} has been voted the best player of the ${lg.name} season.', nationId: n.id);
    }
  }

  void monthly() {
    // Player of the month in the user's league.
    final uc = g.userClub;
    if (uc == null) return;
    final lg = g.comps[uc.leagueId];
    if (lg == null || !g.nations[uc.nationId].seasonActive) return;
    Player? best;
    var bestScore = 0.0;
    for (final cid in lg.participants) {
      for (final p in g.squadOf(cid)) {
        if (p.lastMatchDay < g.day - 30) continue;
        final sc = _score(p) + p.stats.goals * 0.2;
        if (sc > bestScore) {
          bestScore = sc;
          best = p;
        }
      }
    }
    if (best != null) {
      g.addNews(NewsCat.award, '${best.name} is ${lg.name} Player of the Month',
          '${best.name} (${g.clubs[best.clubId]?.name}) wins the monthly award.', nationId: uc.nationId);
    }
  }

  /// Annual world awards (December).
  void yearEnd(int year) {
    final all = g.players.values.where((p) => p.clubId >= 0 && p.career.isNotEmpty || p.stats.apps > 0).toList();
    double worldScore(Player p) {
      final recent = p.career.where((e) => e.season >= year - 1).fold(0.0, (a, e) => a + e.goals * 0.6 + e.apps * 0.15 + e.rating * 2);
      final club = g.clubs[p.clubId];
      return p.ca * 1.2 + p.reputation * 0.6 + recent + (club?.reputation ?? 0) * 0.3 +
          p.trophies * 1.5 + p.intGoals * 0.05 + _score(p) * 0.6;
    }

    if (all.isEmpty) return;
    all.sort((a, b) => worldScore(b).compareTo(worldScore(a)));
    final top = all.first;
    _give(year, 'World Player of the Year', 'World', top, 'Ranked ahead of ${all.length > 1 ? all[1].name : '-'}');
    g.addNews(NewsCat.award, '${top.name} crowned World Player of the Year',
        '${top.name} of ${g.clubs[top.clubId]?.name ?? '-'} wins the Golden Ball for $year.', importance: 3);
    final young = all.where((p) => p.age(g.day) <= 21).toList();
    if (young.isNotEmpty) {
      _give(year, 'World Young Player of the Year', 'World', young.first, '');
    }
    final gks = all.where((p) => p.isGk).toList();
    if (gks.isNotEmpty) _give(year, 'World Goalkeeper of the Year', 'World', gks.first, '');
    // Manager of the year: best win rate among managers of reputable clubs.
    Staff? bestMgr;
    var best = 0.0;
    for (final s in g.staff.values) {
      if (s.role != StaffRole.manager || s.matches < 20 || s.clubId < 0) continue;
      final club = g.clubs[s.clubId];
      final sc = s.wins / s.matches * 100 + (club?.reputation ?? 0) * 0.4 + s.trophies.length * 4;
      if (sc > best) {
        best = sc;
        bestMgr = s;
      }
    }
    final um = g.manager;
    final userMatches = um.totalMatches;
    final userScore = userMatches < 20 ? 0 : um.totalWins / userMatches * 100 + (g.userClub?.reputation ?? 0) * 0.4 + um.trophies.length * 4;
    if (userScore > best && userMatches >= 20) {
      g.awards.insert(0, AwardRecord(year, 'World Manager of the Year', 'World', -2, um.name, g.userClub?.name ?? '', ''));
      um.trophies.add('$year World Manager of the Year');
      g.addMessage(MsgCat.general, 'Manager of the Year!', 'You have been named World Manager of the Year $year.', priority: 2);
    } else if (bestMgr != null) {
      g.awards.insert(0, AwardRecord(year, 'World Manager of the Year', 'World', bestMgr.id,
          '${bestMgr.first} ${bestMgr.last}', g.clubs[bestMgr.clubId]?.name ?? '', ''));
    }
    g.records['lastAwardsYear'] = '${GameDate.year(g.day)}';
  }
}
