import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/attributes.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../world/game_state.dart';
import '../world/people_factory.dart';
import '../world/world_sim.dart';
import 'economy.dart';

/// Day-to-day running of clubs: finances, board, contracts, loans,
/// facilities, youth intakes, retirements and season transitions.
class ClubOps {
  final GameState g;
  final WorldSim sim;
  ClubOps(this.g, this.sim);

  late final PeopleFactory people = PeopleFactory(g.namePools);

  Competition? leagueOf(Club c) => g.comps[c.leagueId];

  double coachingQuality(Club c) {
    var s = 0.0, n = 0;
    for (final id in c.staffIds) {
      final st = g.staff[id];
      if (st == null) continue;
      if (st.role == StaffRole.coach || st.role == StaffRole.assistant || st.role == StaffRole.youthCoach ||
          st.role == StaffRole.fitnessCoach || st.role == StaffRole.gkCoach) {
        s += st.quality;
        n++;
      }
    }
    if (c.managerId == -2) {
      s += g.manager.attrs[0].toDouble();
      n++;
    }
    return n == 0 ? 6 : s / n;
  }

  // ------------------------------------------------------------ budgets & board
  void setSeasonBudgets(Club c) {
    final rev = Economy.revenueFor(c.reputation);
    final ownerBoost = const [0.0, 0.05, 0.25, 0.6][c.ownerType];
    var tb = c.balance * 0.3 + rev * (0.04 + ownerBoost * 0.25);
    if (c.balance < 0) tb = rev * 0.02 * (1 + ownerBoost * 4);
    if (c.transferEmbargo) tb = 0;
    c.transferBudget = math.max(0, tb.round());
    c.wageBudget = (Economy.wageBill(c) * (1.03 + ownerBoost * 0.25)).round();
    final current = currentWageBill(c);
    if (c.wageBudget < current) c.wageBudget = (current * 1.02).round();
  }

  int currentWageBill(Club c) {
    var w = 0;
    for (final p in g.squadOf(c.id)) {
      final ct = p.contract;
      if (ct == null) continue;
      w += p.loan != null ? (ct.wage * p.loan!.wagePct / 100).round() : ct.wage;
    }
    return w;
  }

  int staffWageBill(Club c) {
    var w = 0;
    for (final id in c.staffIds) {
      w += g.staff[id]?.wage ?? 0;
    }
    if (c.managerId == -2) w += g.manager.wage;
    return w;
  }

  /// League objective from the club's reputation rank in its division.
  void setObjectives(Club c) {
    final lg = leagueOf(c);
    if (lg == null) return;
    final ranked = List<int>.from(lg.participants)
      ..sort((a, b) => (g.clubs[b]?.reputation ?? 0).compareTo(g.clubs[a]?.reputation ?? 0));
    final rank = ranked.indexOf(c.id) + 1;
    final n = ranked.length;
    int target;
    if (rank <= 1) {
      target = 1;
    } else if (rank <= 3) {
      target = math.min(3, rank + 1);
    } else if (rank <= n ~/ 3) {
      target = rank + 1;
    } else if (rank <= (n * 2) ~/ 3) {
      target = (n * 0.6).round();
    } else {
      final rel = lg.rules?.releg ?? 3;
      target = n - rel;
    }
    c.targetPosition = target.clamp(1, n);
    c.cupTarget = c.reputation > 70 ? 2 : (c.reputation > 40 ? 1 : 0);
  }

  // ------------------------------------------------------------ daily/weekly/monthly
  void daily() {
    // Loans ending, contracts expiring.
    final day = g.day;
    final list = g.players.values.toList();
    for (final p in list) {
      final ln = p.loan;
      if (ln != null && ln.endDay <= day) endLoan(p);
      final ct = p.contract;
      if (ct != null && p.clubId >= 0 && ct.expiry <= day) {
        contractExpired(p);
      }
    }
    // Facility projects and deferred payments.
    for (final c in g.clubs.values) {
      if (c.projects.isEmpty) continue;
      for (final pr in c.projects.toList()) {
        if (pr.completeDay <= day) {
          completeProject(c, pr);
          c.projects.remove(pr);
        }
      }
    }
    for (final pay in g.payments.toList()) {
      if (pay.day > day) continue;
      g.payments.remove(pay);
      g.clubs[pay.from]?.addExpense(Fin.transfers, pay.amount);
      g.clubs[pay.to]?.addIncome(Fin.sales, pay.amount);
    }
  }

