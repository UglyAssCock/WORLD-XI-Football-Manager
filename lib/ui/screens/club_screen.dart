import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../app.dart';
import 'editor_screen.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'squad_screen.dart';

/// Club profile. For the user's club it doubles as the management hub
/// (finances, facilities, staff, academy, board).
class ClubScreen extends StatelessWidget {
  final int clubId;
  final int initialTab;
  const ClubScreen({super.key, required this.clubId, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final c = g.clubs[clubId];
    if (c == null) return Scaffold(appBar: AppBar(), body: const EmptyState(Icons.info_outline, 'Club not found.'));
    final mine = c.managerId == -2;
    final tabs = <(String, Widget)>[
      ('Overview', _Overview(c: c)),
      ('Squad', _Squad(c: c)),
      ('Finances', _Finances(c: c, mine: mine)),
      ('Facilities', _Facilities(c: c, mine: mine)),
      ('Youth', _Youth(c: c)),
      ('Staff', _StaffTab(c: c, mine: mine)),
      ('History', _History(c: c)),
    ];
    // Keep the 'youth' deep link (tab 4) stable.
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialTab.clamp(0, tabs.length - 1),
      child: Scaffold(
        appBar: AppBar(
          title: Row(children: [Crest.club(c, size: 28), const SizedBox(width: 10), Expanded(child: Text(c.name, overflow: TextOverflow.ellipsis))]),
          actions: [
            if (g.settings.sandboxEdit)
              IconButton(
                tooltip: 'Edit (sandbox)',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClubEditorScreen(c: c))),
              ),
          ],
          bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: t.$1)]),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  final Club c;
  const _Overview({required this.c});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final n = g.nations[c.nationId];
    final lg = g.comps[c.leagueId];
    final mgr = c.managerId == -2 ? g.manager.name : (g.staff[c.managerId]?.name ?? 'Vacant');
    final squad = g.squadOf(c.id);
    final avgAge = squad.isEmpty ? 0 : squad.fold<int>(0, (a, p) => a + p.age(g.day)) / squad.length;
    final best = [...squad]..sort((a, b) => b.ca.compareTo(a.ca));
    final fx = g.teamFixtures(c.id, false);
    final recent = fx.where((f) => f.played).toList().reversed.take(5).toList();
    final next = fx.where((f) => !f.played).take(3).toList();
    final mine = c.managerId == -2;
    return ListView(children: [
      SectionCard(
        child: Column(children: [
          Crest.club(c, size: 72),
          const SizedBox(height: 8),
          Text(c.name, style: Theme.of(context).textTheme.titleLarge),
          Text('${c.city}, ${n.name} · founded ${c.founded}', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
          const SizedBox(height: 6),
          Stars(c.reputation / 20, size: 18),
          if (c.userCreated) const Chip(label: Text('Custom club')),
        ]),
      ),
      SectionCard(
        title: 'Club',
        child: Column(children: [
          KV('League', lg?.name ?? '—'),
          KV('Manager', mgr),
          KV('Stadium', '${c.stadiumName} (${c.capacity})'),
          KV('Ownership', '${Club.ownerTypes[c.ownerType]}${c.ownerName.isEmpty ? '' : ' – ${c.ownerName}'}'),
          KV('Board vision', Club.visions[c.vision]),
          KV('Squad size', '${squad.where((p) => p.squad == 0).length} first team · ${squad.length} total'),
          KV('Average age', avgAge.toStringAsFixed(1)),
          KV('Squad value', money(squad.fold<int>(0, (a, p) => a + p.value))),
          if (c.rivals.isNotEmpty) KV('Rivals', c.rivals.map((r) => g.clubs[r]?.shortName ?? '').where((s) => s.isNotEmpty).join(', ')),
        ]),
      ),
      if (mine)
        SectionCard(
          title: 'Board & supporters',
          child: Column(children: [
            _meter(context, 'Board confidence', c.boardConfidence),
            _meter(context, 'Supporter satisfaction', c.fanSatisfaction),
            _meter(context, 'Dressing room', c.dressingRoom),
            _meter(context, 'Tactical familiarity', c.cohesion),
            const SizedBox(height: 8),
            KV('League objective', 'Finish ${ordinal(c.targetPosition)} or better'),
            KV('Cup objective', const ['None', 'A good run', 'Win it'][c.cupTarget.clamp(0, 2)]),
            KV('Transfer budget', money(c.transferBudget)),
            KV('Wage budget', '${wageStr(c.wageBudget)} (using ${wageStr(app.sim!.ops.currentWageBill(c))})'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton(onPressed: () => _meeting(context), child: const Text('Team meeting')),
              OutlinedButton(onPressed: () => _askBudget(context), child: const Text('Ask board for funds')),
            ]),
          ]),
        ),
      SectionCard(
        title: 'Key players',
        child: Column(children: [
          for (final p in best.take(5))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(p.name),
              subtitle: Text(playerAgePos(g, p)),
              trailing: Stars(starsFor(p.ca), size: 12),
              onTap: () => openPlayer(context, p.id),
            ),
        ]),
      ),
      if (recent.isNotEmpty || next.isNotEmpty)
        SectionCard(
          title: 'Fixtures',
          child: Column(children: [
            for (final f in recent) KV(GameDate.short(f.day), g.fixtureLine(f)),
            for (final f in next) KV(GameDate.short(f.day), g.fixtureLine(f)),
          ]),
        ),
    ]);
  }

  Widget _meter(BuildContext context, String label, double v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 150, child: Text(label)),
          Expanded(child: Bar(v / 100, color: v >= 60 ? Colors.green : (v >= 35 ? Colors.orange : Colors.red))),
          SizedBox(width: 36, child: Text('${v.round()}', textAlign: TextAlign.end)),
        ]),
      );

  Future<void> _meeting(BuildContext context) async {
    final app = AppScope.read(context);
    final tone = await showDialog<int>(context: context, builder: (c) => SimpleDialog(
      title: const Text('Hold a team meeting'),
      children: [
        for (final (i, t) in const ['Praise the squad', 'Calm, positive talk', 'Demand more effort', 'Criticise the performances'].indexed)
          SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text(t)),
      ],
    ));
    if (tone == null || !context.mounted) return;
    final days = app.game!.day - (int.tryParse(app.game!.records['meeting'] ?? '') ?? -999);
    if (days < 14) {
      toast(context, 'You held a meeting recently – the players would tune out.');
      return;
    }
    app.game!.records['meeting'] = '${app.game!.day}';
    app.sim!.careers.teamMeeting(tone);
    app.refresh();
    toast(context, 'The squad have heard your message.');
  }

  Future<void> _askBudget(BuildContext context) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final last = int.tryParse(g.records['budgetAsk'] ?? '') ?? -999;
    if (g.day - last < 120) {
      toast(context, 'The board will not consider another request so soon.');
      return;
    }
    g.records['budgetAsk'] = '${g.day}';
    final r = g.rngFor(c.id, 77);
    final willing = c.boardConfidence / 100 * (c.ownerType >= 2 ? 1.4 : 0.8) * (c.balance > 0 ? 1.0 : 0.3);
    if (r.chance(willing.clamp(0.05, 0.85))) {
      final extra = math.max(100000, (c.transferBudget * (0.15 + r.nextDouble() * 0.2)).round());
      c.transferBudget += extra;
      if (c.ownerType >= 2) c.balance += extra;
      g.addMessage(MsgCat.board, 'Board approves extra funds', 'The board has made an additional ${money(extra)} available for transfers.');
      toast(context, 'Approved: +${money(extra)}');
    } else {
      c.boardConfidence = math.max(0, c.boardConfidence - 2);
      toast(context, 'The board turned down your request.');
    }
    app.refresh();
  }
}

