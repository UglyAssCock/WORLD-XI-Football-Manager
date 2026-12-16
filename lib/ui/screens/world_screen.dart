import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/misc.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'squad_screen.dart';

/// The wider world: news, rankings, player search, awards, hall of fame.
class WorldScreen extends StatelessWidget {
  const WorldScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('World'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'News'), Tab(text: 'Rankings'), Tab(text: 'Players'), Tab(text: 'Awards'), Tab(text: 'Hall of fame'),
          ]),
        ),
        body: const TabBarView(children: [_News(), _Rankings(), _Players(), _Awards(), _HallOfFame()]),
      ),
    );
  }
}

class _News extends StatefulWidget {
  const _News();
  @override
  State<_News> createState() => _NewsState();
}

class _NewsState extends State<_News> {
  NewsCat? cat;
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final l = g.news.reversed.where((n) => cat == null || n.cat == cat).take(300).toList();
    return Column(children: [
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: const Text('All'), selected: cat == null, onSelected: (_) => setState(() => cat = null))),
          for (final c in NewsCat.values)
            Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text(c.label), selected: cat == c, onSelected: (_) => setState(() => cat = c))),
        ]),
      ),
      Expanded(
        child: l.isEmpty
            ? const EmptyState(Icons.newspaper, 'No news yet.')
            : ListView.separated(
                itemCount: l.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (c, i) => ListTile(
                  title: Text(l[i].headline, style: TextStyle(fontWeight: l[i].importance >= 2 ? FontWeight.w700 : FontWeight.normal)),
                  subtitle: Text('${GameDate.format(l[i].day)} · ${l[i].cat.label}\n${l[i].body}', maxLines: 3, overflow: TextOverflow.ellipsis),
                  isThreeLine: true,
                ),
              ),
      ),
    ]);
  }
}

class _Rankings extends StatefulWidget {
  const _Rankings();
  @override
  State<_Rankings> createState() => _RankingsState();
}

class _RankingsState extends State<_Rankings> {
  int mode = 0;
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    Widget body;
    if (mode == 0) {
      final ns = [...g.nations]..sort((a, b) => b.elo.compareTo(a.elo));
      body = ListView.builder(
        itemCount: ns.length,
        itemBuilder: (c, i) => ListTile(
          dense: true,
          leading: SizedBox(width: 60, child: Row(children: [SizedBox(width: 28, child: Text('${i + 1}')), Crest.nation(ns[i], size: 24)])),
          title: Text(ns[i].name),
          subtitle: Text(ns[i].confed),
          trailing: Text(ns[i].elo.round().toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      );
    } else if (mode == 1) {
      final cl = g.clubs.values.toList()..sort((a, b) => b.reputation.compareTo(a.reputation));
      body = ListView.builder(
        itemCount: cl.length.clamp(0, 300),
        itemBuilder: (c, i) => ListTile(
          dense: true,
          leading: SizedBox(width: 60, child: Row(children: [SizedBox(width: 28, child: Text('${i + 1}')), Crest.club(cl[i], size: 24)])),
          title: Text(cl[i].name),
          subtitle: Text(g.nations[cl[i].nationId].name),
          trailing: Text(cl[i].reputation.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () => openClub(c, cl[i].id),
        ),
      );
    } else {
      final ns = g.nations.where((n) => n.coefficients.isNotEmpty).toList()
        ..sort((a, b) => b.coefficient.compareTo(a.coefficient));
      body = ListView.builder(
        itemCount: ns.length,
        itemBuilder: (c, i) => ListTile(
          dense: true,
          leading: SizedBox(width: 60, child: Row(children: [SizedBox(width: 28, child: Text('${i + 1}')), Crest.nation(ns[i], size: 24)])),
          title: Text(ns[i].name),
          subtitle: Text('${ns[i].confed} · league strength ${ns[i].clubStrength.round()}'),
          trailing: Text(ns[i].coefficient.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      );
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(10),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [ButtonSegment(value: 0, label: Text('Nations')), ButtonSegment(value: 1, label: Text('Clubs')), ButtonSegment(value: 2, label: Text('Coefficients'))],
          selected: {mode},
          onSelectionChanged: (s) => setState(() => mode = s.first),
        ),
      ),
      Expanded(child: body),
    ]);
  }
}

class _Players extends StatefulWidget {
  const _Players();
  @override
  State<_Players> createState() => _PlayersState();
}

class _PlayersState extends State<_Players> {
  String q = '';
  int sort = 0;
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final ql = q.toLowerCase();
    final known = g.knowledge;
    var l = g.players.values.where((p) => ql.isEmpty || p.name.toLowerCase().contains(ql)).toList();
    switch (sort) {
      case 0:
        l.sort((a, b) => b.reputation.compareTo(a.reputation));
      case 1:
        l.sort((a, b) => b.stats.goals.compareTo(a.stats.goals));
      case 2:
        l.sort((a, b) => b.value.compareTo(a.value));
      default:
        l.sort((a, b) => b.stats.avgRating.compareTo(a.stats.avgRating));
        l = l.where((p) => p.stats.apps >= 8).toList();
    }
    l = l.take(200).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search any player', isDense: true), onChanged: (v) => setState(() => q = v)),
      ),
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          for (final (i, t) in const ['Reputation', 'Season goals', 'Value', 'Avg rating'].indexed)
            Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text(t), selected: sort == i, onSelected: (_) => setState(() => sort = i))),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: l.length,
          itemBuilder: (c, i) => PlayerRow(
            p: l[i],
            showClub: true,
            trailing: Text(switch (sort) {
              1 => '${l[i].stats.goals}',
              2 => money(l[i].value),
              3 => l[i].stats.avgRating.toStringAsFixed(2),
              _ => known.containsKey(l[i].id) ? '★' : '',
            }, style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => openPlayer(c, l[i].id),
          ),
        ),
      ),
    ]);
  }
}

