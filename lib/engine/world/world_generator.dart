import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/dates.dart';
import '../../core/rng.dart';
import '../../data/world_pack.dart';
import '../../models/attributes.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import '../../models/world.dart';
import '../systems/economy.dart';
import 'game_state.dart';
import 'people_factory.dart';

/// Specification for a user-created club (Create-a-Club mode).
class CreateClubSpec {
  String name;
  String shortName;
  int nationId;
  String city;
  int color1, color2;
  int badgeShape;
  String stadium;
  int capacity;
  double reputation;
  int tier;
  int balance;
  int squadQuality; // 0 weak, 1 average, 2 strong for the division
  int boardExpectation; // 0 patient, 1 normal, 2 demanding
  CreateClubSpec({required this.name, required this.shortName, required this.nationId,
      required this.city, required this.color1, required this.color2,
      this.badgeShape = 0, required this.stadium, required this.capacity,
      required this.reputation, required this.tier, required this.balance,
      this.squadQuality = 1, this.boardExpectation = 1});
}

class NewGameOptions {
  int seed;
  int dbSize; // 0 compact, 1 standard, 2 large
  bool fictional;
  GameSettings settings;
  UserManager manager;
  CreateClubSpec? createClub;
  NewGameOptions({required this.seed, required this.dbSize, this.fictional = false,
      required this.settings, required this.manager, this.createClub});
}

/// Builds a complete football world from a [WorldPack].
class WorldGenerator {
  final WorldPack pack;
  final NewGameOptions opt;
  late GameState g;
  late Rng r;
  late PeopleFactory people;
  final Map<String, Nation> byCode = {};
  final Map<String, List<Nation>> byConfed = {};

  WorldGenerator(this.pack, this.opt);

  /// Game world starts on 1 January 2026; calendar-year leagues are
  /// simulated up to the career start date by the world simulator.
  static final int worldStart = GameDate.fromYmd(2026, 1, 1);
  static final int careerStart = GameDate.fromYmd(2026, 7, 1);

  GameState generate() {
    r = Rng(opt.seed);
    g = GameState(seed: opt.seed, day: worldStart, settings: opt.settings, manager: opt.manager);
    g.settings.dbSize = opt.dbSize;
    g.packName = pack.name;
    people = PeopleFactory(pack.names);
    g.namePools = pack.names;
    _nations();
    _leaguesAndClubs();
    _createUserClub();
    _packPlayers();
    _nationalTeams();
    _freeAgentsAndStaffPool();
    _continental();
    g.rebuildIndexes();
    return g;
  }

  // ---------------------------------------------------------------- nations
  void _nations() {
    var id = 0;
    for (final d in pack.nations) {
      var name = d.name;
      var cities = List<String>.from(d.cities);
      if (opt.fictional) {
        name = _fantasyName(r, 2, 3);
        cities = [for (var i = 0; i < math.max(6, cities.length); i++) _fantasyName(r, 2, 3)];
      }
      final n = Nation(
        id: id++, code: d.code, name: name, confed: d.confed,
        clubStrength: d.strength, ntBase: d.nt, namePools: d.pools,
        seasonMonth: d.month, cities: cities, elo: 1000 + d.nt * 10,
        youthRating: (3 + d.strength / 7 + d.nt / 20 + r.gaussian(0, 1.5)).round().clamp(1, 20),
      );
      g.nations.add(n);
      byCode[n.code] = n;
      (byConfed[n.confed] ??= []).add(n);
    }
  }

  static const _syll = ['ar', 'bel', 'cor', 'dan', 'el', 'fir', 'gal', 'hon',
    'is', 'jor', 'kal', 'lum', 'mar', 'nor', 'ost', 'pra', 'quin', 'ros',
    'sel', 'tar', 'ul', 'var', 'wen', 'xan', 'yor', 'zel', 'ba', 'do', 'ka',
    'li', 'mo', 'ne', 'ri', 'sa', 'tu', 'vo'];

  String _fantasyName(Rng r, int minS, int maxS) {
    final n = r.range(minS, maxS);
    final b = StringBuffer();
    for (var i = 0; i < n; i++) {
      b.write(r.pick(_syll));
    }
    final s = b.toString();
    return s[0].toUpperCase() + s.substring(1);
  }

  // ---------------------------------------------------------------- leagues
  List<LeagueDef> _tiersFor(Nation n) {
    var defs = pack.leagues.where((l) => l.code == n.code).toList()
      ..sort((a, b) => a.tier.compareTo(b.tier));
    final s = n.clubStrength;
    final pool = n.namePools.split(',')[0].split(':')[0];
    if (defs.isEmpty) {
      final names = _templateNames(pool);
      if (s >= 45) {
        defs = [
          LeagueDef(n.code, 1, names[0], 16, 2, 0, 0, 2, false, false, 5, s),
          LeagueDef(n.code, 2, names[1], 16, 2, 2, 0, 0, false, false, 5, s * 0.62),
        ];
      } else if (s >= 25) {
        defs = [
          LeagueDef(n.code, 1, names[0], 14, 2, 0, 0, 2, false, false, 5, s),
          LeagueDef(n.code, 2, names[1], 12, 2, 2, 0, 0, false, true, 5, s * 0.6),
        ];
      } else if (s >= 12) {
        defs = [LeagueDef(n.code, 1, names[0], 12, 2, 0, 0, 0, false, false, -1, s)];
        if (opt.dbSize == 2) {
          defs[0].releg = 2;
          defs.add(LeagueDef(n.code, 2, names[1], 10, 2, 2, 0, 0, false, true, -1, s * 0.6));
        }
      } else {
        defs = [LeagueDef(n.code, 1, names[0], s < 6 ? 8 : 10, s < 6 ? 4 : 3, 0, 0, 0, false, false, -1, s)];
      }
    }
    // Database size filter.
    int maxTiers;
    if (opt.dbSize == 0) {
      maxTiers = s >= 75 ? 2 : 1;
      defs = defs.take(maxTiers).toList();
    } else if (opt.dbSize == 1) {
      final kept = <LeagueDef>[];
      for (final d in defs) {
        if (d.ext) break;
        kept.add(d);
      }
      defs = kept;
    }
    // Copy so that adjustments never touch the pack.
    defs = defs.map((d) => LeagueDef(d.code, d.tier, d.name, d.clubs, d.legs, d.auto,
        d.playoff, d.releg, d.relPlayoff, d.ext, d.foreign, d.rep)).toList();
    // Consistency: relegations must match promotions from the tier below.
    for (var i = 0; i < defs.length; i++) {
      if (i == defs.length - 1) {
        defs[i].releg = 0;
        defs[i].relPlayoff = false;
      } else {
        final below = defs[i + 1];
        final promoted = below.auto + (below.playoff > 0 && !defs[i].relPlayoff ? 1 : 0);
        if (defs[i].relPlayoff) {
          defs[i].releg = below.auto;
        } else {
          defs[i].releg = promoted;
        }
      }
      if (i == 0) {
        defs[i].auto = 0;
        defs[i].playoff = 0;
      }
    }
    return defs;
  }

