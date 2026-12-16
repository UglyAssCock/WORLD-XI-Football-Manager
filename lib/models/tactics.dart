import 'attributes.dart';

class Slot {
  final Pos pos;
  final double x; // 0 left .. 1 right
  final double y; // 0 own goal .. 1 opponent goal
  const Slot(this.pos, this.x, this.y);
}

class Formation {
  final String name;
  final List<Slot> slots;
  const Formation(this.name, this.slots);
}

const _gk = Slot(Pos.gk, 0.5, 0.04);

const List<Formation> formations = [
  Formation('4-3-3', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.dm, 0.5, 0.36), Slot(Pos.mc, 0.7, 0.5), Slot(Pos.mc, 0.3, 0.5), Slot(Pos.amr, 0.86, 0.74), Slot(Pos.st, 0.5, 0.84), Slot(Pos.aml, 0.14, 0.74)]),
  Formation('4-2-3-1', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.dm, 0.64, 0.38), Slot(Pos.dm, 0.36, 0.38), Slot(Pos.amr, 0.85, 0.66), Slot(Pos.amc, 0.5, 0.66), Slot(Pos.aml, 0.15, 0.66), Slot(Pos.st, 0.5, 0.86)]),
  Formation('4-4-2', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.mr, 0.88, 0.52), Slot(Pos.mc, 0.62, 0.48), Slot(Pos.mc, 0.38, 0.48), Slot(Pos.ml, 0.12, 0.52), Slot(Pos.st, 0.62, 0.84), Slot(Pos.st, 0.38, 0.84)]),
  Formation('4-1-4-1', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.dm, 0.5, 0.36), Slot(Pos.mr, 0.88, 0.56), Slot(Pos.mc, 0.64, 0.54), Slot(Pos.mc, 0.36, 0.54), Slot(Pos.ml, 0.12, 0.56), Slot(Pos.st, 0.5, 0.85)]),
  Formation('3-5-2', [_gk, Slot(Pos.dc, 0.75, 0.2), Slot(Pos.dc, 0.5, 0.17), Slot(Pos.dc, 0.25, 0.2), Slot(Pos.wbr, 0.92, 0.46), Slot(Pos.mc, 0.68, 0.5), Slot(Pos.dm, 0.5, 0.38), Slot(Pos.mc, 0.32, 0.5), Slot(Pos.wbl, 0.08, 0.46), Slot(Pos.st, 0.62, 0.84), Slot(Pos.st, 0.38, 0.84)]),
  Formation('3-4-3', [_gk, Slot(Pos.dc, 0.75, 0.2), Slot(Pos.dc, 0.5, 0.17), Slot(Pos.dc, 0.25, 0.2), Slot(Pos.wbr, 0.9, 0.48), Slot(Pos.mc, 0.62, 0.46), Slot(Pos.mc, 0.38, 0.46), Slot(Pos.wbl, 0.1, 0.48), Slot(Pos.amr, 0.82, 0.76), Slot(Pos.st, 0.5, 0.86), Slot(Pos.aml, 0.18, 0.76)]),
  Formation('5-3-2', [_gk, Slot(Pos.wbr, 0.92, 0.3), Slot(Pos.dc, 0.72, 0.18), Slot(Pos.dc, 0.5, 0.16), Slot(Pos.dc, 0.28, 0.18), Slot(Pos.wbl, 0.08, 0.3), Slot(Pos.mc, 0.7, 0.48), Slot(Pos.mc, 0.5, 0.44), Slot(Pos.mc, 0.3, 0.48), Slot(Pos.st, 0.62, 0.82), Slot(Pos.st, 0.38, 0.82)]),
  Formation('5-4-1', [_gk, Slot(Pos.wbr, 0.92, 0.28), Slot(Pos.dc, 0.72, 0.18), Slot(Pos.dc, 0.5, 0.16), Slot(Pos.dc, 0.28, 0.18), Slot(Pos.wbl, 0.08, 0.28), Slot(Pos.mr, 0.86, 0.52), Slot(Pos.mc, 0.6, 0.46), Slot(Pos.mc, 0.4, 0.46), Slot(Pos.ml, 0.14, 0.52), Slot(Pos.st, 0.5, 0.82)]),
  Formation('4-4-1-1', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.mr, 0.88, 0.5), Slot(Pos.mc, 0.62, 0.46), Slot(Pos.mc, 0.38, 0.46), Slot(Pos.ml, 0.12, 0.5), Slot(Pos.amc, 0.5, 0.68), Slot(Pos.st, 0.5, 0.86)]),
  Formation('4-2-2-2', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.dm, 0.62, 0.38), Slot(Pos.dm, 0.38, 0.38), Slot(Pos.amr, 0.72, 0.66), Slot(Pos.aml, 0.28, 0.66), Slot(Pos.st, 0.62, 0.85), Slot(Pos.st, 0.38, 0.85)]),
  Formation('4-3-1-2', [_gk, Slot(Pos.dr, 0.88, 0.22), Slot(Pos.dc, 0.62, 0.18), Slot(Pos.dc, 0.38, 0.18), Slot(Pos.dl, 0.12, 0.22), Slot(Pos.mc, 0.72, 0.46), Slot(Pos.dm, 0.5, 0.38), Slot(Pos.mc, 0.28, 0.46), Slot(Pos.amc, 0.5, 0.66), Slot(Pos.st, 0.62, 0.85), Slot(Pos.st, 0.38, 0.85)]),
];

