import 'dart:typed_data';

import '../core/dates.dart';
import 'attributes.dart';

/// Player contract.
class Contract {
  int wage; // EUR per week
  int expiry; // game day
  int type; // 0 professional, 1 youth, 2 part-time, 3 amateur
  int releaseClause; // 0 = none
  int signingBonus;
  int appearanceBonus;
  int goalBonus;
  int loyaltyBonus;
  int squadRole; // 0 star, 1 regular, 2 rotation, 3 backup, 4 prospect
  int startDay;

  Contract({
    required this.wage,
    required this.expiry,
    this.type = 0,
    this.releaseClause = 0,
    this.signingBonus = 0,
    this.appearanceBonus = 0,
    this.goalBonus = 0,
    this.loyaltyBonus = 0,
    this.squadRole = 2,
    this.startDay = 0,
  });

  static const typeNames = ['Professional', 'Youth', 'Part-time', 'Amateur'];
  static const roleNames = ['Star Player', 'Important', 'Rotation', 'Backup', 'Prospect'];

  List<int> toJson() => [wage, expiry, type, releaseClause, signingBonus,
        appearanceBonus, goalBonus, loyaltyBonus, squadRole, startDay];

  factory Contract.fromJson(List j) => Contract(
        wage: j[0], expiry: j[1], type: j[2], releaseClause: j[3],
        signingBonus: j[4], appearanceBonus: j[5], goalBonus: j[6],
        loyaltyBonus: j[7], squadRole: j[8], startDay: j[9]);
}

class Loan {
  int parentClubId;
  int endDay;
  int fee;
  int wagePct; // share of wage paid by the borrowing club
  int optionFee; // 0 = no option
  bool obligation;
  Loan({required this.parentClubId, required this.endDay, this.fee = 0,
      this.wagePct = 100, this.optionFee = 0, this.obligation = false});
  List toJson() => [parentClubId, endDay, fee, wagePct, optionFee, obligation ? 1 : 0];
  factory Loan.fromJson(List j) => Loan(parentClubId: j[0], endDay: j[1],
      fee: j[2], wagePct: j[3], optionFee: j[4], obligation: j[5] == 1);
}

class Injury {
  String name;
  int daysLeft;
  int totalDays;
  int severity; // 0 minor, 1 moderate, 2 serious
  Injury(this.name, this.daysLeft, this.totalDays, this.severity);
  List toJson() => [name, daysLeft, totalDays, severity];
  factory Injury.fromJson(List j) => Injury(j[0], j[1], j[2], j[3]);
}

/// Season statistics (all competitions combined, plus per-competition goals).
class SeasonStats {
  int apps = 0, starts = 0, mins = 0, goals = 0, assists = 0, yellows = 0,
      reds = 0, cleanSheets = 0, ratingCount = 0, shots = 0, shotsOnTarget = 0,
      passes = 0, passesCompleted = 0, keyPasses = 0, tackles = 0,
      interceptions = 0, saves = 0, motm = 0, leagueGoals = 0, leagueApps = 0;
  double ratingSum = 0, xg = 0, xa = 0;

  double get avgRating => ratingCount == 0 ? 0 : ratingSum / ratingCount;

  List toJson() => [apps, starts, mins, goals, assists, yellows, reds,
        cleanSheets, ratingCount, shots, shotsOnTarget, passes, passesCompleted,
        keyPasses, tackles, interceptions, saves, motm, leagueGoals, leagueApps,
        double.parse(ratingSum.toStringAsFixed(2)),
        double.parse(xg.toStringAsFixed(2)), double.parse(xa.toStringAsFixed(2))];

  static SeasonStats fromJson(List j) {
    final s = SeasonStats();
    s.apps = j[0]; s.starts = j[1]; s.mins = j[2]; s.goals = j[3];
    s.assists = j[4]; s.yellows = j[5]; s.reds = j[6]; s.cleanSheets = j[7];
    s.ratingCount = j[8]; s.shots = j[9]; s.shotsOnTarget = j[10];
    s.passes = j[11]; s.passesCompleted = j[12]; s.keyPasses = j[13];
    s.tackles = j[14]; s.interceptions = j[15]; s.saves = j[16];
    s.motm = j[17]; s.leagueGoals = j[18]; s.leagueApps = j[19];
    s.ratingSum = (j[20] as num).toDouble(); s.xg = (j[21] as num).toDouble();
    s.xa = (j[22] as num).toDouble();
    return s;
  }
}

