enum MsgCat {
  board, player, staff, scouting, transfer, injury, media, competition, match,
  job, contract, finance, youth, general
}

extension MsgCatX on MsgCat {
  String get label => const [
        'Board', 'Players', 'Staff', 'Scouting', 'Transfers', 'Medical',
        'Media', 'Competitions', 'Matches', 'Jobs', 'Contracts', 'Finance',
        'Youth', 'General'
      ][index];
}

class Message {
  int id;
  int day;
  MsgCat cat;
  String title;
  String body;
  bool read = false;
  bool archived = false;
  int priority; // 0 normal, 1 important, 2 urgent
  String action; // '' none
  int ref;
  bool actionDone = false;
  Message({required this.id, required this.day, required this.cat,
      required this.title, required this.body, this.priority = 0,
      this.action = '', this.ref = -1});
  Map<String, dynamic> toJson() => {
        'i': id, 'd': day, 'c': cat.index, 't': title, 'b': body,
        'r': read ? 1 : 0, 'a': archived ? 1 : 0, 'p': priority,
        'ac': action, 'rf': ref, 'ad': actionDone ? 1 : 0,
      };
  factory Message.fromJson(Map<String, dynamic> j) {
    final m = Message(id: j['i'], day: j['d'], cat: MsgCat.values[j['c']],
        title: j['t'], body: j['b'], priority: j['p'], action: j['ac'], ref: j['rf']);
    m.read = j['r'] == 1; m.archived = j['a'] == 1; m.actionDone = j['ad'] == 1;
    return m;
  }
}

enum NewsCat {
  transfer, match, table, injury, manager, award, club, finance, international,
  youth, rivalry
}

extension NewsCatX on NewsCat {
  String get label => const [
        'Transfers', 'Results', 'Tables', 'Injuries', 'Managers', 'Awards',
        'Clubs', 'Finance', 'International', 'Youth', 'Rivalries'
      ][index];
}

class NewsItem {
  int id;
  int day;
  NewsCat cat;
  String headline;
  String body;
  int nationId;
  List<int> clubs;
  int importance; // 0-3
  NewsItem({required this.id, required this.day, required this.cat,
      required this.headline, required this.body, this.nationId = -1,
      List<int>? clubs, this.importance = 1})
      : clubs = clubs ?? [];
  List toJson() => [id, day, cat.index, headline, body, nationId, clubs, importance];
  factory NewsItem.fromJson(List j) => NewsItem(id: j[0], day: j[1],
      cat: NewsCat.values[j[2]], headline: j[3], body: j[4], nationId: j[5],
      clubs: (j[6] as List).cast<int>().toList(), importance: j[7]);
}

class TransferOffer {
  int id;
  int playerId;
  int buyerId;
  int sellerId; // -1 free agent
  int fee;
  int installments; // number of monthly installments (0 = up front)
  int sellOnPct;
  int addOns; // bonus paid after 25 appearances
  bool loan;
  int loanEndDay;
  int wagePct;
  int optionFee;
  bool obligation;
  int swapPlayerId;
  int status; // 0 pending, 1 fee agreed (awaiting contract), 2 rejected, 3 countered, 4 completed, 5 collapsed
  int counterFee;
  int day;
  int respondBy;
  bool userBuyer;
  String note = '';

  TransferOffer({required this.id, required this.playerId, required this.buyerId,
      required this.sellerId, required this.fee, this.installments = 0,
      this.sellOnPct = 0, this.addOns = 0, this.loan = false,
      this.loanEndDay = 0, this.wagePct = 100, this.optionFee = 0,
      this.obligation = false, this.swapPlayerId = -1, this.status = 0,
      this.counterFee = 0, required this.day, required this.respondBy,
      this.userBuyer = false});

  static const statusNames = ['Pending', 'Fee agreed', 'Rejected', 'Counter-offer', 'Completed', 'Collapsed'];

  List toJson() => [id, playerId, buyerId, sellerId, fee, installments,
        sellOnPct, addOns, loan ? 1 : 0, loanEndDay, wagePct, optionFee,
        obligation ? 1 : 0, swapPlayerId, status, counterFee, day, respondBy,
        userBuyer ? 1 : 0, note];
  factory TransferOffer.fromJson(List j) {
    final o = TransferOffer(id: j[0], playerId: j[1], buyerId: j[2],
        sellerId: j[3], fee: j[4], installments: j[5], sellOnPct: j[6],
        addOns: j[7], loan: j[8] == 1, loanEndDay: j[9], wagePct: j[10],
        optionFee: j[11], obligation: j[12] == 1, swapPlayerId: j[13],
        status: j[14], counterFee: j[15], day: j[16], respondBy: j[17],
        userBuyer: j[18] == 1);
    o.note = j[19];
    return o;
  }
}

