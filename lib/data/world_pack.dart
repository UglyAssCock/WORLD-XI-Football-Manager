import 'dart:convert';

/// Reads a text asset (Flutter rootBundle in the app, File in tests).
typedef AssetReader = Future<String> Function(String path);

class NationDef {
  String code, name, confed, pools;
  double strength, nt;
  int month;
  List<String> cities;
  NationDef(this.code, this.name, this.confed, this.strength, this.nt, this.pools, this.month, this.cities);
  Map<String, dynamic> toJson() => {'code': code, 'name': name, 'confed': confed,
        'strength': strength, 'nt': nt, 'pools': pools, 'month': month, 'cities': cities};
}

class LeagueDef {
  String code, name;
  int tier, clubs, legs, auto, playoff, releg, foreign;
  bool relPlayoff, ext;
  double rep;
  LeagueDef(this.code, this.tier, this.name, this.clubs, this.legs, this.auto,
      this.playoff, this.releg, this.relPlayoff, this.ext, this.foreign, this.rep);
  Map<String, dynamic> toJson() => {'code': code, 'tier': tier, 'name': name,
        'clubs': clubs, 'legs': legs, 'autoPromoted': auto, 'playoffTeams': playoff,
        'relegated': releg, 'relegationPlayoff': relPlayoff, 'extended': ext,
        'foreignLimit': foreign, 'reputation': rep};
}

class CupDef {
  String code, name, superName;
  int tiers;
  CupDef(this.code, this.name, this.superName, this.tiers);
}

class ClubCompDef {
  String confed, key, name, short, format;
  int tier, size, direct, month, swissMatches;
  List<int> bands;
  double rep, prize;
  ClubCompDef(this.confed, this.key, this.name, this.short, this.tier, this.size,
      this.format, this.bands, this.direct, this.month, this.rep, this.prize, this.swissMatches);
}

class SuperDef {
  String confed, key, name, a, b;
  int month;
  SuperDef(this.confed, this.key, this.name, this.a, this.b, this.month);
}

class WorldClubDef {
  String key, name;
  int period, first, month, size;
  Map<String, int> slots;
  double rep, prize;
  WorldClubDef(this.key, this.name, this.period, this.first, this.month, this.size, this.slots, this.rep, this.prize);
}

class NationCompDef {
  String key, name, confed, qual;
  int period, first, month, size, qualYears, qualMonth;
  Map<String, int> slots;
  double rep;
  NationCompDef(this.key, this.name, this.confed, this.period, this.first,
      this.month, this.size, this.qual, this.qualYears, this.qualMonth, this.slots, this.rep);
}

/// Optional club definitions supplied by a database pack (real or community data).
class ClubDef {
  String name, nation, city, stadium;
  int tier, capacity, founded;
  double reputation;
  int color1, color2;
  ClubDef(this.name, this.nation, this.city, this.tier, this.reputation, this.stadium,
      this.capacity, this.founded, this.color1, this.color2);
}

/// Optional player definitions supplied by a database pack.
class PlayerDef {
  String first, last, nation, club, position;
  int birthYear, ca, pa;
  Map<String, int> attributes;
  PlayerDef(this.first, this.last, this.nation, this.club, this.position,
      this.birthYear, this.ca, this.pa, this.attributes);
}

class WorldPack {
  WorldPack();
  String id = 'open_world';
  String name = 'World XI Open World';
  String version = '1.0.0';
  int formatVersion = 1;
  String license = 'Original generated content (World XI project).';
  List<NationDef> nations = [];
  List<LeagueDef> leagues = [];
  List<CupDef> cups = [];
  List<ClubCompDef> clubComps = [];
  List<SuperDef> supers = [];
  List<WorldClubDef> worldClub = [];
  List<NationCompDef> nationComps = [];
  Map<String, List<List<String>>> names = {}; // pool -> [first, last]
  List<ClubDef> clubs = [];
  List<PlayerDef> players = [];
  bool fictional = false;

  static const currentFormat = 1;

  static List<String> _lines(String s) => s
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();

  static List<int> parseBands(String s) {
    final out = <int>[];
    for (final part in s.split(',')) {
      if (part.contains('*')) {
        final p = part.split('*');
        final v = int.parse(p[0]);
        final n = int.parse(p[1]);
        for (var i = 0; i < n; i++) {
          out.add(v);
        }
      } else if (part.isNotEmpty) {
        out.add(int.parse(part));
      }
    }
    return out;
  }

