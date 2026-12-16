enum CompKind {
  league, playoff, relegationPlayoff, cup, superCup, continental,
  continentalSuper, worldClub, international, qualifier, friendly
}

class LeagueRules {
  int clubs, legs, autoPromo, playoffTeams, releg;
  bool relPlayoff;
  int foreignLimit;
  int winPts = 3, drawPts = 1;
  LeagueRules({required this.clubs, required this.legs, required this.autoPromo,
      required this.playoffTeams, required this.releg, required this.relPlayoff,
      required this.foreignLimit});
  List toJson() => [clubs, legs, autoPromo, playoffTeams, releg, relPlayoff ? 1 : 0, foreignLimit, winPts, drawPts];
  factory LeagueRules.fromJson(List j) {
    final r = LeagueRules(clubs: j[0], legs: j[1], autoPromo: j[2],
        playoffTeams: j[3], releg: j[4], relPlayoff: j[5] == 1, foreignLimit: j[6]);
    r.winPts = j[7]; r.drawPts = j[8];
    return r;
  }
}

class TableRow {
  int team;
  int p = 0, w = 0, d = 0, l = 0, gf = 0, ga = 0, pts = 0;
  int hw = 0, hd = 0, hl = 0, aw = 0, ad = 0, al = 0;
  int deduction = 0;
  List<int> form = []; // 3 win, 1 draw, 0 loss (latest last)
  TableRow(this.team);
  int get gd => gf - ga;
  List toJson() => [team, p, w, d, l, gf, ga, pts, hw, hd, hl, aw, ad, al, deduction, form];
  factory TableRow.fromJson(List j) {
    final r = TableRow(j[0]);
    r.p = j[1]; r.w = j[2]; r.d = j[3]; r.l = j[4]; r.gf = j[5]; r.ga = j[6];
    r.pts = j[7]; r.hw = j[8]; r.hd = j[9]; r.hl = j[10]; r.aw = j[11];
    r.ad = j[12]; r.al = j[13]; r.deduction = j[14];
    r.form = (j[15] as List).cast<int>().toList();
    return r;
  }
}

class Group {
  String name;
  List<int> teams;
  Map<int, TableRow> rows = {};
  Group(this.name, this.teams) {
    for (final t in teams) {
      rows[t] = TableRow(t);
    }
  }
  Map<String, dynamic> toJson() => {'n': name, 't': teams, 'r': rows.values.map((r) => r.toJson()).toList()};
  factory Group.fromJson(Map<String, dynamic> j) {
    final g = Group(j['n'], (j['t'] as List).cast<int>().toList());
    for (final r in (j['r'] as List)) {
      final row = TableRow.fromJson(r);
      g.rows[row.team] = row;
    }
    return g;
  }
}

class Tie {
  int a, b;
  int legs;
  List<int> fixtures = [];
  int winner = -1;
  bool neutral;
  Tie(this.a, this.b, this.legs, {this.neutral = false});
  List toJson() => [a, b, legs, fixtures, winner, neutral ? 1 : 0];
  factory Tie.fromJson(List j) {
    final t = Tie(j[0], j[1], j[2], neutral: j[5] == 1);
    t.fixtures = (j[3] as List).cast<int>().toList();
    t.winner = j[4];
    return t;
  }
}

enum StageType { table, knockout }

class Stage {
  String name;
  StageType type;
  List<Group> groups = [];
  List<Tie> ties = [];
  int legs;
  int advancePerGroup; // for group stages
  int bestOthers; // number of best next-placed teams that also advance
  bool done = false;
  List<int> fixtureIds = [];
  Stage(this.name, this.type, {this.legs = 2, this.advancePerGroup = 0, this.bestOthers = 0});