/// A deferred payment (transfer installments, sell-on fees, bonuses).
class Payment {
  int from, to, amount, day;
  String reason;
  Payment(this.from, this.to, this.amount, this.day, this.reason);
  List toJson() => [from, to, amount, day, reason];
  factory Payment.fromJson(List j) => Payment(j[0], j[1], j[2], j[3], j[4]);
}

/// Sell-on clause held by a former club.
class SellOn {
  int playerId, clubId, pct;
  SellOn(this.playerId, this.clubId, this.pct);
  List toJson() => [playerId, clubId, pct];
  factory SellOn.fromJson(List j) => SellOn(j[0], j[1], j[2]);
}

class ScoutAssignment {
  int scoutId;
  int type; // 0 nation, 1 confederation, 2 position, 3 age group (U21), 4 free agents, 5 wonderkids, 6 league, 7 specific player
  String param;
  int endDay;
  ScoutAssignment(this.scoutId, this.type, this.param, this.endDay);
  static const typeNames = ['Country', 'Continent', 'Position', 'Under-21s',
    'Free agents', 'Wonderkids', 'League', 'Player'];
  List toJson() => [scoutId, type, param, endDay];
  factory ScoutAssignment.fromJson(List j) => ScoutAssignment(j[0], j[1], j[2], j[3]);
}

class ScoutReport {
  int playerId;
  int day;
  int scoutId;
  int estCa, estPa;
  int grade; // 0 A .. 4 E
  String notes;
  ScoutReport(this.playerId, this.day, this.scoutId, this.estCa, this.estPa, this.grade, this.notes);
  List toJson() => [playerId, day, scoutId, estCa, estPa, grade, notes];
  factory ScoutReport.fromJson(List j) => ScoutReport(j[0], j[1], j[2], j[3], j[4], j[5], j[6]);
  static const grades = ['A', 'B', 'C', 'D', 'E'];
}

class AwardRecord {
  int season;
  String name;
  String scope;
  int playerId; // or staff id, -1
  String winnerName;
  String teamName;
  String detail;
  AwardRecord(this.season, this.name, this.scope, this.playerId, this.winnerName, this.teamName, this.detail);
  List toJson() => [season, name, scope, playerId, winnerName, teamName, detail];
  factory AwardRecord.fromJson(List j) => AwardRecord(j[0], j[1], j[2], j[3], j[4], j[5], j[6]);
}

/// Detailed match report stored for matches the user is involved in.
class MatchReport {
  int fixtureId;
  List<List> events; // [minute, type, side, text]
  List<int> statsH, statsA;
  Map<int, double> ratings;
  int motm;
  MatchReport(this.fixtureId, this.events, this.statsH, this.statsA, this.ratings, this.motm);
  static const statNames = ['Possession %', 'Shots', 'On target', 'Blocked',
    'xG (x100)', 'Big chances', 'Passes', 'Pass accuracy %', 'Key passes',
    'Crosses', 'Cross accuracy %', 'Tackles', 'Interceptions', 'Fouls',
    'Corners', 'Offsides', 'Saves', 'Yellow cards', 'Red cards'];
  Map<String, dynamic> toJson() => {
        'f': fixtureId, 'e': events, 'h': statsH, 'a': statsA,
        'r': ratings.entries.expand((e) => [e.key, (e.value * 10).round()]).toList(),
        'm': motm,
      };
  factory MatchReport.fromJson(Map<String, dynamic> j) {
    final r = <int, double>{};
    final l = (j['r'] as List).cast<int>();
    for (var i = 0; i + 1 < l.length; i += 2) {
      r[l[i]] = l[i + 1] / 10;
    }
    return MatchReport(j['f'], (j['e'] as List).map((e) => e as List).toList(),
        (j['h'] as List).cast<int>().toList(), (j['a'] as List).cast<int>().toList(), r, j['m']);
  }
}

enum GameMode { career, unemployed, nationalTeam, createClub, customDatabase, challenge, historical, sandbox }

extension GameModeX on GameMode {
  String get label => const [
        'Career Mode', 'Unemployed Manager', 'National Team Mode', 'Create-a-Club',
        'Custom Database', 'Challenge Mode', 'Historical Season', 'Sandbox Mode'
      ][index];
}

class Challenge {
  final String id, name, description;
  const Challenge(this.id, this.name, this.description);
}

const challenges = [
  Challenge('survive', 'Great Escape', 'Take over a club tipped for relegation and keep them up.'),
  Challenge('cup', 'Cup Run', 'Win a domestic cup within two seasons.'),
  Challenge('rise', 'From the Bottom', 'Take a bottom-tier club to the top division.'),
  Challenge('continental', 'Continental Glory', 'Win a continental club competition.'),
  Challenge('academy', 'Academy Builder', 'Give 5 academy graduates 20+ first-team appearances in a season.'),
  Challenge('nospend', 'Moneyball', 'Win a league title without spending on transfer fees.'),
  Challenge('giant', 'Restore a Fallen Giant', 'Lead a high-reputation club from a lower division back to the top tier.'),
];

