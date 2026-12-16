import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../engine/world/game_state.dart';
import '../../models/competition.dart';
import '../app.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'match_screen.dart';

/// Competitions browser: your competitions, domestic leagues by nation,
/// continental and international tournaments.
class CompetitionsHub extends StatefulWidget {
  const CompetitionsHub({super.key});
  @override
  State<CompetitionsHub> createState() => _CompetitionsHubState();
}

class _CompetitionsHubState extends State<CompetitionsHub> {
  int tab = 0;
  String query = '';

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final mine = g.comps.values.where((c) => c.active || c.finished)
        .where((c) => c.participants.contains(g.userTeamId) && c.national == g.userIsNational)
        .toList()
      ..sort((a, b) => b.reputation.compareTo(a.reputation));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, l) in const ['Mine', 'Nations', 'Continental', 'International'].indexed)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(l), selected: tab == i, onSelected: (_) => setState(() => tab = i)),
              ),
          ]),
        ),
      ),
      Expanded(child: switch (tab) {
        0 => mine.isEmpty
            ? const EmptyState(Icons.emoji_events_outlined, 'You are not taking part in any competition right now.')
            : ListView(children: [for (final c in mine) _compTile(context, g, c)]),
        1 => _nations(g),
        2 => _list(g, g.comps.values.where((c) => !c.national && c.nationId < 0 && c.kind != CompKind.friendly)),
        _ => _list(g, g.comps.values.where((c) => c.national && c.kind != CompKind.friendly)),
      }),
    ]);
  }

  Widget _list(GameState g, Iterable<Competition> it) {
    final l = it.toList()
      ..sort((a, b) {
        final k = a.confed.compareTo(b.confed);
        return k != 0 ? k : b.reputation.compareTo(a.reputation);
      });
    if (l.isEmpty) return const EmptyState(Icons.emoji_events_outlined, 'No competitions.');
    final out = <Widget>[];
    String? last;
    for (final c in l) {
      if (c.confed != last) {
        last = c.confed;
        out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(c.confed.isEmpty ? 'Other' : c.confed, style: Theme.of(context).textTheme.titleSmall)));
      }
      out.add(_compTile(context, g, c));
    }
    return ListView(children: out);
  }

  Widget _nations(GameState g) {
    final ns = g.nations.where((n) => n.leagueIds.isNotEmpty && n.name.toLowerCase().contains(query.toLowerCase())).toList()
      ..sort((a, b) => b.clubStrength.compareTo(a.clubStrength));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search nation', isDense: true),
          onChanged: (v) => setState(() => query = v),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: ns.length,
          itemBuilder: (c, i) {
            final n = ns[i];
            return ExpansionTile(
              leading: Crest.nation(n, size: 30),
              title: Text(n.name),
              subtitle: Text('${n.confed} · ${n.leagueIds.length} division${n.leagueIds.length == 1 ? '' : 's'}'),
              children: [
                for (final id in [...n.leagueIds, n.cupId, n.superCupId])
                  if (g.comps[id] != null) _compTile(context, g, g.comps[id]!),
              ],
            );
          },
        ),
      ),
    ]);
  }
}

Widget _compTile(BuildContext context, GameState g, Competition c) {
  final w = c.history.isNotEmpty ? c.history.last : null;
  return ListTile(
    leading: Icon(c.isLeague ? Icons.table_rows_outlined : Icons.emoji_events_outlined),
    title: Text(c.name),
    subtitle: Text([
      c.seasonLabel,
      if (c.active) c.currentStage?.name ?? '',
      if (!c.active && w != null) 'Holder: ${w.winnerName}',
    ].where((s) => s.isNotEmpty).join(' · ')),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => openCompetition(context, c.id),
  );
}

class CompetitionScreen extends StatelessWidget {
  final int compId;
  const CompetitionScreen({super.key, required this.compId});

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final c = g.comps[compId]!;
    final hasTables = c.stages.any((s) => s.groups.isNotEmpty);
    final hasTies = c.stages.any((s) => s.ties.isNotEmpty);
    final tabs = <(String, Widget)>[
      if (hasTables) ('Tables', _Tables(c: c)),
      if (hasTies) ('Knockout', _Bracket(c: c)),
      ('Fixtures', _Fixtures(c: c)),
      ('Stats', _Stats(c: c)),
      ('History', _History(c: c)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${c.name} ${c.seasonLabel}'),
          bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: t.$1)]),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
    );
  }
}