class _Squad extends StatelessWidget {
  final Club c;
  const _Squad({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final l = g.squadOf(c.id)..sort((a, b) => a.squad != b.squad ? a.squad.compareTo(b.squad) : a.pos.index.compareTo(b.pos.index));
    return ListView(children: [for (final p in l) PlayerRow(p: p, onTap: () => openPlayer(context, p.id))]);
  }
}

class _Finances extends StatefulWidget {
  final Club c;
  final bool mine;
  const _Finances({required this.c, required this.mine});
  @override
  State<_Finances> createState() => _FinancesState();
}

class _FinancesState extends State<_Finances> {
  bool last = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final app = AppScope.of(context);
    final inc = last ? c.lastSeasonIncome : c.seasonIncome;
    final exp = last ? c.lastSeasonExpense : c.seasonExpense;
    final ti = inc.fold<int>(0, (a, b) => a + b), te = exp.fold<int>(0, (a, b) => a + b);
    if (!widget.mine && c.reputation > 0) {
      // Other clubs: public figures only.
      return ListView(children: [
        SectionCard(title: 'Public accounts', child: Column(children: [
          KV('Estimated balance', money(c.balance)),
          KV('Debt', money(c.debt)),
          KV('Season revenue', money(ti)),
          KV('Season expenditure', money(te)),
          KV('Record fee paid', money(c.recordFeePaid)),
          KV('Record fee received', money(c.recordFeeReceived)),
        ])),
      ]);
    }
    return ListView(children: [
      SectionCard(
        title: 'Overview',
        child: Column(children: [
          KV('Balance', money(c.balance), color: c.balance < 0 ? Colors.red : null),
          KV('Transfer budget', money(c.transferBudget)),
          KV('Weekly wage budget', wageStr(c.wageBudget)),
          KV('Weekly wages (players)', wageStr(app.sim!.ops.currentWageBill(c))),
          KV('Weekly wages (staff)', wageStr(app.sim!.ops.staffWageBill(c))),
          KV('Debt', money(c.debt)),
          if (c.loanWeekly > 0) KV('Loan repayments', wageStr(c.loanWeekly)),
          KV('Main sponsor', '${money(c.sponsorAnnual)}/yr until ${GameDate.year(c.sponsorExpiry)}'),
          if (c.ffpWarnings > 0) KV('Financial fair play warnings', '${c.ffpWarnings}', color: Colors.orange),
          if (c.transferEmbargo) const KV('Transfer embargo', 'ACTIVE', color: Colors.red),
          if (c.inAdministration) const KV('Administration', 'In administration', color: Colors.red),
        ]),
      ),
      SectionCard(
        title: 'Ticketing',
        child: Column(children: [
          Row(children: [
            const Expanded(child: Text('Ticket price')),
            IconButton(onPressed: widget.mine ? () => setState(() => c.ticketPrice = math.max(1, c.ticketPrice - 1)) : null, icon: const Icon(Icons.remove)),
            Text(money(c.ticketPrice)),
            IconButton(onPressed: widget.mine ? () => setState(() => c.ticketPrice = math.min(400, c.ticketPrice + 1)) : null, icon: const Icon(Icons.add)),
          ]),
          KV('Average attendance base', '${c.baseAttendance}'),
          KV('Record attendance', '${c.recordAttendance}'),
          const Text('Higher prices raise matchday income per fan but reduce attendance and supporter mood.', style: TextStyle(fontSize: 12)),
        ]),
      ),
      SectionCard(
        title: 'Season breakdown',
        trailing: TextButton(onPressed: () => setState(() => last = !last), child: Text(last ? 'This season' : 'Last season')),
        child: Column(children: [
          for (var i = 0; i < Fin.income.length; i++) if (inc[i] != 0) KV(Fin.income[i], money(inc[i]), color: Colors.green),
          KV('Total income', money(ti)),
          const Divider(),
          for (var i = 0; i < Fin.expense.length; i++) if (exp[i] != 0) KV(Fin.expense[i], money(exp[i]), color: Colors.red),
          KV('Total expenditure', money(te)),
          const Divider(),
          KV('Profit / loss', money(ti - te), color: ti >= te ? Colors.green : Colors.red),
        ]),
      ),
      if (c.reports.isNotEmpty)
        SectionCard(
          title: 'Monthly reports',
          child: Column(children: [
            for (final r in c.reports.reversed.take(12))
              KV('${GameDate.monthName(GameDate.month(r.day))} ${GameDate.year(r.day)}', '+${money(r.income)} / -${money(r.expense)} → ${money(r.balance)}'),
          ]),
        ),
    ]);
  }
}

