import 'tactics.dart';

class Nation {
  int id;
  String code;
  String name;
  String confed;
  double clubStrength; // 1-100 domestic league strength (evolves)
  double ntBase; // 1-100 national team baseline
  String namePools;
  int seasonMonth;
  List<String> cities;
  double elo;
  int youthRating; // 1-20 national youth development
  List<int> leagueIds = [];
  int cupId = -1;
  int superCupId = -1;
  int playoffId = -1;
  int ntManagerId = -1; // staff id; -2 = user
  Tactic ntTactic = Tactic();
  List<int> ntSquad = [];
  List<double> coefficients = []; // last seasons, newest last
  int ntPlayed = 0, ntWon = 0, ntDrawn = 0, ntLost = 0;
  List<String> ntTrophies = [];
  int currentSeason = 0; // season label (start year) of the domestic season
  bool seasonActive = false;
  int seasonStartDay = 0;
  int seasonEndDay = 0;
  String cupName = '';
  String superCupName = '';

  Nation({
    required this.id,
    required this.code,
    required this.name,
    required this.confed,
    required this.clubStrength,
    required this.ntBase,
    required this.namePools,
    required this.seasonMonth,
    required this.cities,
    required this.elo,
    required this.youthRating,
  });

  bool get calendarYear => seasonMonth < 7;
  double get coefficient {
    if (coefficients.isEmpty) return clubStrength / 10;
    var s = 0.0;
    for (final c in coefficients) {
      s += c;
    }
    return s / coefficients.length;
  }

  Map<String, dynamic> toJson() => {
        'i': id, 'c': code, 'n': name, 'cf': confed, 'cs': clubStrength,
        'nb': ntBase, 'np': namePools, 'sm': seasonMonth, 'ct': cities,
        'e': double.parse(elo.toStringAsFixed(2)), 'yr': youthRating, 'li': leagueIds, 'cu': cupId,
        'sc': superCupId, 'po': playoffId, 'nm': ntManagerId,
        'tt': ntTactic.toJson(), 'sq': ntSquad, 'co': coefficients,
        'rec': [ntPlayed, ntWon, ntDrawn, ntLost], 'tr': ntTrophies,
        'cs2': currentSeason, 'sa': seasonActive ? 1 : 0, 'ssd': seasonStartDay,
        'sed': seasonEndDay, 'cn': cupName, 'scn': superCupName,
      };

  factory Nation.fromJson(Map<String, dynamic> j) {
    final n = Nation(
      id: j['i'], code: j['c'], name: j['n'], confed: j['cf'],
      clubStrength: (j['cs'] as num).toDouble(), ntBase: (j['nb'] as num).toDouble(),
      namePools: j['np'], seasonMonth: j['sm'],
      cities: (j['ct'] as List).cast<String>(), elo: (j['e'] as num).toDouble(),
      youthRating: j['yr'],
    );
    n.leagueIds = (j['li'] as List).cast<int>();
    n.cupId = j['cu']; n.superCupId = j['sc']; n.playoffId = j['po'];
    n.ntManagerId = j['nm']; n.ntTactic = Tactic.fromJson(j['tt']);
    n.ntSquad = (j['sq'] as List).cast<int>();
    n.coefficients = (j['co'] as List).map((e) => (e as num).toDouble()).toList();
    final r = (j['rec'] as List).cast<int>();
    n.ntPlayed = r[0]; n.ntWon = r[1]; n.ntDrawn = r[2]; n.ntLost = r[3];
    n.ntTrophies = (j['tr'] as List).cast<String>();
    n.currentSeason = j['cs2']; n.seasonActive = j['sa'] == 1;
    n.seasonStartDay = j['ssd']; n.seasonEndDay = j['sed'];
    n.cupName = j['cn']; n.superCupName = j['scn'];
    return n;
  }
}

/// A facility upgrade project.
class Project {
  int type; // 0 training, 1 youth facilities, 2 youth recruitment, 3 medical, 4 scouting, 5 stadium expansion, 6 new stadium, 7 pitch
  int cost;
  int completeDay;
  int amount; // new level or added seats
  Project(this.type, this.cost, this.completeDay, this.amount);
  List toJson() => [type, cost, completeDay, amount];
  factory Project.fromJson(List j) => Project(j[0], j[1], j[2], j[3]);
  static const names = ['Training facilities', 'Youth facilities',
    'Youth recruitment network', 'Medical centre', 'Recruitment department',
    'Stadium expansion', 'New stadium', 'Pitch renovation'];
}

class SeasonRecord {
  int season;
  String compName;
  int tier;
  int position;
  int points;
  String cupResult;
  SeasonRecord(this.season, this.compName, this.tier, this.position, this.points, this.cupResult);
  List toJson() => [season, compName, tier, position, points, cupResult];
  factory SeasonRecord.fromJson(List j) => SeasonRecord(j[0], j[1], j[2], j[3], j[4], j[5]);
}

class Trophy {
  int season;
  String name;
  Trophy(this.season, this.name);
  List toJson() => [season, name];
  factory Trophy.fromJson(List j) => Trophy(j[0], j[1]);
}

