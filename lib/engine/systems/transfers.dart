import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/rng.dart';
import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../world/game_state.dart';
import '../world/world_sim.dart';
import 'economy.dart';

/// Result of a contract negotiation round.
class ContractReply {
  final bool accepted;
  final int demandWage;
  final int demandYears;
  final String message;
  ContractReply(this.accepted, this.demandWage, this.demandYears, this.message);
}

/// The transfer market: windows, AI business, offers, negotiations, loans.
class TransferMarket {
  final GameState g;
  final WorldSim sim;
  TransferMarket(this.g, this.sim);

  // ------------------------------------------------------------ windows
  /// Summer and winter windows depend on the nation's season calendar.
  bool windowOpen(int nationId, [int? day]) {
    final d = GameDate.toDate(day ?? g.day);
    final n = g.nations[nationId];
    final m = d.month;
    if (n.calendarYear) {
      return (m >= 1 && m <= 3) || (m == 7) || (m == 8 && d.day <= 15);
    }
    return (m >= 6 && m <= 8) || m == 1;
  }

  String windowLabel(int nationId) {
    if (windowOpen(nationId)) return 'Transfer window open';
    final day = g.day;
    for (var i = 1; i < 370; i++) {
      if (windowOpen(nationId, day + i)) return 'Window opens ${GameDate.format(day + i)}';
    }
    return 'Window closed';
  }

  // ------------------------------------------------------------ valuation
  List<Player> rankedSquad(int clubId) =>
      g.squadOf(clubId).where((p) => p.squad <= 1).toList()..sort((a, b) => b.ca.compareTo(a.ca));

  double importance(Player p) {
    if (p.clubId < 0) return 0;
    final ranked = rankedSquad(p.clubId);
    final i = ranked.indexOf(p);
    if (i < 0) return 0.1;
    if (i < 5) return 1.0;
    if (i < 11) return 0.6;
    if (i < 16) return 0.3;
    return 0.1;
  }

  int askingPrice(Player p) {
    if (p.clubId < 0) return 0;
    var v = p.value.toDouble();
    if (v <= 0) v = Economy.value(p, g.day).toDouble();
    var f = 1.1 + importance(p) * 0.6;
    if (p.status == 1) f *= 0.85;
    if (p.status == 3) f *= 0.9;
    final ct = p.contract;
    if (ct != null && ct.expiry - g.day < 365) f *= 0.8;
    f *= g.settings.negotiationHardness;
    var ask = v * f;
    if (ct != null && ct.releaseClause > 0) ask = math.min(ask, ct.releaseClause.toDouble());
    return _round(ask);
  }

  static int _round(double v) {
    if (v >= 1e6) return (v / 1e5).round() * 100000;
    if (v >= 1e4) return (v / 1e3).round() * 1000;
    return v.round();
  }

  /// Would [p] consider joining [buyer]?
  bool interested(Player p, Club buyer) {
    final cur = p.clubId >= 0 ? g.clubs[p.clubId] : null;
    if (p.status == 3) return true;
    final ambition = p.attrs[A.ambition];
    final gap = buyer.reputation - (cur?.reputation ?? (p.reputation * 0.8));
    if (gap >= -5) return true;
    if (p.clubId < 0) return gap > -25 - (20 - ambition);
    return gap > -10 - (20 - ambition) * 0.6 && p.attrs[A.loyalty] < 15;
  }

  // ------------------------------------------------------------ user offers
  TransferOffer makeOffer({required Player p, required Club buyer, required int fee,
      bool loan = false, int loanMonths = 6, int wagePct = 100, int installments = 0,
      int sellOnPct = 0, int addOns = 0, int optionFee = 0, bool obligation = false, int swapPlayerId = -1}) {
    final o = TransferOffer(id: g.newId(), playerId: p.id, buyerId: buyer.id, sellerId: p.clubId,
        fee: fee, installments: installments, sellOnPct: sellOnPct, addOns: addOns, loan: loan,
        loanEndDay: g.day + loanMonths * 30, wagePct: wagePct, optionFee: optionFee,
        obligation: obligation, swapPlayerId: swapPlayerId, day: g.day,
        respondBy: g.day + 1 + g.rngFor(p.id, 4).nextInt(3), userBuyer: buyer.managerId == -2);
    g.offers.add(o);
    if (p.clubId < 0) {
      o.status = 1; // free agent: straight to contract talks
      o.respondBy = g.day;
    }
    return o;
  }