class _Facilities extends StatelessWidget {
  final Club c;
  final bool mine;
  const _Facilities({required this.c, required this.mine});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final levels = [c.training, c.youthFac, c.youthRecruit, c.medical, c.scouting];
    Widget row(int type, String value, {double? bar}) {
      final busy = c.projects.any((p) => p.type == type);
      final cost = app.sim!.ops.projectCost(c, type);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Project.names[type], style: const TextStyle(fontWeight: FontWeight.w600)),
            if (bar != null) Padding(padding: const EdgeInsets.only(top: 4, right: 12), child: Bar(bar)),
            Text(value, style: const TextStyle(fontSize: 12)),
          ])),
          if (mine)
            busy
                ? const Chip(label: Text('In progress'))
                : TextButton(
                    onPressed: (type < 5 && levels[type] >= 20) ? null : () => _start(context, type, cost),
                    child: Text('Upgrade\n${money(cost)}', textAlign: TextAlign.center),
                  ),
        ]),
      );
    }

    return ListView(children: [
      SectionCard(
        title: 'Facilities',
        child: Column(children: [
          for (var i = 0; i < 5; i++) row(i, 'Level ${levels[i]}/20', bar: levels[i] / 20),
        ]),
      ),
      SectionCard(
        title: 'Stadium',
        child: Column(children: [
          KV('Name', c.stadiumName),
          KV('Capacity', '${c.capacity}'),
          KV('Owned', c.stadiumOwned ? 'Yes' : 'Rented'),
          row(5, 'Add about ${math.max(1000, (c.capacity * 0.15).round())} seats'),
          row(6, 'Build a new ${(c.capacity * 1.6).round()}-seat ground'),
          row(7, 'Pitch condition ${c.pitch.round()}%', bar: c.pitch / 100),
        ]),
      ),
      if (c.projects.isNotEmpty)
        SectionCard(
          title: 'Projects underway',
          child: Column(children: [
            for (final p in c.projects) KV(Project.names[p.type], 'Due ${GameDate.format(p.completeDay)} · ${money(p.cost)}'),
          ]),
        ),
      if (mine) Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Balance: ${money(c.balance)}. Projects are paid up-front and need board approval: they refuse anything costing more than the available balance.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
      ),
      if (!mine) const SizedBox(),
      Text('', key: ValueKey(g.day)),
    ]);
  }

  Future<void> _start(BuildContext context, int type, int cost) async {
    final app = AppScope.read(context);
    if (cost > c.balance) {
      toast(context, 'The board rejected the request: the club cannot afford it.');
      return;
    }
    if (c.projects.length >= 2) {
      toast(context, 'The board will only fund two projects at a time.');
      return;
    }
    if (!await confirm(context, Project.names[type], 'Start this project for ${money(cost)}?', ok: 'Start')) return;
    app.sim!.ops.startProject(c, type);
    app.refresh();
  }
}

