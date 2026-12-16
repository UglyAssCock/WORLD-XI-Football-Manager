import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

import '../engine/world/game_state.dart';
import '../models/competition.dart';
import '../models/misc.dart';
import '../models/people.dart';
import '../models/world.dart';

/// Thrown when a save cannot be decoded (corruption, wrong format, newer version).
class SaveFormatException implements Exception {
  final String message;
  SaveFormatException(this.message);
  @override
  String toString() => 'SaveFormatException: $message';
}

/// Summary information shown in the load screen without decoding the world.
class SaveMeta {
  final String slot;
  final String name;
  final int version;
  final int day;
  final String managerName;
  final String teamName;
  final String mode;
  final int updatedMs;
  final int sizeBytes;
  SaveMeta({required this.slot, required this.name, required this.version, required this.day,
      required this.managerName, required this.teamName, required this.mode,
      required this.updatedMs, this.sizeBytes = 0});

  Map<String, dynamic> toJson() => {
        'slot': slot, 'name': name, 'v': version, 'day': day, 'mgr': managerName,
        'team': teamName, 'mode': mode, 'upd': updatedMs, 'size': sizeBytes,
      };
  factory SaveMeta.fromJson(Map<String, dynamic> j) => SaveMeta(
      slot: j['slot'], name: j['name'], version: j['v'], day: j['day'], managerName: j['mgr'],
      teamName: j['team'], mode: j['mode'], updatedMs: j['upd'], sizeBytes: j['size'] ?? 0);
}

/// Serialises a whole career to compact gzip-compressed JSON with a CRC32
/// checksum, and back. Old save versions are migrated on load.
class SaveCodec {
  static const magic = 'WXI1';

  static SaveMeta metaFor(GameState g, String slot, {int size = 0}) {
    final team = g.userClub?.name ?? (g.userNation?.name ?? 'Unemployed');
    return SaveMeta(slot: slot, name: g.saveName, version: GameState.saveVersion, day: g.day,
        managerName: g.manager.name, teamName: team, mode: g.settings.mode.label,
        updatedMs: DateTime.now().millisecondsSinceEpoch, sizeBytes: size);
  }

  static Map<String, dynamic> toJson(GameState g) => {
        'version': GameState.saveVersion,
        'seed': g.seed,
        'day': g.day,
        'saveName': g.saveName,
        'packName': g.packName,
        'settings': g.settings.toJson(),
        'manager': g.manager.toJson(),
        'nations': g.nations.map((n) => n.toJson()).toList(),
        'clubs': g.clubs.values.map((c) => c.toJson()).toList(),
        'players': g.players.values.map((p) => p.toJson()).toList(),
        'staff': g.staff.values.map((s) => s.toJson()).toList(),
        'comps': g.comps.values.map((c) => c.toJson()).toList(),
        'fixtures': g.fixtures.values.map((f) => f.toJson()).toList(),
        'retired': g.retired.map((r) => r.toJson()).toList(),
        'inbox': g.inbox.map((m) => m.toJson()).toList(),
        'news': g.news.map((n) => n.toJson()).toList(),
        'offers': g.offers.map((o) => o.toJson()).toList(),
        'payments': g.payments.map((p) => p.toJson()).toList(),
        'sellOns': g.sellOns.map((s) => s.toJson()).toList(),
        'scoutJobs': g.scoutJobs.map((s) => s.toJson()).toList(),
        'knowledge': g.knowledge.entries.expand((e) => [e.key, e.value]).toList(),
        'scoutReports': g.scoutReports.map((s) => s.toJson()).toList(),
        'awards': g.awards.map((a) => a.toJson()).toList(),
        'reports': g.reports.values.map((r) => r.toJson()).toList(),
        'training': g.training.toJson(),
        'shortlist': g.shortlist,
        'appliedJobs': g.appliedJobs,
        'records': g.records,
        'nextId': g.nextId,
        'startDay': g.startDay,
        'log': g.log,
        'tutorialDone': g.tutorialDone,
        'namePools': g.namePools,
      };