  List<String> _templateNames(String pool) {
    switch (pool) {
      case 'fr': case 'fwa': return ['Ligue 1', 'Ligue 2'];
      case 'es': case 'la': return ['Primera División', 'Segunda División'];
      case 'pt': case 'br': case 'lusaf': return ['Primeira Liga', 'Segunda Liga'];
      case 'de': return ['Bundesliga', '2. Liga'];
      case 'it': return ['Serie A', 'Serie B'];
      case 'nl': return ['Eredivisie', 'Eerste Divisie'];
      case 'arm': return ['Ligue Professionnelle 1', 'Ligue 2'];
      case 'ar': return ['Pro League', 'First Division'];
      case 'nord': return ['Premier Division', 'First Division'];
      case 'slav': case 'yu': case 'balt': case 'cas': return ['Premier League', 'First League'];
      default: return ['Premier League', 'First Division'];
    }
  }

  static const _blocked = {
    'manchester united', 'manchester city', 'newcastle united', 'leeds united',
    'sheffield united', 'norwich city', 'leicester city', 'bristol city',
    'stoke city', 'hull city', 'coventry city', 'birmingham city',
    'exeter city', 'lincoln city', 'bradford city', 'carlisle united',
    'oxford united', 'cambridge united', 'southend united', 'peterborough united',
    'rotherham united', 'scunthorpe united', 'hartlepool united', 'colchester united',
    'ipswich town', 'luton town', 'swindon town', 'northampton town',
    'huddersfield town', 'grimsby town', 'mansfield town', 'shrewsbury town',
    'derby county', 'stockport county', 'blackburn rovers', 'bristol rovers',
    'tranmere rovers', 'doncaster rovers', 'wolverhampton wanderers',
    'bolton wanderers', 'wycombe wanderers', 'west bromwich albion',
    'burton albion', 'charlton athletic', 'oldham athletic', 'wigan athletic',
    'liverpool fc', 'chelsea fc', 'fulham fc', 'brentford fc', 'watford fc',
    'reading fc', 'millwall fc', 'everton fc', 'burnley fc', 'barnsley fc',
    'afc bournemouth', 'afc wimbledon', 'york city', 'chester fc', 'salford city',
    'real madrid', 'atlético madrid', 'real zaragoza', 'real valladolid',
    'real oviedo', 'real murcia', 'real jaén', 'real ávila', 'valencia cf',
    'villarreal cf', 'girona fc', 'getafe cf', 'málaga cf', 'elche cf',
    'cádiz cf', 'ud almería', 'ud las palmas', 'cd leganés', 'sd eibar',
    'sd huesca', 'cd castellón', 'burgos cf', 'cd mirandés', 'cd lugo',
    'cf fuenlabrada', 'ud ibiza', 'racing ferrol', 'cd badajoz', 'córdoba cf',
    'granada cf', 'cd teruel', 'cd toledo', 'cd guadalajara', 'ud melilla',
    'cd ourense', 'cf talavera', 'deportivo a coruña', 'racing santander',
    'ud salamanca', 'sd logroñés', 'cd tenerife', 'sevilla fc', 'celta vigo',
    'vfb stuttgart', 'sc freiburg', 'fc augsburg', 'vfl wolfsburg', 'vfl bochum',
    'sv darmstadt', '1. fc heidenheim', '1. fc kaiserslautern', '1. fc magdeburg',
    'fc ingolstadt', 'sv sandhausen', 'sc paderborn', 'fortuna düsseldorf',
    'eintracht frankfurt', 'eintracht braunschweig', 'borussia dortmund',
    'borussia mönchengladbach', 'sv elversberg', 'sc verl', 'vfl osnabrück',
    'spvgg unterhaching', 'alemannia aachen', 'kickers offenbach',
    '1. fc saarbrücken', 'sv meppen', 'vfb lübeck', 'vfb oldenburg', 'sv werder bremen',
    'ac milan', 'us lecce', 'ac monza', 'spezia calcio', 'parma calcio',
    'ac pisa', 'cagliari calcio', 'empoli fc', 'frosinone calcio',
    'sassuolo calcio', 'brescia calcio', 'modena fc', 'palermo fc',
    'ascoli calcio', 'pescara calcio', 'us catanzaro', 'fc crotone',
    'ternana calcio', 'benevento calcio', 'pordenone calcio', 'novara calcio',
    'bologna fc', 'genoa calcio', 'como calcio', 'us salernitana', 'ac perugia',
    'olympique marseille', 'olympique lyon', 'stade rennes', 'stade reims',
    'stade brest', 'fc nantes', 'rc lens', 'rc strasbourg', 'as saint-étienne',
    'fc lorient', 'aj auxerre', 'fc metz', 'sc bastia', 'fc sochaux',
    'toulouse fc', 'paris fc', 'en avant guingamp', 'as nancy', 'valenciennes fc',
    'amiens sc', 'fc annecy', 'us quevilly', 'pau fc', 'us concarneau',
    'us orléans', 'fc versailles', 'fc martigues', 'us créteil', 'fc rouen',
    'as cannes', 'fc mulhouse', 'le havre ac', 'montpellier hsc',
    'sc braga', 'fc porto', 'gd chaves', 'fc arouca', 'fc famalicão',
    'fc vizela', 'gd estoril', 'cd tondela', 'fc penafiel', 'sc covilhã',
    'cd mafra', 'fc paços de ferreira', 'união de leiria', 'desportivo de chaves',
    'fc utrecht', 'fc groningen', 'fc emmen', 'fc volendam', 'fc den bosch',
    'fc dordrecht', 'sc heerenveen', 'sparta rotterdam', 'fc eindhoven',
    'royal antwerp', 'kv mechelen', 'kv kortrijk',
  };

