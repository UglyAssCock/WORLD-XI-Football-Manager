import 'package:material_ui/material_ui.dart';

import '../../engine/match/team_sheet.dart';
import '../../models/attributes.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import '../app.dart';
import '../widgets/common.dart';
import '../widgets/pitch.dart';

/// Tactics editor for the user's club (or national team when [national]).
class TacticsScreen extends StatefulWidget {
  final bool national;
  const TacticsScreen({super.key, this.national = false});
  @override
  State<TacticsScreen> createState() => _TacticsScreenState();
}

class _TacticsScreenState extends State<TacticsScreen> {
  Tactic get t {
    final g = AppScope.read(context).game!;
    return widget.national ? g.userNation!.ntTactic : g.userClub!.tactic;
  }

  List<Player> get pool {
    final g = AppScope.read(context).game!;
    if (widget.national) return g.userNation!.ntSquad.map((id) => g.players[id]).whereType<Player>().toList();
    return g.squadOf(g.manager.clubId).where((p) => p.squad <= 1).toList();
  }

  void changed() {
    AppScope.read(context).refresh();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tactics'),
          bottom: const TabBar(isScrollable: true, tabs: [Tab(text: 'Line-up'), Tab(text: 'Team'), Tab(text: 'Roles'), Tab(text: 'Set pieces')]),
        ),
        body: TabBarView(children: [_lineup(), _team(), _roles(), _setPieces()]),
      ),
    );
  }

  Widget _lineup() {
    final sheet = Selector.select(pool, t, rotate: false);
    final slots = t.slots;
    final r = Selector.ratings(sheet);
    return ListView(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: t.formation,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Formation'),
              items: [
                for (var i = 0; i < formations.length; i++) DropdownMenuItem(value: i, child: Text(formations[i].name)),
                const DropdownMenuItem(value: customFormationIndex, child: Text('Custom')),
              ],
              onChanged: (v) {
                if (v == customFormationIndex && t.custom.length != 11) {
                  t.custom = t.slots.map((s) => s.pos.index).toList();
                }
                t.formation = v!;
                t.resetRoles();
                changed();
              },
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: () {
            t.lineup = List.filled(11, -1);
            changed();
          }, child: const Text('Auto-pick')),
        ]),
      ),
      AspectRatio(
        aspectRatio: 0.72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: LayoutBuilder(builder: (c, box) {
            return Stack(children: [
              const Positioned.fill(child: PitchBackground(vertical: true)),
              for (var i = 0; i < 11 && i < slots.length; i++)
                Positioned(
                  left: slots[i].x * (box.maxWidth - 72),
                  top: (1 - slots[i].y) * (box.maxHeight - 64),
                  width: 72,
                  child: GestureDetector(
                    onTap: () => _pickFor(i),
                    child: Column(children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: t.lineup[i] >= 0 ? Colors.white : Colors.white70,
                        child: Text(slots[i].pos.code, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black)),
                      ),
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                        child: Text(sheet.starters[i]?.last ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 10)),
                      ),
                    ]),
                  ),
                ),
            ]);
          }),
        ),
      ),
      SectionCard(
        title: 'Team ratings',
        child: Column(children: [
          for (final k in ['att', 'mid', 'def', 'gk'])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 90, child: Text(const {'att': 'Attack', 'mid': 'Midfield', 'def': 'Defence', 'gk': 'Goalkeeper'}[k]!)),
                Expanded(child: Bar((r[k] ?? 0) / 20)),
                SizedBox(width: 40, child: Text((r[k] ?? 0).toStringAsFixed(1), textAlign: TextAlign.end)),
              ]),
            ),
        ]),
      ),
      SectionCard(
        title: 'Substitutes',
        child: Column(children: [
          for (final p in sheet.bench) ListTile(dense: true, title: Text(p.name), subtitle: Text(p.positionsLabel()), trailing: Stars(starsFor(p.ca), size: 12)),
        ]),
      ),
    ]);
  }

  Future<void> _pickFor(int slot) async {
    final pos = t.slots[slot].pos;
    final list = List<Player>.from(pool)..sort((a, b) => b.abilityAt(pos).compareTo(a.abilityAt(pos)));
    final v = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => ListView(children: [
        ListTile(title: Text('Choose ${pos.code}'), subtitle: const Text('Sorted by suitability')),
        ListTile(leading: const Icon(Icons.auto_fix_high), title: const Text('Automatic'), onTap: () => Navigator.pop(c, -1)),
        for (final p in list)
          ListTile(
            enabled: p.available,
            title: Text(p.name),
            subtitle: Text('${p.positionsLabel()} · cond ${p.condition.round()}%${p.injury != null ? ' · injured' : ''}${p.suspended > 0 ? ' · suspended' : ''}'),
            trailing: Stars(starsFor(p.abilityAt(pos)), size: 12),
            onTap: () => Navigator.pop(c, p.id),
          ),
      ]),
    );
    if (v == null) return;
    if (v >= 0) {
      for (var i = 0; i < 11; i++) {
        if (t.lineup[i] == v) t.lineup[i] = -1;
      }
    }
    t.lineup[slot] = v;
    changed();
  }

  Widget _scale(String label, int value, List<String> names, void Function(int) set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          DropdownButton<int>(
            value: value.clamp(0, names.length - 1),
            items: [for (var i = 0; i < names.length; i++) DropdownMenuItem(value: i, child: Text(names[i]))],
            onChanged: (v) {
              set(v!);
              changed();
            },
          ),
        ]),
      );

  Widget _switch(String label, bool value, void Function(bool) set) => SwitchListTile(
        dense: true, contentPadding: EdgeInsets.zero, title: Text(label), value: value,
        onChanged: (v) {
          set(v);
          changed();
        });

  Widget _team() {
    return ListView(children: [
      SectionCard(
        title: 'Style preset',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButton<int>(
            isExpanded: true,
            value: t.style.clamp(0, styleNames.length - 1),
            items: [for (var i = 0; i < styleNames.length; i++) DropdownMenuItem(value: i, child: Text(styleNames[i]))],
            onChanged: (v) {
              t.applyStyle(v!);
              changed();
            },
          ),
          const Text('Applying a preset sets the team instructions below; you can then fine-tune them.', style: TextStyle(fontSize: 12)),
        ]),
      ),
      SectionCard(
        title: 'In possession',
        child: Column(children: [
          _scale('Mentality', t.mentality, mentalityNames, (v) => t.mentality = v),
          _scale('Passing', t.passing, passingNames, (v) => t.passing = v),
          _scale('Tempo', t.tempo, scale5, (v) => t.tempo = v),
          _scale('Width', t.width, widthNames, (v) => t.width = v),
          _scale('Full-backs', t.fullbacks, fullbackNames, (v) => t.fullbacks = v),
          _scale('Crosses', t.crossType, crossNames, (v) => t.crossType = v),
          _switch('Play out from the back', t.buildFromBack, (v) => t.buildFromBack = v),
        ]),
      ),
      SectionCard(
        title: 'In transition',
        child: Column(children: [
          _switch('Counter-attack', t.counter, (v) => t.counter = v),
          _switch('Counter-press', t.counterPress, (v) => t.counterPress = v),
          _switch('Regroup', t.regroup, (v) => t.regroup = v),
        ]),
      ),
      SectionCard(
        title: 'Out of possession',
        child: Column(children: [
          _scale('Defensive line', t.defLine, scale5, (v) => t.defLine = v),
          _scale('Line of engagement', t.engagement, scale5, (v) => t.engagement = v),
          _scale('Pressing intensity', t.pressing, scale5, (v) => t.pressing = v),
          _scale('Pressing trigger', t.pressTrigger, triggerNames, (v) => t.pressTrigger = v),
          _scale('Defensive width', t.defWidth, widthNames, (v) => t.defWidth = v),
          _scale('Tackling', t.tackling, tacklingNames, (v) => t.tackling = v),
          _switch('Offside trap', t.offsideTrap, (v) => t.offsideTrap = v),
        ]),
      ),
    ]);
  }

  Widget _roles() {
    final slots = t.slots;
    final g = AppScope.read(context).game!;
    final sheet = Selector.select(pool, t, rotate: false);
    return ListView(children: [
      for (var i = 0; i < slots.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (t.formation == customFormationIndex)
                  DropdownButton<int>(
                    value: t.custom[i],
                    items: [for (final p in Pos.values) DropdownMenuItem(value: p.index, child: Text(p.code))],
                    onChanged: (v) {
                      if (i == 0 && v != Pos.gk.index) return;
                      t.custom[i] = v!;
                      t.slotRoles[i] = -1;
                      changed();
                    },
                  )
                else
                  Text(slots[i].pos.code, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Expanded(child: Text(sheet.starters[i]?.name ?? '-', overflow: TextOverflow.ellipsis)),
              ]),
              Row(children: [
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: t.slotRoles[i] < 0 ? defaultRoleFor(slots[i].pos) : t.slotRoles[i],
                    items: [for (final ri in rolesFor(slots[i].pos)) DropdownMenuItem(value: ri, child: Text(roles[ri].name))],
                    onChanged: (v) {
                      t.slotRoles[i] = v!;
                      changed();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: t.slotDuties[i],
                  items: [for (var d = 0; d < 3; d++) DropdownMenuItem(value: d, child: Text(dutyNames[d]))],
                  onChanged: (v) {
                    t.slotDuties[i] = v!;
                    changed();
                  },
                ),
              ]),
              Wrap(spacing: 4, children: [
                for (var k = 0; k < II.all.length; k++)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(II.names[k], style: const TextStyle(fontSize: 11)),
                    selected: t.slotInstr[i] & II.all[k] != 0,
                    onSelected: (v) {
                      t.slotInstr[i] = v ? t.slotInstr[i] | II.all[k] : t.slotInstr[i] & ~II.all[k];
                      changed();
                    },
                  ),
              ]),
            ]),
          ),
        ),
      if (g.userClub != null) const SizedBox(height: 12),
    ]);
  }

  Widget _setPieces() {
    final players = pool..sort((a, b) => b.attrs[A.setPieces].compareTo(a.attrs[A.setPieces]));
    Widget taker(String label, int value, void Function(int) set) => Row(children: [
          Expanded(child: Text(label)),
          DropdownButton<int>(
            value: players.any((p) => p.id == value) ? value : -1,
            items: [
              const DropdownMenuItem(value: -1, child: Text('Automatic')),
              for (final p in players.take(15)) DropdownMenuItem(value: p.id, child: Text(p.last)),
            ],
            onChanged: (v) {
              set(v!);
              changed();
            },
          ),
        ]);
    return ListView(children: [
      SectionCard(
        title: 'Routines',
        child: Column(children: [
          _scale('Attacking corners', t.corners, cornerNames, (v) => t.corners = v),
          _scale('Free kicks', t.freeKicks, fkNames, (v) => t.freeKicks = v),
          _scale('Defending corners', t.defCorners, defCornerNames, (v) => t.defCorners = v),
          _scale('Throw-ins', t.throwIns, throwNames, (v) => t.throwIns = v),
        ]),
      ),
      SectionCard(
        title: 'Takers & captain',
        child: Column(children: [
          taker('Penalties', t.penaltyTaker, (v) => t.penaltyTaker = v),
          taker('Corners', t.cornerTaker, (v) => t.cornerTaker = v),
          taker('Free kicks', t.freeKickTaker, (v) => t.freeKickTaker = v),
          taker('Captain', t.captain, (v) => t.captain = v),
          taker('Vice-captain', t.viceCaptain, (v) => t.viceCaptain = v),
        ]),
      ),
    ]);
  }
}