  /// AI selling club's decision on an offer.
  void respond(TransferOffer o) {
    final p = g.players[o.playerId];
    final seller = g.clubs[o.sellerId];
    final buyer = g.clubs[o.buyerId];
    if (p == null || buyer == null || p.clubId != o.sellerId) {
      o.status = 5;
      return;
    }
    if (seller == null) {
      o.status = 1;
      return;
    }
    final r = g.rngFor(o.id, 6);
    if (o.loan) {
      final imp = importance(p);
      final ok = imp <= 0.3 && o.wagePct >= 50 && rankedSquad(seller.id).length > 20;
      o.status = ok ? 1 : 2;
      o.note = ok ? 'Loan agreed in principle.' : '${seller.name} do not want to loan out ${p.name}.';
    } else {
      final ct = p.contract;
      var effective = o.fee + o.addOns * 0.5 + (o.installments > 0 ? -o.fee * 0.05 : 0);
      if (o.swapPlayerId >= 0) effective += (g.players[o.swapPlayerId]?.value ?? 0) * 0.8;
      if (ct != null && ct.releaseClause > 0 && o.fee >= ct.releaseClause) {
        o.status = 1;
        o.note = 'Release clause met.';
      } else {
        final ask = askingPrice(p) * (0.95 + r.nextDouble() * 0.1);
        if (effective >= ask) {
          o.status = 1;
          o.note = '${seller.name} accept your offer.';
        } else if (effective >= ask * 0.7 && importance(p) < 1.0) {
          o.status = 3;
          o.counterFee = _round(ask * 1.02);
          o.note = '${seller.name} want ${money(o.counterFee)}.';
        } else if (effective >= ask * 0.75) {
          o.status = 3;
          o.counterFee = _round(ask * 1.1);
          o.note = '${p.name} is a key player; ${seller.name} would only sell for ${money(o.counterFee)}.';
        } else {
          o.status = 2;
          o.note = '${seller.name} rejected the offer as too low.';
        }
      }
    }
    if (o.userBuyer) {
      g.addMessage(MsgCat.transfer, 'Offer for ${p.name}: ${TransferOffer.statusNames[o.status]}',
          o.status == 1 ? '${o.note} You can now discuss personal terms with ${p.name}.' : o.note,
          priority: 1, action: o.status == 1 || o.status == 3 ? 'offer' : '', ref: o.id);
    }
  }

  /// Contract negotiation with a player for [club].
  ContractReply negotiate(Player p, Club club, {required int wage, required int years,
      int role = 2, int signingBonus = 0, int releaseClause = 0}) {
    final age = p.age(g.day);
    final base = Economy.expectedWage(p, club.reputation, g.day).toDouble();
    var demand = base * (1 + p.attrs[A.ambition] / 60) * g.settings.negotiationHardness;
    // Better squad role promises lower the wage demand a little.
    final expectedRole = p.ca > (rankedSquad(club.id).take(11).map((x) => x.ca).fold(0, math.max) - 10) ? 1 : 2;
    if (role < expectedRole) demand *= 0.95;
    if (role > expectedRole + 1) demand *= 1.15;
    if (releaseClause > 0 && releaseClause < p.value * 1.5) demand *= 0.93;
    demand -= signingBonus / (52 * math.max(1, years)) * 0.8;
    if (p.contract != null && p.clubId == club.id) demand = math.max(demand, p.contract!.wage * 1.05);
    final wantYears = age >= 32 ? 1 : (age >= 29 ? 2 : (age <= 21 ? 5 : 4));
    final dWage = _round(math.max(30, demand));
    if (!interested(p, club) && p.clubId != club.id) {
      return ContractReply(false, dWage, wantYears, '${p.name} is not interested in joining ${club.name}.');
    }
    if (wage >= dWage * 0.97 && (years - wantYears).abs() <= 2) {
      return ContractReply(true, wage, years, '${p.name} accepts the terms.');
    }
    if (wage < dWage * 0.6) {
      return ContractReply(false, dWage, wantYears, "${p.name}'s agent calls the offer insulting. He wants around ${wageStr(dWage)}.");
    }
    return ContractReply(false, dWage, wantYears, '${p.name} wants ${wageStr(dWage)} over $wantYears years.');
  }