  void weekly() {
    final fp = g.settings.financePressure;
    for (final c in g.clubs.values) {
      final rev = Economy.revenueFor(c.reputation);
      final lg = leagueOf(c);
      final tierF = lg == null ? 1.0 : math.max(0.25, 1.0 - (lg.tier - 1) * 0.18);
      final leagueRep = lg?.reputation ?? 30;
      c.addIncome(Fin.tv, (rev * 0.33 / 52 * (0.75 + leagueRep / 200) * (0.85 + tierF * 0.15) / fp).round());
      c.addIncome(Fin.sponsor, ((c.sponsorAnnual + c.namingRights) / 52).round());
      c.addIncome(Fin.merch, (rev * 0.07 / 52 * (0.5 + c.fanSatisfaction / 100)).round());
      c.addIncome(Fin.commercial, (rev * 0.07 / 52).round());
      c.addExpense(Fin.wages, currentWageBill(c));
      c.addExpense(Fin.staffWages, staffWageBill(c));
      c.addExpense(Fin.stadium, (c.capacity * 0.25 * fp).round());
      c.addExpense(Fin.facilities, ((c.training + c.medical) / 40 * rev * 0.035 / 52 * fp).round());
      c.addExpense(Fin.youth, ((c.youthFac + c.youthRecruit) / 40 * rev * 0.035 / 52 * fp).round());
      c.addExpense(Fin.scouting, (c.scouting / 20 * rev * 0.01 / 52).round());
      if (c.loanWeekly > 0) {
        final pay = math.min(c.loanWeekly, c.debt);
        c.addExpense(Fin.loanRepay, pay);
        c.debt -= pay;
        if (c.debt <= 0) c.loanWeekly = 0;
      }
      // Owners cover losses depending on their means.
      if (c.balance < 0 && c.ownerType >= 2 && c.managerId != -2) {
        final inject = (-c.balance + rev * 0.05).round();
        c.addIncome(Fin.owner, inject);
      } else if (c.balance < -rev * 0.25 && c.ownerType >= 2) {
        final inject = (rev * 0.1).round();
        c.addIncome(Fin.owner, inject);
        if (c.managerId == -2) {
          g.addMessage(MsgCat.finance, 'Owner investment',
              'The owner has injected ${money(inject)} to stabilise the finances.');
        }
      }
      if (c.sponsorExpiry <= g.day) {
        c.sponsorAnnual = (rev * (0.18 + c.reputation / 500) * (0.9 + g.rngFor(c.id, 5).nextDouble() * 0.2)).round();
        c.sponsorExpiry = g.day + 365 * 3;
        if (c.managerId == -2) {
          g.addMessage(MsgCat.finance, 'New sponsorship agreement',
              'The club agreed a new main sponsorship worth ${money(c.sponsorAnnual)} per year.');
        }
      }
    }
    // Training effects for the user's club.
    final uc = g.userClub;
    if (uc != null) _userTraining(uc);
  }

  void _userTraining(Club c) {
    final t = g.training;
    final counts = List<int>.filled(11, 0);
    for (final s in t.sessions) {
      if (s >= 0 && s < counts.length) counts[s]++;
    }
    c.cohesion = (c.cohesion + 0.4 + counts[4] * 0.35 + counts[7] * 0.5).clamp(0, 100);
    final r = g.rngFor(c.id, 88);
    for (final p in g.squadOf(c.id)) {
      if (p.injury != null) continue;
      // Focused sessions nudge development in the trained area.
      final cat = r.pick<int>(t.sessions.where((s) => s >= 0).toList().isEmpty ? [0] : t.sessions.where((s) => s >= 0).toList());
      final age = p.age(g.day);
      if (age <= 24 && p.ca < p.pa) {
        p.devAccum += 0.03 * (1 + t.intensity * 0.5) * (cat == 10 ? 1.4 : 1.0);
      }
      if (t.intensity == 2) p.condition = math.max(60, p.condition - 2);
      if (t.intensity == 0) p.morale = math.min(100, p.morale + 0.3);
    }
  }

