import 'dart:typed_data';

/// Attribute indices (all rated 1-20). Stored compactly in a [Uint8List].
class A {
  // Technical
  static const finishing = 0, firstTouch = 1, passing = 2, longPassing = 3,
      crossing = 4, dribbling = 5, technique = 6, tackling = 7, marking = 8,
      heading = 9, longShots = 10, ballControl = 11, setPieces = 12,
      penalties = 13;
  // Mental
  static const decisions = 14, vision = 15, anticipation = 16,
      concentration = 17, composure = 18, leadership = 19, positioning = 20,
      workRate = 21, teamwork = 22, aggression = 23, determination = 24,
      bravery = 25, flair = 26;
  // Physical
  static const acceleration = 27, pace = 28, stamina = 29, strength = 30,
      balance = 31, agility = 32, jumping = 33, naturalFitness = 34;
  // Goalkeeping
  static const reflexes = 35, handling = 36, oneOnOnes = 37, aerial = 38,
      commandOfArea = 39, distribution = 40, kicking = 41,
      gkPositioning = 42, communication = 43;
  // Hidden
  static const consistency = 44, importantMatches = 45, injuryProneness = 46,
      professionalism = 47, ambition = 48, loyalty = 49, adaptability = 50,
      temperament = 51, pressure = 52;
  static const count = 53;

  static const technical = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13];
  static const mental = [14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26];
  static const physical = [27, 28, 29, 30, 31, 32, 33, 34];
  static const goalkeeping = [35, 36, 37, 38, 39, 40, 41, 42, 43];
  static const hidden = [44, 45, 46, 47, 48, 49, 50, 51, 52];

  static const names = [
    'Finishing', 'First Touch', 'Passing', 'Long Passing', 'Crossing',
    'Dribbling', 'Technique', 'Tackling', 'Marking', 'Heading', 'Long Shots',
    'Ball Control', 'Set Pieces', 'Penalties',
    'Decisions', 'Vision', 'Anticipation', 'Concentration', 'Composure',
    'Leadership', 'Positioning', 'Work Rate', 'Teamwork', 'Aggression',
    'Determination', 'Bravery', 'Flair',
    'Acceleration', 'Pace', 'Stamina', 'Strength', 'Balance', 'Agility',
    'Jumping', 'Natural Fitness',
    'Reflexes', 'Handling', 'One-on-Ones', 'Aerial Ability',
    'Command of Area', 'Distribution', 'Kicking', 'Positioning (GK)',
    'Communication',
    'Consistency', 'Important Matches', 'Injury Proneness', 'Professionalism',
    'Ambition', 'Loyalty', 'Adaptability', 'Temperament', 'Pressure',
  ];
}

/// Pitch positions.
enum Pos { gk, dr, dl, dc, wbr, wbl, dm, mr, ml, mc, amr, aml, amc, st }

extension PosX on Pos {
  String get code => const [
        'GK', 'DR', 'DL', 'DC', 'WBR', 'WBL', 'DM', 'MR', 'ML', 'MC', 'AMR',
        'AML', 'AMC', 'ST'
      ][index];

  /// 0 goalkeeper, 1 defence, 2 midfield, 3 attack.
  int get line {
    switch (this) {
      case Pos.gk:
        return 0;
      case Pos.dr:
      case Pos.dl:
      case Pos.dc:
      case Pos.wbr:
      case Pos.wbl:
        return 1;
      case Pos.dm:
      case Pos.mr:
      case Pos.ml:
      case Pos.mc:
        return 2;
      default:
        return 3;
    }
  }

  bool get wide =>
      this == Pos.dr || this == Pos.dl || this == Pos.wbr || this == Pos.wbl ||
      this == Pos.mr || this == Pos.ml || this == Pos.amr || this == Pos.aml;

  /// Position groups used by squad planning: GK, DEF, MID, ATT.
  String get group => const ['GK', 'DEF', 'MID', 'ATT'][line];
}

Pos posFromCode(String c) =>
    Pos.values.firstWhere((p) => p.code == c, orElse: () => Pos.mc);