class GameSettings {
  int difficulty; // 0 easy, 1 normal, 2 hard, 3 realistic
  double boardPatience; // multiplier
  double negotiationHardness;
  double financePressure;
  double aiStrength;
  double randomness;
  GameMode mode;
  String challengeId;
  int challengeStartDay = 0;
  int challengeStatus = 0; // 0 running, 1 complete, 2 failed
  int dbSize; // 0 compact, 1 standard, 2 large
  String database;
  bool sandboxEdit;
  /// Simulation detail: 0 fast (only the user's matches in detail),
  /// 1 balanced (user's nation at level 2), 2 full (everything at level 2).
  int simDetail = 1;
  bool autosave = true;
  int autosaveDays = 7;

  GameSettings({this.difficulty = 1, this.boardPatience = 1, this.negotiationHardness = 1,
      this.financePressure = 1, this.aiStrength = 1, this.randomness = 1,
      this.mode = GameMode.career, this.challengeId = '', this.dbSize = 1,
      this.database = 'open_world', this.sandboxEdit = false});

  static const difficultyNames = ['Easy', 'Normal', 'Hard', 'Realistic'];

  void applyDifficulty(int d) {
    difficulty = d;
    switch (d) {
      case 0: boardPatience = 1.5; negotiationHardness = 0.75; financePressure = 0.7; aiStrength = 0.9; randomness = 1.0; break;
      case 1: boardPatience = 1.0; negotiationHardness = 1.0; financePressure = 1.0; aiStrength = 1.0; randomness = 1.0; break;
      case 2: boardPatience = 0.75; negotiationHardness = 1.25; financePressure = 1.3; aiStrength = 1.08; randomness = 1.0; break;
      case 3: boardPatience = 0.8; negotiationHardness = 1.2; financePressure = 1.25; aiStrength = 1.05; randomness = 1.25; break;
    }
  }

  Map<String, dynamic> toJson() => {
        'd': difficulty, 'bp': boardPatience, 'nh': negotiationHardness,
        'fp': financePressure, 'ai': aiStrength, 'ra': randomness,
        'm': mode.index, 'ch': challengeId, 'cs': challengeStartDay,
        'cst': challengeStatus, 'db': dbSize, 'dbn': database,
        'se': sandboxEdit ? 1 : 0, 'sd': simDetail, 'as': autosave ? 1 : 0,
        'ad': autosaveDays,
      };
  factory GameSettings.fromJson(Map<String, dynamic> j) {
    final s = GameSettings(difficulty: j['d'],
        boardPatience: (j['bp'] as num).toDouble(),
        negotiationHardness: (j['nh'] as num).toDouble(),
        financePressure: (j['fp'] as num).toDouble(),
        aiStrength: (j['ai'] as num).toDouble(),
        randomness: (j['ra'] as num).toDouble(),
        mode: GameMode.values[j['m']], challengeId: j['ch'], dbSize: j['db'],
        database: j['dbn'], sandboxEdit: j['se'] == 1);
    s.challengeStartDay = j['cs']; s.challengeStatus = j['cst'];
    s.simDetail = j['sd'] ?? 1;
    s.autosave = (j['as'] ?? 1) == 1;
    s.autosaveDays = j['ad'] ?? 7;
    return s;
  }
}

/// Weekly training plan for the user's club.
class TrainingPlan {
  // 7 days x 2 sessions; values index into [categories]; -1 rest
  List<int> sessions;
  int intensity; // 0 light, 1 normal, 2 intense
  int teamFocus; // additional focus category
  TrainingPlan()
      : sessions = [6, 1, 0, 2, 4, 7, 8, -1, 3, 5, 9, 2, -1, -1],
        intensity = 1,
        teamFocus = 2;
  static const categories = ['Attacking', 'Defending', 'Possession',
    'Physical', 'Tactical', 'Set Pieces', 'Goalkeeping', 'Team Cohesion',
    'Recovery', 'Match Preparation', 'Individual'];
  static const intensityNames = ['Light', 'Normal', 'Intense'];
  Map<String, dynamic> toJson() => {'s': sessions, 'i': intensity, 'f': teamFocus};
  factory TrainingPlan.fromJson(Map<String, dynamic> j) {
    final t = TrainingPlan();
    t.sessions = (j['s'] as List).cast<int>().toList();
    t.intensity = j['i']; t.teamFocus = j['f'];
    return t;
  }
}