  static const Map<String, List<String>> _patterns = {
    'en': ['{c} United', '{c} City', '{c} Town', '{c} Athletic', '{c} Rovers', '{c} Wanderers', '{c} Albion', '{c} County', 'AFC {c}', '{c} FC', '{c} Harriers', '{c} Borough', 'Real {c}', '{c} Sporting'],
    'es': ['CD {c}', 'Real {c}', '{c} CF', 'UD {c}', 'SD {c}', 'Racing {c}', 'Atlético {c}', 'CF {c}', 'Deportivo {c}', 'Club {c}', 'Unión {c}'],
    'la': ['Club {c}', 'Deportivo {c}', 'Atlético {c}', 'Sportivo {c}', 'Unión {c}', 'Real {c}', 'Independiente {c}', 'Racing de {c}', 'Defensores de {c}', 'Deportes {c}', 'Club Social {c}'],
    'br': ['EC {c}', 'SC {c}', '{c} FC', 'Atlético {c}', 'América de {c}', 'Grêmio {c}', 'Esporte Clube {c}', 'Clube {c}', 'Ferroviário {c}', 'Operário {c}', 'Guarani de {c}'],
    'pt': ['SC {c}', 'FC {c}', 'GD {c}', 'CD {c}', 'União de {c}', 'Desportivo de {c}', 'Académico de {c}', 'Atlético de {c}'],
    'lusaf': ['Petro de {c}', 'Desportivo de {c}', 'Sporting de {c}', 'Progresso {c}', 'Atlético {c}', 'FC {c}'],
    'fr': ['FC {c}', 'AS {c}', 'Olympique {c}', 'Stade {c}', 'RC {c}', 'US {c}', 'SC {c}', '{c} FC', 'AJ {c}', 'Entente {c}', 'Racing {c}'],
    'it': ['AC {c}', 'US {c}', '{c} Calcio', 'SS {c}', 'FC {c}', 'AS {c}', 'Unione {c}', 'Virtus {c}', 'Polisportiva {c}', 'Real {c}'],
    'de': ['SV {c}', 'FC {c}', '1. FC {c}', 'VfB {c}', 'VfL {c}', 'TSV {c}', 'SC {c}', 'Borussia {c}', 'Eintracht {c}', 'Fortuna {c}', 'Alemannia {c}', 'Kickers {c}', 'SpVgg {c}', 'Union {c}'],
    'nl': ['FC {c}', 'SC {c}', '{c} Boys', 'VV {c}', 'Go Ahead {c}', 'SV {c}', 'Sparta {c}', 'KV {c}', 'Royal {c}', 'Sporting {c}'],
    'nord': ['{c} IF', '{c} FF', '{c} BK', 'IFK {c}', '{c} IK', 'FC {c}', '{c} SK', '{c} IL', '{c} FK'],
    'slav': ['FC {c}', 'Dynamo {c}', 'Lokomotiv {c}', 'Torpedo {c}', 'Spartak {c}', 'Metallurg {c}', 'Avangard {c}', 'Zvezda {c}', 'Sokol {c}', 'Khimik {c}', 'Rotor {c}', 'Neftekhimik {c}'],
    'yu': ['FK {c}', 'NK {c}', 'HNK {c}', 'Radnički {c}', 'Sloboda {c}', 'Mladost {c}', 'Borac {c}', 'Sloga {c}', 'Jedinstvo {c}', 'Rudar {c}'],
    'wsl': ['KS {c}', 'Polonia {c}', 'Odra {c}', 'Górnik {c}', 'Stal {c}', 'Ruch {c}', 'FK {c}', 'SK {c}', 'Slovan {c}', 'Baník {c}', 'Dukla {c}', 'MFK {c}'],
    'hu': ['{c} FC', '{c} TE', '{c} VSC', '{c} ETO', '{c} SE', 'Vasas {c}', '{c} Haladás'],
    'ro': ['FC {c}', 'CS {c}', 'Universitatea {c}', 'Petrolul {c}', 'Rapid {c}', 'Gloria {c}', 'Sportul {c}', 'Concordia {c}', 'Metalul {c}'],
    'gr': ['AO {c}', 'AE {c}', 'PAS {c}', 'Ethnikos {c}', 'Apollon {c}', 'Iraklis {c}', 'Doxa {c}', 'Asteras {c}', '{c} FC'],
    'tr': ['{c}spor', '{c} FK', '{c} Belediyespor', '{c} Gençlik', '{c} İdman Yurdu', '{c} Gücü', 'Yeni {c}spor'],
    'cauc': ['FC {c}', 'Dinamo {c}', 'Torpedo {c}', 'Spartaki {c}', 'Shirak {c}', 'Ararat {c}', 'Mertskhali {c}'],
    'balt': ['FK {c}', '{c} JK', 'FC {c}', 'SK {c}', '{c} United', 'Spartaks {c}'],
    'arm': ['MC {c}', 'USM {c}', 'JS {c}', 'CR {c}', 'ES {c}', 'NA {c}', 'ASM {c}', 'CS {c}', 'Wydad {c}', 'Ittihad {c}', 'Olympique {c}', 'Chabab {c}', 'Mouloudia {c}', 'Union Sportive {c}', 'Stade {c}', 'Avenir Sportif {c}', 'Nadi {c}'],
    'ar': ['Al-Ittihad {c}', 'Al-Shorta {c}', 'Al-Ahli {c}', 'Al-Nasr {c}', 'Al-Shabab {c}', 'Al-Wahda {c}', 'Al-Taawoun {c}', 'Al-Ansar {c}', 'Al-Najma {c}', 'Al-Qadisiya {c}', '{c} SC', '{c} Club', 'Al-Jazira {c}'],
    'ir': ['{c} FC', 'Esteghlal {c}', 'Paykan {c}', 'Mes {c}', 'Foolad {c}', 'Sanat Naft {c}', 'Aluminium {c}', 'Malavan {c}', 'Shahrdari {c}'],
    'waf': ['{c} United', '{c} Stars', '{c} Rangers', '{c} Pillars', '{c} Sharks', '{c} Hearts', '{c} Warriors', '{c} Tornadoes', '{c} Lions', '{c} City', '{c} Bees', '{c} Rovers'],
    'fwa': ['AS {c}', 'Stade {c}', 'US {c}', 'Jeunesse {c}', 'Racing Club {c}', 'Union Sportive {c}', 'Olympique {c}', 'Étoile {c}', 'Renaissance {c}', 'Daring Club {c}', 'Espoir {c}'],
    'eaf': ['{c} FC', '{c} Stars', '{c} United', '{c} City', '{c} Sports Club', '{c} Leopards', '{c} Rangers', 'Young {c}', '{c} Police', '{c} Prisons'],
    'saf': ['{c} Arrows', '{c} Stars', '{c} City', '{c} United', '{c} Swallows', '{c} Galaxy', '{c} Dynamos', '{c} Highlanders', '{c} Leopards', '{c} Rovers'],
    'sas': ['{c} FC', '{c} United', '{c} City', '{c} Tigers', '{c} Warriors', '{c} Strikers', 'Real {c}', 'Sporting {c}', '{c} Heroes'],
    'cn': ['{c} FC', '{c} City', '{c} Dragons', '{c} Tigers', '{c} Phoenix', '{c} Eagles', '{c} Thunder', '{c} Victory'],
    'jp': ['{c} FC', 'FC {c}', '{c} Stella', '{c} Vento', '{c} Grande', '{c} Fuoco', '{c} Azzurri', '{c} Celeste', '{c} Sol', '{c} Arco'],
    'kr': ['{c} FC', '{c} United', '{c} City', '{c} Dragons', '{c} Citizen', '{c} Eagles', '{c} Phoenix', '{c} Tigers'],
    'sea': ['PS {c}', 'Persatuan {c}', '{c} FC', '{c} United', '{c} City', '{c} Warriors', '{c} Raiders'],
    'th': ['{c} FC', '{c} United', '{c} City', '{c} Warriors', '{c} Lions'],
    'vn': ['{c} FC', 'Cong An {c}', '{c} City', '{c} United', 'Song {c}'],
    'cas': ['FC {c}', '{c} FK', 'Neftchi {c}', 'Navbahor {c}', 'Lokomotiv {c}', 'Dinamo {c}', 'Shakhter {c}', 'Energetik {c}'],
    'pac': ['{c} FC', '{c} United', '{c} City', '{c} Stars', '{c} Rangers', '{c} Warriors', 'AS {c}', '{c} Sharks'],
    'car': ['{c} FC', '{c} United', '{c} City', '{c} Stars', '{c} Strikers', '{c} Rangers', '{c} Warriors', '{c} Rovers', '{c} Tigers'],
    'il': ['Hapoel {c}', 'Maccabi {c}', 'Beitar {c}', 'Bnei {c}', 'Ironi {c}', 'Sektzia {c}', 'Hakoah {c}'],
    'alb': ['KF {c}', 'FK {c}', 'KS {c}', 'Besa {c}', 'Flamurtari {c}', 'Drita {c}', 'Ballkani {c}'],
  };

