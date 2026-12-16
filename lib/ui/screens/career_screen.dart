import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/people.dart';
import '../../models/world.dart';
import '../app.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'squad_screen.dart';
import 'tactics_screen.dart';

/// The user's manager profile and career record.
class CareerScreen extends StatelessWidget {
  const CareerScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final m = g.manager;
    final s = app.sim!;
    return Scaffold(
      appBar: AppBar(title: const Text('My career')),
      body: ListView(children: [
        SectionCard(
          child: Row(children: [
            PlayerAvatar(name: m.name, color: Color(m.avatarColor), size: 64),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.name, style: Theme.of(context).textTheme.titleLarge),
              Text('${g.nations[m.nationId].name} · ${GameDate.ageOn(m.birthDay, g.day)} yrs'),
              Text(UserManager.qualNames[m.qualification]),
              const SizedBox(height: 4),
              Stars(m.reputation / 20, size: 16),
            ])),
          ]),
        ),
        SectionCard(
          title: 'Current position',
          child: Column(children: [
            KV('Club', m.clubId >= 0 ? g.clubs[m.clubId]!.name : 'Unemployed'),
            if (m.clubId >= 0) KV('Contract', '${wageStr(m.wage)} until ${GameDate.format(m.expiry)}'),
            if (m.nationalTeamId >= 0) KV('National team', '${g.nations[m.nationalTeamId].name} (until ${GameDate.year(m.ntExpiry)})'),
            if (m.clubId >= 0) KV('Job security', '${m.jobSecurity.round()}%', color: m.jobSecurity < 30 ? Colors.red : null),
            KV('Supporter backing', '${m.fanSupport.round()}%'),
            KV('Media standing', '${m.mediaRep.round()}%'),
            KV('Career earnings', money(m.earnings)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              if (m.clubId >= 0)
                OutlinedButton(
                  onPressed: () async {
                    if (await confirm(context, 'Resign?', 'You will leave ${g.clubs[m.clubId]!.name} immediately and become unemployed.', ok: 'Resign')) {
                      s.careers.resign();
                      app.refresh();
                    }
                  },
                  child: const Text('Resign from club')),
              if (m.nationalTeamId >= 0)
                OutlinedButton(
                  onPressed: () async {
                    if (await confirm(context, 'Resign?', 'You will step down as ${g.nations[m.nationalTeamId].name} manager.', ok: 'Resign')) {
                      s.careers.resign(national: true);
                      app.refresh();
                    }
                  },
                  child: const Text('Resign national job')),
            ]),
          ]),
        ),
        SectionCard(
          title: 'Record',
          child: Column(children: [
            KV('Matches', '${m.totalMatches}'),
            KV('Won / drawn / lost', '${m.totalWins} / ${m.totalDraws} / ${m.totalLosses}'),
            KV('Win rate', m.totalMatches == 0 ? '—' : pct(m.totalWins / m.totalMatches)),
            KV('Trophies', '${m.trophies.length}'),
          ]),
        ),
        if (m.trophies.isNotEmpty)
          SectionCard(title: 'Honours', child: Column(children: [for (final t in m.trophies.reversed) Align(alignment: Alignment.centerLeft, child: Text('🏆 $t'))])),
        SectionCard(
          title: 'Career history',
          child: m.stints.isEmpty
              ? const Text('Your managerial story starts here.')
              : Column(children: [
                  for (final st in m.stints.reversed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: teamCrest(g, st.teamId, st.national, size: 30),
                      title: Text(st.teamName),
                      subtitle: Text('${GameDate.format(st.startDay)} – ${st.endDay < 0 ? 'present' : GameDate.format(st.endDay)}\n'
                          'P${st.matches} W${st.wins} D${st.draws} L${st.losses}${st.trophies.isEmpty ? '' : ' · ${st.trophies.length} trophies'}'
                          '${st.leftReason.isEmpty ? '' : '\n${st.leftReason}'}'),
                      isThreeLine: true,
                    ),
                ]),
        ),
        SectionCard(
          title: 'Attributes',
          child: Column(children: [
            for (var i = 0; i < MA.count; i++)
              Row(children: [Expanded(child: Text(MA.names[i])), Text('${m.attrs[i]}', style: TextStyle(fontWeight: FontWeight.w700, color: attrColor(context, m.attrs[i])))]),
          ]),
        ),
      ]),
    );
  }
}