  static Map<String, int> parseSlots(String s) {
    final m = <String, int>{};
    for (final part in s.split(',')) {
      final p = part.split(':');
      if (p.length == 2) m[p[0]] = int.parse(p[1]);
    }
    return m;
  }

  /// Loads the built-in Open World database from text assets.
  static Future<WorldPack> loadBuiltIn(AssetReader read, {String dir = 'assets/db/open_world'}) async {
    final pack = WorldPack();
    for (final l in _lines(await read('$dir/nations.txt'))) {
      final p = l.split('|');
      pack.nations.add(NationDef(p[0], p[1], p[2], double.parse(p[3]),
          double.parse(p[4]), p[5], int.parse(p[6]), p[7].split(',').map((e) => e.trim()).toList()));
    }
    for (final l in _lines(await read('$dir/leagues.txt'))) {
      final p = l.split('|');
      pack.leagues.add(LeagueDef(p[0], int.parse(p[1]), p[2], int.parse(p[3]),
          int.parse(p[4]), int.parse(p[5]), int.parse(p[6]), int.parse(p[7]),
          p[8] == '1', p[9] == '1', int.parse(p[10]), double.parse(p[11])));
    }
    for (final l in _lines(await read('$dir/cups.txt'))) {
      final p = l.split('|');
      pack.cups.add(CupDef(p[0], p[1], p[2], int.parse(p[3])));
    }
    for (final l in _lines(await read('$dir/competitions.txt'))) {
      final p = l.split('|');
      switch (p[0]) {
        case 'CLUB':
          pack.clubComps.add(ClubCompDef(p[1], p[2], p[3], p[4], int.parse(p[5]),
              int.parse(p[6]), p[7], parseBands(p[8]), int.parse(p[9]),
              int.parse(p[10]), double.parse(p[11]), double.parse(p[12]) * 1e6,
              int.parse(p[13])));
          break;
        case 'SUPER':
          pack.supers.add(SuperDef(p[1], p[2], p[3], p[4], p[5], int.parse(p[6])));
          break;
        case 'WORLDCLUB':
          pack.worldClub.add(WorldClubDef(p[1], p[2], int.parse(p[3]), int.parse(p[4]),
              int.parse(p[5]), int.parse(p[6]), parseSlots(p[7]), double.parse(p[8]),
              double.parse(p[9]) * 1e6));
          break;
        case 'NATION':
          pack.nationComps.add(NationCompDef(p[1], p[2], p[3], int.parse(p[4]),
              int.parse(p[5]), int.parse(p[6]), int.parse(p[7]), p[8],
              int.parse(p[9]), int.parse(p[10]), parseSlots(p[11]), double.parse(p[12])));
          break;
      }
    }
    for (final l in _lines(await read('$dir/names.txt'))) {
      final p = l.split('|');
      pack.names[p[0]] = [p[1].split(','), p[2].split(',')];
    }
    return pack;
  }

  /// Validates a pack. Returns a list of human-readable problems (empty = valid).
  List<String> validate() {
    final errors = <String>[];
    if (formatVersion > currentFormat) {
      errors.add('Pack format $formatVersion is newer than supported ($currentFormat).');
    }
    if (nations.isEmpty) errors.add('Pack defines no nations.');
    final codes = <String>{};
    const confeds = {'UEFA', 'CONMEBOL', 'CONCACAF', 'CAF', 'AFC', 'OFC'};
    for (final n in nations) {
      if (!codes.add(n.code)) errors.add('Duplicate nation code ${n.code}.');
      if (!confeds.contains(n.confed)) errors.add('Nation ${n.code} has unknown confederation ${n.confed}.');
      if (n.strength < 1 || n.strength > 100) errors.add('Nation ${n.code} strength out of range.');
      if (n.cities.isEmpty) errors.add('Nation ${n.code} has no cities.');
      if (n.month < 1 || n.month > 12) errors.add('Nation ${n.code} has invalid season month.');
      for (final pool in n.pools.split(',')) {
        final key = pool.split(':')[0];
        if (!names.containsKey(key)) errors.add('Nation ${n.code} uses missing name pool "$key".');
      }
    }
    final tiers = <String, Set<int>>{};
    for (final l in leagues) {
      if (!codes.contains(l.code)) errors.add('League ${l.name} references unknown nation ${l.code}.');
      if (l.clubs < 4 || l.clubs > 40) errors.add('League ${l.name} has invalid club count ${l.clubs}.');
      if (l.legs < 1 || l.legs > 4) errors.add('League ${l.name} has invalid number of legs.');
      if (l.auto + l.playoff + l.releg >= l.clubs) errors.add('League ${l.name} moves too many clubs.');
      if (!(tiers.putIfAbsent(l.code, () => {})).add(l.tier)) errors.add('Duplicate tier ${l.tier} for ${l.code}.');
    }
    tiers.forEach((code, t) {
      final sorted = t.toList()..sort();
      for (var i = 0; i < sorted.length; i++) {
        if (sorted[i] != i + 1) {
          errors.add('Nation $code league tiers are not contiguous from 1.');
          break;
        }
      }
    });
    for (final c in clubs) {
      if (!codes.contains(c.nation)) errors.add('Club ${c.name} references unknown nation ${c.nation}.');
      if (c.reputation < 0 || c.reputation > 100) errors.add('Club ${c.name} reputation out of range.');
    }
    for (final p in players) {
      if (p.ca < 1 || p.ca > 200 || p.pa < 1 || p.pa > 200) errors.add('Player ${p.first} ${p.last} has abilities out of range.');
      for (final v in p.attributes.values) {
        if (v < 1 || v > 20) {
          errors.add('Player ${p.first} ${p.last} has an attribute outside 1-20.');
          break;
        }
      }
    }
    return errors;
  }