const int customFormationIndex = 11;

/// Default pitch coordinates for a position, used for custom formations.
Slot defaultSlotFor(Pos p, int sameIndex, int sameCount) {
  double y;
  switch (p) {
    case Pos.gk: y = 0.04; break;
    case Pos.dc: y = 0.18; break;
    case Pos.dr: case Pos.dl: y = 0.22; break;
    case Pos.wbr: case Pos.wbl: y = 0.4; break;
    case Pos.dm: y = 0.36; break;
    case Pos.mc: y = 0.5; break;
    case Pos.mr: case Pos.ml: y = 0.52; break;
    case Pos.amc: y = 0.67; break;
    case Pos.amr: case Pos.aml: y = 0.72; break;
    case Pos.st: y = 0.85; break;
  }
  double x;
  if (p == Pos.dr || p == Pos.wbr || p == Pos.mr || p == Pos.amr) {
    x = 0.88;
  } else if (p == Pos.dl || p == Pos.wbl || p == Pos.ml || p == Pos.aml) {
    x = 0.12;
  } else {
    x = sameCount <= 1 ? 0.5 : 0.25 + 0.5 * (sameIndex / (sameCount - 1));
  }
  return Slot(p, x, y);
}

/// Player roles with behavioural profiles used by the match engine.
class Role {
  final String name;
  final List<Pos> positions;
  final double shoot, pass, dribble, cross, press, defend, runs, risk;
  const Role(this.name, this.positions, {this.shoot = 1, this.pass = 1,
      this.dribble = 1, this.cross = 1, this.press = 1, this.defend = 1,
      this.runs = 1, this.risk = 1});
}

