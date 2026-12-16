import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/rng.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../match/match_engine.dart';
import '../world/game_state.dart';
import '../world/people_factory.dart';
import '../world/world_sim.dart';
import 'economy.dart';

/// A press conference question with possible answers.
class PressQuestion {
  final String question;
  final List<String> answers;
  // Effects per answer: [team morale, media reputation, board confidence, fan support]
  final List<List<double>> effects;
  const PressQuestion(this.question, this.answers, this.effects);
}

/// Manager careers: the user's jobs, board relations, sackings, AI managers,
/// press conferences and challenge mode objectives.
class Careers {
  final GameState g;
  final WorldSim sim;
  Careers(this.g, this.sim);

  late final PeopleFactory people = PeopleFactory(g.namePools);
  UserManager get m => g.manager;

  // ------------------------------------------------------------ job market
  bool isVacant(Club c) => c.managerId == -1;

  List<Club> vacancies() => g.clubs.values.where(isVacant).toList()
    ..sort((a, b) => b.reputation.compareTo(a.reputation));

  List<Nation> ntVacancies() => g.nations.where((n) => n.ntManagerId == -1).toList();

  /// Probability that a club board would hire the user (0-1).
  double hireChance(double teamRep, {bool national = false}) {
    final rep = m.reputation + m.qualification * 3 + m.playingCareer * 2;
    final diff = rep - teamRep * (national ? 0.95 : 0.9);
    final base = 0.5 + diff / 30;
    final diffMod = const [1.2, 1.0, 0.85, 0.8][g.settings.difficulty];
    return (base * diffMod).clamp(0.02, 0.97).toDouble();
  }

  void applyForJob(int teamId, {bool national = false}) {
    final key = national ? -teamId - 1 : teamId;
    if (g.appliedJobs.contains(key)) return;
    g.appliedJobs.add(key);
    g.records['app:$key'] = '${g.day + 3 + g.rngFor(key, 3).nextInt(6)}';
  }

  void acceptJob(int teamId, {bool national = false}) {
    if (national) {
      final n = g.nations[teamId];
      final old = g.staff[n.ntManagerId];
      if (old != null) old.nationalTeamId = -1;
      n.ntManagerId = -2;
      m.nationalTeamId = n.id;
      m.ntExpiry = g.day + 365 * 2;
      m.stints.add(ManagerStint(n.id, true, n.name, g.day));
      g.addMessage(MsgCat.job, 'Welcome, ${n.name} manager',
          'You have been appointed manager of ${n.name}. Your task: qualify for the next major tournament and make the nation proud.',
          priority: 1);
      g.addNews(NewsCat.manager, '${m.name} appointed ${n.name} manager',
          '${n.name} have named ${m.name} as their new head coach.', nationId: n.id, importance: 2);
      sim.nts.select(n);
    } else {
      final c = g.clubs[teamId]!;
      final old = g.staff[c.managerId];
      if (old != null) {
        old.clubId = -1;
        c.staffIds.remove(old.id);
      }
      c.managerId = -2;
      m.clubId = c.id;
      m.wage = (Economy.revenueFor(c.reputation) * 0.012 / 52 * (0.6 + m.reputation / 100)).round();
      m.expiry = g.day + 365 * (c.reputation > 60 ? 3 : 2);
      m.stints.add(ManagerStint(c.id, false, c.name, g.day));
      m.jobSecurity = 60;
      c.boardConfidence = 65;
      sim.ops.setObjectives(c);
      g.addMessage(MsgCat.board, 'Welcome to ${c.name}', _welcomeText(c), priority: 2);
      g.addNews(NewsCat.manager, '${c.name} appoint ${m.name}',
          '${c.name} have appointed ${m.name} as their new manager on a contract until ${GameDate.format(m.expiry)}.',
          nationId: c.nationId, clubs: [c.id], importance: 1);
    }
    g.appliedJobs.remove(national ? -teamId - 1 : teamId);
  }

  String _welcomeText(Club c) {
    final lg = g.comps[c.leagueId];
    final target = c.targetPosition <= 1
        ? 'win the league title'
        : (lg != null && c.targetPosition >= lg.participants.length - (lg.rules?.releg ?? 3)
            ? 'avoid relegation'
            : 'finish ${ordinal(c.targetPosition)} or better');
    return 'The board welcomes you to ${c.name}.\n\n'
        'Board vision: ${Club.visions[c.vision]}.\n'
        'League objective: $target in the ${lg?.name ?? 'league'}.\n'
        'Cup expectation: ${const ['No expectation', 'A good run', 'Win the cup'][c.cupTarget]}.\n'
        'Transfer budget: ${money(c.transferBudget)}. Wage budget: ${wageStr(c.wageBudget)}.\n\n'
        'Owner: ${c.ownerName} (${Club.ownerTypes[c.ownerType]}).';
  }