/// Browse vacancies and apply for jobs.
class JobCentreScreen extends StatefulWidget {
  const JobCentreScreen({super.key});
  @override
  State<JobCentreScreen> createState() => _JobCentreScreenState();
}

class _JobCentreScreenState extends State<JobCentreScreen> {
  bool national = false;
  String filter = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final cs = app.sim!.careers;
    final clubs = cs.vacancies().where((c) => c.id != g.manager.clubId && g.clubs[c.id]!.name.toLowerCase().contains(filter.toLowerCase())).take(150).toList();
    final nats = cs.ntVacancies().where((n) => n.id != g.manager.nationalTeamId && n.name.toLowerCase().contains(filter.toLowerCase())).toList()
      ..sort((a, b) => b.elo.compareTo(a.elo));
    Widget status(int key, double chance) {
      if (g.appliedJobs.contains(key)) return const Chip(label: Text('Applied'));
      return Text('${(chance * 100).round()}%', style: TextStyle(color: chance > 0.5 ? Colors.green : (chance > 0.2 ? Colors.orange : Colors.red), fontWeight: FontWeight.w700));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Job centre')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: false, label: Text('Clubs')), ButtonSegment(value: true, label: Text('National teams'))],
              selected: {national},
              onSelectionChanged: (s) => setState(() => national = s.first),
            ),
            const SizedBox(height: 8),
            TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Filter', isDense: true), onChanged: (v) => setState(() => filter = v)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Your reputation: ${g.manager.reputation.round()}/100. Applications are answered within about a week; offers arrive in your inbox.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
        ),
        Expanded(
          child: national
              ? (nats.isEmpty
                  ? const EmptyState(Icons.flag_outlined, 'No national team vacancies at the moment.')
                  : ListView(children: [
                      for (final n in nats)
                        ListTile(
                          leading: Crest.nation(n, size: 30),
                          title: Text(n.name),
                          subtitle: Text('${n.confed} · rating ${n.elo.round()}'),
                          trailing: status(-n.id - 1, cs.hireChance(n.ntBase, national: true)),
                          onTap: () => _apply(n.id, true, n.name),
                        ),
                    ]))
              : (clubs.isEmpty
                  ? const EmptyState(Icons.work_off_outlined, 'No club vacancies at the moment. Check back soon – managers are sacked all the time.')
                  : ListView(children: [
                      for (final c in clubs)
                        ListTile(
                          leading: Crest.club(c, size: 30),
                          title: Text(c.name),
                          subtitle: Text('${g.nations[c.nationId].name} · ${g.comps[c.leagueId]?.name ?? ''}'),
                          trailing: status(c.id, cs.hireChance(c.reputation)),
                          onTap: () => _apply(c.id, false, c.name),
                        ),
                    ])),
        ),
      ]),
    );
  }

  Future<void> _apply(int id, bool nat, String name) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final key = nat ? -id - 1 : id;
    if (g.appliedJobs.contains(key)) return;
    if (!nat) {
      final open = await showModalBottomSheet<bool>(context: context, builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(name), subtitle: const Text('Vacancy')),
          ListTile(leading: const Icon(Icons.info_outline), title: const Text('View club'), onTap: () => Navigator.pop(c, false)),
          ListTile(leading: const Icon(Icons.send), title: const Text('Apply for the job'), onTap: () => Navigator.pop(c, true)),
        ]),
      ));
      if (open == null || !mounted) return;
      if (!open) {
        openClub(context, id);
        return;
      }
    } else if (!await confirm(context, 'Apply?', 'Apply to become manager of $name?', ok: 'Apply')) {
      return;
    }
    app.sim!.careers.applyForJob(id, national: nat);
    app.refresh();
    if (mounted) toast(context, 'Application sent to $name.');
  }
}