class _Tables extends StatelessWidget {
  final Competition c;
  const _Tables({required this.c});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final out = <Widget>[];
    for (final s in c.stages.reversed) {
      for (final grp in s.groups) {
        final rows = app.sim!.ce.sorted(c, grp);
        out.add(SectionCard(
          title: s.groups.length > 1 ? '${s.name} – ${grp.name}' : s.name,
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: LeagueTable(g: g, c: c, rows: rows, stage: s),
        ));
      }
    }
    if (c.isLeague && c.rules != null) {
      final r = c.rules!;
      out.add(SectionCard(
        title: 'Rules',
        child: Column(children: [
          KV('Clubs', '${r.clubs}'),
          KV('Rounds', '${r.legs == 2 ? 'Home & away' : 'Single'}${r.legs > 2 ? ' ×${r.legs}' : ''}'),
          if (r.autoPromo > 0) KV('Automatic promotion', '${r.autoPromo}'),
          if (r.playoffTeams > 0) KV('Promotion play-offs', '${r.playoffTeams} teams'),
          if (r.releg > 0) KV('Relegation', '${r.releg}${r.relPlayoff ? ' + play-off' : ''}'),
          if (r.foreignLimit > 0) KV('Foreign players per match', '${r.foreignLimit}'),
          KV('Prize pool', money(c.prizePool)),
        ]),
      ));
    }
    if (out.isEmpty) return const EmptyState(Icons.table_rows_outlined, 'No table yet.');
    return ListView(children: out);
  }
}

class LeagueTable extends StatelessWidget {
  final GameState g;
  final Competition c;
  final List<TableRow> rows;
  final Stage? stage;
  final int? highlightLimit;
  const LeagueTable({super.key, required this.g, required this.c, required this.rows, this.stage, this.highlightLimit});

  Color? _zone(BuildContext context, int i) {
    final r = c.rules;
    final n = rows.length;
    if (c.isLeague && r != null && stage != null && c.stages.length == 1) {
      if (i < r.autoPromo) return Colors.green;
      if (i < r.autoPromo + r.playoffTeams) return Colors.lightGreen;
      if (i >= n - r.releg) return Colors.red;
      if (r.relPlayoff && i == n - r.releg - 1) return Colors.orange;
      final tier = c.tier;
      if (tier == 1 && i < 4) return Colors.blue;
      return null;
    }
    if (stage != null && stage!.advancePerGroup > 0 && i < stage!.advancePerGroup) return Colors.green;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const st = TextStyle(fontSize: 12);
    const hd = TextStyle(fontSize: 11, fontWeight: FontWeight.w700);
    Widget cell(String s, {double w = 26, TextStyle style = st}) => SizedBox(width: w, child: Text(s, textAlign: TextAlign.center, style: style));
    return Column(children: [
      Row(children: [
        cell('#', w: 26, style: hd),
        const Expanded(child: Text('Team', style: hd)),
        cell('P', style: hd), cell('W', style: hd), cell('D', style: hd), cell('L', style: hd),
        cell('GD', w: 32, style: hd), cell('Pts', w: 32, style: hd),
      ]),
      const Divider(height: 8),
      for (var i = 0; i < rows.length; i++)
        InkWell(
          onTap: () => c.national ? null : openClub(context, rows[i].team),
          child: Container(
            color: g.isUserTeam(rows[i].team, c.national) ? cs.primaryContainer.withValues(alpha: 0.6) : null,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(width: 3, height: 18, color: _zone(context, i) ?? Colors.transparent),
              cell('${i + 1}', w: 23),
              teamCrest(g, rows[i].team, c.national, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(g.teamName(rows[i].team, c.national), overflow: TextOverflow.ellipsis, style: st)),
              cell('${rows[i].p}'), cell('${rows[i].w}'), cell('${rows[i].d}'), cell('${rows[i].l}'),
              cell('${rows[i].gd > 0 ? '+' : ''}${rows[i].gd}', w: 32),
              cell('${rows[i].pts}', w: 32, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
    ]);
  }
}

class _Bracket extends StatelessWidget {
  final Competition c;
  const _Bracket({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final out = <Widget>[];
    for (final s in c.stages) {
      if (s.ties.isEmpty) continue;
      out.add(SectionCard(
        title: s.name,
        child: Column(children: [
          for (final t in s.ties) _tie(context, g, t),
        ]),
      ));
    }
    return ListView(children: out);
  }

  Widget _tie(BuildContext context, GameState g, Tie t) {
    final fx = [for (final id in t.fixtures) if (g.fixtures[id] != null) g.fixtures[id]!];
    var a = 0, b = 0;
    for (final f in fx.where((f) => f.played)) {
      if (f.home == t.a) {
        a += f.hg;
        b += f.ag;
      } else {
        a += f.ag;
        b += f.hg;
      }
    }
    final played = fx.any((f) => f.played);
    TextStyle sty(int team) => TextStyle(fontWeight: t.winner == team ? FontWeight.w800 : FontWeight.normal,
        color: t.winner >= 0 && t.winner != team ? Theme.of(context).colorScheme.outline : null);
    return InkWell(
      onTap: fx.isEmpty ? null : () => _showTie(context, g, fx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          teamCrest(g, t.a, c.national, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(g.teamName(t.a, c.national), style: sty(t.a), overflow: TextOverflow.ellipsis)),
          Text(played ? '$a – $b' : (fx.isEmpty ? '' : GameDate.short(fx.first.day)), style: const TextStyle(fontWeight: FontWeight.w700)),
          Expanded(child: Text(g.teamName(t.b, c.national), textAlign: TextAlign.end, style: sty(t.b), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          teamCrest(g, t.b, c.national, size: 18),
        ]),
      ),
    );
  }

  void _showTie(BuildContext context, GameState g, List<Fixture> fx) {
    showModalBottomSheet(context: context, builder: (c) => ListView(shrinkWrap: true, children: [
      for (final f in fx)
        ListTile(
          title: Text(g.fixtureLine(f)),
          subtitle: Text(GameDate.formatLong(f.day)),
          onTap: f.played ? () {
            Navigator.pop(c);
            Navigator.push(context, MaterialPageRoute(builder: (_) => MatchReportScreen(fixtureId: f.id)));
          } : null,
        ),
    ]));
  }
}

class _Fixtures extends StatelessWidget {
  final Competition c;
  const _Fixtures({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final fx = g.fixtures.values.where((f) => f.compId == c.id).toList()..sort((a, b) => a.day.compareTo(b.day));
    if (fx.isEmpty) return const EmptyState(Icons.event_busy, 'No fixtures scheduled.');
    var start = fx.indexWhere((f) => !f.played);
    if (start < 0) start = fx.length - 1;
    final out = <Widget>[];
    int? lastDay;
    for (final f in fx) {
      if (f.day != lastDay) {
        lastDay = f.day;
        out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Text(GameDate.formatLong(f.day), style: Theme.of(context).textTheme.labelLarge)));
      }
      final mine = g.isUserTeam(f.home, c.national) || g.isUserTeam(f.away, c.national);
      out.add(ListTile(
        dense: true,
        tileColor: mine ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4) : null,
        title: Text(g.fixtureLine(f), style: TextStyle(fontWeight: mine ? FontWeight.w700 : FontWeight.normal)),
        onTap: f.played ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => MatchReportScreen(fixtureId: f.id))) : null,
      ));
    }
    return ListView(children: out);
  }
}