/// One line of a player's career history.
class CareerEntry {
  int season;
  int clubId;
  String clubName;
  int apps, goals, assists;
  double rating;
  bool loan;
  CareerEntry(this.season, this.clubId, this.clubName, this.apps, this.goals,
      this.assists, this.rating, this.loan);
  List toJson() => [season, clubId, clubName, apps, goals, assists,
        double.parse(rating.toStringAsFixed(2)), loan ? 1 : 0];
  factory CareerEntry.fromJson(List j) => CareerEntry(j[0], j[1], j[2], j[3],
      j[4], j[5], (j[6] as num).toDouble(), j[7] == 1);
}

class TransferRecord {
  int day, fromClub, toClub, fee;
  int type; // 0 transfer, 1 loan, 2 free, 3 loan return, 4 release
  TransferRecord(this.day, this.fromClub, this.toClub, this.fee, this.type);
  List toJson() => [day, fromClub, toClub, fee, type];
  factory TransferRecord.fromJson(List j) =>
      TransferRecord(j[0], j[1], j[2], j[3], j[4]);
  static const typeNames = ['Transfer', 'Loan', 'Free', 'Loan return', 'Released'];
}

/// A promise made by the manager to a player.
class Promise {
  int type; // 0 playing time, 1 new contract, 2 sign quality players, 3 let leave if offer
  int deadline;
  Promise(this.type, this.deadline);
  List toJson() => [type, deadline];
  factory Promise.fromJson(List j) => Promise(j[0], j[1]);
  static const names = ['Regular playing time', 'Improved contract',
    'Strengthen the squad', 'Allow to leave for suitable offer'];
}

class Player {
  int id;
  String first, last;
  int nationId;
  int nation2; // second nationality, -1 none
  int birthDay;
  int height, weight;
  int foot; // 0 right, 1 left, 2 both
  Pos pos;
  Uint8List posRatings; // 14 positions, 1-20
  Uint8List attrs; // A.count
  int pa; // potential ability 1-200 (hidden)
  int ca = 0;
  double devAccum = 0;
  int clubId; // -1 free agent
  Contract? contract;
  Loan? loan;
  int squad = 0; // 0 first team, 1 reserves, 2 youth
  int shirt = 0;
  int status = 0; // 0 none, 1 transfer listed, 2 loan listed, 3 wants to leave, 4 not needed
  double morale = 65;
  double condition = 95;
  double sharpness = 70;
  Injury? injury;
  int injuryLoad = 0; // recent injury days, decays (recurring injury risk)
  int suspended = 0;
  int yellowAcc = 0;
  SeasonStats stats = SeasonStats();
  List<CareerEntry> career = [];
  List<TransferRecord> transfers = [];
  int caps = 0, intGoals = 0;
  bool capLocked = false;
  int value = 0;
  double reputation = 10;
  List<Promise> promises = [];
  int joinedDay = 0;
  int freeSinceDay = -1;
  int trainingFocus = -1; // -1 none, else attribute index
  int retrainPos = -1; // Pos index being trained
  int lastMatchDay = -1;
  int unhappyDays = 0;
  int youthCaps = 0;
  int trophies = 0;
  List<String> awards = [];

  Player({
    required this.id,
    required this.first,
    required this.last,
    required this.nationId,
    this.nation2 = -1,
    required this.birthDay,
    required this.height,
    required this.weight,
    required this.foot,
    required this.pos,
    required this.posRatings,
    required this.attrs,
    required this.pa,
    this.clubId = -1,
  }) {
    recalc();
  }

  String get name => '$first $last';
  String get shortName => first.isEmpty ? last : '${first[0]}. $last';
  int age(int today) => GameDate.ageOn(birthDay, today);
  bool get injured => injury != null;
  bool get available => injury == null && suspended == 0;
  bool get isGk => pos == Pos.gk;
  bool get onLoan => loan != null;
  int attr(int i) => attrs[i];

