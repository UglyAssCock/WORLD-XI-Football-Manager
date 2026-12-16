import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/rng.dart';
import '../../engine/systems/economy.dart';
import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../app.dart';
import '../widgets/common.dart';
import 'squad_screen.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final g = AppScope.of(context).game!;
    final s = AppScope.of(context).sim!;
    final club = g.userClub!;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Transfers'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Search'), Tab(text: 'Shortlist'), Tab(text: 'Offers'), Tab(text: 'Scouting'),
          ]),
        ),
        body: Column(children: [
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.primaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Budget ${money(club.transferBudget)} · Wages ${wageStr(s.ops.currentWageBill(club))} / ${wageStr(club.wageBudget)} · '
                '${s.market.windowLabel(club.nationId)}${club.transferEmbargo ? ' · EMBARGO' : ''}',
                style: const TextStyle(fontSize: 12)),
          ),
          const Expanded(child: TabBarView(children: [_Search(), _Shortlist(), _Offers(), _Scouting()])),
        ]),
      ),
    );
  }
}

class _Search extends StatefulWidget {
  const _Search();
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  String q = '';
  int line = -1;
  RangeValues age = const RangeValues(16, 36);
  double maxValue = 0; // 0 = any (log scale index)
  bool freeOnly = false;
  bool listedOnly = false;
  int nation = -1;

  static const _values = [0, 100000, 500000, 1000000, 5000000, 10000000, 25000000, 50000000, 100000000];

  @override
  Widget build(BuildContext context) {
    final g = AppScope.of(context).game!;
    final mv = _values[maxValue.round()];
    final res = <Player>[];
    for (final p in g.players.values) {
      if (p.clubId == g.manager.clubId) continue;
      if (line >= 0 && p.pos.line != line) continue;
      final a = p.age(g.day);
      if (a < age.start || a > age.end) continue;
      if (freeOnly && p.clubId >= 0) continue;
      if (listedOnly && p.status != 1) continue;
      if (mv > 0 && p.value > mv) continue;
      if (nation >= 0 && p.nationId != nation) continue;
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) continue;
      res.add(p);
    }
    res.sort((a, b) => b.ca.compareTo(a.ca));
    final shown = res.take(150).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Player name'),
            onChanged: (v) => setState(() => q = v.toLowerCase())),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          for (final (i, l) in [(-1, 'All'), (0, 'GK'), (1, 'DEF'), (2, 'MID'), (3, 'ATT')])
            Padding(padding: const EdgeInsets.only(right: 4), child: ChoiceChip(label: Text(l), selected: line == i, onSelected: (_) => setState(() => line = i))),
          FilterChip(label: const Text('Free agents'), selected: freeOnly, onSelected: (v) => setState(() => freeOnly = v)),
          const SizedBox(width: 4),
          FilterChip(label: const Text('Listed'), selected: listedOnly, onSelected: (v) => setState(() => listedOnly = v)),
          const SizedBox(width: 4),
          ActionChip(label: Text(nation < 0 ? 'Any nation' : g.nations[nation].name), onPressed: () async {
            final list = List<Nation>.from(g.nations)..sort((a, b) => a.name.compareTo(b.name));
            final v = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('Nationality'), children: [
              SimpleDialogOption(onPressed: () => Navigator.pop(c, -1), child: const Text('Any')),
              for (final n in list) SimpleDialogOption(onPressed: () => Navigator.pop(c, n.id), child: Text(n.name)),
            ]));
            if (v != null) setState(() => nation = v);
          }),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Text('Age ${age.start.round()}-${age.end.round()}'),
          Expanded(child: RangeSlider(values: age, min: 15, max: 40, divisions: 25, onChanged: (v) => setState(() => age = v))),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          SizedBox(width: 110, child: Text(mv == 0 ? 'Any value' : 'Max ${money(mv)}')),
          Expanded(child: Slider(value: maxValue, min: 0, max: (_values.length - 1).toDouble(), divisions: _values.length - 1, onChanged: (v) => setState(() => maxValue = v))),
        ]),
      ),
      Text('${res.length} players found${res.length > 150 ? ' (showing best 150)' : ''}', style: const TextStyle(fontSize: 12)),
      Expanded(child: ListView.builder(itemCount: shown.length, itemBuilder: (c, i) => PlayerRow(p: shown[i], showClub: true))),
    ]);
  }
}

