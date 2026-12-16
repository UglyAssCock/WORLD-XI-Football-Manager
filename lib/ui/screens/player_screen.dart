import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../engine/systems/economy.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../app.dart';
import 'editor_screen.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'squad_screen.dart';
import 'transfers_screen.dart';

class PlayerScreen extends StatelessWidget {
  final int playerId;
  const PlayerScreen({super.key, required this.playerId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final p = g.players[playerId];
    if (p == null) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(Icons.person_off, 'This player has retired or is no longer in the database.'));
    }
    final own = p.clubId == g.manager.clubId && p.clubId >= 0;
    final known = own || g.knowledge.containsKey(p.id) || g.scoutReports.any((r) => r.playerId == p.id) ||
        g.manager.nationalTeamId == p.nationId;
    final club = g.clubs[p.clubId];
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(p.name),
          actions: [
            if (g.settings.sandboxEdit)
              IconButton(
                tooltip: 'Edit (sandbox)',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerEditorScreen(p: p))),
              ),
            if (!own && g.userClub != null)
              IconButton(
                tooltip: 'Shortlist',
                icon: Icon(g.shortlist.contains(p.id) ? Icons.bookmark : Icons.bookmark_border),
                onPressed: () {
                  g.shortlist.contains(p.id) ? g.shortlist.remove(p.id) : g.shortlist.add(p.id);
                  app.refresh();
                },
              ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Profile'), Tab(text: 'Attributes'), Tab(text: 'History')]),
        ),
        body: TabBarView(children: [
          ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                PlayerAvatar(name: p.name, color: kitColor(g, p), size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.positionsLabel(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text('${p.age(g.day)} years · ${g.nations[p.nationId].name}${p.nation2 >= 0 ? ' / ${g.nations[p.nation2].name}' : ''}'),
                    InkWell(
                      onTap: club == null ? null : () => openClub(context, club.id),
                      child: Text(club?.name ?? (p.status == 5 ? 'Home-based amateur' : 'Free agent'),
                          style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                    ),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Text('Ability '), Stars(starsFor(p.ca)),
                    ]),
                    if (known)
                      Row(children: [
                        const Text('Potential '), Stars(starsFor(p.pa)),
                      ]),
                  ]),
                ),
              ]),
            ),
            SectionCard(
              title: 'Overview',
              child: Column(children: [
                KV('Value', money(p.value)),
                KV('Height / weight', '${p.height} cm / ${p.weight} kg'),
                KV('Preferred foot', p.footName),
                KV('Personality', known ? personality(p) : 'Unknown'),
                KV('Reputation', p.reputation.toStringAsFixed(0)),
                KV('Caps / goals', '${p.caps} / ${p.intGoals}'),
                if (own) KV('Morale', moraleLabel(p.morale)),
                if (own) KV('Condition', '${p.condition.round()}%'),
                if (own) KV('Match sharpness', '${p.sharpness.round()}%'),
                if (p.injury != null) KV('Injury', '${p.injury!.name} (${p.injury!.daysLeft} days)', color: Colors.red),
                if (p.suspended > 0) KV('Suspended', '${p.suspended} match(es)', color: Colors.red),
              ]),
            ),
            if (p.contract != null)
              SectionCard(
                title: 'Contract',
                child: Column(children: [
                  KV('Wage', wageStr(p.contract!.wage)),
                  KV('Expires', GameDate.formatLong(p.contract!.expiry)),
                  KV('Type', Contract.typeNames[p.contract!.type]),
                  KV('Squad status', Contract.roleNames[p.contract!.squadRole]),
                  if (p.contract!.releaseClause > 0) KV('Release clause', money(p.contract!.releaseClause)),
                  if (p.loan != null) KV('On loan from', g.clubs[p.loan!.parentClubId]?.name ?? '-'),
                  if (p.loan != null) KV('Loan ends', GameDate.formatLong(p.loan!.endDay)),
                ]),
              ),
            SectionCard(
              title: 'This season',
              child: Column(children: [
                KV('Appearances (starts)', '${p.stats.apps} (${p.stats.starts})'),
                KV('Goals / assists', '${p.stats.goals} / ${p.stats.assists}'),
                KV('Average rating', p.stats.ratingCount == 0 ? '-' : p.stats.avgRating.toStringAsFixed(2)),
                KV('Minutes', '${p.stats.mins}'),
                KV('xG / xA', '${p.stats.xg.toStringAsFixed(1)} / ${p.stats.xa.toStringAsFixed(1)}'),
                if (p.isGk) KV('Clean sheets / saves', '${p.stats.cleanSheets} / ${p.stats.saves}'),
                KV('Yellow / red cards', '${p.stats.yellows} / ${p.stats.reds}'),
              ]),
            ),
            if (own) _ownActions(context, p),
            if (!own && g.userClub != null && p.status != 5) _buyActions(context, p),
          ]),
          _attributes(context, p, known),
          ListView(children: [
            SectionCard(
              title: 'Career',
              child: p.career.isEmpty
                  ? const Text('No senior career history yet.')
                  : Column(children: [
                      for (final e in p.career.reversed)
                        KV('${GameDate.seasonLabel(e.season, false)} ${e.clubName}${e.loan ? ' (loan)' : ''}',
                            '${e.apps} apps · ${e.goals} gls · ${e.rating.toStringAsFixed(2)}'),
                    ]),
            ),
            SectionCard(
              title: 'Transfers',
              child: p.transfers.isEmpty
                  ? const Text('No transfers recorded.')
                  : Column(children: [
                      for (final t in p.transfers.reversed)
                        KV('${GameDate.short(t.day)} ${TransferRecord.typeNames[t.type]}',
                            '${g.clubs[t.fromClub]?.name ?? '-'} → ${g.clubs[t.toClub]?.name ?? '-'}${t.fee > 0 ? ' · ${money(t.fee)}' : ''}'),
                    ]),
            ),
            if (p.awards.isNotEmpty)
              SectionCard(title: 'Awards', child: Column(children: [for (final a in p.awards.reversed) KV(a, '')])),
          ]),
        ]),
      ),
    );
  }

  Widget _attributes(BuildContext context, Player p, bool known) {
    Widget group(String title, List<int> idx) => SectionCard(
          title: title,
          child: Column(children: [
            for (final i in idx)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(child: Text(A.names[i])),
                  if (known)
                    Container(
                      width: 34, alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(color: attrColor(context, p.attrs[i]).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
                      child: Text('${p.attrs[i]}', style: TextStyle(fontWeight: FontWeight.w800, color: attrColor(context, p.attrs[i]))),
                    )
                  else
                    Text('${math.max(1, p.attrs[i] - 2 - (p.id + i) % 2)}-${math.min(20, p.attrs[i] + 2 + (p.id * 3 + i) % 2)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              ),
          ]),
        );
    return ListView(children: [
      if (!known)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Attributes are estimates. Scout the player for exact values.', style: TextStyle(fontStyle: FontStyle.italic)),
        ),
      SectionCard(
        title: 'Positions',
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final pos in Pos.values)
            if (p.posRatings[pos.index] >= 8)
              Chip(
                label: Text('${pos.code} ${p.posRatings[pos.index] >= 18 ? 'Natural' : p.posRatings[pos.index] >= 14 ? 'Accomplished' : 'Competent'}'),
                visualDensity: VisualDensity.compact,
              ),
        ]),
      ),
      if (p.isGk) group('Goalkeeping', A.goalkeeping) else group('Technical', A.technical),
      group('Mental', A.mental),
      group('Physical', A.physical),
    ]);
  }

  Widget _ownActions(BuildContext context, Player p) {
    final app = AppScope.of(context);
    final g = app.game!;
    final s = app.sim!;
    return SectionCard(
      title: 'Manage',
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        if (p.loan == null)
          ActionChip(avatar: const Icon(Icons.edit_document, size: 16), label: const Text('Offer new contract'), onPressed: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => ContractScreen(playerId: p.id, renewal: true)));
          }),
        ActionChip(
          avatar: const Icon(Icons.sell_outlined, size: 16),
          label: Text(p.status == 1 ? 'Remove from transfer list' : 'Transfer list'),
          onPressed: () {
            p.status = p.status == 1 ? 0 : 1;
            app.refresh();
          }),
        ActionChip(
          avatar: const Icon(Icons.swap_vert, size: 16),
          label: Text(p.squad == 0 ? 'Move to reserves' : 'Move to first team'),
          onPressed: () {
            p.squad = p.squad == 0 ? 1 : 0;
            app.refresh();
          }),
        if (p.squad != 2 && p.age(g.day) <= 19)
          ActionChip(label: const Text('Move to youth team'), onPressed: () {
            p.squad = 2;
            app.refresh();
          }),
        ActionChip(avatar: const Icon(Icons.fitness_center, size: 16), label: Text(p.trainingFocus < 0 ? 'Individual focus' : 'Focus: ${A.names[p.trainingFocus]}'), onPressed: () async {
          final v = await showDialog<int>(context: context, builder: (c) => SimpleDialog(
            title: const Text('Individual training focus'),
            children: [
              SimpleDialogOption(onPressed: () => Navigator.pop(c, -1), child: const Text('None')),
              for (final i in [...(p.isGk ? A.goalkeeping : A.technical), ...A.mental, ...A.physical])
                SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text(A.names[i])),
            ],
          ));
          if (v != null) {
            p.trainingFocus = v;
            app.refresh();
          }
        }),
        ActionChip(label: Text(p.retrainPos < 0 ? 'Learn new position' : 'Learning ${Pos.values[p.retrainPos].code}'), onPressed: () async {
          final v = await showDialog<int>(context: context, builder: (c) => SimpleDialog(
            title: const Text('Position training'),
            children: [
              SimpleDialogOption(onPressed: () => Navigator.pop(c, -1), child: const Text('None')),
              for (final pos in Pos.values)
                if (p.posRatings[pos.index] < 18) SimpleDialogOption(onPressed: () => Navigator.pop(c, pos.index), child: Text(pos.code)),
            ],
          ));
          if (v != null) {
            p.retrainPos = v;
            app.refresh();
          }
        }),
        ActionChip(avatar: const Icon(Icons.handshake_outlined, size: 16), label: const Text('Promise playing time'), onPressed: () {
          p.promises.add(Promise(0, g.day + 120));
          p.morale = math.min(100, p.morale + 10);
          if (p.status == 3) p.status = 0;
          app.refresh();
          toast(context, '${p.name} appreciates the promise. Keep it within four months.');
        }),
        ActionChip(avatar: const Icon(Icons.flag_outlined, size: 16), label: const Text('Make captain'), onPressed: () {
          g.userClub!.tactic.captain = p.id;
          app.refresh();
          toast(context, '${p.name} is the new club captain.');
        }),
        if (p.loan == null)
          ActionChip(avatar: const Icon(Icons.logout, size: 16), label: const Text('Release'), onPressed: () async {
            final cost = s.market.releaseCost(p);
            if (await confirm(context, 'Release ${p.name}?', 'The club will pay ${money(cost)} in compensation.', ok: 'Release')) {
              s.market.releasePlayer(p);
              app.refresh();
              if (context.mounted) Navigator.pop(context);
            }
          }),
      ]),
    );
  }

  Widget _buyActions(BuildContext context, Player p) {
    final g = gameOf(context);
    final s = AppScope.of(context).sim!;
    final open = s.market.windowOpen(g.userClub!.nationId);
    return SectionCard(
      title: 'Transfer',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(open ? 'Transfer window is open.' : s.market.windowLabel(g.userClub!.nationId)),
        KV('Asking price (estimate)', p.clubId < 0 ? 'Free' : money(s.market.askingPrice(p))),
        KV('Expected wage', wageStr(Economy.expectedWage(p, g.userClub!.reputation, g.day))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          FilledButton(
            onPressed: open || p.clubId < 0
                ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => MakeOfferScreen(playerId: p.id)))
                : null,
            child: Text(p.clubId < 0 ? 'Offer contract' : 'Make offer'),
          ),
          OutlinedButton(
            onPressed: () {
              s.g.knowledge[p.id] = s.g.day;
              AppScope.read(context).refresh();
              toast(context, 'Your scouts have filed a report on ${p.name}.');
            },
            child: const Text('Scout player'),
          ),
        ]),
      ]),
    );
  }
}