class _Awards extends StatelessWidget {
  const _Awards();
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    if (g.awards.isEmpty) return const EmptyState(Icons.military_tech_outlined, 'Awards are presented at the end of each season and each year.');
    final l = g.awards.reversed.toList();
    return ListView.builder(
      itemCount: l.length,
      itemBuilder: (c, i) {
        final a = l[i];
        return ListTile(
          leading: const Icon(Icons.military_tech),
          title: Text('${a.name} ${a.season}'),
          subtitle: Text('${a.winnerName}${a.teamName.isEmpty ? '' : ' (${a.teamName})'}${a.scope.isEmpty ? '' : ' · ${a.scope}'}${a.detail.isEmpty ? '' : '\n${a.detail}'}'),
          onTap: a.playerId >= 0 && g.players[a.playerId] != null ? () => openPlayer(c, a.playerId) : null,
        );
      },
    );
  }
}

class _HallOfFame extends StatelessWidget {
  const _HallOfFame();
  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final l = g.retired.where((r) => r.peakCa >= 130 || r.awards.isNotEmpty || r.caps >= 50).toList()
      ..sort((a, b) => (b.peakCa + b.awards.length * 10 + b.caps ~/ 5).compareTo(a.peakCa + a.awards.length * 10 + a.caps ~/ 5));
    if (l.isEmpty) return const EmptyState(Icons.account_balance_outlined, 'Retired greats will be honoured here.');
    return ListView.builder(
      itemCount: l.length.clamp(0, 300),
      itemBuilder: (c, i) {
        final r = l[i];
        return ListTile(
          leading: Crest.nation(g.nations[r.nationId], size: 28),
          title: Text(r.name),
          subtitle: Text('Retired ${r.retiredYear} · ${r.apps} apps, ${r.goals} goals, ${r.caps} caps'
              '${r.trophies > 0 ? ' · ${r.trophies} trophies' : ''}${r.awards.isEmpty ? '' : '\n${r.awards.join(', ')}'}'),
          trailing: Stars(starsFor(r.peakCa), size: 11),
        );
      },
    );
  }
}