  void monthly() {
    final day = g.day;
    for (final c in g.clubs.values) {
      c.reports.add(MonthReport(day, c.monthIncome, c.monthExpense, c.balance));
      if (c.reports.length > 36) c.reports.removeAt(0);
      c.monthIncome = 0;
      c.monthExpense = 0;
      // Interest on debt.
      if (c.debt > 0) c.addExpense(Fin.loanRepay, (c.debt * 0.004).round());
      // Administration risk for deep, persistent losses.
      final rev = Economy.revenueFor(c.reputation);
      if (c.balance < -rev * 0.6 && !c.inAdministration && c.ownerType >= 2 && c.managerId != -2 &&
          g.rngFor(c.id, 903).chance(0.75)) {
        // Rich owners usually write off the losses rather than let the club collapse.
        c.addIncome(Fin.owner, (-c.balance + rev * 0.1).round());
        g.addNews(NewsCat.finance, '${c.name} owner clears debts',
            'The owners of ${c.name} have converted the club\'s debts into equity.',
            nationId: c.nationId, clubs: [c.id], importance: 1);
      } else if (c.balance < -rev * 0.6 && !c.inAdministration) {
        c.inAdministration = true;
        c.pointsDeduction = 10;
        c.transferEmbargo = true;
        c.addIncome(Fin.owner, (-c.balance * 0.8).round());
        g.addNews(NewsCat.finance, '${c.name} enter administration',
            '${c.name} have entered administration and will be deducted points next season.',
            nationId: c.nationId, clubs: [c.id], importance: 2);
        if (c.managerId == -2) {
          g.addMessage(MsgCat.finance, 'Club in administration',
              'Debts have forced the club into administration. A points deduction and a transfer embargo apply.',
              priority: 2);
        }
      } else if (c.inAdministration && c.balance > 0) {
        c.inAdministration = false;
        c.transferEmbargo = false;
      }
      // Fans drift back to neutral, ticket price sensitivity.
      c.fanSatisfaction += (60 - c.fanSatisfaction) * 0.05;
    }
    for (final p in g.players.values) {
      if (p.injuryLoad > 0) p.injuryLoad = math.max(0, p.injuryLoad - 12);
      final lg = p.clubId >= 0 ? leagueOf(g.clubs[p.clubId]!) : null;
      p.value = Economy.value(p, day, leagueRep: lg?.reputation ?? 30);
      // Reputation follows ability and recent form.
      final targetRep = (p.ca / 2 + (p.stats.avgRating - 6.7) * 8 + p.intGoals * 0.05 + (p.caps > 20 ? 5 : 0)).clamp(1, 100);
      p.reputation += (targetRep - p.reputation) * 0.06;
      // Morale drifts to a baseline set by playing time and contract.
      var base = 62.0;
      if (p.clubId >= 0 && p.squad == 0 && p.contract != null) {
        final role = p.contract!.squadRole;
        final share = p.stats.apps == 0 ? 0 : p.stats.starts / math.max(1, p.stats.apps);
        if (role <= 1 && p.stats.apps > 3 && share < 0.4) base -= 12;
      }
      if (p.status == 3) base -= 10;
      p.morale += (base - p.morale) * 0.15;
    }
    _aiContracts();
    _aiFacilities();
    _promises();
  }