  static const _palette = [
    [0xFFD32F2F, 0xFFFFFFFF], [0xFF1565C0, 0xFFFFFFFF], [0xFF2E7D32, 0xFFFFFFFF],
    [0xFFFFFFFF, 0xFF212121], [0xFF212121, 0xFFFFFFFF], [0xFFFBC02D, 0xFF212121],
    [0xFF6A1B9A, 0xFFFFFFFF], [0xFF0D47A1, 0xFFFFEB3B], [0xFFC62828, 0xFF1565C0],
    [0xFFE65100, 0xFF212121], [0xFF00838F, 0xFFFFFFFF], [0xFF8D1B3D, 0xFF64B5F6],
    [0xFF1B5E20, 0xFFFFEB3B], [0xFF4FC3F7, 0xFFFFFFFF], [0xFFB71C1C, 0xFF212121],
    [0xFF283593, 0xFFE53935], [0xFFFF8F00, 0xFF0D47A1], [0xFF37474F, 0xFFFFD54F],
  ];

  String _clubName(Nation n, String city, Set<String> used, Rng r) {
    final pool = n.namePools.split(',')[0].split(':')[0];
    final pats = _patterns[pool] ?? _patterns['en']!;
    for (var attempt = 0; attempt < 40; attempt++) {
      final name = r.pick(pats).replaceAll('{c}', city);
      if (used.contains(name)) continue;
      if (_blocked.contains(name.toLowerCase())) continue;
      used.add(name);
      return name;
    }
    var i = 2;
    while (used.contains('$city $i')) {
      i++;
    }
    final name = '$city ${['Athletic', 'Sporting', 'Club'][i % 3]} $i';
    used.add(name);
    return name;
  }

  String _stadiumName(Nation n, String city, String clubName, Rng r) {
    final pool = n.namePools.split(',')[0].split(':')[0];
    final opts = switch (pool) {
      'es' || 'la' => ['Estadio $city', 'Estadio Municipal de $city', 'Campo de $city', 'Estadio Nuevo $city'],
      'fr' || 'fwa' || 'arm' => ['Stade de $city', 'Stade Municipal de $city', 'Stade du Parc $city'],
      'pt' || 'br' || 'lusaf' => ['Estádio de $city', 'Estádio Municipal $city', 'Arena $city'],
      'it' => ['Stadio $city', 'Stadio Comunale $city', 'Stadio Nuovo $city'],
      'de' => ['$city Arena', 'Stadion $city', 'Sportpark $city', 'Waldstadion $city'],
      _ => ['$city Stadium', '$city Park', '$city Arena', '$city Ground', 'Municipal Stadium $city'],
    };
    return r.pick(opts);
  }