class _Shortlist extends StatelessWidget {
  const _Shortlist();
  @override
  Widget build(BuildContext context) {
    final g = AppScope.of(context).game!;
    final list = g.shortlist.map((id) => g.players[id]).whereType<Player>().toList();
    if (list.isEmpty) return const EmptyState(Icons.bookmark_border, 'Bookmark players from their profile to follow them here.');
    return ListView(children: [for (final p in list) PlayerRow(p: p, showClub: true)]);
  }
}

class _Offers extends StatelessWidget {
  const _Offers();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final mine = g.manager.clubId;
    final list = g.offers.where((o) => o.buyerId == mine || o.sellerId == mine).toList().reversed.toList();
    if (list.isEmpty) return const EmptyState(Icons.swap_horiz, 'No transfer activity yet.');
    return ListView(children: [
      for (final o in list)
        ListTile(
          leading: Icon(o.buyerId == mine ? Icons.call_received : Icons.call_made),
          title: Text(g.players[o.playerId]?.name ?? 'Unknown player'),
          subtitle: Text('${o.buyerId == mine ? 'From ${g.clubs[o.sellerId]?.name ?? 'free agency'}' : 'To ${g.clubs[o.buyerId]?.name}'} · '
              '${o.loan ? 'Loan' : money(o.fee)} · ${TransferOffer.statusNames[o.status]}${o.status == 3 ? ' (${money(o.counterFee)})' : ''}'),
          trailing: (o.buyerId == mine && (o.status == 1 || o.status == 3)) || (o.sellerId == mine && o.status == 0)
              ? const Icon(Icons.chevron_right)
              : null,
          onTap: () {
            if (o.buyerId == mine && (o.status == 1 || o.status == 3)) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => OfferScreen(offerId: o.id)));
            } else if (o.sellerId == mine && o.status == 0) {
              showDialog(context: context, builder: (c) => AlertDialog(
                title: Text('Offer for ${g.players[o.playerId]?.name}'),
                content: Text('${g.clubs[o.buyerId]?.name} offer ${money(o.fee)}${o.installments > 0 ? ' in instalments' : ''}'
                    '${o.sellOnPct > 0 ? ' with a ${o.sellOnPct}% sell-on clause' : ''}.'),
                actions: [
                  TextButton(onPressed: () {
                    app.sim!.market.rejectIncoming(o);
                    app.refresh();
                    Navigator.pop(c);
                  }, child: const Text('Reject')),
                  FilledButton(onPressed: () {
                    app.sim!.market.acceptIncoming(o);
                    app.refresh();
                    Navigator.pop(c);
                  }, child: const Text('Accept')),
                ],
              ));
            }
          },
        ),
    ]);
  }
}

class _Scouting extends StatelessWidget {
  const _Scouting();

  /// Completes finished assignments by filing reports.
  static void process(dynamic g) {
    final done = (g.scoutJobs as List<ScoutAssignment>).where((a) => a.endDay <= g.day).toList();
    for (final a in done) {
      g.scoutJobs.remove(a);
      final r = Rng.derive(g.seed as int, a.endDay, a.type, a.param.hashCode);
      final pool = (g.players.values as Iterable<Player>).where((p) {
        if (p.clubId == g.manager.clubId) return false;
        final age = p.age(g.day as int);
        switch (a.type) {
          case 0: return p.nationId.toString() == a.param;
          case 1: return g.nations[p.nationId].confed == a.param;
          case 2: return p.pos.line.toString() == a.param;
          case 3: return age <= 21;
          case 4: return p.clubId < 0 && p.status != 5;
          case 5: return age <= 19 && p.pa >= 140;
          default: return true;
        }
      }).toList()
        ..sort((x, y) => (y.pa + y.ca).compareTo(x.pa + x.ca));
      final picks = pool.take(40).toList();
      r.shuffle(picks);
      for (final p in picks.take(8)) {
        final err = r.range(-8, 8);
        final grade = ((200 - p.pa) / 30).clamp(0, 4).round();
        g.scoutReports.insert(0, ScoutReport(p.id, g.day, -1, p.ca + err, p.pa + r.range(-15, 15), grade,
            '${personalityNote(p)} Recommended ${grade <= 1 ? 'strongly' : 'as an option'}.'));
        g.knowledge[p.id] = g.day;
      }
      g.addMessage(MsgCat.scouting, 'Scouting assignment complete',
          '${ScoutAssignment.typeNames[a.type]} assignment finished with ${math.min(8, picks.length)} reports.');
    }
  }