  /// Completes a transfer whose fee and personal terms have been agreed.
  void complete(TransferOffer o, Contract contract) {
    final p = g.players[o.playerId];
    final buyer = g.clubs[o.buyerId];
    if (p == null || buyer == null) return;
    final seller = p.clubId >= 0 ? g.clubs[p.clubId] : null;
    if (o.loan) {
      p.loan = Loan(parentClubId: seller?.id ?? -1, endDay: o.loanEndDay, fee: o.fee,
          wagePct: o.wagePct, optionFee: o.optionFee, obligation: o.obligation);
      if (o.fee > 0) {
        buyer.addExpense(Fin.transfers, o.fee);
        seller?.addIncome(Fin.sales, o.fee);
      }
      p.transfers.add(TransferRecord(g.day, seller?.id ?? -1, buyer.id, o.fee, 1));
      g.setPlayerClub(p, buyer.id);
      p.squad = 0;
    } else {
      _payFee(o, buyer, seller, p);
      p.transfers.add(TransferRecord(g.day, seller?.id ?? -1, buyer.id, o.fee, seller == null ? 2 : 0));
      if (o.swapPlayerId >= 0) {
        final sp = g.players[o.swapPlayerId];
        if (sp != null && seller != null) {
          sp.transfers.add(TransferRecord(g.day, buyer.id, seller.id, 0, 0));
          g.setPlayerClub(sp, seller.id);
          sp.contract = Contract(wage: sp.contract?.wage ?? 100, expiry: g.day + 365 * 3,
              type: 0, squadRole: 2, startDay: g.day);
        }
      }
      g.setPlayerClub(p, buyer.id);
      p.contract = contract;
      p.joinedDay = g.day;
      p.squad = 0;
      p.status = 0;
      p.loan = null;
      if (o.sellOnPct > 0 && seller != null) g.sellOns.add(SellOn(p.id, seller.id, o.sellOnPct));
      buyer.addExpense(Fin.bonuses, contract.signingBonus);
      if (o.fee > 0) buyer.addExpense(Fin.agentFees, (o.fee * 0.05).round());
    }
    p.morale = math.min(100, p.morale + 10);
    o.status = 4;
    _assignShirt(p, buyer.id);
    _news(p, seller, buyer, o);
    if (seller != null && seller.managerId == -2) {
      g.addMessage(MsgCat.transfer, '${p.name} leaves',
          '${p.name} has joined ${buyer.name}${o.loan ? ' on loan' : (o.fee > 0 ? ' for ${money(o.fee)}' : '')}.', ref: p.id);
    }
    if (buyer.managerId == -2) {
      g.addMessage(MsgCat.transfer, '${p.name} signs',
          '${p.name} has joined the club${o.loan ? ' on loan' : (o.fee > 0 ? ' for ${money(o.fee)}' : ' on a free transfer')}.',
          ref: p.id);
    }
    g.teamCache.remove(buyer.id);
  }

  void _payFee(TransferOffer o, Club buyer, Club? seller, Player p) {
    if (o.fee <= 0) return;
    if (o.installments > 0) {
      final up = (o.fee * 0.4).round();
      buyer.addExpense(Fin.transfers, up);
      seller?.addIncome(Fin.sales, up);
      final rest = o.fee - up;
      final each = (rest / o.installments).round();
      for (var i = 1; i <= o.installments; i++) {
        if (seller != null) g.payments.add(Payment(buyer.id, seller.id, each, g.day + 30 * i, 'Instalment for ${p.name}'));
      }
    } else {
      buyer.addExpense(Fin.transfers, o.fee);
      seller?.addIncome(Fin.sales, o.fee);
    }
    if (buyer.managerId == -2 || buyer.transferBudget > 0) {
      buyer.transferBudget = math.max(0, buyer.transferBudget - o.fee);
    }
    if (seller != null && seller.managerId == -2) {
      seller.transferBudget += (o.fee * 0.5).round();
    }
    // Sell-on clauses held by former clubs.
    for (final s in g.sellOns.where((s) => s.playerId == p.id).toList()) {
      if (seller == null) break;
      final cut = (o.fee * s.pct / 100).round();
      seller.addExpense(Fin.transfers, cut);
      g.clubs[s.clubId]?.addIncome(Fin.sales, cut);
      g.sellOns.remove(s);
    }
    if (o.fee > buyer.recordFeePaid) buyer.recordFeePaid = o.fee;
    if (seller != null && o.fee > seller.recordFeeReceived) seller.recordFeeReceived = o.fee;
    final rec = g.records['recordTransfer'];
    final recFee = rec == null ? 0 : int.tryParse(rec.split('|').first) ?? 0;
    if (o.fee > recFee) {
      g.records['recordTransfer'] = '${o.fee}|${p.name}|${seller?.name ?? ''}|${buyer.name}|${GameDate.year(g.day)}';
    }
  }