  void _promises() {
    final uc = g.userClub;
    if (uc == null) return;
    for (final p in g.squadOf(uc.id)) {
      for (final pr in p.promises.toList()) {
        if (pr.deadline > g.day) continue;
        p.promises.remove(pr);
        var kept = true;
        if (pr.type == 0) kept = p.stats.apps >= 6 && p.stats.starts >= p.stats.apps * 0.5;
        if (pr.type == 1) kept = p.contract != null && p.contract!.startDay > g.day - 200;
        if (!kept) {
          p.morale = math.max(5, p.morale - 25);
          p.status = 3;
          uc.dressingRoom = math.max(0, uc.dressingRoom - 6);
          g.addMessage(MsgCat.player, '${p.name} feels let down',
              '${p.name} believes you broke your promise (${Promise.names[pr.type]}) and wants to leave.',
              priority: 1, ref: p.id);
        } else {
          p.morale = math.min(100, p.morale + 8);
        }
      }
    }
  }

  /// AI clubs renew wanted players six months before expiry.
  void _aiContracts() {
    final r = g.rngFor(901);
    for (final c in g.clubs.values) {
      if (c.managerId == -2) continue;
      final squad = g.squadOf(c.id)..sort((a, b) => b.ca.compareTo(a.ca));
      for (var i = 0; i < squad.length; i++) {
        final p = squad[i];
        final ct = p.contract;
        if (ct == null || p.loan != null) continue;
        if (ct.expiry - g.day > 200) continue;
        final age = p.age(g.day);
        final wanted = (i < 20 && age <= 31) || (age <= 23 && p.pa > p.ca + 10) || (i < 12 && age <= 33);
        if (!wanted) continue;
        if (!r.chance(0.55)) continue;
        // Ambitious players at smaller clubs may refuse.
        final ambitious = p.attrs[A.ambition] > 14 && p.reputation > c.reputation + 8;
        if (ambitious && r.chance(0.6)) continue;
        final broke = c.balance < 0;
        final years = age >= 31 || broke ? 1 : r.range(2, 4);
        final offer = (Economy.expectedWage(p, c.reputation, g.day) * (0.9 + r.nextDouble() * 0.25)).round();
        ct.wage = broke ? math.min(ct.wage, offer) : math.max(ct.wage, offer);
        ct.expiry = ct.expiry + 365 * years;
        ct.startDay = g.day;
      }
    }
  }

  void _aiFacilities() {
    if (GameDate.month(g.day) != 7) return;
    final r = g.rngFor(902);
    for (final c in g.clubs.values) {
      if (c.managerId == -2) continue;
      final rev = Economy.revenueFor(c.reputation);
      if (c.balance < rev * 0.4) continue;
      final targetLvl = (c.reputation / 5.2 + 1.5).round().clamp(1, 20);
      if (c.training < targetLvl && r.chance(0.3)) c.training++;
      if (c.youthFac < targetLvl && r.chance(0.25)) c.youthFac++;
      if (c.medical < targetLvl && r.chance(0.25)) c.medical++;
      if (c.baseAttendance > c.capacity * 0.95 && r.chance(0.2)) {
        final add = (c.capacity * 0.1).round();
        c.addExpense(Fin.stadium, add * 1500);
        c.capacity += add;
      }
    }
  }