  void resign({bool national = false}) {
    if (national) {
      final n = m.nationalTeamId >= 0 ? g.nations[m.nationalTeamId] : null;
      if (n == null) return;
      n.ntManagerId = -1;
      _endStint(true, 'Resigned');
      m.nationalTeamId = -1;
    } else {
      final c = g.userClub;
      if (c == null) return;
      c.managerId = -1;
      g.records['vac:${c.id}'] = '${g.day}';
      _endStint(false, 'Resigned');
      m.clubId = -1;
      m.unemployedSince = g.day;
      m.reputation = math.max(1, m.reputation - 2);
    }
  }

  void _endStint(bool national, String reason) {
    final s = m.currentStint(national);
    if (s != null) {
      s.endDay = g.day;
      s.leftReason = reason;
    }
  }

  void sackUser(String reason) {
    final c = g.userClub;
    if (c == null) return;
    final comp = (m.wage * math.max(0, (m.expiry - g.day) / 7) * 0.5).round();
    c.addExpense(Fin.staffWages, comp);
    m.earnings += comp;
    c.managerId = -1;
    g.records['vac:${c.id}'] = '${g.day}';
    _endStint(false, 'Sacked');
    g.addMessage(MsgCat.job, 'You have been sacked',
        'The board of ${c.name} has decided to terminate your contract. $reason\n'
        'You receive ${money(comp)} in compensation. Browse the job centre to find a new club.',
        priority: 2, action: 'jobs');
    g.addNews(NewsCat.manager, '${c.name} sack ${m.name}', '${m.name} has been dismissed by ${c.name}. $reason',
        nationId: c.nationId, clubs: [c.id], importance: 2);
    m.clubId = -1;
    m.unemployedSince = g.day;
    m.reputation = math.max(1, m.reputation - 4);
  }

  // ------------------------------------------------------------ daily / monthly
  void daily() {
    // Applications.
    for (final key in List<int>.from(g.appliedJobs)) {
      final due = int.tryParse(g.records['app:$key'] ?? '') ?? g.day;
      if (due > g.day) continue;
      g.records.remove('app:$key');
      g.appliedJobs.remove(key);
      final national = key < 0;
      final id = national ? -key - 1 : key;
      final rep = national ? g.nations[id].ntBase : (g.clubs[id]?.reputation ?? 99);
      final stillVacant = national ? g.nations[id].ntManagerId == -1 : g.clubs[id]?.managerId == -1;
      final name = national ? g.nations[id].name : g.clubs[id]?.name ?? '';
      final r = g.rngFor(key, 5);
      if (stillVacant && r.chance(hireChance(rep, national: national))) {
        g.records['offer:$key'] = '${g.day + 10}';
        g.addMessage(MsgCat.job, 'Job offer from $name',
            '$name would like to appoint you as their ${national ? 'national team head coach' : 'manager'}. '
            'The offer stands for 10 days.', priority: 2, action: 'joboffer', ref: key);
      } else {
        g.addMessage(MsgCat.job, 'Application unsuccessful',
            '$name have decided not to proceed with your application.');
      }
    }
    // Expire stale offers.
    for (final k in g.records.keys.where((k) => k.startsWith('offer:')).toList()) {
      if ((int.tryParse(g.records[k]!) ?? 0) < g.day) g.records.remove(k);
    }
    // AI clubs fill vacancies after a short search.
    for (final c in g.clubs.values) {
      if (c.managerId != -1) continue;
      final since = int.tryParse(g.records['vac:${c.id}'] ?? '');
      if (since == null) {
        g.records['vac:${c.id}'] = '${g.day}';
        continue;
      }
      final offerOpen = g.records.containsKey('offer:${c.id}');
      if (g.day - since >= 12 && !offerOpen) _appointAi(c);
    }
    if (GameDate.weekday(g.day) == 1) {
      m.earnings += m.wage;
      if (m.clubId < 0 && m.nationalTeamId < 0) _unsolicitedOffers();
    }
    // Manager contracts.
    final uc = g.userClub;
    if (uc != null && m.expiry <= g.day) {
      if (uc.boardConfidence >= 45) {
        m.expiry = g.day + 365 * 2;
        m.wage = (m.wage * 1.1).round();
        g.addMessage(MsgCat.job, 'Contract extended',
            'The board has extended your contract until ${GameDate.format(m.expiry)} on improved terms (${wageStr(m.wage)}).');
      } else {
        sackUser('Your contract was not renewed.');
      }
    }
    if (m.nationalTeamId >= 0 && m.ntExpiry <= g.day) {
      m.ntExpiry = g.day + 365 * 2;
    }
  }