  void recalc() {
    ca = abilityFor(attrs, pos);
  }

  /// Ability when played in [p], accounting for positional familiarity.
  int abilityAt(Pos p) {
    if (p == pos) return ca;
    final fam = posRatings[p.index];
    final base = abilityFor(attrs, p);
    final factor = fam >= 18 ? 1.0 : fam >= 14 ? 0.95 : fam >= 10 ? 0.85 : fam >= 6 ? 0.7 : 0.5;
    return (base * factor).round();
  }

  String get footName => const ['Right', 'Left', 'Either'][foot];

  String positionsLabel() {
    final list = <String>[pos.code];
    for (final p in Pos.values) {
      if (p != pos && posRatings[p.index] >= 15) list.add(p.code);
    }
    return list.join(', ');
  }

  Map<String, dynamic> toJson() => {
        'i': id, 'f': first, 'l': last, 'n': nationId, 'n2': nation2,
        'b': birthDay, 'h': height, 'w': weight, 'ft': foot, 'p': pos.index,
        'pr': posRatings.toList(), 'a': attrs.toList(), 'pa': pa,
        'da': double.parse(devAccum.toStringAsFixed(3)), 'c': clubId,
        if (contract != null) 'ct': contract!.toJson(),
        if (loan != null) 'ln': loan!.toJson(),
        'sq': squad, 'sh': shirt, 'st': status,
        'mo': morale.round(), 'co': condition.round(), 'sp': sharpness.round(),
        if (injury != null) 'inj': injury!.toJson(),
        'il': injuryLoad, 'su': suspended, 'ya': yellowAcc,
        'ss': stats.toJson(),
        'car': career.map((e) => e.toJson()).toList(),
        'tr': transfers.map((e) => e.toJson()).toList(),
        'cp': caps, 'ig': intGoals, 'cl': capLocked ? 1 : 0, 'v': value,
        'rp': double.parse(reputation.toStringAsFixed(1)),
        'pm': promises.map((e) => e.toJson()).toList(),
        'jd': joinedDay, 'fs': freeSinceDay, 'tf': trainingFocus,
        'rt': retrainPos, 'lm': lastMatchDay, 'ud': unhappyDays,
        'yc': youthCaps, 'tp': trophies, 'aw': awards,
      };

  factory Player.fromJson(Map<String, dynamic> j) {
    final p = Player(
      id: j['i'], first: j['f'], last: j['l'], nationId: j['n'],
      nation2: j['n2'], birthDay: j['b'], height: j['h'], weight: j['w'],
      foot: j['ft'], pos: Pos.values[j['p']],
      posRatings: Uint8List.fromList((j['pr'] as List).cast<int>()),
      attrs: Uint8List.fromList((j['a'] as List).cast<int>()),
      pa: j['pa'], clubId: j['c'],
    );
    p.devAccum = (j['da'] as num).toDouble();
    if (j['ct'] != null) p.contract = Contract.fromJson(j['ct']);
    if (j['ln'] != null) p.loan = Loan.fromJson(j['ln']);
    p.squad = j['sq']; p.shirt = j['sh']; p.status = j['st'];
    p.morale = (j['mo'] as num).toDouble();
    p.condition = (j['co'] as num).toDouble();
    p.sharpness = (j['sp'] as num).toDouble();
    if (j['inj'] != null) p.injury = Injury.fromJson(j['inj']);
    p.injuryLoad = j['il']; p.suspended = j['su']; p.yellowAcc = j['ya'];
    p.stats = SeasonStats.fromJson(j['ss']);
    p.career = (j['car'] as List).map((e) => CareerEntry.fromJson(e)).toList();
    p.transfers = (j['tr'] as List).map((e) => TransferRecord.fromJson(e)).toList();
    p.caps = j['cp']; p.intGoals = j['ig']; p.capLocked = j['cl'] == 1;
    p.value = j['v']; p.reputation = (j['rp'] as num).toDouble();
    p.promises = (j['pm'] as List).map((e) => Promise.fromJson(e)).toList();
    p.joinedDay = j['jd']; p.freeSinceDay = j['fs']; p.trainingFocus = j['tf'];
    p.retrainPos = j['rt']; p.lastMatchDay = j['lm']; p.unhappyDays = j['ud'];
    p.youthCaps = j['yc'] ?? 0; p.trophies = j['tp'] ?? 0;
    p.awards = ((j['aw'] ?? []) as List).cast<String>();
    return p;
  }
}