  // ------------------------------------------------------------ matches
  void matchFinances(Fixture f, Competition c) {
    final home = g.clubs[f.home];
    if (home == null || f.neutral) {
      // Neutral venues: both clubs get a share of the gate.
      final att = (40000 * (0.5 + c.reputation / 200)).round();
      f.attendance = att;
      for (final id in [f.home, f.away]) {
        g.clubs[id]?.addIncome(Fin.matchday, (att * 30 * 0.3).round());
      }
      return;
    }
    final away = g.clubs[f.away];
    final big = (away?.reputation ?? 30) > home.reputation;
    var demand = home.baseAttendance * (0.75 + home.fanSatisfaction / 200) *
        (c.kind == CompKind.league ? 1.0 : (c.kind == CompKind.continental ? 1.25 : 1.1)) *
        (big ? 1.1 : 1.0) * (home.rivals.contains(f.away) ? 1.2 : 1.0);
    final priceF = home.ticketPrice / math.max(1, Economy.ticketPriceFor(home.reputation));
    demand *= math.pow(priceF, -0.6);
    final att = demand.clamp(100, home.capacity.toDouble()).round();
    f.attendance = att;
    if (att > home.recordAttendance) home.recordAttendance = att;
    final paying = math.max(0, att - home.seasonTickets);
    home.addIncome(Fin.matchday, (paying * home.ticketPrice * (c.kind == CompKind.league ? 1.0 : 1.3)).round());
    if (c.kind != CompKind.league && away != null) {
      away.addIncome(Fin.matchday, (paying * home.ticketPrice * 0.25).round());
    }
    away?.addExpense(Fin.travel, (500 + (away.reputation * 120)).round());
    home.atmosphere = (home.atmosphere * 0.8 + (att / home.capacity * 100) * 0.2).clamp(10, 100);
  }

  /// Board, fans, cohesion and manager records after a club match.
  void afterMatch(Fixture f, Competition c) {
    if (c.kind == CompKind.friendly) return;
    for (final team in [f.home, f.away]) {
      final club = g.clubs[team];
      if (club == null) continue;
      final res = f.resultFor(team);
      final opp = g.clubs[f.opponent(team)];
      final expectWin = (club.reputation - (opp?.reputation ?? 30)) / 25;
      final delta = res == 3 ? 1.3 - expectWin * 0.4 : (res == 1 ? -0.2 - expectWin * 0.4 : -1.4 - expectWin * 0.5);
      club.fanSatisfaction = (club.fanSatisfaction + delta * 1.5).clamp(0, 100);
      club.cohesion = (club.cohesion + 0.25).clamp(0, 100);
      final patience = g.settings.boardPatience * (club.boardPatience / 50);
      club.boardConfidence = (club.boardConfidence + delta / math.max(0.4, patience)).clamp(0, 100);
      final mgr = g.staff[club.managerId];
      if (mgr != null) {
        mgr.matches++;
        if (res == 3) {
          mgr.wins++;
        } else if (res == 1) {
          mgr.draws++;
        } else {
          mgr.losses++;
        }
        mgr.boardConfidence = club.boardConfidence;
      }
      for (final p in g.squadOf(team)) {
        if (p.lastMatchDay != f.day) {
          // Players left out are a little less happy when results are bad.
          if (res == 0 && p.contract != null && p.contract!.squadRole <= 1) p.morale -= 0.5;
        }
      }
    }
    // Record wins.
    final diff = (f.hg - f.ag).abs();
    if (diff >= 5) {
      final w = f.hg > f.ag ? g.clubs[f.home] : g.clubs[f.away];
      if (w != null) w.recordWin = '${f.hg}-${f.ag} v ${g.clubs[f.opponent(w.id)]?.name ?? ''} (${GameDate.year(f.day)})';
    }
  }

  // ------------------------------------------------------------ contracts & loans
  void contractExpired(Player p) {
    final club = g.clubs[p.clubId];
    final user = club != null && club.managerId == -2;
    if (user) {
      g.addMessage(MsgCat.contract, '${p.name} leaves on a free',
          "${p.name}'s contract has expired and he has left the club.", ref: p.id);
    }
    p.transfers.add(TransferRecord(g.day, p.clubId, -1, 0, 4));
    g.setPlayerClub(p, -1);
  }

  void endLoan(Player p) {
    final ln = p.loan!;
    final from = p.clubId;
    p.loan = null;
    final parent = g.clubs[ln.parentClubId];
    if (ln.obligation && ln.optionFee > 0 && g.clubs[from] != null) {
      // Obligation to buy: complete a permanent transfer.
      g.clubs[from]!.addExpense(Fin.transfers, ln.optionFee);
      parent?.addIncome(Fin.sales, ln.optionFee);
      p.transfers.add(TransferRecord(g.day, ln.parentClubId, from, ln.optionFee, 0));
      return;
    }
    if (parent == null) {
      g.setPlayerClub(p, -1);
      return;
    }
    g.setPlayerClub(p, parent.id);
    p.transfers.add(TransferRecord(g.day, from, parent.id, 0, 3));
    if (parent.managerId == -2) {
      g.addMessage(MsgCat.transfer, '${p.name} returns from loan',
          '${p.name} has returned from his loan at ${g.clubs[from]?.name ?? 'another club'}.', ref: p.id);
    }
  }