/// Income and expenditure categories.
class Fin {
  static const income = ['Matchday', 'Season tickets', 'Broadcasting',
    'Sponsorship', 'Merchandise', 'Prize money', 'Player sales', 'Commercial',
    'Loans received', 'Owner investment'];
  static const expense = ['Player wages', 'Staff wages', 'Transfer fees',
    'Bonuses', 'Stadium maintenance', 'Facilities', 'Youth academy',
    'Scouting', 'Travel', 'Medical', 'Loan repayments', 'Agent fees'];
  // income indices
  static const matchday = 0, seasonTickets = 1, tv = 2, sponsor = 3,
      merch = 4, prize = 5, sales = 6, commercial = 7, loanIn = 8, owner = 9;
  // expense indices
  static const wages = 0, staffWages = 1, transfers = 2, bonuses = 3,
      stadium = 4, facilities = 5, youth = 6, scouting = 7, travel = 8,
      medical = 9, loanRepay = 10, agentFees = 11;
}

class MonthReport {
  int day;
  int income;
  int expense;
  int balance;
  MonthReport(this.day, this.income, this.expense, this.balance);
  List toJson() => [day, income, expense, balance];
  factory MonthReport.fromJson(List j) => MonthReport(j[0], j[1], j[2], j[3]);
}

class Club {
  int id;
  String name;
  String shortName;
  int nationId;
  String city;
  int founded;
  int color1, color2;
  int badgeShape = 0;
  double reputation; // 0-100
  int leagueId = -1;
  String stadiumName;
  int capacity;
  double pitch = 80; // 0-100
  bool stadiumOwned = true;
  int training, youthFac, youthRecruit, medical, scouting;
  List<Project> projects = [];
  // Finances
  int balance;
  int transferBudget = 0;
  int wageBudget = 0; // weekly
  int debt = 0;
  int loanWeekly = 0;
  int ticketPrice;
  int seasonTickets = 0;
  int sponsorAnnual = 0;
  int sponsorExpiry = 0;
  int namingRights = 0;
  List<int> seasonIncome = List.filled(Fin.income.length, 0);
  List<int> seasonExpense = List.filled(Fin.expense.length, 0);
  List<int> lastSeasonIncome = List.filled(Fin.income.length, 0);
  List<int> lastSeasonExpense = List.filled(Fin.expense.length, 0);
  int monthIncome = 0, monthExpense = 0;
  List<MonthReport> reports = [];
  List<int> lossHistory = []; // season results for financial fair play
  int ffpWarnings = 0;
  bool transferEmbargo = false;
  bool inAdministration = false;
  int pointsDeduction = 0;
  // Board & owner
  double boardConfidence = 65;
  int targetPosition = 10;
  int cupTarget = 1; // 0 none, 1 good run, 2 win
  int ownerType; // 0 members, 1 local business, 2 wealthy, 3 state backed
  String ownerName = '';
  double boardPatience = 50;
  int vision = 0; // 0 compete, 1 develop youth, 2 financial stability, 3 attractive football
  // Fans & culture
  double fanSatisfaction = 60;
  double fanLoyalty = 60;
  int baseAttendance;
  double atmosphere = 60;
  double cohesion = 60; // tactical familiarity & team chemistry
  double dressingRoom = 65;
  // Squad
  int managerId = -1; // staff id or -2 for user
  List<int> staffIds = [];
  Tactic tactic = Tactic();
  List<int> rivals = [];
  List<Trophy> trophies = [];
  List<SeasonRecord> history = [];
  List<int> legends = []; // retired player ids
  String recordWin = '';
  int recordAttendance = 0;
  int recordFeePaid = 0, recordFeeReceived = 0;
  bool userCreated = false;
  List<int> shortlist = [];

  Club({
    required this.id,
    required this.name,
    required this.shortName,
    required this.nationId,
    required this.city,
    required this.founded,
    required this.color1,
    required this.color2,
    required this.reputation,
    required this.stadiumName,
    required this.capacity,
    required this.training,
    required this.youthFac,
    required this.youthRecruit,
    required this.medical,
    required this.scouting,
    required this.balance,
    required this.ticketPrice,
    required this.ownerType,
    required this.baseAttendance,
  });

  static const ownerTypes = ['Supporter-owned', 'Local business owner', 'Wealthy investor', 'State-backed group'];
  static const visions = ['Compete for honours', 'Develop young talent', 'Financial stability', 'Attractive football'];

  void addIncome(int cat, int amount) {
    seasonIncome[cat] += amount;
    monthIncome += amount;
    balance += amount;
  }

  void addExpense(int cat, int amount) {
    seasonExpense[cat] += amount;
    monthExpense += amount;
    balance -= amount;
  }