  static String personalityNote(Player p) {
    if (p.attrs[A.professionalism] >= 15) return 'Very professional attitude.';
    if (p.attrs[A.ambition] >= 15) return 'Highly ambitious.';
    if (p.attrs[A.temperament] <= 6) return 'Can be hot-headed.';
    return 'Settled character.';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    process(g);
    final reports = g.scoutReports.take(60).toList();
    return ListView(children: [
      SectionCard(
        title: 'Assignments',
        trailing: TextButton.icon(onPressed: () => _assign(context), icon: const Icon(Icons.add), label: const Text('New')),
        child: g.scoutJobs.isEmpty
            ? const Text('No active assignments. Scouts report back after about two weeks.')
            : Column(children: [
                for (final a in g.scoutJobs) KV('${ScoutAssignment.typeNames[a.type]} ${_param(g, a)}', 'until ${GameDate.short(a.endDay)}'),
              ]),
      ),
      SectionCard(
        title: 'Reports',
        child: reports.isEmpty
            ? const Text('No reports yet.')
            : Column(children: [
                for (final r in reports)
                  if (g.players[r.playerId] != null)
                    PlayerRow(
                      p: g.players[r.playerId]!,
                      showClub: true,
                      trailing: CircleAvatar(radius: 14, child: Text(ScoutReport.grades[r.grade])),
                    ),
              ]),
      ),
    ]);
  }

  String _param(dynamic g, ScoutAssignment a) {
    if (a.type == 0) return g.nations[int.parse(a.param)].name;
    if (a.type == 1) return a.param;
    if (a.type == 2) return const ['GK', 'Defenders', 'Midfielders', 'Attackers'][int.parse(a.param)];
    return '';
  }

  Future<void> _assign(BuildContext context) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final type = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('Scouting focus'), children: [
      for (final i in [0, 1, 2, 3, 4, 5]) SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text(ScoutAssignment.typeNames[i])),
    ]));
    if (type == null || !context.mounted) return;
    String param = '';
    if (type == 0) {
      final list = List<Nation>.from(g.nations)..sort((a, b) => a.name.compareTo(b.name));
      final v = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('Country'), children: [
        for (final n in list) SimpleDialogOption(onPressed: () => Navigator.pop(c, n.id), child: Text(n.name)),
      ]));
      if (v == null) return;
      param = '$v';
    } else if (type == 1) {
      final v = await showDialog<String>(context: context, builder: (c) => SimpleDialog(title: const Text('Confederation'), children: [
        for (final n in const ['UEFA', 'CONMEBOL', 'CONCACAF', 'CAF', 'AFC', 'OFC']) SimpleDialogOption(onPressed: () => Navigator.pop(c, n), child: Text(n)),
      ]));
      if (v == null) return;
      param = v;
    } else if (type == 2) {
      final v = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('Position'), children: [
        for (final (i, n) in const [(0, 'Goalkeepers'), (1, 'Defenders'), (2, 'Midfielders'), (3, 'Attackers')]) SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text(n)),
      ]));
      if (v == null) return;
      param = '$v';
    }
    final scouting = g.userClub?.scouting ?? 8;
    g.scoutJobs.add(ScoutAssignment(-1, type, param, g.day + (24 - scouting).clamp(7, 21)));
    g.userClub?.addExpense(Fin.scouting, 5000 + scouting * 2000);
    app.refresh();
  }
}

/// Transfer or loan offer for another club's player (or a free agent).
class MakeOfferScreen extends StatefulWidget {
  final int playerId;
  const MakeOfferScreen({super.key, required this.playerId});
  @override
  State<MakeOfferScreen> createState() => _MakeOfferScreenState();
}