  void _leaguesAndClubs() {
    for (final n in g.nations) {
      final defs = _tiersFor(n);
      final usedNames = <String>{};
      final packClubs = pack.clubs.where((c) => c.nation == n.code).toList();
      var cityIdx = 0;
      final cities = List<String>.from(n.cities);
      r.shuffle(cities);
      // Keep the first city (usually the capital / largest) favoured for top clubs.
      cities.remove(n.cities.first);
      cities.insert(0, n.cities.first);
      final sizes = defs.map((d) => d.clubs).toList();
      for (var ti = 0; ti < defs.length; ti++) {
        final d = defs[ti];
        final comp = Competition(
          id: g.newId(), key: 'lg_${n.code}_${d.tier}', name: d.name,
          shortName: d.name, kind: CompKind.league, nationId: n.id, tier: d.tier,
          reputation: d.rep,
          rules: LeagueRules(clubs: d.clubs, legs: d.legs, autoPromo: d.auto,
              playoffTeams: d.playoff, releg: d.releg, relPlayoff: d.relPlayoff,
              foreignLimit: d.foreign),
        );
        comp.calendarYear = n.calendarYear;
        g.comps[comp.id] = comp;
        n.leagueIds.add(comp.id);
        final spread = d.rep >= 80 ? 34.0 : (d.rep >= 50 ? 26.0 : 18.0);
        for (var i = 0; i < sizes[ti]; i++) {
          final rankFrac = sizes[ti] <= 1 ? 0.5 : i / (sizes[ti] - 1);
          var rep = (d.rep + spread * (0.55 - rankFrac) + r.gaussian(0, 3)).clamp(1.0, 100.0);
          final pc = packClubs.where((c) => c.tier == d.tier).toList();
          ClubDef? def;
          if (i < pc.length) def = pc[i];
          final city = def?.city ?? cities[cityIdx++ % cities.length];
          final name = def?.name ?? _clubName(n, city, usedNames, r);
          if (def != null) {
            usedNames.add(name);
            rep = def.reputation;
          }
          final club = _makeClub(n, comp, name, city, rep, d.tier, def);
          comp.participants.add(club.id);
        }
      }
      // Rivalries: same city clubs and the traditional top clubs.
      final nationClubs = g.clubs.values.where((c) => c.nationId == n.id).toList();
      for (final c in nationClubs) {
        for (final o in nationClubs) {
          if (o.id != c.id && o.city == c.city && !c.rivals.contains(o.id)) c.rivals.add(o.id);
        }
      }
      if (n.leagueIds.isNotEmpty) {
        final top = g.comps[n.leagueIds.first]!.participants.map((id) => g.clubs[id]!).toList()
          ..sort((a, b) => b.reputation.compareTo(a.reputation));
        for (var i = 0; i < math.min(3, top.length); i++) {
          for (var j = 0; j < math.min(3, top.length); j++) {
            if (i != j && !top[i].rivals.contains(top[j].id)) top[i].rivals.add(top[j].id);
          }
        }
      }
      // Domestic cup, super cup and play-off shells.
      final cupDef = pack.cups.where((c) => c.code == n.code).toList();
      n.cupName = cupDef.isNotEmpty ? cupDef.first.name : '${n.name} Cup';
      n.superCupName = cupDef.isNotEmpty ? cupDef.first.superName : '${n.name} Super Cup';
      final cup = Competition(id: g.newId(), key: 'cup_${n.code}', name: n.cupName,
          shortName: n.cupName, kind: CompKind.cup, nationId: n.id,
          reputation: (n.clubStrength * 0.8), prizePool: Economy.revenueFor(n.clubStrength) * 0.4,
          config: {'tiers': cupDef.isNotEmpty ? cupDef.first.tiers : 0});
      cup.calendarYear = n.calendarYear;
      g.comps[cup.id] = cup;
      n.cupId = cup.id;
      final sc = Competition(id: g.newId(), key: 'sc_${n.code}', name: n.superCupName,
          shortName: n.superCupName, kind: CompKind.superCup, nationId: n.id,
          reputation: n.clubStrength * 0.5, prizePool: Economy.revenueFor(n.clubStrength) * 0.05);
      sc.calendarYear = n.calendarYear;
      g.comps[sc.id] = sc;
      n.superCupId = sc.id;
    }
  }

  Club _makeClub(Nation n, Competition league, String name, String city,
      double rep, int tier, ClubDef? def) {
    final colors = _palette[r.nextInt(_palette.length)];
    final rev = Economy.revenueFor(rep);
    final ownerType = rep > 75 && r.chance(0.12)
        ? 3
        : rep > 55 && r.chance(0.3)
            ? 2
            : r.chance(0.5)
                ? 1
                : 0;
    final cap = def?.capacity ??
        (Economy.capacityFor(rep, 1.0) * (0.75 + r.nextDouble() * 0.5)).round();
    final club = Club(
      id: g.newId(), name: name,
      shortName: name.length > 14 ? name.split(' ').firstWhere((w) => w.length > 3, orElse: () => name) : name,
      nationId: n.id, city: city,
      founded: def?.founded ?? r.range(n.confed == 'UEFA' ? 1870 : 1900, 2005),
      color1: def?.color1 ?? colors[0], color2: def?.color2 ?? colors[1],
      reputation: rep,
      stadiumName: def?.stadium ?? _stadiumName(n, city, name, r),
      capacity: math.max(800, cap),
      training: (rep / 5.2 + r.gaussian(0, 1.5)).round().clamp(1, 20),
      youthFac: (rep / 5.5 + r.gaussian(0, 2)).round().clamp(1, 20),
      youthRecruit: (rep / 5.5 + r.gaussian(0, 2)).round().clamp(1, 20),
      medical: (rep / 5.4 + r.gaussian(0, 1.5)).round().clamp(1, 20),
      scouting: (rep / 5.4 + r.gaussian(0, 2)).round().clamp(1, 20),
      balance: (rev * (0.04 + r.nextDouble() * 0.3)).round(),
      ticketPrice: Economy.ticketPriceFor(rep),
      ownerType: ownerType,
      baseAttendance: 0,
    );
    club.badgeShape = r.nextInt(5);
    club.baseAttendance = (club.capacity * (0.45 + rep / 220 + r.nextDouble() * 0.1)).clamp(200, club.capacity).round();
    club.leagueId = league.id;
    club.sponsorAnnual = (rev * 0.22).round();
    club.sponsorExpiry = g.day + 365 * r.range(1, 4);
    club.transferBudget = (rev * (0.08 + r.nextDouble() * 0.12)).round();
    club.wageBudget = (Economy.wageBill(club) * 1.05).round();
    club.seasonTickets = (club.baseAttendance * 0.4).round();
    club.ownerName = ownerType == 0 ? 'Supporters Trust' : '${people.name(people.pickPool(n.namePools, r), r).join(' ')}';
    club.vision = r.nextInt(4);
    club.fanLoyalty = 45 + r.range(0, 45).toDouble();
    club.tactic = Tactic(formation: r.nextInt(formations.length));
    club.tactic.applyStyle(r.nextInt(styleNames.length));
    club.tactic.resetRoles();
    g.clubs[club.id] = club;
    _squad(club, n, tier);
    _staff(club, n);
    return club;
  }