const List<Role> roles = [
  Role('Goalkeeper', [Pos.gk], shoot: 0, risk: 0.6),
  Role('Sweeper Keeper', [Pos.gk], shoot: 0, risk: 1.2, pass: 1.3),
  Role('Central Defender', [Pos.dc], shoot: 0.2, dribble: 0.3, defend: 1.2, runs: 0.2, risk: 0.6),
  Role('Ball-Playing Defender', [Pos.dc], shoot: 0.2, pass: 1.4, dribble: 0.5, defend: 1.05, runs: 0.3, risk: 1.3),
  Role('No-Nonsense Defender', [Pos.dc], shoot: 0.1, pass: 0.6, dribble: 0.2, defend: 1.3, runs: 0.1, risk: 0.4),
  Role('Full-Back', [Pos.dr, Pos.dl], shoot: 0.3, cross: 1.1, defend: 1.1, runs: 0.8),
  Role('Wing-Back', [Pos.dr, Pos.dl, Pos.wbr, Pos.wbl], shoot: 0.4, cross: 1.5, dribble: 1.2, defend: 0.85, runs: 1.5, press: 1.1),
  Role('Inverted Full-Back', [Pos.dr, Pos.dl], shoot: 0.3, pass: 1.3, cross: 0.4, defend: 1.1, runs: 0.6),
  Role('Anchor', [Pos.dm], shoot: 0.3, pass: 0.9, dribble: 0.4, defend: 1.4, runs: 0.2, risk: 0.6),
  Role('Deep-Lying Playmaker', [Pos.dm, Pos.mc], shoot: 0.5, pass: 1.6, dribble: 0.8, defend: 0.9, runs: 0.4, risk: 1.4),
  Role('Ball-Winning Midfielder', [Pos.dm, Pos.mc], shoot: 0.5, pass: 0.8, defend: 1.3, press: 1.5, runs: 0.6),
  Role('Box-to-Box Midfielder', [Pos.mc], shoot: 1.1, pass: 1.0, defend: 1.1, press: 1.2, runs: 1.3),
  Role('Central Midfielder', [Pos.mc, Pos.dm], shoot: 0.8, pass: 1.1, defend: 1.0, runs: 0.9),
  Role('Mezzala', [Pos.mc], shoot: 1.2, pass: 1.1, dribble: 1.3, defend: 0.7, runs: 1.5, risk: 1.2),
  Role('Wide Midfielder', [Pos.mr, Pos.ml], shoot: 0.7, cross: 1.3, defend: 1.0, runs: 1.0),
  Role('Winger', [Pos.mr, Pos.ml, Pos.amr, Pos.aml], shoot: 0.8, cross: 1.6, dribble: 1.5, defend: 0.6, runs: 1.3, risk: 1.2),
  Role('Inside Forward', [Pos.amr, Pos.aml, Pos.mr, Pos.ml], shoot: 1.6, cross: 0.5, dribble: 1.5, defend: 0.5, runs: 1.6, risk: 1.2),
  Role('Inverted Winger', [Pos.amr, Pos.aml, Pos.mr, Pos.ml], shoot: 1.1, pass: 1.3, cross: 0.8, dribble: 1.3, defend: 0.6, runs: 1.1, risk: 1.2),
  Role('Attacking Midfielder', [Pos.amc], shoot: 1.3, pass: 1.2, dribble: 1.2, defend: 0.5, runs: 1.3),
  Role('Advanced Playmaker', [Pos.amc, Pos.mc, Pos.amr, Pos.aml], shoot: 0.9, pass: 1.7, dribble: 1.2, defend: 0.5, runs: 0.9, risk: 1.4),
  Role('Shadow Striker', [Pos.amc], shoot: 1.8, pass: 0.8, dribble: 1.1, defend: 0.4, runs: 1.8, risk: 1.1),
  Role('Advanced Forward', [Pos.st], shoot: 1.8, pass: 0.7, dribble: 1.3, defend: 0.3, runs: 1.7, press: 0.9),
  Role('Target Man', [Pos.st], shoot: 1.5, pass: 0.9, dribble: 0.6, defend: 0.4, runs: 0.8),
  Role('Poacher', [Pos.st], shoot: 2.1, pass: 0.5, dribble: 0.8, defend: 0.2, runs: 1.9, press: 0.6),
  Role('False Nine', [Pos.st], shoot: 1.2, pass: 1.6, dribble: 1.4, defend: 0.5, runs: 0.8, risk: 1.3),
  Role('Pressing Forward', [Pos.st], shoot: 1.5, pass: 0.8, dribble: 1.0, defend: 0.7, runs: 1.4, press: 1.9),
];

int defaultRoleFor(Pos p) {
  switch (p) {
    case Pos.gk: return 0;
    case Pos.dc: return 2;
    case Pos.dr: case Pos.dl: return 5;
    case Pos.wbr: case Pos.wbl: return 6;
    case Pos.dm: return 8;
    case Pos.mc: return 12;
    case Pos.mr: case Pos.ml: return 14;
    case Pos.amr: case Pos.aml: return 15;
    case Pos.amc: return 18;
    case Pos.st: return 21;
  }
}

List<int> rolesFor(Pos p) => [
      for (var i = 0; i < roles.length; i++)
        if (roles[i].positions.contains(p)) i
    ];