  /// Applies a JSON database pack on top of this pack (overlay) and returns
  /// the list of validation errors. Nothing is changed when errors are found.
  List<String> applyJsonPack(String jsonText) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(jsonText) as Map<String, dynamic>;
    } catch (e) {
      return ['The file is not valid JSON: $e'];
    }
    if (j['format'] != 'worldxi-pack') return ['Missing "format": "worldxi-pack" header.'];
    final copy = WorldPack.fromJson(toJson());
    try {
      copy.formatVersion = (j['formatVersion'] ?? 1) as int;
      copy.id = (j['id'] ?? 'custom') as String;
      copy.name = (j['name'] ?? 'Custom database') as String;
      copy.version = (j['version'] ?? '1.0') as String;
      copy.license = (j['license'] ?? 'Unspecified') as String;
      if (j['names'] is Map) {
        (j['names'] as Map).forEach((k, v) {
          copy.names[k as String] = [
            ((v as Map)['first'] as List).cast<String>(),
            (v['last'] as List).cast<String>()
          ];
        });
      }
      for (final n in (j['nations'] ?? []) as List) {
        final m = n as Map;
        final def = NationDef(m['code'], m['name'], m['confed'],
            (m['strength'] as num).toDouble(), (m['nt'] as num? ?? m['strength'] as num).toDouble(),
            m['pools'] ?? 'en', m['month'] ?? 8, (m['cities'] as List).cast<String>());
        copy.nations.removeWhere((x) => x.code == def.code);
        copy.nations.add(def);
      }
      final leagueNations = <String>{};
      for (final l in (j['leagues'] ?? []) as List) {
        leagueNations.add((l as Map)['code']);
      }
      copy.leagues.removeWhere((l) => leagueNations.contains(l.code));
      for (final l in (j['leagues'] ?? []) as List) {
        final m = l as Map;
        copy.leagues.add(LeagueDef(m['code'], m['tier'], m['name'], m['clubs'],
            m['legs'] ?? 2, m['autoPromoted'] ?? 0, m['playoffTeams'] ?? 0,
            m['relegated'] ?? 0, m['relegationPlayoff'] == true, m['extended'] == true,
            m['foreignLimit'] ?? -1, (m['reputation'] as num? ?? 50).toDouble()));
      }
      for (final c in (j['clubs'] ?? []) as List) {
        final m = c as Map;
        copy.clubs.add(ClubDef(m['name'], m['nation'], m['city'] ?? m['name'],
            m['tier'] ?? 1, (m['reputation'] as num? ?? 40).toDouble(),
            m['stadium'] ?? '${m['name']} Stadium', m['capacity'] ?? 10000,
            m['founded'] ?? 1920, m['color1'] ?? 0xFF1E88E5, m['color2'] ?? 0xFFFFFFFF));
      }
      for (final p in (j['players'] ?? []) as List) {
        final m = p as Map;
        copy.players.add(PlayerDef(m['first'] ?? '', m['last'], m['nation'],
            m['club'] ?? '', m['position'] ?? 'MC', m['birthYear'] ?? 2000,
            m['ca'] ?? 80, m['pa'] ?? (m['ca'] ?? 80),
            ((m['attributes'] ?? {}) as Map).map((k, v) => MapEntry(k as String, v as int))));
      }
    } catch (e) {
      return ['Pack structure error: $e'];
    }
    final errors = copy.validate();
    if (errors.isNotEmpty) return errors;
    _copyFrom(copy);
    return [];
  }

  void _copyFrom(WorldPack o) {
    id = o.id; name = o.name; version = o.version; formatVersion = o.formatVersion;
    license = o.license; nations = o.nations; leagues = o.leagues; cups = o.cups;
    clubComps = o.clubComps; supers = o.supers; worldClub = o.worldClub;
    nationComps = o.nationComps; names = o.names; clubs = o.clubs; players = o.players;
  }

  Map<String, dynamic> toJson() => {
        'format': 'worldxi-pack', 'formatVersion': formatVersion, 'id': id,
        'name': name, 'version': version, 'license': license,
        'nations': nations.map((n) => n.toJson()).toList(),
        'leagues': leagues.map((l) => l.toJson()).toList(),
        'names': names.map((k, v) => MapEntry(k, {'first': v[0], 'last': v[1]})),
        '_internal': {
          'cups': cups.map((c) => [c.code, c.name, c.superName, c.tiers]).toList(),
          'clubComps': clubComps.map((c) => [c.confed, c.key, c.name, c.short, c.tier, c.size, c.format, c.bands, c.direct, c.month, c.rep, c.prize, c.swissMatches]).toList(),
          'supers': supers.map((s) => [s.confed, s.key, s.name, s.a, s.b, s.month]).toList(),
          'worldClub': worldClub.map((w) => [w.key, w.name, w.period, w.first, w.month, w.size, w.slots, w.rep, w.prize]).toList(),
          'nationComps': nationComps.map((n) => [n.key, n.name, n.confed, n.period, n.first, n.month, n.size, n.qual, n.qualYears, n.qualMonth, n.slots, n.rep]).toList(),
        },
      };

  String toJsonString() => jsonEncode(toJson());
  static WorldPack fromJsonString(String s) => WorldPack.fromJson(jsonDecode(s) as Map<String, dynamic>);

  factory WorldPack.fromJson(Map<String, dynamic> j) {
    final p = WorldPack();
    p.id = j['id']; p.name = j['name']; p.version = j['version'];
    p.formatVersion = j['formatVersion']; p.license = j['license'];
    for (final n in j['nations'] as List) {
      final m = n as Map;
      p.nations.add(NationDef(m['code'], m['name'], m['confed'],
          (m['strength'] as num).toDouble(), (m['nt'] as num).toDouble(),
          m['pools'], m['month'], (m['cities'] as List).cast<String>().toList()));
    }
    for (final l in j['leagues'] as List) {
      final m = l as Map;
      p.leagues.add(LeagueDef(m['code'], m['tier'], m['name'], m['clubs'], m['legs'],
          m['autoPromoted'], m['playoffTeams'], m['relegated'], m['relegationPlayoff'],
          m['extended'], m['foreignLimit'], (m['reputation'] as num).toDouble()));
    }
    (j['names'] as Map).forEach((k, v) {
      p.names[k] = [((v as Map)['first'] as List).cast<String>().toList(), (v['last'] as List).cast<String>().toList()];
    });
    final i = j['_internal'] as Map?;
    if (i != null) {
      for (final c in i['cups'] as List) {
        p.cups.add(CupDef(c[0], c[1], c[2], c[3]));
      }
      for (final c in i['clubComps'] as List) {
        p.clubComps.add(ClubCompDef(c[0], c[1], c[2], c[3], c[4], c[5], c[6],
            (c[7] as List).cast<int>(), c[8], c[9], (c[10] as num).toDouble(),
            (c[11] as num).toDouble(), c[12]));
      }
      for (final s in i['supers'] as List) {
        p.supers.add(SuperDef(s[0], s[1], s[2], s[3], s[4], s[5]));
      }
      for (final w in i['worldClub'] as List) {
        p.worldClub.add(WorldClubDef(w[0], w[1], w[2], w[3], w[4], w[5],
            (w[6] as Map).cast<String, int>(), (w[7] as num).toDouble(), (w[8] as num).toDouble()));
      }
      for (final n in i['nationComps'] as List) {
        p.nationComps.add(NationCompDef(n[0], n[1], n[2], n[3], n[4], n[5], n[6],
            n[7], n[8], n[9], (n[10] as Map).cast<String, int>(), (n[11] as num).toDouble()));
      }
    }
    return p;
  }
}