  Map<String, dynamic> toJson() => {
        'n': name, 'ty': type.index, 'g': groups.map((g) => g.toJson()).toList(),
        't': ties.map((t) => t.toJson()).toList(), 'l': legs,
        'a': advancePerGroup, 'b': bestOthers, 'd': done ? 1 : 0, 'f': fixtureIds,
      };
  factory Stage.fromJson(Map<String, dynamic> j) {
    final s = Stage(j['n'], StageType.values[j['ty']], legs: j['l'],
        advancePerGroup: j['a'], bestOthers: j['b']);
    s.groups = (j['g'] as List).map((g) => Group.fromJson(g)).toList();
    s.ties = (j['t'] as List).map((t) => Tie.fromJson(t)).toList();
    s.done = j['d'] == 1;
    s.fixtureIds = (j['f'] as List).cast<int>().toList();
    return s;
  }
}

class CompHistory {
  int season;
  int winner, runnerUp;
  String winnerName, runnerUpName;
  String extra; // e.g. top scorer
  CompHistory(this.season, this.winner, this.runnerUp, this.winnerName, this.runnerUpName, [this.extra = '']);
  List toJson() => [season, winner, runnerUp, winnerName, runnerUpName, extra];
  factory CompHistory.fromJson(List j) => CompHistory(j[0], j[1], j[2], j[3], j[4], j[5]);
}

class Competition {
  int id;
  String key;
  String name;
  String shortName;
  CompKind kind;
  int nationId; // -1 for continental/global
  String confed; // '' for domestic, 'WORLD' for global
  int tier;
  double reputation;
  bool national; // participants are nations
  LeagueRules? rules;
  int season = 0;
  bool calendarYear = false;
  List<Stage> stages = [];
  int stageIndex = 0;
  List<int> participants = [];
  bool active = false;
  bool finished = false;
  int winnerId = -1, runnerUpId = -1;
  List<CompHistory> history = [];
  double prizePool; // EUR
  Map<String, dynamic> config;
  Map<int, int> scorers = {};
  Map<int, int> assists = {};
  int startDay = 0;
  int endDay = 0;
  int nextEditionDay = -1;

  Competition({
    required this.id,
    required this.key,
    required this.name,
    required this.shortName,
    required this.kind,
    this.nationId = -1,
    this.confed = '',
    this.tier = 1,
    required this.reputation,
    this.national = false,
    this.rules,
    this.prizePool = 0,
    Map<String, dynamic>? config,
  }) : config = config ?? {};

  Stage? get currentStage => stageIndex < stages.length ? stages[stageIndex] : null;

  String get seasonLabel => calendarYear || national
      ? '$season'
      : '$season/${((season + 1) % 100).toString().padLeft(2, '0')}';

  bool get isLeague => kind == CompKind.league;
  bool get isCup => kind == CompKind.cup || kind == CompKind.superCup ||
      kind == CompKind.continentalSuper || kind == CompKind.playoff ||
      kind == CompKind.relegationPlayoff;

  Map<String, dynamic> toJson() => {
        'i': id, 'k': key, 'n': name, 'sn': shortName, 'kd': kind.index,
        'na': nationId, 'cf': confed, 'tr': tier, 'rp': reputation,
        'nt': national ? 1 : 0, if (rules != null) 'ru': rules!.toJson(),
        'se': season, 'cy': calendarYear ? 1 : 0,
        'stg': stages.map((s) => s.toJson()).toList(), 'si': stageIndex,
        'pa': participants, 'ac': active ? 1 : 0, 'fi': finished ? 1 : 0,
        'w': winnerId, 'ru2': runnerUpId,
        'hi': history.map((h) => h.toJson()).toList(), 'pp': prizePool,
        'cfg': config,
        'sc': scorers.entries.expand((e) => [e.key, e.value]).toList(),
        'as': assists.entries.expand((e) => [e.key, e.value]).toList(),
        'sd': startDay, 'ed': endDay, 'ne': nextEditionDay,
      };

