import 'dart:math' as math;

import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../competition/competition_engine.dart';
import '../world/game_state.dart';
import '../world/people_factory.dart';
import '../world/world_sim.dart';

/// National team squads, eligibility and national team managers.
class NationalTeams {
  final GameState g;
  final WorldSim sim;
  NationalTeams(this.g, this.sim);

  late final PeopleFactory people = PeopleFactory(g.namePools);

  /// Whether [p] may play for nation [nid].
  bool eligible(Player p, int nid) {
    if (p.nationId == nid) return true;
    if (p.nation2 == nid && !p.capLocked) return true;
    return false;
  }

  List<Player> eligiblePlayers(Nation n) {
    final ids = g.nationPlayers[n.id] ?? const [];
    return ids.map((id) => g.players[id]).whereType<Player>()
        .where((p) => eligible(p, n.id) && p.age(g.day) >= 16).toList();
  }

  /// AI squad selection: balanced 23 (26 for tournaments) by ability.
  void select(Nation n, {int size = 23}) {
    var pool = eligiblePlayers(n);
    if (pool.length < size) {
      _ensureDepth(n, size + 4 - pool.length);
      pool = eligiblePlayers(n);
    }
    double score(Player p) {
      var s = p.ca.toDouble() + p.reputation * 0.08 + (p.stats.avgRating - 6.6) * 4;
      if (p.injury != null) s -= p.injury!.daysLeft > 10 ? 200 : 15;
      if (p.age(g.day) <= 18) s -= 6;
      return s;
    }

    pool.sort((a, b) => score(b).compareTo(score(a)));
    final quota = size >= 26 ? [3, 9, 8, 6] : [3, 8, 7, 5];
    final picked = <Player>[];
    final counts = List<int>.filled(4, 0);
    for (final p in pool) {
      if (picked.length >= size) break;
      final line = p.pos.line;
      if (counts[line] >= quota[line]) continue;
      if (p.injury != null && p.injury!.daysLeft > 10) continue;
      picked.add(p);
      counts[line]++;
    }
    for (final p in pool) {
      if (picked.length >= size) break;
      if (!picked.contains(p) && (p.injury == null)) picked.add(p);
    }
    n.ntSquad = picked.map((p) => p.id).toList();
  }

  /// Small football nations get home-based amateur players so that every
  /// national team can field a squad.
  void _ensureDepth(Nation n, int count) {
    final r = g.rngFor(n.id, 404);
    const positions = [Pos.gk, Pos.dc, Pos.dc, Pos.dr, Pos.dl, Pos.dm, Pos.mc, Pos.mc, Pos.mr, Pos.ml, Pos.amc, Pos.st, Pos.st];
    for (var i = 0; i < count; i++) {
      final ca = (18 + n.ntBase * 0.9 + r.gaussian(0, 9)).round().clamp(10, 120);
      final p = people.player(g: g, nation: n, pos: positions[i % positions.length], ca: ca,
          age: r.range(19, 32), r: r);
      p.status = 5;
      p.freeSinceDay = g.day;
      g.addPlayer(p);
    }
  }

  void selectAll({bool force = false, int size = 23}) {
    for (final n in g.nations) {
      if (n.ntManagerId == -2 && !force && n.ntSquad.isNotEmpty) continue;
      select(n, size: size);
    }
  }

  /// Daily: squads are named ten days before each window and before
  /// tournaments; vacancies are filled.
  void daily() {
    final windows = CompetitionEngine.windowDays(g.year);
    final soon = windows.any((d) => d - g.day == 10);
    if (soon) {
      for (final n in g.nations) {
        if (n.ntManagerId == -2) {
          if (n.ntSquad.isEmpty) select(n);
          _userReminder(n);
          continue;
        }
        select(n);
      }
      _callUpNotices();
    }
    for (final c in sim.intl.tournaments) {
      if (c.config['state'] == 'finals' && c.startDay - g.day == 12) {
        for (final id in c.participants) {
          final n = g.nations[id];
          if (n.ntManagerId == -2) {
            _userReminder(n);
          } else {
            select(n, size: 26);
          }
        }
      }
    }
    // Vacant national team jobs.
    for (final n in g.nations) {
      if (n.ntManagerId == -1) _appointAi(n);
    }
  }

  void _userReminder(Nation n) {
    g.addMessage(MsgCat.competition, 'Squad selection for ${n.name}',
        'International fixtures are approaching. Review your ${n.name} squad selection.',
        priority: 1, action: 'ntsquad');
  }

  void _callUpNotices() {
    final uc = g.userClub;
    if (uc == null) return;
    final called = <String>[];
    for (final p in g.squadOf(uc.id)) {
      for (final nid in [p.nationId, p.nation2]) {
        if (nid < 0) continue;
        if (g.nations[nid].ntSquad.contains(p.id)) called.add('${p.name} (${g.nations[nid].name})');
      }
    }
    if (called.isNotEmpty) {
      g.addMessage(MsgCat.competition, 'International call-ups',
          'The following players have been called up: ${called.join(', ')}.');
    }
  }

  void _appointAi(Nation n) {
    final candidates = g.staff.values.where((s) =>
        s.role == StaffRole.manager && s.clubId < 0 && s.nationalTeamId < 0).toList();
    if (candidates.isEmpty) return;
    candidates.sort((a, b) {
      double sc(Staff s) => s.reputation - (s.reputation - n.ntBase).abs() * 0.6 + (s.nationId == n.id ? 15 : 0);
      return sc(b).compareTo(sc(a));
    });
    final s = candidates.first;
    s.nationalTeamId = n.id;
    s.expiry = g.day + 365 * 2;
    n.ntManagerId = s.id;
    n.ntTactic = n.ntTactic.copy()..formation = s.formation;
    n.ntTactic.applyStyle(s.style);
    n.ntTactic.resetRoles();
  }

  /// Leadership and ability decide the captain.
  Player? captainOf(Nation n) {
    final squad = n.ntSquad.map((id) => g.players[id]).whereType<Player>().toList();
    if (squad.isEmpty) return null;
    squad.sort((a, b) => (b.attrs[A.leadership] * 3 + b.caps * 0.1 + b.ca / 10)
        .compareTo(a.attrs[A.leadership] * 3 + a.caps * 0.1 + a.ca / 10));
    return squad.first;
  }

  double strength(Nation n) {
    final squad = n.ntSquad.map((id) => g.players[id]).whereType<Player>().toList()
      ..sort((a, b) => b.ca.compareTo(a.ca));
    if (squad.isEmpty) return 0;
    final top = squad.take(11);
    return top.map((p) => p.ca).reduce((a, b) => a + b) / math.min(11, squad.length);
  }
}