/// Compact record kept for retired players (history and Hall of Fame).
class RetiredPlayer {
  int id;
  String name;
  int nationId;
  int retiredYear;
  int apps, goals, caps, trophies;
  int lastClubId;
  int peakCa;
  List<String> awards;
  RetiredPlayer(this.id, this.name, this.nationId, this.retiredYear, this.apps,
      this.goals, this.caps, this.trophies, this.lastClubId, this.peakCa, this.awards);
  List toJson() => [id, name, nationId, retiredYear, apps, goals, caps, trophies, lastClubId, peakCa, awards];
  factory RetiredPlayer.fromJson(List j) => RetiredPlayer(j[0], j[1], j[2],
      j[3], j[4], j[5], j[6], j[7], j[8], j[9], (j[10] as List).cast<String>());
}

enum StaffRole {
  manager, assistant, coach, gkCoach, fitnessCoach, youthCoach, analyst,
  scout, chiefScout, directorOfFootball, sportingDirector, technicalDirector,
  doctor, physio, sportsScientist
}

extension StaffRoleX on StaffRole {
  String get label => const [
        'Manager', 'Assistant Manager', 'Coach', 'Goalkeeping Coach',
        'Fitness Coach', 'Youth Coach', 'Tactical Analyst', 'Scout',
        'Chief Scout', 'Director of Football', 'Sporting Director',
        'Technical Director', 'Club Doctor', 'Physiotherapist',
        'Sports Scientist'
      ][index];
}

/// Staff attribute indices (1-20).
class SA {
  static const attacking = 0, defending = 1, technical = 2, tactical = 3,
      mental = 4, fitness = 5, goalkeeping = 6, youth = 7, judgingAbility = 8,
      judgingPotential = 9, motivation = 10, discipline = 11,
      manManagement = 12, tacticalKnowledge = 13, negotiation = 14,
      physiotherapy = 15, sportsScience = 16, medicine = 17,
      adaptability = 18, determination = 19, media = 20;
  static const count = 21;
  static const names = [
    'Coaching: Attacking', 'Coaching: Defending', 'Coaching: Technical',
    'Coaching: Tactical', 'Coaching: Mental', 'Coaching: Fitness',
    'Coaching: Goalkeeping', 'Working with Youngsters', 'Judging Ability',
    'Judging Potential', 'Motivating', 'Discipline', 'Man Management',
    'Tactical Knowledge', 'Negotiating', 'Physiotherapy', 'Sports Science',
    'Medicine', 'Adaptability', 'Determination', 'Media Handling'
  ];

  /// Attributes most relevant for each role (used for quality ratings).
  static List<int> keyFor(StaffRole r) {
    switch (r) {
      case StaffRole.manager:
      case StaffRole.assistant:
        return [tacticalKnowledge, motivation, manManagement, discipline, judgingAbility, tactical];
      case StaffRole.coach:
        return [attacking, defending, technical, tactical, mental];
      case StaffRole.gkCoach:
        return [goalkeeping, technical, mental];
      case StaffRole.fitnessCoach:
        return [fitness, sportsScience, motivation];
      case StaffRole.youthCoach:
        return [youth, technical, mental, judgingPotential];
      case StaffRole.analyst:
        return [tacticalKnowledge, tactical, judgingAbility];
      case StaffRole.scout:
      case StaffRole.chiefScout:
        return [judgingAbility, judgingPotential, adaptability];
      case StaffRole.directorOfFootball:
      case StaffRole.sportingDirector:
      case StaffRole.technicalDirector:
        return [negotiation, judgingAbility, judgingPotential, manManagement];
      case StaffRole.doctor:
        return [medicine, physiotherapy, sportsScience];
      case StaffRole.physio:
        return [physiotherapy, medicine];
      case StaffRole.sportsScientist:
        return [sportsScience, fitness, medicine];
    }
  }
}