  void _unsolicitedOffers() {
    final r = g.rngFor(55);
    if (!r.chance(0.25)) return;
    final options = vacancies().where((c) => (c.reputation - m.reputation).abs() < 12).toList();
    if (options.isEmpty) return;
    final c = options[r.nextInt(options.length)];
    g.records['offer:${c.id}'] = '${g.day + 10}';
    g.addMessage(MsgCat.job, 'Approach from ${c.name}',
        '${c.name} have contacted your representatives about their vacant manager position.',
        priority: 1, action: 'joboffer', ref: c.id);
  }

  void _appointAi(Club c) {
    final pool = g.staff.values.where((s) => s.role == StaffRole.manager && s.clubId < 0 && s.nationalTeamId < 0).toList();
    Staff s;
    if (pool.isNotEmpty) {
      pool.sort((a, b) {
        double sc(Staff x) => -(x.reputation - c.reputation).abs() + x.quality;
        return sc(b).compareTo(sc(a));
      });
      s = pool.first;
    } else {
      final r = g.rngFor(c.id, 72);
      s = people.staffMember(g: g, nation: g.nations[c.nationId], role: StaffRole.manager,
          quality: (c.reputation / 5.4 + 1.5).clamp(2.0, 19.0), r: r);
      g.staff[s.id] = s;
    }
    s.clubId = c.id;
    s.expiry = g.day + 365 * 2;
    s.wage = PeopleFactory.staffWage(s);
    c.managerId = s.id;
    if (!c.staffIds.contains(s.id)) c.staffIds.add(s.id);
    c.boardConfidence = 65;
    c.tactic = c.tactic.copy()..formation = s.formation;
    c.tactic.applyStyle(s.style);
    c.tactic.resetRoles();
    c.cohesion = math.max(30, c.cohesion - 15);
    g.records.remove('vac:${c.id}');
    if (c.reputation > 45) {
      g.addNews(NewsCat.manager, '${c.name} appoint ${s.first} ${s.last}',
          '${s.first} ${s.last} is the new manager of ${c.name}.', nationId: c.nationId, clubs: [c.id]);
    }
  }

  void monthly() {
    final r = g.rngFor(61);
    // AI sackings.
    for (final c in g.clubs.values) {
      if (c.managerId < 0) continue;
      final mgr = g.staff[c.managerId];
      if (mgr == null) continue;
      if (c.boardConfidence < 20 && r.chance(0.7)) {
        mgr.clubId = -1;
        c.staffIds.remove(mgr.id);
        mgr.reputation = math.max(1, mgr.reputation - 5);
        c.managerId = -1;
        g.records['vac:${c.id}'] = '${g.day}';
        if (c.reputation > 40) {
          g.addNews(NewsCat.manager, '${c.name} part company with ${mgr.first} ${mgr.last}',
              '${c.name} have dismissed manager ${mgr.first} ${mgr.last} after a poor run of results.',
              nationId: c.nationId, clubs: [c.id], importance: c.reputation > 70 ? 2 : 1);
        }
      }
    }
    // The user's board.
    final uc = g.userClub;
    if (uc != null) {
      final stint = m.currentStint(false);
      final tenure = stint == null ? 999 : g.day - stint.startDay;
      final threshold = 14 / g.settings.boardPatience;
      m.jobSecurity = uc.boardConfidence;
      if (uc.boardConfidence < threshold && tenure > 100 && g.settings.mode != GameMode.sandbox) {
        sackUser('Results have fallen well short of expectations.');
      } else if (uc.boardConfidence < threshold + 14 && tenure > 60) {
        g.addMessage(MsgCat.board, 'The board is concerned',
            'The board is unhappy with recent results. An immediate improvement is expected.', priority: 1);
      }
      // Supporters.
      m.fanSupport = uc.fanSatisfaction;
    }
    // Manager reputation decays slowly while unemployed.
    if (m.clubId < 0 && m.nationalTeamId < 0) m.reputation = math.max(1, m.reputation - 0.3);
  }

