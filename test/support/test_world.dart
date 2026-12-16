import 'dart:io';
import 'dart:typed_data';

import 'package:world_xi/data/world_pack.dart';
import 'package:world_xi/engine/world/game_state.dart';
import 'package:world_xi/engine/world/world_generator.dart';
import 'package:world_xi/engine/world/world_sim.dart';
import 'package:world_xi/models/misc.dart';
import 'package:world_xi/models/people.dart';

WorldPack? _cached;

Future<WorldPack> loadPack() async {
  return _cached ??= await WorldPack.loadBuiltIn((path) async => File(path).readAsString());
}

UserManager testManager() => UserManager(
      first: 'Test', last: 'Manager', nationId: 0, birthDay: 0,
      attrs: Uint8List.fromList(List.filled(10, 12)), reputation: 30);

/// Generates a world and returns it with its simulator, ready at world start.
Future<(GameState, WorldSim)> makeWorld({int seed = 7, int dbSize = 0, bool fictional = false,
    CreateClubSpec? createClub}) async {
  final pack = await loadPack();
  final settings = GameSettings()..applyDifficulty(1);
  final gen = WorldGenerator(pack, NewGameOptions(seed: seed, dbSize: dbSize, fictional: fictional,
      settings: settings, manager: testManager(), createClub: createClub));
  final g = gen.generate();
  final sim = WorldSim(g);
  sim.initNewWorld();
  return (g, sim);
}