  void _assignShirt(Player p, int clubId) {
    final used = g.squadOf(clubId).where((x) => x.id != p.id).map((x) => x.shirt).toSet();
    var n = p.shirt > 0 && !used.contains(p.shirt) ? p.shirt : 0;
    if (n == 0) {
      n = 2;
      while (used.contains(n)) {
        n++;
      }
    }
    p.shirt = n;
  }

  void _news(Player p, Club? seller, Club buyer, TransferOffer o) {
    final big = o.fee >= 8e6 || p.reputation >= 65 || buyer.managerId == -2 || seller?.managerId == -2;
    if (!big) return;
    final what = o.loan ? 'on loan' : (o.fee > 0 ? 'for ${money(o.fee)}' : 'on a free transfer');
    g.addNews(NewsCat.transfer, '${p.name} joins ${buyer.name}',
        '${p.name} has completed a move${seller != null ? ' from ${seller.name}' : ''} to ${buyer.name} $what.',
        nationId: buyer.nationId, clubs: [buyer.id, if (seller != null) seller.id], importance: o.fee >= 5e7 ? 3 : 1);
  }

  /// Standard contract offered by an AI club.
  Contract aiContract(Player p, Club c, Rng r) {
    final age = p.age(g.day);
    final years = age >= 32 ? 1 : (age >= 29 ? r.range(1, 3) : r.range(2, 5));
    final wage = (Economy.expectedWage(p, c.reputation, g.day) * (0.95 + r.nextDouble() * 0.2)).round();
    final squad = rankedSquad(c.id);
    final better = squad.where((x) => x.ca > p.ca).length;
    return Contract(wage: math.max(30, wage), expiry: g.day + 365 * years, type: c.reputation < 12 ? 2 : 0,
        squadRole: better < 3 ? 0 : (better < 11 ? 1 : (better < 17 ? 2 : (age <= 20 ? 4 : 3))), startDay: g.day,
        releaseClause: c.reputation < 70 && r.chance(0.25) ? (p.value * 3) : 0);
  }

  // ------------------------------------------------------------ user selling
  void acceptIncoming(TransferOffer o) {
    final p = g.players[o.playerId];
    final buyer = g.clubs[o.buyerId];
    if (p == null || buyer == null) return;
    final r = g.rngFor(o.id, 9);
    if (!o.loan && !interested(p, buyer)) {
      o.status = 5;
      g.addMessage(MsgCat.transfer, 'Transfer collapsed',
          '${p.name} could not agree personal terms with ${buyer.name}.', ref: p.id);
      return;
    }
    complete(o, o.loan ? p.contract! : aiContract(p, buyer, r));
  }

  void rejectIncoming(TransferOffer o) {
    o.status = 2;
    final p = g.players[o.playerId];
    if (p != null && p.attrs[A.ambition] >= 15 && (g.clubs[o.buyerId]?.reputation ?? 0) > (g.clubs[p.clubId]?.reputation ?? 0) + 10) {
      p.morale = math.max(5, p.morale - 15);
      p.status = 3;
      g.addMessage(MsgCat.player, '${p.name} is unsettled',
          '${p.name} is unhappy that you turned down the offer from ${g.clubs[o.buyerId]?.name}.', ref: p.id);
    }
  }

  /// Releases a player; the club pays up 50% of the remaining contract.
  int releaseCost(Player p) {
    final ct = p.contract;
    if (ct == null) return 0;
    final weeks = math.max(0, (ct.expiry - g.day) / 7);
    return (ct.wage * weeks * 0.5).round();
  }

  void releasePlayer(Player p) {
    final c = g.clubs[p.clubId];
    if (c == null) return;
    c.addExpense(Fin.wages, releaseCost(p));
    p.transfers.add(TransferRecord(g.day, c.id, -1, 0, 4));
    g.setPlayerClub(p, -1);
  }

  // ------------------------------------------------------------ daily / weekly
  void daily() {
    for (final o in g.offers.toList()) {
      if (o.status == 0 && o.respondBy <= g.day && o.userBuyer) respond(o);
      // Incoming bids for the user's players expire after a week.
      if (o.status == 0 && !o.userBuyer && o.respondBy < g.day) o.status = 5;
      if ((o.status >= 2 && o.status != 3) && o.day < g.day - 60) g.offers.remove(o);
      if (o.status == 3 && o.day < g.day - 14) o.status = 5;
    }
    if (g.offers.length > 300) g.offers.removeRange(0, g.offers.length - 300);
  }