  // ------------------------------------------------------------ matches
  void afterUserMatch(Fixture f, Competition c, MatchResult res) {
    final national = c.national;
    final team = national ? m.nationalTeamId : m.clubId;
    final st = m.currentStint(national);
    final mine = f.home == team ? f.hg : f.ag;
    final theirs = f.home == team ? f.ag : f.hg;
    if (st != null && c.kind != CompKind.friendly) {
      st.matches++;
      if (mine > theirs) {
        st.wins++;
      } else if (mine == theirs) {
        st.draws++;
      } else {
        st.losses++;
      }
    }
    final oppRep = national ? g.nations[f.opponent(team)].ntBase : (g.clubs[f.opponent(team)]?.reputation ?? 30);
    final ownRep = national ? g.nations[team].ntBase : (g.clubs[team]?.reputation ?? 30);
    final surprise = (oppRep - ownRep) / 40;
    final delta = mine > theirs ? 0.12 + surprise * 0.1 : (mine == theirs ? 0.02 : -0.1 + surprise * 0.05);
    m.reputation = (m.reputation + delta * (c.reputation / 50)).clamp(1, 100);
    // Occasional press conference after matches.
    final r = Rng.derive(g.seed, f.id, 77, 0);
    if (r.chance(0.35)) {
      final q = mine > theirs ? 0 : (mine == theirs ? 1 : 2);
      g.addMessage(MsgCat.media, 'Post-match press conference',
          'The media want your thoughts after the ${mine}-${theirs} ${mine > theirs ? 'win' : (mine == theirs ? 'draw' : 'defeat')} '
          'against ${g.teamName(f.opponent(team), national)}.', action: 'press', ref: q);
    }
  }

  static const press = [
    PressQuestion('A fine result today. Is this team a genuine contender?',
        ['We take it one game at a time.', 'Absolutely, we can beat anyone.', 'The players deserve all the credit.'],
        [[1, 1, 0, 0], [2, 0, 1, 2], [3, 1, 0, 1]]),
    PressQuestion('A draw today. Are you satisfied with the performance?',
        ['A fair result, we move on.', 'We should have won, I am disappointed.', 'The referee cost us today.'],
        [[0, 1, 0, 0], [-1, 0, 1, 1], [1, -3, -1, 1]]),
    PressQuestion('A disappointing defeat. Is your job under pressure?',
        ['I take full responsibility.', 'The players let themselves down.', 'I am confident we will turn it around.'],
        [[2, 1, 0, 0], [-4, 0, 1, -1], [1, 0, 1, 1]]),
  ];

  /// Applies a press conference answer.
  void answerPress(int questionIdx, int answer) {
    final e = press[questionIdx].effects[answer];
    final uc = g.userClub;
    if (uc != null) {
      for (final p in g.squadOf(uc.id)) {
        p.morale = (p.morale + e[0] * 1.5).clamp(5, 100);
      }
      uc.boardConfidence = (uc.boardConfidence + e[2]).clamp(0, 100);
      uc.fanSatisfaction = (uc.fanSatisfaction + e[3] * 1.5).clamp(0, 100);
      uc.dressingRoom = (uc.dressingRoom + e[0]).clamp(0, 100);
    }
    m.mediaRep = (m.mediaRep + e[1] * 2).clamp(0, 100);
  }

  /// Team talk effects outside the live match (pre-match motivation).
  void teamMeeting(int tone) {
    final uc = g.userClub;
    if (uc == null) return;
    final r = g.rngFor(uc.id, 19);
    for (final p in g.squadOf(uc.id)) {
      final temper = p.attrs[51];
      final d = tone == 0 ? 3 : (tone == 1 ? (temper > 12 ? 4 : -2) : (r.chance(0.5) ? 2 : -1));
      p.morale = (p.morale + d).clamp(5, 100);
    }
  }

  // ------------------------------------------------------------ trophies & seasons
  void trophyWon(Competition c, int team) {
    if (!g.isUserTeam(team, c.national)) return;
    final label = '${GameDate.seasonLabel(c.season, c.calendarYear)} ${c.name}';
    m.trophies.add(label);
    m.currentStint(c.national)?.trophies.add(label);
    m.reputation = (m.reputation + c.reputation / 12).clamp(1, 100);
    final uc = g.userClub;
    if (!c.national && uc != null) uc.boardConfidence = (uc.boardConfidence + 15).clamp(0, 100);
    g.addMessage(MsgCat.competition, 'Champions! ${c.name}',
        'Congratulations! You have won the ${c.name}.', priority: 2, action: 'trophy');
  }