class _Youth extends StatelessWidget {
  final Club c;
  const _Youth({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final youth = g.squadOf(c.id).where((p) => p.squad == 2).toList()..sort((a, b) => b.ca.compareTo(a.ca));
    final grads = g.squadOf(c.id).where((p) => p.squad != 2 && p.age(g.day) <= 21).toList()..sort((a, b) => b.ca.compareTo(a.ca));
    return ListView(children: [
      SectionCard(
        title: 'Academy',
        child: Column(children: [
          KV('Youth facilities', '${c.youthFac}/20'),
          KV('Youth recruitment', '${c.youthRecruit}/20'),
          KV('National youth rating', '${g.nations[c.nationId].youthRating}/20'),
          KV('Intake', 'Once per season, at the end of the domestic season'),
        ]),
      ),
      SectionCard(
        title: 'Youth squad (${youth.length})',
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
        child: youth.isEmpty
            ? const Padding(padding: EdgeInsets.all(16), child: Text('No players in the academy.'))
            : Column(children: [for (final p in youth) PlayerRow(p: p, onTap: () => openPlayer(context, p.id))]),
      ),
      if (grads.isNotEmpty)
        SectionCard(
          title: 'Young players in the senior squads',
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
          child: Column(children: [for (final p in grads) PlayerRow(p: p, onTap: () => openPlayer(context, p.id))]),
        ),
    ]);
  }
}

class _StaffTab extends StatelessWidget {
  final Club c;
  final bool mine;
  const _StaffTab({required this.c, required this.mine});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final list = [for (final id in c.staffIds) if (g.staff[id] != null) g.staff[id]!]..sort((a, b) => a.role.index.compareTo(b.role.index));
    return ListView(children: [
      SectionCard(
        title: 'Backroom staff',
        trailing: mine ? TextButton.icon(onPressed: () => _hire(context), icon: const Icon(Icons.person_add_alt), label: const Text('Hire')) : null,
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
        child: list.isEmpty
            ? const Padding(padding: EdgeInsets.all(16), child: Text('No staff employed.'))
            : Column(children: [
                for (final s in list)
                  ListTile(
                    title: Text(s.name),
                    subtitle: Text('${s.role.label} · ${s.age(g.day)} yrs · ${wageStr(s.wage)}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Stars(s.quality / 4, size: 12),
                      if (mine) IconButton(icon: const Icon(Icons.close), tooltip: 'Dismiss', onPressed: () => _fire(context, s)),
                    ]),
                    onTap: () => _show(context, s),
                  ),
              ]),
      ),
      if (mine)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Coaches raise training quality and player development; doctors and physios reduce injuries; scouts improve scouting reports. Staff wage bill: ${wageStr(app.sim!.ops.staffWageBill(c))}.',
              style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
    ]);
  }

  void _show(BuildContext context, Staff s) {
    showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => DraggableScrollableSheet(
      expand: false,
      builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
        Text(s.name, style: Theme.of(context).textTheme.titleLarge),
        Text(s.role.label),
        const SizedBox(height: 10),
        for (var i = 0; i < SA.count; i++)
          Row(children: [Expanded(child: Text(SA.names[i])), Text('${s.attrs[i]}', style: TextStyle(color: attrColor(context, s.attrs[i]), fontWeight: FontWeight.w700))]),
      ]),
    ));
  }

  Future<void> _fire(BuildContext context, Staff s) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final weeks = math.max(0, (s.expiry - g.day) ~/ 7);
    final comp = s.wage * math.min(weeks, 52).toInt();
    if (!await confirm(context, 'Dismiss ${s.name}?', 'Compensation payable: ${money(comp)}.', ok: 'Dismiss')) return;
    c.staffIds.remove(s.id);
    s.clubId = -1;
    c.addExpense(Fin.staffWages, comp);
    app.refresh();
  }

  Future<void> _hire(BuildContext context) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final role = await showDialog<StaffRole>(context: context, builder: (c) => SimpleDialog(
      title: const Text('Which role?'),
      children: [
        for (final r in StaffRole.values.where((r) => r != StaffRole.manager))
          SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: Text(r.label)),
      ],
    ));
    if (role == null || !context.mounted) return;
    final cands = g.staff.values.where((s) => s.clubId < 0 && s.nationalTeamId < 0 && s.role == role).toList()
      ..sort((a, b) => b.quality.compareTo(a.quality));
    final pick = await showModalBottomSheet<Staff>(context: context, builder: (c2) => cands.isEmpty
        ? const EmptyState(Icons.person_off_outlined, 'No unemployed staff for this role.')
        : ListView(children: [
            for (final s in cands.take(40))
              ListTile(
                title: Text(s.name),
                subtitle: Text('${g.nations[s.nationId].name} · ${s.age(g.day)} yrs · asks ${wageStr(_ask(s))}'),
                trailing: Stars(s.quality / 4, size: 12),
                onTap: () => Navigator.pop(c2, s),
              ),
          ]));
    if (pick == null || !context.mounted) return;
    final ask = _ask(pick);
    final interest = pick.reputation <= c.reputation + 15;
    if (!interest) {
      toast(context, '${pick.name} is not interested in joining a club of your stature.');
      return;
    }
    if (!await confirm(context, 'Hire ${pick.name}?', '${pick.role.label} on ${wageStr(ask)} for 2 years.', ok: 'Hire')) return;
    pick.clubId = c.id;
    pick.wage = ask;
    pick.expiry = g.day + 730;
    c.staffIds.add(pick.id);
    app.refresh();
  }

  int _ask(Staff s) => math.max(300, (s.reputation * s.reputation * 3 + s.quality * 60).round());
}