  // ---------------------------------------------------------------- squads
  static const _template = [Pos.gk, Pos.gk, Pos.gk, Pos.dc, Pos.dc, Pos.dc,
    Pos.dc, Pos.dr, Pos.dr, Pos.dl, Pos.dl, Pos.dm, Pos.dm, Pos.mc, Pos.mc,
    Pos.mc, Pos.mr, Pos.ml, Pos.amr, Pos.aml, Pos.amc, Pos.st, Pos.st, Pos.st];
  static const _starterIdx = {0, 3, 4, 7, 9, 11, 13, 14, 18, 19, 21};

  List<Nation>? _foreignPool;
  List<double>? _foreignWeights;

  Nation _foreignNation(Nation home) {
    if (_foreignPool == null) {
      _foreignPool = g.nations;
      _foreignWeights = g.nations.map((n) => math.pow(n.ntBase / 10, 2.2).toDouble() + 0.3).toList();
    }
    for (var i = 0; i < 6; i++) {
      final n = _foreignPool![r.weighted(_foreignWeights!)];
      if (n.id == home.id) continue;
      if (n.confed == home.confed || r.chance(0.55)) return n;
    }
    return _foreignPool![r.weighted(_foreignWeights!)];
  }

  void _squad(Club club, Nation n, int tier) {
    final level = 28 + club.reputation * 1.38;
    final league = g.comps[club.leagueId]!;
    final foreignLimit = league.rules?.foreignLimit ?? -1;
    var foreignShare = 0.04 + n.clubStrength / 100 * 0.42 - (tier - 1) * 0.08;
    if (n.clubStrength < 15) foreignShare *= 0.4;
    var foreignCount = 0;
    final maxForeign = foreignLimit < 0 ? 99 : foreignLimit + 2;
    final size = tier <= 1 ? 24 : 22;
    final squad = <Player>[];
    final seasonEnd = _seasonEndAfter(n, g.day);
    for (var i = 0; i < size; i++) {
      final pos = _template[i % _template.length];
      final starter = _starterIdx.contains(i);
      var ca = (level + (starter ? 6 : -6) + r.gaussian(0, 9)).round();
      int age;
      if (i >= 22) {
        age = r.range(17, 20);
        ca -= 14;
      } else {
        age = (25.5 + r.gaussian(0, 4.2)).round().clamp(17, 37);
      }
      ca = ca.clamp(15, 195);
      final foreign = foreignCount < maxForeign && r.chance(foreignShare);
      final nat = foreign ? _foreignNation(n) : n;
      if (foreign) foreignCount++;
      final p = people.player(g: g, nation: nat, pos: pos, ca: ca, age: age, r: r, clubId: club.id);
      if (!foreign && r.chance(0.04)) {
        // Dual nationality via heritage.
        p.nation2 = _foreignNation(n).id;
      }
      p.joinedDay = g.day - r.range(0, 365 * 5);
      squad.add(p);
    }
    // Contracts scaled to the club's wage bill.
    final bill = Economy.wageBill(club);
    final wages = squad.map((p) => Economy.expectedWage(p, club.reputation, g.day).toDouble()).toList();
    final total = wages.fold(0.0, (a, b) => a + b);
    final scale = total > 0 ? bill * 0.92 / total : 1.0;
    squad.sort((a, b) => b.ca.compareTo(a.ca));
    for (var i = 0; i < squad.length; i++) {
      final p = squad[i];
      final age = p.age(g.day);
      final idx = squad.indexOf(p);
      final w = (Economy.expectedWage(p, club.reputation, g.day) * scale).round();
      final years = age > 31 ? r.range(1, 2) : r.range(1, 5);
      p.contract = Contract(
        wage: math.max(30, w), expiry: seasonEnd + 365 * (years - 1),
        type: club.reputation < 18 ? (club.reputation < 10 ? 3 : 2) : (age < 18 ? 1 : 0),
        squadRole: idx < 3 ? 0 : idx < 11 ? 1 : idx < 17 ? 2 : (age <= 20 ? 4 : 3),
        startDay: p.joinedDay,
      );
      if (club.reputation > 60 && r.chance(0.2)) {
        p.contract!.releaseClause = (Economy.value(p, g.day, leagueRep: league.reputation) * (2 + r.nextDouble() * 2)).round();
      }
      if (age <= 18 && p.ca < level - 12) p.squad = 2;
      g.players[p.id] = p;
      p.value = Economy.value(p, g.day, leagueRep: league.reputation);
    }
    _assignShirts(squad);
  }

  static void _assignShirts(List<Player> squad) {
    final used = <int>{};
    final pref = {Pos.gk: 1, Pos.dr: 2, Pos.dl: 3, Pos.dc: 5, Pos.dm: 6, Pos.mr: 7,
      Pos.amr: 7, Pos.mc: 8, Pos.st: 9, Pos.amc: 10, Pos.aml: 11, Pos.ml: 11};
    for (final p in squad) {
      var n = pref[p.pos] ?? 14;
      if (used.contains(n)) n = 12;
      while (used.contains(n)) {
        n++;
      }
      used.add(n);
      p.shirt = n;
    }
  }

  int _seasonEndAfter(Nation n, int day) {
    final y = GameDate.year(day);
    if (n.calendarYear) return GameDate.fromYmd(y, 12, 31);
    final end = GameDate.fromYmd(y, 6, 30);
    return end >= day ? end : GameDate.fromYmd(y + 1, 6, 30);
  }