class TrainingScreen extends StatelessWidget {
  const TrainingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.game!.training;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Scaffold(
      appBar: AppBar(title: const Text('Training')),
      body: ListView(children: [
        SectionCard(
          title: 'Intensity',
          child: SegmentedButton<int>(
            segments: [for (var i = 0; i < 3; i++) ButtonSegment(value: i, label: Text(TrainingPlan.intensityNames[i]))],
            selected: {t.intensity},
            onSelectionChanged: (s) {
              t.intensity = s.first;
              app.refresh();
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Intense training speeds up development and tactical cohesion but tires players and raises injury risk. '
              'Tactical and team cohesion sessions improve familiarity; individual sessions favour each player\'s focus.',
              style: TextStyle(fontSize: 12)),
        ),
        SectionCard(
          title: 'Weekly schedule',
          child: Column(children: [
            for (var d = 0; d < 7; d++)
              Row(children: [
                SizedBox(width: 40, child: Text(days[d], style: const TextStyle(fontWeight: FontWeight.w700))),
                for (var s = 0; s < 2; s++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: DropdownButton<int>(
                        isExpanded: true,
                        value: t.sessions[d * 2 + s],
                        items: [
                          const DropdownMenuItem(value: -1, child: Text('Rest', style: TextStyle(fontSize: 12))),
                          for (var c = 0; c < TrainingPlan.categories.length; c++)
                            DropdownMenuItem(value: c, child: Text(TrainingPlan.categories[c], style: const TextStyle(fontSize: 12))),
                        ],
                        onChanged: (v) {
                          t.sessions[d * 2 + s] = v!;
                          app.refresh();
                        },
                      ),
                    ),
                  ),
              ]),
          ]),
        ),
        SectionCard(
          title: 'Squad cohesion',
          child: Column(children: [
            Bar((app.game!.userClub?.cohesion ?? 50) / 100),
            const SizedBox(height: 6),
            Text('${(app.game!.userClub?.cohesion ?? 50).round()}% tactical familiarity'),
          ]),
        ),
      ]),
    );
  }
}