class _History extends StatelessWidget {
  final Club c;
  const _History({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final trophies = <String, List<int>>{};
    for (final t in c.trophies) {
      trophies.putIfAbsent(t.name, () => []).add(t.season);
    }
    return ListView(children: [
      SectionCard(
        title: 'Honours',
        child: trophies.isEmpty
            ? const Text('No major honours recorded in this save yet.')
            : Column(children: [
                for (final e in trophies.entries) KV('${e.key} ×${e.value.length}', e.value.reversed.take(6).join(', ')),
              ]),
      ),
      SectionCard(
        title: 'Records',
        child: Column(children: [
          if (c.recordWin.isNotEmpty) KV('Record win', c.recordWin),
          KV('Record attendance', '${c.recordAttendance}'),
          KV('Record fee paid', money(c.recordFeePaid)),
          KV('Record fee received', money(c.recordFeeReceived)),
        ]),
      ),
      if (c.legends.isNotEmpty)
        SectionCard(
          title: 'Club legends',
          child: Column(children: [
            for (final id in c.legends)
              for (final r in g.retired.where((r) => r.id == id))
                KV(r.name, '${r.apps} apps · ${r.goals} goals · retired ${r.retiredYear}'),
          ]),
        ),
      SectionCard(
        title: 'Season by season',
        child: c.history.isEmpty
            ? const Text('No completed seasons yet.')
            : Column(children: [
                for (final h in c.history.reversed)
                  KV('${h.season}', '${h.compName}: ${ordinal(h.position)} (${h.points} pts)${h.cupResult.isEmpty ? '' : ' · Cup: ${h.cupResult}'}'),
              ]),
      ),
    ]);
  }
}