  void _staff(Club club, Nation n) {
    final q = (club.reputation / 5.4 + 1.5).clamp(2.0, 19.0);
    final roles = <StaffRole>[StaffRole.manager, StaffRole.assistant, StaffRole.coach, StaffRole.physio, StaffRole.scout];
    if (club.reputation > 20) roles.addAll([StaffRole.gkCoach, StaffRole.fitnessCoach, StaffRole.youthCoach]);
    if (club.reputation > 35) roles.addAll([StaffRole.coach, StaffRole.doctor, StaffRole.scout]);
    if (club.reputation > 50) roles.addAll([StaffRole.sportsScientist, StaffRole.analyst, StaffRole.chiefScout, StaffRole.coach]);
    if (club.reputation > 62) roles.addAll([StaffRole.directorOfFootball, StaffRole.scout, StaffRole.physio, StaffRole.youthCoach]);
    if (club.reputation > 78) roles.addAll([StaffRole.coach, StaffRole.scout, StaffRole.technicalDirector]);
    for (final role in roles) {
      final s = people.staffMember(g: g, nation: r.chance(0.85) ? n : _foreignNation(n),
          role: role, quality: q + r.gaussian(0, 1.8), r: r, clubId: club.id);
      s.expiry = g.day + 365 * r.range(1, 4);
      g.staff[s.id] = s;
      club.staffIds.add(s.id);
      if (role == StaffRole.manager) {
        club.managerId = s.id;
        club.tactic = Tactic(formation: s.formation);
        club.tactic.applyStyle(s.style);
        club.tactic.resetRoles();
      }
    }
  }

  // ------------------------------------------------------- user created club
  void _createUserClub() {
    final spec = opt.createClub;
    if (spec == null) return;
    final n = g.nations[spec.nationId];
    final leagues = n.leagueIds.map((id) => g.comps[id]!).toList();
    final league = leagues[(spec.tier - 1).clamp(0, leagues.length - 1)];
    // Replace the weakest club of the chosen division.
    final weakest = league.participants.map((id) => g.clubs[id]!).toList()
      ..sort((a, b) => a.reputation.compareTo(b.reputation));
    final victim = weakest.first;
    for (final p in g.players.values.where((p) => p.clubId == victim.id).toList()) {
      g.players.remove(p.id);
    }
    for (final s in victim.staffIds) {
      g.staff.remove(s);
    }
    g.clubs.remove(victim.id);
    league.participants.remove(victim.id);
    final c = Club(
      id: g.newId(), name: spec.name, shortName: spec.shortName, nationId: n.id,
      city: spec.city, founded: GameDate.year(g.day), color1: spec.color1,
      color2: spec.color2, reputation: spec.reputation, stadiumName: spec.stadium,
      capacity: spec.capacity,
      training: (spec.reputation / 5.5).round().clamp(1, 20),
      youthFac: (spec.reputation / 6).round().clamp(1, 20),
      youthRecruit: (spec.reputation / 6).round().clamp(1, 20),
      medical: (spec.reputation / 5.5).round().clamp(1, 20),
      scouting: (spec.reputation / 6).round().clamp(1, 20),
      balance: spec.balance, ticketPrice: Economy.ticketPriceFor(spec.reputation),
      ownerType: 1, baseAttendance: (spec.capacity * 0.5).round(),
    );
    c.badgeShape = spec.badgeShape;
    c.userCreated = true;
    c.leagueId = league.id;
    c.ownerName = '${opt.manager.first} ${opt.manager.last} Holdings';
    c.boardPatience = [80.0, 55.0, 30.0][spec.boardExpectation];
    c.sponsorAnnual = (Economy.revenueFor(spec.reputation) * 0.2).round();
    c.sponsorExpiry = g.day + 365 * 2;
    c.transferBudget = (spec.balance * 0.4).round();
    c.wageBudget = (Economy.wageBill(c) * 1.05).round();
    c.seasonTickets = (c.baseAttendance * 0.3).round();
    g.clubs[c.id] = c;
    league.participants.add(c.id);
    final saved = c.reputation;
    c.reputation = (saved + (spec.squadQuality - 1) * 8).clamp(1, 100);
    _squad(c, n, spec.tier);
    c.reputation = saved;
    _staff(c, n);
    // The user replaces the generated manager.
    final mgr = g.staff[c.managerId];
    if (mgr != null) {
      g.staff.remove(mgr.id);
      c.staffIds.remove(mgr.id);
    }
    c.managerId = -1;
    g.manager.clubId = -1;
    g.settings.challengeId = g.settings.challengeId;
    g.records['createdClub'] = '${c.id}';
  }

  // ---------------------------------------------------------- national teams
  /// Players defined by an imported database pack.
  void _packPlayers() {
    if (pack.players.isEmpty) return;
    final byName = <String, Club>{for (final c in g.clubs.values) c.name.toLowerCase(): c};
    final byCode = <String, Nation>{for (final n in g.nations) n.code: n};
    String norm(String k) => k.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    final attrIdx = <String, int>{for (var i = 0; i < A.names.length; i++) norm(A.names[i]): i};
    for (final d in pack.players) {
      final nat = byCode[d.nation];
      if (nat == null) continue;
      final club = byName[d.club.toLowerCase()];
      final pos = Pos.values.firstWhere((x) => x.code == d.position.toUpperCase(), orElse: () => Pos.mc);
      final age = (GameDate.year(g.day) - d.birthYear).clamp(15, 45);
      final p = people.player(g: g, nation: nat, pos: pos, ca: d.ca, age: age, r: r,
          clubId: club?.id ?? -1, pa: math.max(d.ca, d.pa));
      if (d.first.isNotEmpty || d.last.isNotEmpty) {
        p.first = d.first;
        p.last = d.last;
      }
      d.attributes.forEach((k, v) {
        final i = attrIdx[norm(k)];
        if (i != null) p.attrs[i] = v.clamp(1, 20);
      });
      p.recalc();
      if (p.pa < p.ca) p.pa = p.ca;
      p.reputation = (p.ca / 2).clamp(1, 100).toDouble();
      p.value = Economy.value(p, g.day);
      if (club != null) {
        p.joinedDay = g.day;
        p.contract = Contract(
          wage: math.max(30, Economy.expectedWage(p, club.reputation, g.day)),
          expiry: g.day + 365 * 3, squadRole: 1, startDay: g.day);
      } else {
        p.freeSinceDay = g.day;
      }
      g.players[p.id] = p;
    }
  }