class _MakeOfferScreenState extends State<MakeOfferScreen> {
  bool loan = false;
  double fee = 0;
  int installments = 0;
  int sellOn = 0;
  int loanMonths = 6;
  int wagePct = 100;
  bool init = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final s = app.sim!;
    final p = g.players[widget.playerId]!;
    final club = g.userClub!;
    if (p.clubId < 0) {
      return ContractScreen(playerId: p.id, renewal: false);
    }
    final ask = s.market.askingPrice(p).toDouble();
    if (!init) {
      fee = (ask * 0.9 / 10000).round() * 10000.0;
      init = true;
    }
    final maxFee = math.max(ask * 2, 100000.0);
    return Scaffold(
      appBar: AppBar(title: Text('Offer for ${p.name}')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        SectionCard(child: Column(children: [
          KV('Club', g.clubs[p.clubId]!.name),
          KV('Value', money(p.value)),
          KV('Contract until', GameDate.formatLong(p.contract!.expiry)),
          KV('Your transfer budget', money(club.transferBudget)),
        ])),
        SectionCard(
          title: 'Deal type',
          child: SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Transfer')), ButtonSegment(value: true, label: Text('Loan'))],
            selected: {loan},
            onSelectionChanged: (v) => setState(() => loan = v.first),
          ),
        ),
        if (!loan)
          SectionCard(
            title: 'Fee: ${money(fee)}',
            child: Column(children: [
              Slider(value: fee.clamp(0, maxFee), min: 0, max: maxFee, divisions: 100, onChanged: (v) => setState(() => fee = (v / 10000).round() * 10000.0)),
              _stepRow('Instalments (months)', installments, 0, 24, 6, (v) => installments = v),
              _stepRow('Sell-on clause %', sellOn, 0, 30, 5, (v) => sellOn = v),
            ]),
          )
        else
          SectionCard(
            title: 'Loan terms',
            child: Column(children: [
              _stepRow('Duration (months)', loanMonths, 3, 12, 3, (v) => loanMonths = v),
              _stepRow('Wage contribution %', wagePct, 0, 100, 25, (v) => wagePct = v),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: !loan && fee > club.transferBudget
                ? null
                : () {
                    s.market.makeOffer(p: p, buyer: club, fee: loan ? 0 : fee.round(), loan: loan,
                        loanMonths: loanMonths, wagePct: wagePct, installments: installments, sellOnPct: sellOn);
                    app.refresh();
                    toast(context, 'Offer submitted. ${g.clubs[p.clubId]!.name} will respond within a few days.');
                    Navigator.pop(context);
                  },
            child: Text(!loan && fee > club.transferBudget ? 'Exceeds budget' : 'Submit offer'),
          ),
        ),
      ]),
    );
  }

  Widget _stepRow(String label, int v, int min, int max, int step, void Function(int) set) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(onPressed: v > min ? () => setState(() => set(math.max(min, v - step))) : null, icon: const Icon(Icons.remove)),
        Text('$v', style: const TextStyle(fontWeight: FontWeight.w700)),
        IconButton(onPressed: v < max ? () => setState(() => set(math.min(max, v + step))) : null, icon: const Icon(Icons.add)),
      ]);
}

/// Response to an accepted or countered offer.
class OfferScreen extends StatelessWidget {
  final int offerId;
  const OfferScreen({super.key, required this.offerId});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final o = g.offers.firstWhere((x) => x.id == offerId);
    final p = g.players[o.playerId]!;
    if (o.status == 1) return ContractScreen(playerId: p.id, renewal: false, offerId: o.id);
    return Scaffold(
      appBar: AppBar(title: Text('Counter-offer: ${p.name}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(o.note, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 16),
        KV('Your offer', money(o.fee)),
        KV('They want', money(o.counterFee)),
        KV('Your budget', money(g.userClub!.transferBudget)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: o.counterFee > g.userClub!.transferBudget ? null : () {
            o.fee = o.counterFee;
            o.status = 1;
            app.refresh();
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ContractScreen(playerId: p.id, renewal: false, offerId: o.id)));
          },
          child: Text('Accept ${money(o.counterFee)}'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () {
          o.status = 2;
          app.refresh();
          Navigator.pop(context);
        }, child: const Text('Walk away')),
      ]),
    );
  }
}