  final Map<int, List<Player>> _index = {};

  void _buildIndex() {
    _index.clear();
    for (final p in g.players.values) {
      if (p.injury != null && p.injury!.severity >= 2) continue;
      if (p.loan != null || p.squad == 2) continue;
      (_index[p.pos.line] ??= []).add(p);
    }
    for (final l in _index.values) {
      l.sort((a, b) => a.ca.compareTo(b.ca));
    }
  }

  void weekly() {
    final r = g.rngFor(777);
    final open = <int>{for (final n in g.nations) if (windowOpen(n.id)) n.id};
    _purgeFreeAgents(r);
    if (open.isEmpty) {
      _freeAgentFills(r, open);
      return;
    }
    _buildIndex();
    final clubs = g.clubs.values.where((c) => open.contains(c.nationId) && c.managerId != -2).toList();
    r.shuffle(clubs);
    for (final c in clubs) {
      if (!r.chance(0.3)) continue;
      _aiBusiness(c, r, open);
    }
    _freeAgentFills(r, open);
    _bidsForUserPlayers(r, open);
  }

  static const _ideal = [3, 8, 8, 5];

  void _aiBusiness(Club c, Rng r, Set<int> open) {
    final squad = rankedSquad(c.id);
    if (squad.isEmpty) return;
    final level = squad.take(14).map((p) => p.ca).fold(0, (a, b) => a + b) / math.min(14, squad.length);
    final counts = List<int>.filled(4, 0);
    final best = List<int>.filled(4, 0);
    for (final p in squad) {
      counts[p.pos.line]++;
      if (p.ca > best[p.pos.line]) best[p.pos.line] = p.ca;
    }
    // Sell or release surplus.
    if (squad.length > 27) {
      final surplus = squad.sublist(25).where((p) => p.loan == null).toList();
      for (final p in surplus.take(2)) {
        if (p.age(g.day) <= 21 && p.pa > level) {
          _aiLoanOut(p, c, r, open);
        } else {
          p.status = 1;
          if (r.chance(0.4)) releasePlayer(p);
        }
      }
    }
    if (c.transferEmbargo) return;
    // Choose the weakest line relative to the ideal shape.
    var need = -1;
    var worst = 0.0;
    for (var l = 0; l < 4; l++) {
      final shortage = (_ideal[l] - counts[l]) * 1.0 + (level - best[l]) / 12;
      if (shortage > worst) {
        worst = shortage;
        need = l;
      }
    }
    if (squad.length >= 26 && worst < 2) return;
    if (need < 0) {
      if (!r.chance(0.25)) return;
      need = r.nextInt(4);
    }
    final budget = c.transferBudget;
    final wageRoom = c.wageBudget - sim.ops.currentWageBill(c);
    final candidates = _index[need] ?? const <Player>[];
    final lo = (level + 1).round(), hi = (level + 22).round();
    final pool = <Player>[];
    var start = _lowerBound(candidates, lo);
    for (var i = start; i < candidates.length && candidates[i].ca <= hi; i++) {
      final p = candidates[i];
      if (p.clubId == c.id || p.clubId == g.manager.clubId) continue;
      if (p.clubId >= 0 && !open.contains(g.clubs[p.clubId]?.nationId)) continue;
      final age = p.age(g.day);
      if (age > 31 || age < 18) continue;
      pool.add(p);
    }
    if (pool.isEmpty) return;
    for (var tries = 0; tries < 6; tries++) {
      final p = pool[r.nextInt(pool.length)];
      final price = p.clubId < 0 ? 0 : askingPrice(p);
      if (price > budget) continue;
      final wage = Economy.expectedWage(p, c.reputation, g.day);
      if (wage > wageRoom + (squad.isNotEmpty ? squad.last.contract?.wage ?? 0 : 0)) continue;
      if (!interested(p, c)) continue;
      final seller = p.clubId >= 0 ? g.clubs[p.clubId] : null;
      if (seller != null && rankedSquad(seller.id).length <= 18) continue;
      final o = TransferOffer(id: g.newId(), playerId: p.id, buyerId: c.id, sellerId: p.clubId,
          fee: price, day: g.day, respondBy: g.day, installments: price > 2e7 && r.chance(0.5) ? 3 : 0);
      complete(o, aiContract(p, c, r));
      // Sold players are replaced by the selling club later in the window.
      break;
    }
  }