class _Stats extends StatelessWidget {
  final Competition c;
  const _Stats({required this.c});
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    List<MapEntry<int, int>> top(Map<int, int> m) =>
        (m.entries.where((e) => g.players[e.key] != null).toList()..sort((a, b) => b.value.compareTo(a.value))).take(20).toList();
    Widget list(String title, Map<int, int> m) => SectionCard(
          title: title,
          child: m.isEmpty
              ? const Text('No data yet.')
              : Column(children: [
                  for (final e in top(m))
                    InkWell(
                      onTap: () => openPlayer(context, e.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text(g.players[e.key]!.name)),
                          Text(g.teamName(g.players[e.key]!.clubId, false), style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12)),
                          const SizedBox(width: 12),
                          SizedBox(width: 28, child: Text('${e.value}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800))),
                        ]),
                      ),
                    ),
                ]),
        );
    return ListView(children: [list('Top scorers', c.scorers), list('Top assists', c.assists)]);
  }
}

class _History extends StatelessWidget {
  final Competition c;
  const _History({required this.c});
  @override
  Widget build(BuildContext context) {
    if (c.history.isEmpty) return const EmptyState(Icons.history, 'No completed editions yet in this save.');
    final counts = <String, int>{};
    for (final h in c.history) {
      counts[h.winnerName] = (counts[h.winnerName] ?? 0) + 1;
    }
    final most = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(children: [
      SectionCard(
        title: 'Most titles',
        child: Column(children: [for (final e in most.take(8)) KV(e.key, '${e.value}')]),
      ),
      SectionCard(
        title: 'Roll of honour',
        child: Column(children: [
          for (final h in c.history.reversed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text(GameDate.seasonLabel(h.season, c.calendarYear || c.national)),
              title: Text(h.winnerName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([if (h.runnerUpName.isNotEmpty) 'Runner-up: ${h.runnerUpName}', if (h.extra.isNotEmpty) h.extra].join(' · ')),
            ),
        ]),
      ),
    ]);
  }
}