class Staff {
  int id;
  String first, last;
  int nationId;
  int birthDay;
  StaffRole role;
  Uint8List attrs;
  double reputation; // 0-100
  int clubId; // -1 unemployed
  int nationalTeamId = -1;
  int wage;
  int expiry;
  int formation; // preferred formation index
  int style; // preferred style index
  int matches = 0, wins = 0, draws = 0, losses = 0;
  List<String> trophies = [];
  double boardConfidence = 60;
  int formerPlayerId = -1;

  Staff({
    required this.id,
    required this.first,
    required this.last,
    required this.nationId,
    required this.birthDay,
    required this.role,
    required this.attrs,
    required this.reputation,
    this.clubId = -1,
    this.wage = 0,
    this.expiry = 0,
    this.formation = 0,
    this.style = 0,
  });

  String get name => '$first $last';
  int age(int today) => GameDate.ageOn(birthDay, today);

  /// Overall quality for the current role on a 1-20 scale.
  double get quality {
    final keys = SA.keyFor(role);
    var s = 0.0;
    for (final k in keys) {
      s += attrs[k];
    }
    return s / keys.length;
  }

  Map<String, dynamic> toJson() => {
        'i': id, 'f': first, 'l': last, 'n': nationId, 'b': birthDay,
        'r': role.index, 'a': attrs.toList(),
        'rp': double.parse(reputation.toStringAsFixed(1)), 'c': clubId,
        'nt': nationalTeamId, 'w': wage, 'e': expiry, 'fm': formation,
        'sy': style, 'm': [matches, wins, draws, losses], 'tr': trophies,
        'bc': boardConfidence.round(), 'fp': formerPlayerId,
      };

  factory Staff.fromJson(Map<String, dynamic> j) {
    final s = Staff(
      id: j['i'], first: j['f'], last: j['l'], nationId: j['n'],
      birthDay: j['b'], role: StaffRole.values[j['r']],
      attrs: Uint8List.fromList((j['a'] as List).cast<int>()),
      reputation: (j['rp'] as num).toDouble(), clubId: j['c'],
      wage: j['w'], expiry: j['e'], formation: j['fm'], style: j['sy'],
    );
    s.nationalTeamId = j['nt'];
    final m = j['m'] as List;
    s.matches = m[0]; s.wins = m[1]; s.draws = m[2]; s.losses = m[3];
    s.trophies = (j['tr'] as List).cast<String>();
    s.boardConfidence = (j['bc'] as num).toDouble();
    s.formerPlayerId = j['fp'];
    return s;
  }
}

/// Manager attribute indices for the user (1-20).
class MA {
  static const tactical = 0, development = 1, motivation = 2, discipline = 3,
      manManagement = 4, judgingAbility = 5, judgingPotential = 6,
      negotiation = 7, media = 8, adaptability = 9;
  static const count = 10;
  static const names = [
    'Tactical Knowledge', 'Player Development', 'Motivation', 'Discipline',
    'Man Management', 'Judging Player Ability', 'Judging Player Potential',
    'Negotiation', 'Media Handling', 'Adaptability'
  ];
}

class ManagerStint {
  int teamId;
  bool national;
  String teamName;
  int startDay;
  int endDay; // -1 ongoing
  int matches = 0, wins = 0, draws = 0, losses = 0;
  List<String> trophies = [];
  String leftReason = '';
  ManagerStint(this.teamId, this.national, this.teamName, this.startDay, [this.endDay = -1]);
  List toJson() => [teamId, national ? 1 : 0, teamName, startDay, endDay,
        matches, wins, draws, losses, trophies, leftReason];
  factory ManagerStint.fromJson(List j) {
    final s = ManagerStint(j[0], j[1] == 1, j[2], j[3], j[4]);
    s.matches = j[5]; s.wins = j[6]; s.draws = j[7]; s.losses = j[8];
    s.trophies = (j[9] as List).cast<String>();
    s.leftReason = j[10];
    return s;
  }
}