  int _lowerBound(List<Player> l, int ca) {
    var lo = 0, hi = l.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (l[mid].ca < ca) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  void _aiLoanOut(Player p, Club parent, Rng r, Set<int> open) {
    final targets = g.clubs.values.where((c) =>
        c.nationId == parent.nationId && c.reputation < parent.reputation - 10 &&
        c.reputation > parent.reputation - 35 && c.managerId != -2 && rankedSquad(c.id).length < 26).toList();
    if (targets.isEmpty) return;
    final to = targets[r.nextInt(targets.length)];
    final o = TransferOffer(id: g.newId(), playerId: p.id, buyerId: to.id, sellerId: parent.id,
        fee: 0, loan: true, loanEndDay: g.day + 300, wagePct: 50, day: g.day, respondBy: g.day);
    complete(o, p.contract!);
  }

  void _freeAgentFills(Rng r, Set<int> open) {
    final free = g.players.values.where((p) => p.clubId < 0 && p.age(g.day) >= 17 && p.injury == null).toList();
    if (free.isEmpty) return;
    free.sort((a, b) => b.ca.compareTo(a.ca));
    for (final c in g.clubs.values) {
      if (c.managerId == -2) continue;
      final squad = rankedSquad(c.id);
      if (squad.length >= 24) continue;
      final short = squad.length < 20;
      if (!short && !r.chance(0.25)) continue;
      final level = squad.isEmpty ? 40 : squad.take(14).map((p) => p.ca).reduce((a, b) => a + b) / math.min(14, squad.length);
      // Best affordable free agent close to the club's level; with a full-ish
      // squad, only young players with potential are taken on.
      for (final p in free) {
        if (p.clubId >= 0) continue;
        if (p.ca > level + 15) continue;
        if (p.ca < level - 30) break;
        if (!short && (p.age(g.day) > 23 || p.pa < level)) continue;
        if (!interested(p, c)) continue;
        final o = TransferOffer(id: g.newId(), playerId: p.id, buyerId: c.id, sellerId: -1,
            fee: 0, day: g.day, respondBy: g.day);
        complete(o, aiContract(p, c, r));
        break;
      }
    }
  }

  void _purgeFreeAgents(Rng r) {
    for (final p in g.players.values.where((p) => p.clubId < 0).toList()) {
      if (p.status == 5) continue; // home-based amateurs of small nations
      final age = p.age(g.day);
      final since = p.freeSinceDay < 0 ? 0 : g.day - p.freeSinceDay;
      if ((age >= 33 && since > 120) || since > 540 || (age >= 30 && since > 300 && r.chance(0.3)) ||
          (age <= 23 && since > 200 && r.chance(0.5))) {
        sim.ops.retire(p);
      }
    }
  }

  void _bidsForUserPlayers(Rng r, Set<int> open) {
    final uc = g.userClub;
    if (uc == null || !open.contains(uc.nationId)) return;
    for (final p in rankedSquad(uc.id)) {
      if (p.loan != null) continue;
      final pending = g.offers.any((o) => o.playerId == p.id && o.status == 0);
      if (pending) continue;
      var chance = 0.015 + p.reputation / 2500 + (p.status == 1 ? 0.12 : 0) + (p.status == 3 ? 0.06 : 0);
      if (!r.chance(chance)) continue;
      final buyers = g.clubs.values.where((c) =>
          c.id != uc.id && c.managerId != -2 && c.transferBudget >= p.value * 0.8 &&
          c.reputation >= p.reputation * 0.7 && open.contains(c.nationId)).toList();
      if (buyers.isEmpty) continue;
      final b = buyers[r.nextInt(buyers.length)];
      final fee = _round(p.value * (0.8 + r.nextDouble() * 0.5));
      final o = TransferOffer(id: g.newId(), playerId: p.id, buyerId: b.id, sellerId: uc.id,
          fee: fee, day: g.day, respondBy: g.day + 7, installments: r.chance(0.3) ? 2 : 0,
          sellOnPct: r.chance(0.2) ? 10 : 0);
      g.offers.add(o);
      g.addMessage(MsgCat.transfer, 'Offer for ${p.name}',
          '${b.name} have bid ${money(fee)} for ${p.name}${o.installments > 0 ? ' (paid in instalments)' : ''}. '
          'The offer is open for 7 days.', priority: 1, action: 'incoming', ref: o.id);
    }
  }
}