const dutyNames = ['Defend', 'Support', 'Attack'];
const mentalityNames = ['Very Defensive', 'Defensive', 'Balanced', 'Positive', 'Very Attacking'];
const scale5 = ['Very Low', 'Low', 'Standard', 'High', 'Very High'];
const passingNames = ['Very Short', 'Short', 'Mixed', 'Direct', 'Very Direct'];
const widthNames = ['Very Narrow', 'Narrow', 'Balanced', 'Wide', 'Very Wide'];
const fullbackNames = ['Stay Back', 'Overlap', 'Underlap'];
const crossNames = ['Mixed', 'Low Crosses', 'Whipped', 'High Crosses'];
const triggerNames = ['Balanced', 'Bad Touch', 'Back Pass', 'Always'];
const tacklingNames = ['Stay on Feet', 'Normal', 'Get Stuck In'];
const cornerNames = ['Mixed', 'Near Post', 'Far Post', 'Short'];
const fkNames = ['Mixed', 'Shoot', 'Cross'];
const defCornerNames = ['Zonal', 'Man Marking', 'Mixed'];
const throwNames = ['Short', 'Long'];

/// Individual instruction bit flags.
class II {
  static const pressMore = 1, shootMore = 2, riskyPasses = 4, getForward = 8,
      stayBack = 16, dribbleMore = 32, holdUp = 64, markTight = 128;
  static const all = [pressMore, shootMore, riskyPasses, getForward, stayBack, dribbleMore, holdUp, markTight];
  static const names = ['Press more', 'Shoot more often', 'Take more risks',
    'Get further forward', 'Hold position', 'Dribble more', 'Hold up ball', 'Mark tighter'];
}

const styleNames = [
  'Balanced', 'Possession', 'Tiki-Taka', 'Gegenpressing', 'Counter-Attack',
  'Direct', 'Long Ball', 'Low Block', 'High Press', 'Wing Play', 'Route One'
];

class Tactic {
  int formation;
  List<int> custom; // Pos indices for custom formation (11)
  int mentality = 2;
  int style = 0;
  int passing = 2, tempo = 2, width = 2;
  bool buildFromBack = false;
  int fullbacks = 0;
  int crossType = 0;
  bool counter = false;
  int defLine = 2, engagement = 2, pressing = 2, pressTrigger = 0;
  int defWidth = 2;
  bool offsideTrap = false;
  int tackling = 1;
  bool counterPress = false;
  bool regroup = false;
  int corners = 0, freeKicks = 0, defCorners = 0, throwIns = 0;
  List<int> slotRoles;
  List<int> slotDuties;
  List<int> slotInstr;
  // Lineup
  List<int> lineup; // 11 player ids by slot (-1 empty)
  List<int> bench;
  int captain = -1, viceCaptain = -1;
  int penaltyTaker = -1, cornerTaker = -1, freeKickTaker = -1;

  Tactic({this.formation = 0})
      : custom = [],
        slotRoles = List.filled(11, -1),
        slotDuties = List.filled(11, 1),
        slotInstr = List.filled(11, 0),
        lineup = List.filled(11, -1),
        bench = [];

  List<Slot> get slots {
    if (formation == customFormationIndex && custom.length == 11) {
      final ps = custom.map((i) => Pos.values[i]).toList();
      final out = <Slot>[];
      for (var i = 0; i < 11; i++) {
        final same = [for (var j = 0; j < 11; j++) if (ps[j] == ps[i]) j];
        out.add(defaultSlotFor(ps[i], same.indexOf(i), same.length));
      }
      return out;
    }
    return formations[formation.clamp(0, formations.length - 1)].slots;
  }

  String get formationName => formation == customFormationIndex
      ? 'Custom'
      : formations[formation.clamp(0, formations.length - 1)].name;

  Role roleAt(int slot) {
    final r = slotRoles[slot];
    if (r >= 0 && r < roles.length) return roles[r];
    return roles[defaultRoleFor(slots[slot].pos)];
  }

  void resetRoles() {
    final s = slots;
    for (var i = 0; i < 11; i++) {
      slotRoles[i] = defaultRoleFor(s[i].pos);
      slotDuties[i] = s[i].pos.line == 1 ? 0 : (s[i].pos.line == 3 ? 2 : 1);
    }
  }

