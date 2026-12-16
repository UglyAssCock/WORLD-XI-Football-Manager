// Six seasons of the whole world. Checks that the simulation stays sound:
// population, abilities, squads, finances, competitions and saves.
import 'package:flutter_test/flutter_test.dart';
import 'package:world_xi/core/dates.dart';
import 'package:world_xi/models/competition.dart';
import 'package:world_xi/persistence/save_codec.dart';

import 'support/test_world.dart';

void main() {
  test('six seasons of world simulation stay balanced', () async {
    final (g, sim) = await makeWorld(seed: 7);
    final players0 = g.players.length;
    double best11(int club) {
      final s = g.squadOf(club).map((p) => p.ca).toList()..sort();
      return s.reversed.take(11).fold(0, (a, b) => a + b) / 11;
    }

    final eng = g.nations.firstWhere((n) => n.code == 'ENG');
    for (var y = 2026; y < 2032; y++) {
      final end = GameDate.fromYmd(y + 1, 1, 1);
      while (g.day < end) {
        sim.advanceDay();
      }
      final top = g.comps[eng.leagueIds.first]!;
      final levels = top.participants.map(best11).toList()..sort();
      final squads = g.clubs.values.map((c) => g.squadOf(c.id).length).toList()..sort();
      final balances = g.clubs.values.map((c) => c.balance).toList()..sort();
      print('$y: players ${g.players.length} top-flight best XI ${levels.first.round()}-${levels.last.round()} '
          'squad median ${squads[squads.length ~/ 2]} balance median ${balances[balances.length ~/ 2]}');
      // Population and abilities stay within sensible bounds.
      expect(g.players.length, inInclusiveRange(players0 * 0.85, players0 * 1.2));
      expect(levels.last, inInclusiveRange(140, 200));
      expect(levels.first, greaterThan(110));
      expect(squads[squads.length ~/ 2], inInclusiveRange(18, 32));
      expect(balances[balances.length ~/ 2], greaterThan(0));
      // Nothing is left unplayed in the past.
      expect(g.fixtures.values.where((f) => !f.played && f.day < g.day - 1), isEmpty);
    }
    // Every competition family produced winners.
    for (final kind in [CompKind.league, CompKind.cup, CompKind.continental, CompKind.worldClub, CompKind.international]) {
      expect(g.comps.values.where((c) => c.kind == kind && c.history.any((h) => h.season >= 2026)), isNotEmpty, reason: '$kind');
    }
    final wc = g.comps.values.firstWhere((c) => c.key == 'wc');
    expect(wc.history.any((h) => h.season == 2030), isTrue, reason: '2030 World Cup played');
    // A long save still round-trips.
    final g2 = SaveCodec.decode(SaveCodec.encode(g));
    expect(g2.players.length, g.players.length);
    expect(g2.day, g.day);
  }, timeout: const Timeout(Duration(minutes: 40)));
}