  // ------------------------------------------------------------ projects
  void startProject(Club c, int type) {
    final rev = Economy.revenueFor(c.reputation);
    int cost, days, amount;
    switch (type) {
      case 5:
        amount = math.max(1000, (c.capacity * 0.15).round());
        cost = amount * 2200;
        days = 300;
        break;
      case 6:
        amount = (c.capacity * 1.6).round();
        cost = amount * 5200;
        days = 900;
        break;
      case 7:
        amount = 100;
        cost = (60000 + rev * 0.003).round();
        days = 30;
        break;
      default:
        final level = [c.training, c.youthFac, c.youthRecruit, c.medical, c.scouting][type];
        amount = math.min(20, level + 1);
        cost = (rev * 0.012 * (level + 1) + 100000).round();
        days = 120 + level * 12;
    }
    c.addExpense(Fin.facilities, cost);
    c.projects.add(Project(type, cost, g.day + days, amount));
  }

  int projectCost(Club c, int type) {
    final rev = Economy.revenueFor(c.reputation);
    switch (type) {
      case 5:
        return math.max(1000, (c.capacity * 0.15).round()) * 2200;
      case 6:
        return (c.capacity * 1.6).round() * 5200;
      case 7:
        return (60000 + rev * 0.003).round();
      default:
        final level = [c.training, c.youthFac, c.youthRecruit, c.medical, c.scouting][type];
        return (rev * 0.012 * (level + 1) + 100000).round();
    }
  }

  void completeProject(Club c, Project pr) {
    switch (pr.type) {
      case 0:
        c.training = pr.amount;
        break;
      case 1:
        c.youthFac = pr.amount;
        break;
      case 2:
        c.youthRecruit = pr.amount;
        break;
      case 3:
        c.medical = pr.amount;
        break;
      case 4:
        c.scouting = pr.amount;
        break;
      case 5:
        c.capacity += pr.amount;
        break;
      case 6:
        c.capacity = pr.amount;
        c.stadiumName = '${c.city} Arena';
        break;
      case 7:
        c.pitch = 100;
        break;
    }
    if (c.managerId == -2) {
      g.addMessage(MsgCat.board, '${Project.names[pr.type]} completed',
          'Work on the ${Project.names[pr.type].toLowerCase()} project has been completed.');
    }
  }

  // ------------------------------------------------------------ season end
  void seasonEnd(Nation n, int season) {
    final clubs = <Club>[];
    for (final lid in n.leagueIds) {
      for (final id in g.comps[lid]!.participants) {
        final c = g.clubs[id];
        if (c != null) clubs.add(c);
      }
    }
    final r = g.rngFor(n.id, season);
    for (final c in clubs) {
      _closeSeason(c, season, r);
    }
    _retirements(n, r);
    for (final c in clubs) {
      youthIntake(c, r);
    }
  }