class UserManager {
  String first, last;
  int nationId;
  int birthDay;
  String language;
  int avatarStyle;
  int avatarColor;
  int qualification; // 0 none, 1 C, 2 B, 3 A, 4 Pro
  int playingCareer; // 0 none, 1 amateur, 2 semi-pro, 3 professional, 4 international
  int philosophy; // index into philosophies
  int formation;
  int style;
  Uint8List attrs;
  double reputation;
  int clubId = -1;
  int nationalTeamId = -1;
  int wage = 0;
  int expiry = 0;
  int ntExpiry = 0;
  List<ManagerStint> stints = [];
  List<String> trophies = [];
  int earnings = 0;
  int unemployedSince = 0;
  double jobSecurity = 60;
  double fanSupport = 60;
  double mediaRep = 50;

  UserManager({
    required this.first,
    required this.last,
    required this.nationId,
    required this.birthDay,
    this.language = 'en',
    this.avatarStyle = 0,
    this.avatarColor = 0,
    this.qualification = 1,
    this.playingCareer = 0,
    this.philosophy = 0,
    this.formation = 0,
    this.style = 0,
    required this.attrs,
    required this.reputation,
  });

  String get name => '$first $last';

  static const qualNames = ['None', 'National C Licence', 'National B Licence',
    'Continental A Licence', 'Continental Pro Licence'];
  static const careerNames = ['No playing career', 'Amateur player',
    'Semi-professional player', 'Professional player', 'International player'];
  static const philosophies = ['Develop youth', 'Attractive football',
    'Win at all costs', 'Pragmatic & organised', 'Financially prudent',
    'Building a dynasty'];

  int get totalMatches => stints.fold(0, (a, s) => a + s.matches);
  int get totalWins => stints.fold(0, (a, s) => a + s.wins);
  int get totalDraws => stints.fold(0, (a, s) => a + s.draws);
  int get totalLosses => stints.fold(0, (a, s) => a + s.losses);

  ManagerStint? currentStint(bool national) {
    for (final s in stints.reversed) {
      if (s.national == national && s.endDay == -1) return s;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'f': first, 'l': last, 'n': nationId, 'b': birthDay, 'lg': language,
        'as': avatarStyle, 'ac': avatarColor, 'q': qualification,
        'pc': playingCareer, 'ph': philosophy, 'fm': formation, 'sy': style,
        'a': attrs.toList(), 'rp': reputation, 'c': clubId,
        'nt': nationalTeamId, 'w': wage, 'e': expiry, 'ne': ntExpiry,
        'stn': stints.map((s) => s.toJson()).toList(), 'tr': trophies,
        'er': earnings, 'us': unemployedSince, 'js': jobSecurity,
        'fs': fanSupport, 'mr': mediaRep,
      };

  factory UserManager.fromJson(Map<String, dynamic> j) {
    final m = UserManager(
      first: j['f'], last: j['l'], nationId: j['n'], birthDay: j['b'],
      language: j['lg'], avatarStyle: j['as'], avatarColor: j['ac'],
      qualification: j['q'], playingCareer: j['pc'], philosophy: j['ph'],
      formation: j['fm'], style: j['sy'],
      attrs: Uint8List.fromList((j['a'] as List).cast<int>()),
      reputation: (j['rp'] as num).toDouble(),
    );
    m.clubId = j['c']; m.nationalTeamId = j['nt']; m.wage = j['w'];
    m.expiry = j['e']; m.ntExpiry = j['ne'] ?? 0;
    m.stints = (j['stn'] as List).map((e) => ManagerStint.fromJson(e)).toList();
    m.trophies = (j['tr'] as List).cast<String>();
    m.earnings = j['er']; m.unemployedSince = j['us'];
    m.jobSecurity = (j['js'] as num).toDouble();
    m.fanSupport = (j['fs'] as num).toDouble();
    m.mediaRep = (j['mr'] as num).toDouble();
    return m;
  }
}