  /// Applies a playing-style preset to the team instructions.
  void applyStyle(int s) {
    style = s;
    switch (s) {
      case 0: // balanced
        mentality = 2; passing = 2; tempo = 2; width = 2; defLine = 2; engagement = 2; pressing = 2;
        counter = false; counterPress = false; buildFromBack = false; regroup = false; offsideTrap = false;
        break;
      case 1: // possession
        mentality = 2; passing = 1; tempo = 1; width = 3; defLine = 3; engagement = 2; pressing = 2;
        buildFromBack = true; counter = false; counterPress = true; regroup = false;
        break;
      case 2: // tiki-taka
        mentality = 3; passing = 0; tempo = 2; width = 2; defLine = 3; engagement = 3; pressing = 3;
        buildFromBack = true; counterPress = true; counter = false; offsideTrap = true;
        break;
      case 3: // gegenpress
        mentality = 3; passing = 2; tempo = 4; width = 2; defLine = 4; engagement = 4; pressing = 4;
        counterPress = true; counter = true; offsideTrap = true; buildFromBack = false; pressTrigger = 3;
        break;
      case 4: // counter
        mentality = 1; passing = 3; tempo = 3; width = 2; defLine = 1; engagement = 1; pressing = 1;
        counter = true; regroup = true; counterPress = false; buildFromBack = false;
        break;
      case 5: // direct
        mentality = 3; passing = 3; tempo = 3; width = 3; defLine = 2; engagement = 2; pressing = 2;
        counter = true; buildFromBack = false;
        break;
      case 6: // long ball
        mentality = 2; passing = 4; tempo = 3; width = 3; defLine = 1; engagement = 2; pressing = 2;
        buildFromBack = false; crossType = 3;
        break;
      case 7: // low block
        mentality = 0; passing = 3; tempo = 1; width = 1; defLine = 0; engagement = 0; pressing = 0;
        regroup = true; counter = true; defWidth = 1; offsideTrap = false;
        break;
      case 8: // high press
        mentality = 3; passing = 2; tempo = 3; width = 2; defLine = 4; engagement = 4; pressing = 4;
        counterPress = true; offsideTrap = true; pressTrigger = 3;
        break;
      case 9: // wing play
        mentality = 3; passing = 2; tempo = 3; width = 4; defLine = 2; engagement = 2; pressing = 2;
        fullbacks = 1; crossType = 2;
        break;
      case 10: // route one
        mentality = 3; passing = 4; tempo = 4; width = 2; defLine = 1; engagement = 1; pressing = 1;
        buildFromBack = false; crossType = 3;
        break;
    }
  }

  Tactic copy() => Tactic.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'f': formation, 'cu': custom, 'm': mentality, 's': style,
        'i': [passing, tempo, width, buildFromBack ? 1 : 0, fullbacks, crossType,
          counter ? 1 : 0, defLine, engagement, pressing, pressTrigger, defWidth,
          offsideTrap ? 1 : 0, tackling, counterPress ? 1 : 0, regroup ? 1 : 0,
          corners, freeKicks, defCorners, throwIns],
        'r': slotRoles, 'd': slotDuties, 'ii': slotInstr, 'l': lineup, 'b': bench,
        'k': [captain, viceCaptain, penaltyTaker, cornerTaker, freeKickTaker],
      };

  factory Tactic.fromJson(Map<String, dynamic> j) {
    final t = Tactic(formation: j['f']);
    t.custom = (j['cu'] as List).cast<int>().toList();
    t.mentality = j['m']; t.style = j['s'];
    final i = (j['i'] as List).cast<int>();
    t.passing = i[0]; t.tempo = i[1]; t.width = i[2]; t.buildFromBack = i[3] == 1;
    t.fullbacks = i[4]; t.crossType = i[5]; t.counter = i[6] == 1; t.defLine = i[7];
    t.engagement = i[8]; t.pressing = i[9]; t.pressTrigger = i[10]; t.defWidth = i[11];
    t.offsideTrap = i[12] == 1; t.tackling = i[13]; t.counterPress = i[14] == 1;
    t.regroup = i[15] == 1; t.corners = i[16]; t.freeKicks = i[17];
    t.defCorners = i[18]; t.throwIns = i[19];
    t.slotRoles = (j['r'] as List).cast<int>().toList();
    t.slotDuties = (j['d'] as List).cast<int>().toList();
    t.slotInstr = (j['ii'] as List).cast<int>().toList();
    t.lineup = (j['l'] as List).cast<int>().toList();
    t.bench = (j['b'] as List).cast<int>().toList();
    final k = (j['k'] as List).cast<int>();
    t.captain = k[0]; t.viceCaptain = k[1]; t.penaltyTaker = k[2];
    t.cornerTaker = k[3]; t.freeKickTaker = k[4];
    return t;
  }
}