  void _closeSeason(Club c, int season, dynamic r) {
    // Player season stats into career history.
    for (final p in g.squadOf(c.id)) {
      if (p.stats.apps > 0) {
        p.career.add(CareerEntry(season, c.id, c.name, p.stats.apps, p.stats.goals,
            p.stats.assists, p.stats.avgRating, p.loan != null));
        if (p.career.length > 30) p.career.removeAt(0);
      }
      p.stats = SeasonStats();
      p.yellowAcc = 0;
    }
    // Finances: financial fair play over a rolling three-season window.
    final result = c.seasonIncomeTotal - c.seasonExpenseTotal;
    c.lossHistory.add(result);
    if (c.lossHistory.length > 3) c.lossHistory.removeAt(0);
    final lg = leagueOf(c);
    final sumLoss = c.lossHistory.fold(0, (a, b) => a + b);
    final allowance = -Economy.revenueFor(c.reputation) * 0.3;
    if (lg != null && lg.tier == 1 && lg.reputation >= 60 && sumLoss < allowance && c.ownerType != 0) {
      c.ffpWarnings++;
      if (c.ffpWarnings >= 2) {
        c.transferEmbargo = true;
        g.addNews(NewsCat.finance, '${c.name} sanctioned under financial fair play',
            '${c.name} face a transfer embargo after repeated breaches of the financial rules.',
            nationId: c.nationId, clubs: [c.id], importance: 2);
      }
      if (c.managerId == -2) {
        g.addMessage(MsgCat.finance, 'Financial fair play warning',
            'The club has breached the break-even requirement over the last seasons (${money(sumLoss)}).',
            priority: 1);
      }
    } else if (c.ffpWarnings > 0 && sumLoss > allowance) {
      c.ffpWarnings = 0;
      if (!c.inAdministration) c.transferEmbargo = false;
    }
    c.lastSeasonIncome = List<int>.from(c.seasonIncome);
    c.lastSeasonExpense = List<int>.from(c.seasonExpense);
    c.seasonIncome = List.filled(Fin.income.length, 0);
    c.seasonExpense = List.filled(Fin.expense.length, 0);
    // Reputation drifts towards achievement.
    if (lg != null && c.history.isNotEmpty) {
      final last = c.history.last;
      final size = lg.participants.length;
      final perf = 1 - (last.position - 1) / math.max(1, size - 1); // 1 top, 0 bottom
      final tierBase = (lg.reputation * 0.9 + 6);
      final target = (tierBase + (perf - 0.5) * 22 - (lg.tier - 1) * 3).clamp(1.0, 99.0);
      c.reputation += (target - c.reputation) * 0.12;
      c.reputation = c.reputation.clamp(1, 99);
      // Supporters grow with success.
      c.baseAttendance = (c.baseAttendance * (0.97 + perf * 0.08)).round().clamp(200, c.capacity);
      c.seasonTickets = (c.baseAttendance * (0.3 + c.fanLoyalty / 250)).round();
    }
    // League prize money and TV merit payments.
    if (lg != null && c.history.isNotEmpty) {
      final pos = c.history.last.position;
      final size = lg.participants.length;
      final pool = Economy.revenueFor(lg.reputation) * 1.2;
      final share = pool * 2 * (size - pos + 1) / (size * (size + 1));
      c.addIncome(Fin.prize, share.round());
    }
  }

  void _retirements(Nation n, dynamic r) {
    final candidates = g.players.values.where((p) {
      if (p.clubId >= 0) return g.clubs[p.clubId]?.nationId == n.id;
      return p.nationId == n.id;
    }).toList();
    for (final p in candidates) {
      final age = p.age(g.day);
      if (age < 33) continue;
      var chance = 0.12 + (age - 33) * 0.14 - p.ca / 600;
      if (p.clubId < 0) chance += 0.35;
      if (p.isGk) chance -= 0.08;
      if (age >= 40) chance = 1;
      if (p.contract != null && p.contract!.expiry > g.day + 200 && age < 38) chance *= 0.3;
      if ((r.nextDouble() as double) < chance) retire(p);
    }
  }