  static GameState fromJson(Map<String, dynamic> j) {
    var version = j['version'] as int? ?? 0;
    if (version > GameState.saveVersion) {
      throw SaveFormatException('This save was created by a newer version of the game (v$version).');
    }
    j = migrate(j, version);
    version = GameState.saveVersion;
    final g = GameState(seed: j['seed'], day: j['day'],
        settings: GameSettings.fromJson(j['settings']), manager: UserManager.fromJson(j['manager']));
    g.saveName = j['saveName'];
    g.packName = j['packName'];
    g.nations = (j['nations'] as List).map((e) => Nation.fromJson(e)).toList();
    for (final e in j['clubs'] as List) {
      final c = Club.fromJson(e);
      g.clubs[c.id] = c;
    }
    for (final e in j['players'] as List) {
      final p = Player.fromJson(e);
      g.players[p.id] = p;
    }
    for (final e in j['staff'] as List) {
      final s = Staff.fromJson(e);
      g.staff[s.id] = s;
    }
    for (final e in j['comps'] as List) {
      final c = Competition.fromJson(e);
      g.comps[c.id] = c;
    }
    for (final e in j['fixtures'] as List) {
      final f = Fixture.fromJson(e);
      g.fixtures[f.id] = f;
    }
    g.retired = (j['retired'] as List).map((e) => RetiredPlayer.fromJson(e)).toList();
    g.inbox = (j['inbox'] as List).map((e) => Message.fromJson(e)).toList();
    g.news = (j['news'] as List).map((e) => NewsItem.fromJson(e)).toList();
    g.offers = (j['offers'] as List).map((e) => TransferOffer.fromJson(e)).toList();
    g.payments = (j['payments'] as List).map((e) => Payment.fromJson(e)).toList();
    g.sellOns = (j['sellOns'] as List).map((e) => SellOn.fromJson(e)).toList();
    g.scoutJobs = (j['scoutJobs'] as List).map((e) => ScoutAssignment.fromJson(e)).toList();
    final kn = (j['knowledge'] as List).cast<int>();
    for (var i = 0; i + 1 < kn.length; i += 2) {
      g.knowledge[kn[i]] = kn[i + 1];
    }
    g.scoutReports = (j['scoutReports'] as List).map((e) => ScoutReport.fromJson(e)).toList();
    g.awards = (j['awards'] as List).map((e) => AwardRecord.fromJson(e)).toList();
    for (final e in j['reports'] as List) {
      final r = MatchReport.fromJson(e);
      g.reports[r.fixtureId] = r;
    }
    g.training = TrainingPlan.fromJson(j['training']);
    g.shortlist = (j['shortlist'] as List).cast<int>().toList();
    g.appliedJobs = (j['appliedJobs'] as List).cast<int>().toList();
    g.records = Map<String, String>.from(j['records'] as Map);
    g.nextId = j['nextId'];
    g.startDay = j['startDay'];
    g.log = (j['log'] as List).cast<String>().toList();
    g.tutorialDone = j['tutorialDone'] == true;
    final np = j['namePools'] as Map;
    g.namePools = np.map((k, v) => MapEntry(k as String,
        (v as List).map((l) => (l as List).cast<String>().toList()).toList()));
    g.rebuildIndexes();
    validate(g);
    return g;
  }

  /// Upgrades older save formats to the current one.
  static Map<String, dynamic> migrate(Map<String, dynamic> j, int from) {
    // Version 1 is the first public format; future migrations go here, e.g.
    // if (from < 2) { ...add new fields with defaults... }
    return j;
  }

  /// Structural integrity checks; repairs what can be repaired safely.
  static void validate(GameState g) {
    if (g.nations.isEmpty || g.clubs.isEmpty) throw SaveFormatException('Save contains no world data.');
    for (final p in g.players.values) {
      if (p.clubId >= 0 && !g.clubs.containsKey(p.clubId)) {
        p.clubId = -1;
      }
      if (p.nationId < 0 || p.nationId >= g.nations.length) throw SaveFormatException('Invalid nationality for player ${p.id}.');
    }
    for (final c in g.clubs.values) {
      if (c.nationId < 0 || c.nationId >= g.nations.length) throw SaveFormatException('Invalid nation for club ${c.id}.');
      if (c.managerId >= 0 && !g.staff.containsKey(c.managerId)) c.managerId = -1;
    }
    final maxId = [
      ...g.players.keys, ...g.clubs.keys, ...g.staff.keys, ...g.comps.keys, ...g.fixtures.keys
    ].fold(0, (a, b) => a > b ? a : b);
    if (g.nextId <= maxId) g.nextId = maxId + 1;
    if (g.manager.clubId >= 0 && !g.clubs.containsKey(g.manager.clubId)) g.manager.clubId = -1;
  }

  /// Encodes to bytes: magic + crc32 (4 bytes, big endian) + gzip(json).
  static Uint8List encode(GameState g) {
    final json = utf8.encode(jsonEncode(toJson(g)));
    final gz = GZipCodec(level: 6).encode(json);
    final crc = getCrc32(gz);
    final out = BytesBuilder(copy: false);
    out.add(ascii.encode(magic));
    out.add([(crc >> 24) & 0xff, (crc >> 16) & 0xff, (crc >> 8) & 0xff, crc & 0xff]);
    out.add(gz);
    return out.toBytes();
  }

  static GameState decode(Uint8List bytes) {
    if (bytes.length < 9 || ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != magic) {
      throw SaveFormatException('Not a World XI save file.');
    }
    final crc = (bytes[4] << 24) | (bytes[5] << 16) | (bytes[6] << 8) | bytes[7];
    final gz = Uint8List.sublistView(bytes, 8);
    if (getCrc32(gz) != crc) throw SaveFormatException('Checksum mismatch: the save is damaged.');
    final List<int> raw;
    try {
      raw = GZipCodec().decode(gz);
    } catch (e) {
      throw SaveFormatException('Could not decompress save: $e');
    }
    final Object? j;
    try {
      j = jsonDecode(utf8.decode(raw));
    } catch (e) {
      throw SaveFormatException('Could not parse save: $e');
    }
    if (j is! Map<String, dynamic>) throw SaveFormatException('Unexpected save structure.');
    return fromJson(j);
  }
}
