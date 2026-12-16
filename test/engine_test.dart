import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:world_xi/core/dates.dart';
import 'package:world_xi/core/rng.dart';
import 'package:world_xi/data/world_pack.dart';
import 'package:world_xi/engine/match/match_engine.dart';
import 'package:world_xi/engine/match/quick_sim.dart';
import 'package:world_xi/engine/match/team_sheet.dart';
import 'package:world_xi/engine/world/game_state.dart';
import 'package:world_xi/engine/world/world_generator.dart';
import 'package:world_xi/engine/world/world_sim.dart';
import 'package:world_xi/models/competition.dart';
import 'package:world_xi/models/misc.dart';
import 'package:world_xi/models/people.dart';
import 'package:world_xi/persistence/save_codec.dart';
import 'package:world_xi/persistence/save_store.dart';

import 'support/test_world.dart';

late GameState g;

bool _decodes(Uint8List b) {
  try {
    SaveCodec.decode(b);
    return true;
  } catch (_) {
    return false;
  }
}
late WorldSim sim;

List<int> topClubs(GameState g, String nationCode) {
  final n = g.nations.firstWhere((n) => n.code == nationCode);
  return g.comps[n.leagueIds.first]!.participants;
}

void main() {
  setUpAll(() async {
    final w = await makeWorld(seed: 3);
    g = w.$1;
    sim = w.$2;
    // Into the European season so leagues have fixtures and results.
    sim.simulateUntil(GameDate.fromYmd(2026, 9, 20));
  });

  group('data pack', () {
    test('built-in pack validates and covers every FIFA member association', () async {
      final pack = await loadPack();
      expect(pack.validate(), isEmpty);
      expect(pack.nations.length, greaterThanOrEqualTo(211));
      final codes = pack.nations.map((n) => n.code).toSet();
      expect(codes.length, pack.nations.length, reason: 'nation codes must be unique');
      for (final conf in ['UEFA', 'CAF', 'AFC', 'CONMEBOL', 'CONCACAF', 'OFC']) {
        expect(pack.nations.where((n) => n.confed == conf), isNotEmpty, reason: conf);
      }
    });

    test('JSON pack round-trips and overlays are validated', () async {
      final pack = await loadPack();
      final copy = WorldPack.fromJsonString(pack.toJsonString());
      expect(copy.nations.length, pack.nations.length);
      expect(copy.leagues.length, pack.leagues.length);
      expect(copy.applyJsonPack('{not json'), isNotEmpty);
    });
  });

  test('imported pack clubs and players appear in a new world', () async {
    final pack = WorldPack.fromJsonString((await loadPack()).toJsonString());
    final errs = pack.applyJsonPack('''{
      "format": "worldxi-pack", "name": "Test pack",
      "clubs": [{"name": "Example Town FC", "nation": "ENG", "tier": 1, "reputation": 80}],
      "players": [{"first": "Sam", "last": "Example", "nation": "ENG", "club": "Example Town FC",
                   "position": "ST", "birthYear": 2001, "ca": 150, "pa": 165,
                   "attributes": {"finishing": 18, "Long Shots": 15}}]
    }''');
    expect(errs, isEmpty);
    expect(pack.applyJsonPack('{"format": "worldxi-pack", "players": [{"last": "X", "nation": "ENG", "ca": 500}]}'), isNotEmpty);
    final gw = WorldGenerator(pack, NewGameOptions(seed: 4, dbSize: 0,
        settings: GameSettings()..applyDifficulty(1), manager: testManager())).generate();
    final club = gw.clubs.values.firstWhere((c) => c.name == 'Example Town FC');
    final p = gw.squadOf(club.id).firstWhere((p) => p.last == 'Example');
    expect(p.first, 'Sam');
    expect(p.attrs[0], 18);
    expect(p.pa, greaterThanOrEqualTo(p.ca));
  });

  group('rng', () {
    test('deterministic and derived streams differ', () {
      final a = Rng(42), b = Rng(42);
      for (var i = 0; i < 100; i++) {
        expect(a.nextInt(1000), b.nextInt(1000));
      }
      expect(Rng.derive(1, 2, 3, 4).nextInt(1 << 30), isNot(Rng.derive(1, 2, 3, 5).nextInt(1 << 30)));
    });
  });

  group('dates', () {
    test('addMonths handles negatives and year boundaries', () {
      final d = GameDate.fromYmd(2026, 1, 15);
      expect(GameDate.month(GameDate.addMonths(d, -1)), 12);
      expect(GameDate.year(GameDate.addMonths(d, -1)), 2025);
      expect(GameDate.month(GameDate.addMonths(d, 13)), 2);
      expect(GameDate.year(GameDate.addMonths(d, 13)), 2027);
    });
  });

  group('world generation', () {
    test('generates consistent world', () {
      expect(g.clubs.length, greaterThan(1000));
      expect(g.players.length, greaterThan(20000));
      for (final c in g.clubs.values.take(500)) {
        final squad = g.squadOf(c.id);
        expect(squad.length, greaterThanOrEqualTo(16), reason: c.name);
        expect(squad.where((p) => p.isGk), isNotEmpty, reason: '${c.name} has a goalkeeper');
      }
      for (final p in g.players.values.take(3000)) {
        expect(p.ca, inInclusiveRange(1, 200));
        expect(p.pa, greaterThanOrEqualTo(p.ca - 1));
        for (final a in p.attrs) {
          expect(a, inInclusiveRange(1, 20));
        }
      }
    });

    test('same seed gives the same world', () async {
      final (g2, _) = await makeWorld(seed: 3);
      final (g1, _) = await makeWorld(seed: 3);
      expect(g2.players.length, g1.players.length);
      final ids = g1.players.keys.take(50);
      for (final id in ids) {
        expect(g2.players[id]!.name, g1.players[id]!.name);
        expect(g2.players[id]!.ca, g1.players[id]!.ca);
      }
    });

    test('fictional database uses no real club names from the pack', () async {
      final (gf, _) = await makeWorld(seed: 5, fictional: true);
      final pack = await loadPack();
      final real = pack.clubs.map((c) => c.name).toSet();
      final overlap = gf.clubs.values.where((c) => real.contains(c.name)).length;
      expect(overlap, lessThan(gf.clubs.length * 0.02));
    });
  });

  group('match engine', () {
    TeamSheet sheet(int club) => Selector.select(g.squadOf(club), g.clubs[club]!.tactic, rotate: false);

    test('full match is deterministic for a seed', () {
      final ids = topClubs(g, 'ENG');
      MatchResult run() {
        final ctx = MatchContext(seed: 99, homeName: 'A', awayName: 'B');
        return MatchEngine(ctx, sheet(ids[0]), sheet(ids[1])).runToEnd();
      }

      final a = run(), b = run();
      expect(a.hg, b.hg);
      expect(a.ag, b.ag);
      expect(a.events.length, b.events.length);
      expect(a.statsH, b.statsH);
    });

    test('goal rate, home advantage and stats are realistic', () {
      final ids = topClubs(g, 'ESP');
      var goals = 0, home = 0, away = 0, draws = 0, n = 0;
      var shots = 0;
      for (var i = 0; i < ids.length; i++) {
        for (var j = 0; j < ids.length; j++) {
          if (i == j) continue;
          final ctx = MatchContext(seed: i * 100 + j, homeName: 'H', awayName: 'A');
          final r = MatchEngine(ctx, sheet(ids[i]), sheet(ids[j])).runToEnd();
          goals += r.hg + r.ag;
          shots += r.statsH[1] + r.statsA[1];
          if (r.hg > r.ag) {
            home++;
          } else if (r.hg < r.ag) {
            away++;
          } else {
            draws++;
          }
          expect(r.statsH[0] + r.statsA[0], inInclusiveRange(99, 101), reason: 'possession sums to 100');
          n++;
        }
      }
      final gpm = goals / n;
      expect(gpm, inInclusiveRange(2.0, 3.3));
      expect(home, greaterThan(away));
      expect(draws / n, inInclusiveRange(0.15, 0.38));
      expect(shots / n, inInclusiveRange(14, 36));
    });

    test('stronger team wins more often', () {
      final ids = [...topClubs(g, 'ENG')]..sort((a, b) => g.clubs[b]!.reputation.compareTo(g.clubs[a]!.reputation));
      final strong = ids.first, weak = ids.last;
      var sw = 0, ww = 0;
      for (var i = 0; i < 60; i++) {
        final ctx = MatchContext(seed: 1000 + i, homeName: 'S', awayName: 'W', neutral: true);
        final r = MatchEngine(ctx, sheet(strong), sheet(weak)).runToEnd();
        if (r.hg > r.ag) sw++;
        if (r.ag > r.hg) ww++;
      }
      expect(sw, greaterThan(ww * 2));
    });

    test('knockout matches always produce a winner', () {
      final ids = topClubs(g, 'ITA');
      for (var i = 0; i < 30; i++) {
        final ctx = MatchContext(seed: 500 + i, homeName: 'H', awayName: 'A', knockout: true);
        final r = MatchEngine(ctx, sheet(ids[0]), sheet(ids[0 + 1])).runToEnd();
        final level = r.hg == r.ag;
        if (level) {
          expect(r.pensH, greaterThanOrEqualTo(0));
          expect(r.pensH, isNot(r.pensA));
        }
      }
    });

    test('interactive match pauses at half-time and accepts substitutions', () {
      final ids = topClubs(g, 'GER');
      final hs = sheet(ids[0]), as = sheet(ids[1]);
      final e = MatchEngine(MatchContext(seed: 7, homeName: 'H', awayName: 'A'), hs, as, interactive: true);
      while (e.state == 'first') {
        e.step();
      }
      expect(e.state, 'ht');
      final out = e.home.onPitch.last.p.id;
      final inn = e.home.bench.first.id;
      expect(e.substitute(0, out, inn), isTrue);
      expect(e.home.subsUsed, 1);
      expect(e.teamTalk(0, 1, 14), isNotEmpty);
      e.resumeAfterHalfTime();
      final res = e.runToEnd();
      expect(e.finished, isTrue);
      expect(res.lines.any((l) => l.playerId == inn), isTrue);
    });

    test('quick sim is calibrated like the full engine', () {
      final ids = topClubs(g, 'FRA');
      var goals = 0, n = 0;
      final r = Rng(5);
      for (var i = 0; i < ids.length; i++) {
        for (var j = 0; j < ids.length; j++) {
          if (i == j) continue;
          final res = QuickSim.simulate(home: sheet(ids[i]), away: sheet(ids[j]), r: r);
          goals += res.hg + res.ag;
          n++;
        }
      }
      expect(goals / n, inInclusiveRange(2.0, 3.3));
    });
  });

  group('competitions', () {
    test('league tables follow the results', () {
      final eng = g.nations.firstWhere((n) => n.code == 'ENG');
      final c = g.comps[eng.leagueIds.first]!;
      final rows = c.stages.first.groups.first.rows.values.toList();
      final pts = rows.fold<int>(0, (a, r) => a + r.pts);
      final played = g.fixtures.values.where((f) => f.compId == c.id && f.played).toList();
      final draws = played.where((f) => f.hg == f.ag).length;
      expect(pts, (played.length - draws) * 3 + draws * 2);
      for (final r in rows) {
        expect(r.p, r.w + r.d + r.l);
        expect(r.pts, r.w * 3 + r.d - r.deduction);
      }
    });

    test('every league fixture pair plays the right number of times', () {
      final esp = g.nations.firstWhere((n) => n.code == 'ESP');
      final c = g.comps[esp.leagueIds.first]!;
      expect(c.active, isTrue);
      final fx = g.fixtures.values.where((f) => f.compId == c.id).toList();
      final n = c.participants.length;
      expect(fx.length, n * (n - 1) * (c.rules!.legs / 2));
      final pairs = <String>{};
      for (final f in fx) {
        pairs.add('${f.home}-${f.away}');
      }
      expect(pairs.length, fx.length, reason: 'no duplicate home/away pairing');
    });
  });

  group('transfers and contracts', () {
    test('agreed transfer moves player, money and records', () {
      final ids = topClubs(g, 'ENG');
      final buyer = g.clubs[ids[0]]!;
      final p = g.squadOf(ids[1]).first;
      final seller = g.clubs[ids[1]]!;
      final bb = buyer.balance, sb = seller.balance;
      final o = sim.market.makeOffer(p: p, buyer: buyer, fee: 5000000);
      sim.market.complete(o, Contract(wage: 50000, expiry: g.day + 365 * 4));
      expect(p.clubId, buyer.id);
      expect(buyer.balance, lessThan(bb));
      expect(seller.balance, greaterThan(sb));
      expect(p.transfers.last.fee, 5000000);
      expect(g.squadOf(buyer.id).contains(p), isTrue);
      expect(g.squadOf(seller.id).contains(p), isFalse);
    });

    test('asking price scales with ability', () {
      final ps = g.players.values.where((p) => p.clubId >= 0 && p.age(g.day) == 25).toList()..sort((a, b) => a.ca.compareTo(b.ca));
      expect(sim.market.askingPrice(ps.last), greaterThan(sim.market.askingPrice(ps.first)));
    });
  });

  group('development & medical', () {
    test('young high-potential players improve faster than veterans', () {
      final young = g.players.values.where((p) => p.age(g.day) <= 19 && p.pa - p.ca > 40).take(50).toList();
      final old = g.players.values.where((p) => p.age(g.day) >= 33).take(50).toList();
      final r = Rng(1);
      final dy = young.map((p) => sim.dev.monthlyDelta(p, g.clubs[p.clubId], r)).reduce((a, b) => a + b) / young.length;
      final dold = old.map((p) => sim.dev.monthlyDelta(p, g.clubs[p.clubId], r)).reduce((a, b) => a + b) / old.length;
      expect(dy, greaterThan(0));
      expect(dold, lessThan(dy));
    });

    test('injuries heal over time', () {
      final p = g.players.values.firstWhere((p) => p.clubId >= 0 && !p.injured);
      sim.medical.injure(p, forceSeverity: 0);
      expect(p.injured, isTrue);
      final days = p.injury!.daysLeft;
      for (var i = 0; i <= days + 2; i++) {
        sim.medical.tick(p, 1);
      }
      expect(p.injured, isFalse);
    });
  });

  group('save system', () {
    test('codec round-trips the full state and detects corruption', () {
      final bytes = SaveCodec.encode(g);
      final g2 = SaveCodec.decode(bytes);
      expect(g2.day, g.day);
      expect(g2.players.length, g.players.length);
      expect(g2.clubs.length, g.clubs.length);
      expect(g2.fixtures.length, g.fixtures.length);
      expect(SaveCodec.encode(g2), bytes, reason: 'stable re-encoding');
      final bad = Uint8List.fromList(bytes);
      bad[bad.length ~/ 2] ^= 0xFF;
      expect(() => SaveCodec.decode(bad), throwsA(isA<SaveFormatException>()));
      expect(() => SaveCodec.decode(Uint8List.fromList([1, 2, 3])), throwsA(isA<SaveFormatException>()));
    });

    test('store writes atomically, keeps a backup and recovers from it', () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('wxi');
      final store = SaveStore(databaseFactoryFfi, '${dir.path}/saves.db');
      final bytes = SaveCodec.encode(g);
      await store.write('slot1', bytes, SaveCodec.metaFor(g, 'slot1', size: bytes.length));
      await store.write('slot1', bytes, SaveCodec.metaFor(g, 'slot1', size: bytes.length));
      final list = await store.list(includeBackups: true);
      expect(list.map((m) => m.slot), containsAll(['slot1', 'slot1${SaveStore.backupSuffix}']));
      final (read, usedBackup) = await store.readVerified('slot1', _decodes);
      expect(usedBackup, isFalse);
      expect(read, bytes);
      // Corrupt the main slot: the backup must be used.
      final db = await store.db;
      await db.update('chunks', {'data': Uint8List.fromList([0, 1, 2])}, where: 'slot = ? AND idx = 0', whereArgs: ['slot1']);
      final (read2, usedBackup2) = await store.readVerified('slot1', _decodes);
      expect(usedBackup2, isTrue);
      expect(SaveCodec.decode(read2).day, g.day);
      await store.rename('slot1', 'Renamed');
      await store.delete('slot1');
      expect(await store.exists('slot1'), isFalse);
      await store.close();
      await dir.delete(recursive: true);
    });
  });

  group('season simulation', () {
    test('a full season produces champions, promotion and relegation', () async {
      final (g3, s3) = await makeWorld(seed: 21);
      final eng = g3.nations.firstWhere((n) => n.code == 'ENG');
      final top0 = g3.comps[eng.leagueIds.first]!.participants.toSet();
      final second0 = g3.comps[eng.leagueIds[1]]!.participants.toSet();
      final end = GameDate.fromYmd(2027, 7, 15);
      while (g3.day < end) {
        s3.advanceDay();
      }
      final top = g3.comps[eng.leagueIds.first]!;
      expect(top.history, isNotEmpty);
      final top1 = top.participants.toSet();
      expect(top1.length, top0.length, reason: 'division size preserved');
      final promoted = top1.difference(top0);
      expect(promoted, isNotEmpty);
      expect(promoted.every(second0.contains), isTrue, reason: 'promoted clubs came from tier 2');
      final cup = g3.comps[eng.cupId]!;
      expect(cup.history, isNotEmpty);
      final cl = g3.comps.values.firstWhere((c) => c.kind == CompKind.continental && c.confed == 'UEFA' && c.tier == 1);
      expect(cl.history, isNotEmpty, reason: 'top continental competition completed');
      // No fixture left behind in the past.
      expect(g3.fixtures.values.where((f) => !f.played && f.day < g3.day), isEmpty);
      // Inbox and news have been produced.
      expect(g3.news, isNotEmpty);
      expect(g3.awards, isNotEmpty);
    }, timeout: const Timeout(Duration(minutes: 10)));
  });

  group('career', () {
    test('user can take a job, gets fixtures and messages', () {
      final c = g.clubs[topClubs(g, 'NED').first]!;
      sim.careers.acceptJob(c.id);
      expect(g.manager.clubId, c.id);
      expect(c.managerId, -2);
      expect(g.inbox.where((m) => m.title.startsWith('Welcome')), isNotEmpty);
      expect(sim.nextUserFixture(), isNotNull);
    });

    test('job applications are answered', () {
      final c = sim.careers.vacancies().firstOrNull;
      if (c == null) return;
      sim.careers.applyForJob(c.id);
      final before = g.inbox.length;
      for (var i = 0; i < 12; i++) {
        sim.advanceDay();
      }
      expect(g.inbox.length, greaterThan(before));
    });
  });

  test('new-game options create a custom club', () async {
    final (gc, _) = await makeWorld(seed: 9, createClub: CreateClubSpec(
        name: 'Testville FC', shortName: 'Testville', nationId: (await loadPack()).nations.indexWhere((n) => n.code == 'ENG'),
        city: 'Testville', color1: 0xFF112233, color2: 0xFFFFFFFF, badgeShape: 1, stadium: 'Test Park',
        capacity: 12000, reputation: 40, tier: 2, balance: 5000000));
    final id = int.parse(gc.records['createdClub']!);
    final c = gc.clubs[id]!;
    expect(c.userCreated, isTrue);
    expect(gc.squadOf(id).length, greaterThanOrEqualTo(18));
    expect(gc.comps[c.leagueId], isNotNull);
    expect(WorldGenerator.careerStart, greaterThan(gc.day));
  });
}