  factory Competition.fromJson(Map<String, dynamic> j) {
    final c = Competition(
      id: j['i'], key: j['k'], name: j['n'], shortName: j['sn'],
      kind: CompKind.values[j['kd']], nationId: j['na'], confed: j['cf'],
      tier: j['tr'], reputation: (j['rp'] as num).toDouble(),
      national: j['nt'] == 1,
      rules: j['ru'] != null ? LeagueRules.fromJson(j['ru']) : null,
      prizePool: (j['pp'] as num).toDouble(),
      config: Map<String, dynamic>.from(j['cfg'] as Map),
    );
    c.season = j['se']; c.calendarYear = j['cy'] == 1;
    c.stages = (j['stg'] as List).map((s) => Stage.fromJson(s)).toList();
    c.stageIndex = j['si']; c.participants = (j['pa'] as List).cast<int>().toList();
    c.active = j['ac'] == 1; c.finished = j['fi'] == 1;
    c.winnerId = j['w']; c.runnerUpId = j['ru2'];
    c.history = (j['hi'] as List).map((h) => CompHistory.fromJson(h)).toList();
    final sc = (j['sc'] as List).cast<int>();
    for (var i = 0; i + 1 < sc.length; i += 2) {
      c.scorers[sc[i]] = sc[i + 1];
    }
    final as = (j['as'] as List).cast<int>();
    for (var i = 0; i + 1 < as.length; i += 2) {
      c.assists[as[i]] = as[i + 1];
    }
    c.startDay = j['sd']; c.endDay = j['ed']; c.nextEditionDay = j['ne'];
    return c;
  }
}

class Fixture {
  int id;
  int compId;
  int stage;
  int group; // -1 knockout
  int round;
  int tie; // -1 none
  int leg;
  int day;
  int home, away;
  int hg = 0, ag = 0;
  bool played = false;
  bool extraTime = false;
  int pensH = -1, pensA = -1;
  int attendance = 0;
  bool neutral = false;
  List<int> goals = []; // triples: playerId, minute, side (0 home, 1 away, 2 home og, 3 away og)
  double xgH = 0, xgA = 0;

  Fixture({required this.id, required this.compId, required this.stage,
      this.group = -1, required this.round, this.tie = -1, this.leg = 0,
      required this.day, required this.home, required this.away, this.neutral = false});

  bool involves(int team) => home == team || away == team;
  int opponent(int team) => home == team ? away : home;

  /// Result from [team]'s perspective: 3 win, 1 draw, 0 loss.
  int resultFor(int team) {
    final mine = home == team ? hg : ag;
    final theirs = home == team ? ag : hg;
    if (mine > theirs) return 3;
    if (mine == theirs) {
      if (pensH >= 0) {
        final mp = home == team ? pensH : pensA;
        final tp = home == team ? pensA : pensH;
        return mp > tp ? 3 : 0;
      }
      return 1;
    }
    return 0;
  }

  String get scoreText {
    if (!played) return 'v';
    var s = '$hg-$ag';
    if (pensH >= 0) s += ' (${pensH}-${pensA}p)';
    else if (extraTime) s += ' aet';
    return s;
  }

  List toJson() => [id, compId, stage, group, round, tie, leg, day, home, away,
        hg, ag, played ? 1 : 0, extraTime ? 1 : 0, pensH, pensA, attendance,
        neutral ? 1 : 0, goals, (xgH * 100).round(), (xgA * 100).round()];

  factory Fixture.fromJson(List j) {
    final f = Fixture(id: j[0], compId: j[1], stage: j[2], group: j[3],
        round: j[4], tie: j[5], leg: j[6], day: j[7], home: j[8], away: j[9],
        neutral: j[17] == 1);
    f.hg = j[10]; f.ag = j[11]; f.played = j[12] == 1; f.extraTime = j[13] == 1;
    f.pensH = j[14]; f.pensA = j[15]; f.attendance = j[16];
    f.goals = (j[18] as List).cast<int>().toList();
    f.xgH = (j[19] as num) / 100; f.xgA = (j[20] as num) / 100;
    return f;
  }
}