  int get seasonIncomeTotal => seasonIncome.fold(0, (a, b) => a + b);
  int get seasonExpenseTotal => seasonExpense.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'i': id, 'n': name, 'sn': shortName, 'na': nationId, 'ci': city,
        'fo': founded, 'c1': color1, 'c2': color2, 'bs': badgeShape,
        'rp': double.parse(reputation.toStringAsFixed(2)), 'lg': leagueId,
        'sd': stadiumName, 'cap': capacity, 'pi': pitch.round(),
        'so': stadiumOwned ? 1 : 0,
        'fa': [training, youthFac, youthRecruit, medical, scouting],
        'pj': projects.map((p) => p.toJson()).toList(),
        'fin': [balance, transferBudget, wageBudget, debt, loanWeekly,
          ticketPrice, seasonTickets, sponsorAnnual, sponsorExpiry, namingRights,
          monthIncome, monthExpense, ffpWarnings, transferEmbargo ? 1 : 0,
          inAdministration ? 1 : 0, pointsDeduction],
        'si': seasonIncome, 'se': seasonExpense, 'lsi': lastSeasonIncome,
        'lse': lastSeasonExpense, 'rep': reports.map((r) => r.toJson()).toList(),
        'lh': lossHistory,
        'bd': [boardConfidence, targetPosition, cupTarget, ownerType,
          boardPatience, vision],
        'on': ownerName,
        'fn': [fanSatisfaction, fanLoyalty, baseAttendance, atmosphere,
          cohesion, dressingRoom],
        'mg': managerId, 'st': staffIds, 'tt': tactic.toJson(), 'rv': rivals,
        'tr': trophies.map((t) => t.toJson()).toList(),
        'hi': history.map((h) => h.toJson()).toList(), 'le': legends,
        'rec': [recordWin, recordAttendance, recordFeePaid, recordFeeReceived],
        'uc': userCreated ? 1 : 0, 'sl': shortlist,
      };

  factory Club.fromJson(Map<String, dynamic> j) {
    final fa = (j['fa'] as List).cast<int>();
    final fin = (j['fin'] as List).cast<int>();
    final bd = (j['bd'] as List);
    final fn = (j['fn'] as List);
    final c = Club(
      id: j['i'], name: j['n'], shortName: j['sn'], nationId: j['na'],
      city: j['ci'], founded: j['fo'], color1: j['c1'], color2: j['c2'],
      reputation: (j['rp'] as num).toDouble(), stadiumName: j['sd'],
      capacity: j['cap'], training: fa[0], youthFac: fa[1],
      youthRecruit: fa[2], medical: fa[3], scouting: fa[4], balance: fin[0],
      ticketPrice: fin[5], ownerType: (bd[3] as num).toInt(),
      baseAttendance: (fn[2] as num).toInt(),
    );
    c.badgeShape = j['bs']; c.leagueId = j['lg'];
    c.pitch = (j['pi'] as num).toDouble(); c.stadiumOwned = j['so'] == 1;
    c.projects = (j['pj'] as List).map((p) => Project.fromJson(p)).toList();
    c.transferBudget = fin[1]; c.wageBudget = fin[2]; c.debt = fin[3];
    c.loanWeekly = fin[4]; c.seasonTickets = fin[6]; c.sponsorAnnual = fin[7];
    c.sponsorExpiry = fin[8]; c.namingRights = fin[9]; c.monthIncome = fin[10];
    c.monthExpense = fin[11]; c.ffpWarnings = fin[12];
    c.transferEmbargo = fin[13] == 1; c.inAdministration = fin[14] == 1;
    c.pointsDeduction = fin[15];
    c.seasonIncome = (j['si'] as List).cast<int>().toList();
    c.seasonExpense = (j['se'] as List).cast<int>().toList();
    c.lastSeasonIncome = (j['lsi'] as List).cast<int>().toList();
    c.lastSeasonExpense = (j['lse'] as List).cast<int>().toList();
    c.reports = (j['rep'] as List).map((r) => MonthReport.fromJson(r)).toList();
    c.lossHistory = (j['lh'] as List).cast<int>().toList();
    c.boardConfidence = (bd[0] as num).toDouble();
    c.targetPosition = (bd[1] as num).toInt();
    c.cupTarget = (bd[2] as num).toInt();
    c.boardPatience = (bd[4] as num).toDouble();
    c.vision = (bd[5] as num).toInt();
    c.ownerName = j['on'];
    c.fanSatisfaction = (fn[0] as num).toDouble();
    c.fanLoyalty = (fn[1] as num).toDouble();
    c.atmosphere = (fn[3] as num).toDouble();
    c.cohesion = (fn[4] as num).toDouble();
    c.dressingRoom = (fn[5] as num).toDouble();
    c.managerId = j['mg']; c.staffIds = (j['st'] as List).cast<int>().toList();
    c.tactic = Tactic.fromJson(j['tt']);
    c.rivals = (j['rv'] as List).cast<int>().toList();
    c.trophies = (j['tr'] as List).map((t) => Trophy.fromJson(t)).toList();
    c.history = (j['hi'] as List).map((h) => SeasonRecord.fromJson(h)).toList();
    c.legends = (j['le'] as List).cast<int>().toList();
    final rec = j['rec'] as List;
    c.recordWin = rec[0]; c.recordAttendance = rec[1];
    c.recordFeePaid = rec[2]; c.recordFeeReceived = rec[3];
    c.userCreated = j['uc'] == 1;
    c.shortlist = (j['sl'] as List).cast<int>().toList();
    return c;
  }
}
