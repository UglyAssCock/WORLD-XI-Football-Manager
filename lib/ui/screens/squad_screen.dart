import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../models/attributes.dart';
import '../../models/people.dart';
import '../app.dart';
import '../helpers.dart';
import '../widgets/common.dart';

class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});
  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  int group = 0; // 0 first team, 1 reserves, 2 youth, 3 loaned out
  int sort = 0; // 0 position, 1 ability, 2 age, 3 value, 4 rating

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final club = g.userClub;
    if (club == null) {
      final n = g.userNation;
      if (n == null) return const EmptyState(Icons.groups_outlined, 'You are not managing a team.');
      final squad = n.ntSquad.map((id) => g.players[id]).whereType<Player>().toList()
        ..sort((a, b) => a.pos.index.compareTo(b.pos.index));
      return ListView(children: [for (final p in squad) PlayerRow(p: p)]);
    }
    List<Player> list;
    if (group == 3) {
      list = g.players.values.where((p) => p.loan?.parentClubId == club.id).toList();
    } else {
      list = g.squadOf(club.id).where((p) => group == 2 ? p.squad == 2 : (group == 1 ? p.squad == 1 : p.squad == 0)).toList();
    }
    switch (sort) {
      case 0:
        list.sort((a, b) => a.pos.index != b.pos.index ? a.pos.index.compareTo(b.pos.index) : b.ca.compareTo(a.ca));
        break;
      case 1:
        list.sort((a, b) => b.ca.compareTo(a.ca));
        break;
      case 2:
        list.sort((a, b) => a.birthDay.compareTo(b.birthDay));
        break;
      case 3:
        list.sort((a, b) => b.value.compareTo(a.value));
        break;
      default:
        list.sort((a, b) => b.stats.avgRating.compareTo(a.stats.avgRating));
    }
    final wage = list.fold(0, (a, p) => a + (p.contract?.wage ?? 0));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, l) in const ['First team', 'Reserves', 'Youth', 'On loan'].indexed)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(l), selected: group == i, onSelected: (_) => setState(() => group = i)),
              ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Expanded(child: Text('${list.length} players · ${wageStr(wage)}', overflow: TextOverflow.ellipsis)),
          DropdownButton<int>(
            value: sort,
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Position')),
              DropdownMenuItem(value: 1, child: Text('Ability')),
              DropdownMenuItem(value: 2, child: Text('Age')),
              DropdownMenuItem(value: 3, child: Text('Value')),
              DropdownMenuItem(value: 4, child: Text('Avg rating')),
            ],
            onChanged: (v) => setState(() => sort = v!),
          ),
        ]),
      ),
      Expanded(
        child: list.isEmpty
            ? const EmptyState(Icons.person_off_outlined, 'No players here.')
            : ListView.builder(itemCount: list.length, itemBuilder: (c, i) => PlayerRow(p: list[i], showClub: group == 3)),
      ),
    ]);
  }
}

/// Compact player row used throughout the app.
class PlayerRow extends StatelessWidget {
  final Player p;
  final bool showClub;
  final Widget? trailing;
  final VoidCallback? onTap;
  const PlayerRow({super.key, required this.p, this.showClub = false, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final ownClub = p.clubId == g.manager.clubId && p.clubId >= 0;
    final st = p.stats;
    return ListTile(
      onTap: onTap ?? () => openPlayer(context, p.id),
      leading: Stack(children: [
        PlayerAvatar(name: p.name, color: kitColor(g, p)),
        if (p.injury != null)
          const Positioned(right: 0, bottom: 0, child: Icon(Icons.local_hospital, size: 14, color: Colors.red)),
        if (p.suspended > 0)
          const Positioned(right: 0, top: 0, child: Icon(Icons.square, size: 12, color: Colors.red)),
      ]),
      title: Row(children: [
        Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (p.status == 1) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.sell_outlined, size: 14)),
        if (p.status == 3) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.sentiment_dissatisfied, size: 14, color: Colors.orange)),
      ]),
      subtitle: Text(showClub || !ownClub
          ? '${p.pos.code} · ${p.age(g.day)} · ${g.clubs[p.clubId]?.name ?? 'Free agent'}'
          : '${p.positionsLabel()} · ${p.age(g.day)} · ${st.apps} apps ${st.goals} gls${st.ratingCount > 0 ? ' · ${st.avgRating.toStringAsFixed(2)}' : ''}'),
      trailing: trailing ??
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Stars(starsFor(p.ca), size: 12),
            const SizedBox(height: 4),
            if (ownClub)
              SizedBox(width: 60, child: Bar(p.condition / 100, height: 4, color: p.condition > 85 ? Colors.green : (p.condition > 70 ? Colors.orange : Colors.red)))
            else
              Text(money(p.value), style: const TextStyle(fontSize: 11)),
          ]),
    );
  }
}

String moraleLabel(double m) => m >= 85 ? 'Superb' : m >= 70 ? 'Very good' : m >= 55 ? 'Good' : m >= 40 ? 'Okay' : m >= 25 ? 'Poor' : 'Very poor';

String personality(Player p) {
  final a = p.attrs;
  if (a[A.professionalism] >= 17 && a[A.determination] >= 15) return 'Model professional';
  if (a[A.professionalism] >= 15) return 'Professional';
  if (a[A.ambition] >= 16) return 'Ambitious';
  if (a[A.loyalty] >= 17) return 'Loyal';
  if (a[A.temperament] <= 5) return 'Volatile';
  if (a[A.pressure] >= 16) return 'Thrives under pressure';
  if (a[A.professionalism] <= 6) return 'Unprofessional';
  return 'Balanced';
}