/// Contract negotiation (new signing or renewal).
class ContractScreen extends StatefulWidget {
  final int playerId;
  final bool renewal;
  final int? offerId;
  const ContractScreen({super.key, required this.playerId, required this.renewal, this.offerId});
  @override
  State<ContractScreen> createState() => _ContractScreenState();
}

class _ContractScreenState extends State<ContractScreen> {
  int wage = 0;
  int years = 3;
  int role = 2;
  int bonus = 0;
  int release = 0;
  int rounds = 0;
  String reply = '';
  bool init = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final s = app.sim!;
    final p = g.players[widget.playerId]!;
    final club = g.userClub!;
    if (!init) {
      wage = (Economy.expectedWage(p, club.reputation, g.day) * 0.9).round();
      if (widget.renewal && p.contract != null) wage = math.max(wage, p.contract!.wage);
      years = p.age(g.day) >= 30 ? 2 : 3;
      init = true;
    }
    final room = club.wageBudget - s.ops.currentWageBill(club) + (widget.renewal ? (p.contract?.wage ?? 0) : 0);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.renewal ? 'New contract' : 'Personal terms'}: ${p.name}')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        if (reply.isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(padding: const EdgeInsets.all(16), child: Text(reply)),
          ),
        SectionCard(
          title: 'Weekly wage: ${wageStr(wage)}',
          child: Column(children: [
            Slider(
              value: wage.toDouble(), min: 0, max: math.max(wage * 2.0, 2000),
              onChanged: (v) => setState(() => wage = (v / 10).round() * 10),
            ),
            Text('Wage budget room: ${wageStr(room)}', style: TextStyle(color: wage > room ? Colors.red : null)),
          ]),
        ),
        SectionCard(
          title: 'Terms',
          child: Column(children: [
            Row(children: [
              const Expanded(child: Text('Length (years)')),
              DropdownButton<int>(value: years, items: [for (var i = 1; i <= 5; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                  onChanged: (v) => setState(() => years = v!)),
            ]),
            Row(children: [
              const Expanded(child: Text('Squad role')),
              DropdownButton<int>(value: role, items: [for (var i = 0; i < 5; i++) DropdownMenuItem(value: i, child: Text(Contract.roleNames[i]))],
                  onChanged: (v) => setState(() => role = v!)),
            ]),
            Row(children: [
              const Expanded(child: Text('Signing bonus')),
              DropdownButton<int>(value: bonus, items: [for (final b in [0, 10000, 50000, 100000, 500000, 1000000, 5000000]) DropdownMenuItem(value: b, child: Text(money(b)))],
                  onChanged: (v) => setState(() => bonus = v!)),
            ]),
            Row(children: [
              const Expanded(child: Text('Release clause')),
              DropdownButton<int>(value: release, items: [
                const DropdownMenuItem(value: 0, child: Text('None')),
                if (p.value > 0) for (final m in [2, 3, 5]) DropdownMenuItem(value: p.value * m, child: Text('${m}x value (${money(p.value * m)})')),
              ], onChanged: (v) => setState(() => release = v!)),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: rounds >= 5 ? null : () {
              final r = s.market.negotiate(p, club, wage: wage, years: years, role: role, signingBonus: bonus, releaseClause: release);
              rounds++;
              if (r.accepted) {
                final ct = Contract(wage: wage, expiry: g.day + 365 * years, type: 0, squadRole: role,
                    signingBonus: bonus, releaseClause: release, startDay: g.day);
                if (widget.renewal) {
                  p.contract = ct;
                  club.addExpense(Fin.bonuses, bonus);
                  p.morale = math.min(100, p.morale + 8);
                  if (p.status == 3) p.status = 0;
                  toast(context, '${p.name} signed a new contract.');
                } else {
                  final o = widget.offerId != null
                      ? g.offers.firstWhere((x) => x.id == widget.offerId)
                      : s.market.makeOffer(p: p, buyer: club, fee: 0);
                  s.market.complete(o, ct);
                  toast(context, '${p.name} has signed for ${club.name}!');
                }
                app.refresh();
                Navigator.pop(context);
              } else {
                setState(() => reply = '${r.message}${rounds >= 5 ? '\n\nTalks have broken down.' : ''}');
              }
            },
            child: Text(rounds >= 5 ? 'Negotiations ended' : 'Propose terms'),
          ),
        ),
      ]),
    );
  }
}
