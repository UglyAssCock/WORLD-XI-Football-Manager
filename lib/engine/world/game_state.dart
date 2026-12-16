import '../../core/dates.dart';
import '../../core/rng.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';

/// Complete state of a career: the entire simulated football world.
class GameState {
  static const saveVersion = 1;

  int seed;
  int day;
  String saveName = 'Career';
  String packName = 'World XI Open World';
  GameSettings settings;
  UserManager manager;
  List<Nation> nations = [];
  Map<int, Club> clubs = {};
  Map<int, Player> players = {};
  Map<int, Staff> staff = {};
  Map<int, Competition> comps = {};
  Map<int, Fixture> fixtures = {};
  List<RetiredPlayer> retired = [];
  List<Message> inbox = [];
  List<NewsItem> news = [];
  List<TransferOffer> offers = [];
  List<Payment> payments = [];
  List<SellOn> sellOns = [];
  List<ScoutAssignment> scoutJobs = [];
  Map<int, int> knowledge = {};
  List<ScoutReport> scoutReports = [];
  List<AwardRecord> awards = [];
  Map<int, MatchReport> reports = {};
  TrainingPlan training = TrainingPlan();
  List<int> shortlist = [];
  List<int> appliedJobs = []; // club ids (or -nationId-1 for national teams)
  Map<String, String> records = {};
  int nextId = 1;
  int startDay = 0;
  List<String> log = [];
  bool tutorialDone = false;
  /// Name pools used to generate new people (youth intakes, regens, staff).
  Map<String, List<List<String>>> namePools = {};

  // ---- Transient indexes (rebuilt after load) ----
  final Map<int, List<int>> clubPlayers = {};
  final Map<int, List<int>> fixturesByDay = {};
  final Map<int, List<int>> nationPlayers = {};
  final Map<int, int> clubBusy = {}; // transient
  final Map<int, Map<String, double>> teamCache = {};

  GameState({required this.seed, required this.day, required this.settings, required this.manager});

  int newId() => nextId++;

  Rng rngFor(int a, [int b = 0]) => Rng.derive(seed, day, a, b);

  int get year => GameDate.year(day);

  Nation nation(int id) => nations[id];
  Club? club(int id) => clubs[id];

  Club? get userClub => manager.clubId >= 0 ? clubs[manager.clubId] : null;
  Nation? get userNation => manager.nationalTeamId >= 0 ? nations[manager.nationalTeamId] : null;

  String teamName(int id, bool national) {
    if (national) return id >= 0 && id < nations.length ? nations[id].name : '?';
    return clubs[id]?.name ?? '?';
  }

  String compTeamName(Competition c, int id) => teamName(id, c.national);

  void rebuildIndexes() {
    clubPlayers.clear();
    nationPlayers.clear();
    for (final c in clubs.keys) {
      clubPlayers[c] = [];
    }
    for (final p in players.values) {
      if (p.clubId >= 0) (clubPlayers[p.clubId] ??= []).add(p.id);
      (nationPlayers[p.nationId] ??= []).add(p.id);
      if (p.nation2 >= 0) (nationPlayers[p.nation2] ??= []).add(p.id);
    }
    fixturesByDay.clear();
    for (final f in fixtures.values) {
      (fixturesByDay[f.day] ??= []).add(f.id);
    }
    teamCache.clear();
  }

  List<Player> squadOf(int clubId) =>
      (clubPlayers[clubId] ?? const []).map((id) => players[id]!).toList();

  List<Fixture> fixturesOn(int d) =>
      (fixturesByDay[d] ?? const []).map((id) => fixtures[id]).whereType<Fixture>().toList();

  void addFixture(Fixture f) {
    // Never schedule into the past: such a match would never be played.
    if (!f.played && f.day <= day) f.day = day + 1;
    fixtures[f.id] = f;
    (fixturesByDay[f.day] ??= []).add(f.id);
  }

  void moveFixture(Fixture f, int newDay) {
    fixturesByDay[f.day]?.remove(f.id);
    f.day = newDay;
    (fixturesByDay[newDay] ??= []).add(f.id);
  }

  void removeFixture(int id) {
    final f = fixtures.remove(id);
    if (f != null) fixturesByDay[f.day]?.remove(id);
  }

  /// Moves a player to a new club (or -1 for free agency), keeping indexes valid.
  void setPlayerClub(Player p, int clubId) {
    if (p.clubId >= 0) {
      clubPlayers[p.clubId]?.remove(p.id);
      teamCache.remove(p.clubId);
    }
    p.clubId = clubId;
    if (clubId >= 0) {
      (clubPlayers[clubId] ??= []).add(p.id);
      teamCache.remove(clubId);
      p.freeSinceDay = -1;
    } else {
      p.freeSinceDay = day;
      p.contract = null;
      p.squad = 0;
      p.status = 0;
      p.shirt = 0;
    }
  }

  void addPlayer(Player p) {
    players[p.id] = p;
    if (p.clubId >= 0) (clubPlayers[p.clubId] ??= []).add(p.id);
    (nationPlayers[p.nationId] ??= []).add(p.id);
    if (p.nation2 >= 0) (nationPlayers[p.nation2] ??= []).add(p.id);
  }

  void removePlayer(Player p) {
    players.remove(p.id);
    if (p.clubId >= 0) clubPlayers[p.clubId]?.remove(p.id);
    nationPlayers[p.nationId]?.remove(p.id);
    if (p.nation2 >= 0) nationPlayers[p.nation2]?.remove(p.id);
  }

  Message addMessage(MsgCat cat, String title, String body,
      {int priority = 0, String action = '', int ref = -1}) {
    final m = Message(id: newId(), day: day, cat: cat, title: title, body: body,
        priority: priority, action: action, ref: ref);
    inbox.insert(0, m);
    if (inbox.length > 400) {
      inbox.removeWhere((x) => x.archived && x.day < day - 365);
      if (inbox.length > 400) inbox.removeRange(400, inbox.length);
    }
    return m;
  }

  void addNews(NewsCat cat, String headline, String body,
      {int nationId = -1, List<int>? clubs, int importance = 1}) {
    news.insert(0, NewsItem(id: newId(), day: day, cat: cat, headline: headline,
        body: body, nationId: nationId, clubs: clubs, importance: importance));
    if (news.length > 600) news.removeRange(600, news.length);
  }

  void logLine(String s) {
    log.add('${GameDate.format(day)}: $s');
    if (log.length > 300) log.removeRange(0, log.length - 300);
  }

  bool isUserTeam(int teamId, bool national) =>
      national ? teamId == manager.nationalTeamId : teamId == manager.clubId;
}
