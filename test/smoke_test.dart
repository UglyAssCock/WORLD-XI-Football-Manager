import 'package:flutter_test/flutter_test.dart';
import 'package:world_xi/core/dates.dart';
import 'package:world_xi/models/competition.dart';

import 'support/test_world.dart';

void main() {
  test('smoke: simulate 18 months', () async {
    final sw = Stopwatch()..start();
    final (g, sim) = await makeWorld(dbSize: 0);
    print('generated: clubs ${g.clubs.length} players ${g.players.length} comps ${g.comps.length} in ${sw.elapsedMilliseconds}ms');
    sw.reset();
    final end = GameDate.fromYmd(2027, 7, 1);
    var lastMonth = -1;
    while (g.day < end) {
      sim.advanceDay();
      final m = GameDate.month(g.day);
      if (m != lastMonth) {
        lastMonth = m;
        final played = g.fixtures.values.where((f) => f.played).length;
        print('${GameDate.format(g.day)} t=${sw.elapsedMilliseconds}ms played=$played players=${g.players.length} fixtures=${g.fixtures.length}');
      }
    }
    var goals = 0, matches = 0;
    for (final f in g.fixtures.values) {
      if (!f.played) continue;
      final c = g.comps[f.compId];
      if (c?.kind != CompKind.league) continue;
      goals += f.hg + f.ag;
      matches++;
    }
    print('league goals/match ${(goals / matches).toStringAsFixed(2)} over $matches');
    for (final c in g.comps.values.where((c) => c.kind == CompKind.continental || c.kind == CompKind.international)) {
      print('${c.name}: season ${c.season} stage ${c.stageIndex}/${c.stages.length} finished=${c.finished} winner=${c.winnerId >= 0 ? g.compTeamName(c, c.winnerId) : '-'} hist=${c.history.length}');
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