  void retire(Player p) {
    final club = p.clubId >= 0 ? g.clubs[p.clubId] : null;
    if (club != null && club.managerId == -2) {
      g.addMessage(MsgCat.player, '${p.name} retires',
          '${p.name} has announced his retirement from professional football aged ${p.age(g.day)}.', ref: p.id);
    }
    final totalApps = p.career.fold(0, (a, e) => a + e.apps);
    final totalGoals = p.career.fold(0, (a, e) => a + e.goals);
    g.retired.add(RetiredPlayer(p.id, p.name, p.nationId, GameDate.year(g.day), totalApps,
        totalGoals, p.caps, p.trophies, p.career.isEmpty ? -1 : p.career.last.clubId, p.ca, List<String>.from(p.awards)));
    if (g.retired.length > 4000) g.retired.removeAt(0);
    // Club legends: long-serving, high-reputation players.
    if (club != null && p.reputation > club.reputation * 0.7 && g.day - p.joinedDay > 365 * 6) {
      club.legends.add(p.id);
    }
    g.setPlayerClub(p, -1);
    g.removePlayer(p);
  }

  /// Annual youth intake.
  void youthIntake(Club c, dynamic r) {
    final n = g.nations[c.nationId];
    final count = 1 + (c.youthRecruit / 8).round() + ((r.nextDouble() as double) < 0.4 ? 1 : 0);
    final made = <Player>[];
    for (var i = 0; i < count; i++) {
      final p = people.youthProspect(g: g, club: c, nation: n, r: r);
      p.contract = Contract(wage: math.max(20, (Economy.expectedWage(p, c.reputation, g.day) * 0.5).round()),
          expiry: g.day + 365 * 3, type: 1, squadRole: 4, startDay: g.day);
      p.joinedDay = g.day;
      p.value = Economy.value(p, g.day);
      g.addPlayer(p);
      made.add(p);
    }
    if (c.managerId == -2 && made.isNotEmpty) {
      made.sort((a, b) => b.pa.compareTo(a.pa));
      final best = made.first;
      g.addMessage(MsgCat.youth, 'Youth intake day',
          '${made.length} youngsters have joined the academy. Your youth coaches are most excited about '
          '${best.name} (${best.pos.code}, ${best.age(g.day)}).', priority: 1, action: 'youth');
    }
    // Trim academy: release surplus low-potential youngsters.
    final youth = g.squadOf(c.id).where((p) => p.squad == 2).toList()..sort((a, b) => a.pa.compareTo(b.pa));
    while (youth.length > 10) {
      final p = youth.removeAt(0);
      g.setPlayerClub(p, -1);
    }
    if (c.managerId != -2) _aiSquadShape(c);
  }

  /// AI: promote ready youngsters, demote surplus seniors.
  void _aiSquadShape(Club c) {
    final squad = g.squadOf(c.id);
    final first = squad.where((p) => p.squad <= 1).toList()..sort((a, b) => b.ca.compareTo(a.ca));
    final youth = squad.where((p) => p.squad == 2).toList()..sort((a, b) => b.ca.compareTo(a.ca));
    final cutoff = first.length > 18 ? first[18].ca : 0;
    // Trim an oversized senior squad: release the weakest non-prospects.
    if (first.length > 26) {
      // Keep value for the future: young players count their potential,
      // veterans lose out as they age.
      double keep(Player p) {
        final age = p.age(g.day);
        return p.ca + (age <= 23 ? (p.pa - p.ca) * 0.5 : 0) - (age > 29 ? (age - 29) * 4 : 0);
      }
      final cut = first.where((p) => p.age(g.day) >= 20 && p.loan == null).toList()..sort((a, b) => keep(a).compareTo(keep(b)));
      for (final p in cut.take(first.length - 25)) {
        p.transfers.add(TransferRecord(g.day, c.id, -1, 0, 4));
        g.setPlayerClub(p, -1);
        first.remove(p);
      }
    }
    for (final y in youth) {
      final age = y.age(g.day);
      if (age >= 18 && (y.ca >= cutoff - 5 || first.length < 22)) {
        y.squad = 0;
        first.add(y);
      } else if (age >= 18 && (y.pa >= cutoff - 5 || age == 18) && first.length < 28) {
        // Promising but not ready: move to the reserves to keep developing.
        y.squad = 1;
        first.add(y);
      } else if (age >= 19) {
        y.transfers.add(TransferRecord(g.day, c.id, -1, 0, 4));
        g.setPlayerClub(y, -1);
      }
    }
  }
}