/// Position-specific attribute weights used for Current Ability.
final Map<Pos, Map<int, double>> positionWeights = {
  Pos.gk: {
    A.reflexes: 3, A.handling: 2.5, A.oneOnOnes: 2, A.aerial: 1.5,
    A.commandOfArea: 1.5, A.gkPositioning: 2.5, A.communication: 1,
    A.distribution: 1, A.kicking: 1, A.concentration: 1.5, A.decisions: 1,
    A.composure: 1, A.agility: 1.5, A.anticipation: 1, A.jumping: 0.5,
  },
  Pos.dc: {
    A.tackling: 2.5, A.marking: 3, A.heading: 2.5, A.positioning: 3,
    A.strength: 2, A.jumping: 2, A.anticipation: 1.5, A.concentration: 1.5,
    A.bravery: 1, A.decisions: 1, A.pace: 1.5, A.acceleration: 1,
    A.composure: 1, A.passing: 1, A.firstTouch: 0.5,
  },
  Pos.dr: _fullback,
  Pos.dl: _fullback,
  Pos.wbr: _wingback,
  Pos.wbl: _wingback,
  Pos.dm: {
    A.tackling: 2.5, A.positioning: 2.5, A.anticipation: 2, A.passing: 2,
    A.decisions: 2, A.teamwork: 1.5, A.workRate: 1.5, A.concentration: 1.5,
    A.marking: 1.5, A.strength: 1, A.stamina: 1.5, A.composure: 1.5,
    A.firstTouch: 1, A.vision: 1,
  },
  Pos.mc: {
    A.passing: 3, A.vision: 2, A.decisions: 2, A.firstTouch: 2,
    A.technique: 1.5, A.teamwork: 1.5, A.workRate: 1.5, A.stamina: 1.5,
    A.composure: 1.5, A.anticipation: 1, A.tackling: 1, A.longPassing: 1,
    A.dribbling: 1, A.ballControl: 1, A.longShots: 0.5,
  },
  Pos.mr: _wideMid,
  Pos.ml: _wideMid,
  Pos.amr: _winger,
  Pos.aml: _winger,
  Pos.amc: {
    A.passing: 2.5, A.vision: 2.5, A.technique: 2.5, A.firstTouch: 2,
    A.dribbling: 2, A.decisions: 2, A.flair: 1.5, A.composure: 1.5,
    A.longShots: 1, A.finishing: 1, A.ballControl: 1, A.agility: 1,
  },
  Pos.st: {
    A.finishing: 3.5, A.composure: 2, A.firstTouch: 2, A.anticipation: 2,
    A.pace: 2, A.acceleration: 2, A.heading: 1.5, A.dribbling: 1.5,
    A.technique: 1.5, A.strength: 1.5, A.ballControl: 1, A.jumping: 1,
    A.decisions: 1, A.balance: 0.5,
  },
};

const Map<int, double> _fullback = {
  A.tackling: 2, A.marking: 2, A.positioning: 2, A.pace: 2.5,
  A.acceleration: 2, A.stamina: 2, A.crossing: 1.5, A.workRate: 1.5,
  A.passing: 1, A.dribbling: 1, A.anticipation: 1, A.concentration: 1,
  A.teamwork: 1, A.decisions: 1, A.agility: 1,
};
const Map<int, double> _wingback = {
  A.crossing: 2, A.pace: 2.5, A.acceleration: 2, A.stamina: 2.5,
  A.dribbling: 1.5, A.workRate: 2, A.tackling: 1.5, A.marking: 1,
  A.positioning: 1, A.passing: 1, A.teamwork: 1, A.technique: 1,
};
const Map<int, double> _wideMid = {
  A.crossing: 2.5, A.pace: 2, A.acceleration: 2, A.dribbling: 2,
  A.stamina: 1.5, A.workRate: 1.5, A.passing: 1.5, A.technique: 1.5,
  A.firstTouch: 1, A.teamwork: 1, A.decisions: 1, A.agility: 1,
};
const Map<int, double> _winger = {
  A.dribbling: 3, A.pace: 2.5, A.acceleration: 2.5, A.technique: 2,
  A.flair: 1.5, A.crossing: 1.5, A.finishing: 1.5, A.firstTouch: 1.5,
  A.agility: 1.5, A.balance: 1, A.decisions: 1, A.composure: 1,
  A.vision: 1,
};

/// Computes ability on the 1-200 scale for a position.
int abilityFor(Uint8List attrs, Pos pos) {
  final w = positionWeights[pos]!;
  var sum = 0.0, wsum = 0.0;
  w.forEach((k, v) {
    sum += attrs[k] * v;
    wsum += v;
  });
  // A small general component so that all-round quality matters.
  var gen = 0.0;
  for (final i in const [A.decisions, A.anticipation, A.composure, A.teamwork, A.workRate]) {
    gen += attrs[i];
  }
  gen /= 5;
  final avg = (sum / wsum) * 0.85 + gen * 0.15;
  final ca = ((avg - 1) / 19 * 200).round();
  return ca < 1 ? 1 : (ca > 200 ? 200 : ca);
}