  void nationSeasonStarted(Nation n, int season) {
    final uc = g.userClub;
    if (uc == null || uc.nationId != n.id) return;
    final lg = g.comps[uc.leagueId];
    g.addMessage(MsgCat.board, 'Season objectives ${GameDate.seasonLabel(season, n.calendarYear)}',
        'The board expects a finish of ${ordinal(uc.targetPosition)} or better in the ${lg?.name}.\n'
        'Transfer budget: ${money(uc.transferBudget)}. Wage budget: ${wageStr(uc.wageBudget)}.',
        priority: 1);
  }

  void nationSeasonEnded(Nation n, int season) {
    final uc = g.userClub;
    if (uc == null || uc.nationId != n.id || uc.history.isEmpty) return;
    final rec = uc.history.last;
    final diff = uc.targetPosition - rec.position;
    final verdict = diff >= 3
        ? 'exceeded all expectations'
        : diff >= 0
            ? 'met the objectives'
            : diff >= -3
                ? 'fallen slightly short of the objectives'
                : 'failed to meet the objectives';
    uc.boardConfidence = (uc.boardConfidence + diff * 3.5).clamp(0, 100);
    g.addMessage(MsgCat.board, 'Season review',
        'You finished ${ordinal(rec.position)} in the ${rec.compName} (target ${ordinal(uc.targetPosition)}). '
        'The board feels you have $verdict.', priority: 1);
    if (diff < -6 && g.settings.mode != GameMode.sandbox && uc.boardConfidence < 35) {
      sackUser('The season ended far below the objectives.');
    }
  }

  // ------------------------------------------------------------ challenges
  void checkChallenge() {
    final s = g.settings;
    if (s.challengeStatus != 0 || s.challengeId.isEmpty) return;
    final uc = g.userClub;
    if (uc == null) {
      if (m.stints.isNotEmpty) _challengeEnd(false, 'You lost your job.');
      return;
    }
    final elapsed = g.day - s.challengeStartDay;
    switch (s.challengeId) {
      case 'survive':
      case 'rise':
      case 'giant':
        final lg = g.comps[uc.leagueId];
        if (s.challengeId == 'survive' && uc.history.isNotEmpty && uc.history.last.season >= GameDate.year(s.challengeStartDay)) {
          final rel = (lg?.config['relegated'] as List?)?.contains(uc.id) ?? false;
          _challengeEnd(!rel, rel ? 'Relegated.' : 'Survival achieved!');
        }
        if (s.challengeId != 'survive' && lg != null && lg.tier == 1) _challengeEnd(true, 'Top division reached!');
        if (elapsed > 365 * 10) _challengeEnd(false, 'Time is up.');
        break;
      case 'cup':
        if (uc.trophies.any((t) => g.comps[g.nations[uc.nationId].cupId]?.name == t.name && t.season >= GameDate.year(s.challengeStartDay))) {
          _challengeEnd(true, 'Cup won!');
        } else if (elapsed > 365 * 2) {
          _challengeEnd(false, 'Two seasons have passed.');
        }
        break;
      case 'continental':
        final names = g.comps.values.where((c) => c.kind == CompKind.continental).map((c) => c.name).toSet();
        if (uc.trophies.any((t) => names.contains(t.name) && t.season >= GameDate.year(s.challengeStartDay) - 1)) {
          _challengeEnd(true, 'Continental champions!');
        }
        break;
      case 'academy':
        final grads = g.squadOf(uc.id).where((p) => p.transfers.isEmpty && p.joinedDay >= s.challengeStartDay - 30 && p.stats.apps >= 20);
        if (grads.length >= 5) _challengeEnd(true, 'Five academy graduates are established first-teamers.');
        break;
      case 'nospend':
        final lg = g.comps[uc.leagueId];
        if (uc.seasonExpense[Fin.transfers] > 0) _challengeEnd(false, 'Transfer fees were paid.');
        if (lg != null && lg.tier == 1 && lg.history.isNotEmpty && lg.history.first.winner == uc.id) {
          _challengeEnd(true, 'League won without spending!');
        }
        break;
    }
  }

  void _challengeEnd(bool success, String note) {
    g.settings.challengeStatus = success ? 1 : 2;
    g.addMessage(MsgCat.general, success ? 'Challenge complete!' : 'Challenge failed', note, priority: 2);
  }
}