/// National team management for the user's nation.
class NationalTeamScreen extends StatefulWidget {
  const NationalTeamScreen({super.key});
  @override
  State<NationalTeamScreen> createState() => _NationalTeamScreenState();
}

class _NationalTeamScreenState extends State<NationalTeamScreen> {
  bool pickMode = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    if (g.manager.nationalTeamId < 0) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(Icons.flag_outlined, 'You are not managing a national team.'));
    }
    final n = g.nations[g.manager.nationalTeamId];
    final squad = [for (final id in n.ntSquad) if (g.players[id] != null) g.players[id]!]..sort((a, b) => a.pos.index.compareTo(b.pos.index));
    final fx = g.teamFixtures(n.id, true);
    final next = fx.where((f) => !f.played).take(4);
    final recent = fx.where((f) => f.played).toList().reversed.take(5);
    return Scaffold(
      appBar: AppBar(title: Text(n.name), actions: [
        IconButton(icon: const Icon(Icons.tune), tooltip: 'Tactics',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TacticsScreen(national: true)))),
      ]),
      body: ListView(children: [
        SectionCard(
          child: Column(children: [
            Crest.nation(n, size: 64),
            const SizedBox(height: 8),
            Text(n.name, style: Theme.of(context).textTheme.titleLarge),
            Text('${n.confed} · rating ${n.elo.round()}'),
            Text('P${n.ntPlayed} W${n.ntWon} D${n.ntDrawn} L${n.ntLost}'),
            if (n.ntTrophies.isNotEmpty) Text('Honours: ${n.ntTrophies.join(', ')}', textAlign: TextAlign.center),
          ]),
        ),
        if (next.isNotEmpty || recent.isNotEmpty)
          SectionCard(title: 'Fixtures', child: Column(children: [
            for (final f in recent) KV(GameDate.short(f.day), g.fixtureLine(f)),
            for (final f in next) KV(GameDate.short(f.day), g.fixtureLine(f)),
          ])),
        SectionCard(
          title: 'Squad (${squad.length})',
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            TextButton(onPressed: () {
              app.sim!.nts.select(n, size: 26);
              app.refresh();
            }, child: const Text('Auto-pick')),
            TextButton(onPressed: () => _addPlayer(context), child: const Text('Call up')),
          ]),
          child: Column(children: [
            for (final p in squad)
              PlayerRow(
                p: p,
                showClub: true,
                onTap: () => openPlayer(context, p.id),
                trailing: IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () {
                  n.ntSquad.remove(p.id);
                  app.refresh();
                }),
              ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _addPlayer(BuildContext context) async {
    final app = AppScope.read(context);
    final g = app.game!;
    final n = g.nations[g.manager.nationalTeamId];
    if (n.ntSquad.length >= 26) {
      toast(context, 'Squads are limited to 26 players.');
      return;
    }
    final pool = app.sim!.nts.eligiblePlayers(n).where((p) => !n.ntSquad.contains(p.id)).toList()..sort((a, b) => b.ca.compareTo(a.ca));
    final pick = await showModalBottomSheet<Player>(context: context, isScrollControlled: true, builder: (c) => DraggableScrollableSheet(
      expand: false,
      builder: (_, sc) => ListView(controller: sc, children: [
        const ListTile(title: Text('Eligible players')),
        for (final p in pool.take(120))
          ListTile(
            title: Text(p.name),
            subtitle: Text('${playerAgePos(g, p)} · ${g.teamName(p.clubId, false)}${p.nation2 == n.id ? ' · dual national' : ''}'),
            trailing: Stars(starsFor(p.ca), size: 12),
            onTap: () => Navigator.pop(c, p),
          ),
      ]),
    ));
    if (pick == null) return;
    n.ntSquad.add(pick.id);
    app.refresh();
  }
}

String clubLabel(Club c) => c.name;