  void _nationalTeams() {
    for (final n in g.nations) {
      final s = people.staffMember(g: g, nation: n, role: StaffRole.manager,
          quality: (n.ntBase / 5.5 + 2).clamp(3, 19), r: r);
      s.nationalTeamId = n.id;
      s.expiry = g.day + 365 * r.range(1, 4);
      s.reputation = (n.ntBase * 0.8 + r.gaussian(0, 5)).clamp(5, 100);
      g.staff[s.id] = s;
      n.ntManagerId = s.id;
      n.ntTactic = Tactic(formation: s.formation)..applyStyle(s.style);
      n.ntTactic.resetRoles();
    }
  }

  void _freeAgentsAndStaffPool() {
    final clubCount = g.clubs.length;
    for (var i = 0; i < clubCount; i++) {
      final n = g.nations[r.weighted(g.nations.map((x) => x.clubStrength).toList())];
      final pos = _template[r.nextInt(_template.length)];
      final age = r.range(19, 34);
      final ca = (35 + n.clubStrength * 0.9 + r.gaussian(0, 14)).round().clamp(20, 150);
      final p = people.player(g: g, nation: n, pos: pos, ca: ca, age: age, r: r);
      p.freeSinceDay = g.day - r.range(0, 120);
      p.value = Economy.value(p, g.day);
      g.players[p.id] = p;
    }
    // Unemployed staff, including managers looking for work.
    final roles = StaffRole.values;
    for (var i = 0; i < (clubCount * 0.35).round(); i++) {
      final n = g.nations[r.weighted(g.nations.map((x) => x.clubStrength).toList())];
      final role = i % 3 == 0 ? StaffRole.manager : roles[r.nextInt(roles.length)];
      final s = people.staffMember(g: g, nation: n, role: role,
          quality: (n.clubStrength / 6 + r.gaussian(0, 3)).clamp(2, 19), r: r);
      g.staff[s.id] = s;
    }
  }

  // ------------------------------------------------- continental competitions
  void _continental() {
    for (final d in pack.clubComps) {
      final c = Competition(id: g.newId(), key: d.key, name: d.name, shortName: d.short,
          kind: CompKind.continental, confed: d.confed, tier: d.tier,
          reputation: d.rep, prizePool: d.prize,
          config: {'size': d.size, 'format': d.format, 'bands': d.bands,
            'direct': d.direct, 'month': d.month, 'swiss': d.swissMatches});
      c.calendarYear = d.month < 7;
      g.comps[c.id] = c;
    }
    for (final d in pack.supers) {
      final c = Competition(id: g.newId(), key: d.key, name: d.name, shortName: d.name,
          kind: CompKind.continentalSuper, confed: d.confed, reputation: 60,
          prizePool: 5e6, config: {'a': d.a, 'b': d.b, 'month': d.month});
      g.comps[c.id] = c;
    }
    for (final d in pack.worldClub) {
      final c = Competition(id: g.newId(), key: d.key, name: d.name, shortName: d.name,
          kind: CompKind.worldClub, confed: 'WORLD', reputation: d.rep,
          prizePool: d.prize,
          config: {'period': d.period, 'first': d.first, 'month': d.month, 'size': d.size, 'slots': d.slots});
      g.comps[c.id] = c;
    }
    for (final d in pack.nationComps) {
      final c = Competition(id: g.newId(), key: d.key, name: d.name, shortName: d.name,
          kind: CompKind.international, confed: d.confed, reputation: d.rep,
          national: true, prizePool: d.rep * 5e5,
          config: {'period': d.period, 'first': d.first, 'month': d.month,
            'size': d.size, 'qual': d.qual, 'qy': d.qualYears, 'qm': d.qualMonth,
            'slots': d.slots});
      g.comps[c.id] = c;
      _seedInternationalHistory(c);
    }
    final fr = Competition(id: g.newId(), key: 'friendly', name: 'International Friendlies',
        shortName: 'Friendly', kind: CompKind.friendly, confed: 'WORLD',
        reputation: 20, national: true);
    g.comps[fr.id] = fr;
  }

  /// Real historical winners of senior national-team tournaments (public facts).
  void _seedInternationalHistory(Competition c) {
    const data = {
      'wc': [[2022, 'ARG', 'FRA'], [2018, 'FRA', 'CRO'], [2014, 'GER', 'ARG'], [2010, 'ESP', 'NED'], [2006, 'ITA', 'FRA'], [2002, 'BRA', 'GER']],
      'euro': [[2024, 'ESP', 'ENG'], [2021, 'ITA', 'ENG'], [2016, 'POR', 'FRA'], [2012, 'ESP', 'ITA'], [2008, 'ESP', 'GER']],
      'copa': [[2024, 'ARG', 'COL'], [2021, 'ARG', 'BRA'], [2019, 'BRA', 'PER'], [2016, 'CHI', 'ARG'], [2015, 'CHI', 'ARG']],
      'afcon': [[2025, 'MAR', 'SEN'], [2023, 'CIV', 'NGA'], [2021, 'SEN', 'EGY'], [2019, 'ALG', 'SEN'], [2017, 'CMR', 'EGY']],
      'asian': [[2023, 'QAT', 'JOR'], [2019, 'QAT', 'JPN'], [2015, 'AUS', 'KOR'], [2011, 'JPN', 'AUS']],
      'gold': [[2025, 'MEX', 'USA'], [2023, 'MEX', 'PAN'], [2021, 'USA', 'MEX'], [2019, 'MEX', 'USA']],
      'ofcnc': [[2024, 'NZL', 'VAN'], [2016, 'NZL', 'PNG'], [2012, 'TAH', 'NCL']],
    };
    final list = data[c.key];
    if (list == null || opt.fictional) return;
    for (final e in list) {
      final w = byCode[e[1]];
      final ru = byCode[e[2]];
      if (w == null || ru == null) continue;
      c.history.add(CompHistory(e[0] as int, w.id, ru.id, w.name, ru.name, 'Historical record'));
    }
  }
}

/// Utility used by other systems to regenerate a squad-number layout.
void assignShirtNumbers(List<Player> squad) {
  final used = <int>{for (final p in squad) if (p.shirt > 0) p.shirt};
  for (final p in squad) {
    if (p.shirt > 0) continue;
    var n = 12;
    while (used.contains(n)) {
      n++;
    }
    used.add(n);
    p.shirt = n;
  }
}

Uint8List emptyAttrs() => Uint8List(A.count);
