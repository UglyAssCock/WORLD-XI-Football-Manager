import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../engine/world/game_state.dart';
import '../../models/attributes.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import '../../engine/match/match_engine.dart';
import '../../engine/match/team_sheet.dart';
import '../app.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import '../widgets/pitch.dart';
import 'tactics_screen.dart';

const talkNames = ['Calm and composed', 'Encourage', 'Focus', 'Demand more', 'Angry'];

class MatchScreen extends StatefulWidget {
  final int fixtureId;
  const MatchScreen({super.key, required this.fixtureId});
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  String phase = 'pre';
  int view = 2;
  MatchEngine? eng;
  TeamSheet? hs, as;
  Timer? timer;
  bool paused = false;
  int preTalk = -1;
  String? talkReaction;
  MatchResult? result;
  String? flash;
  int flashUntil = 0;

  Fixture get f => AppScope.read(context).game!.fixtures[widget.fixtureId]!;

  @override
  void initState() {
    super.initState();
    view = AppScope.read(context).defaultView;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool get national => AppScope.read(context).game!.comps[f.compId]!.national;
  int get userSide => AppScope.read(context).game!.isUserTeam(f.home, national) ? 0 : 1;

  void _kickOff() {
    final app = AppScope.read(context);
    final s = app.sim!;
    final r = s.g.rngFor(f.id, 9);
    hs = s.sheetFor(f.home, national, rng: r, important: true);
    as = s.sheetFor(f.away, national, rng: r, important: true);
    final ctx = s.contextFor(f);
    eng = MatchEngine(ctx, hs!, as!, interactive: true);
    if (preTalk >= 0) talkReaction = eng!.teamTalk(userSide, preTalk, app.game!.manager.attrs[2].toDouble());
    if (view == 0) {
      eng!.runToEnd();
      _finish();
      return;
    }
    setState(() => phase = 'live');
    _startTimer();
  }

  int get _interval => const [450, 160, 50, 12][AppScope.read(context).matchSpeed.clamp(0, 3)];

  void _startTimer() {
    timer?.cancel();
    timer = Timer.periodic(Duration(milliseconds: _interval), (_) => _tick());
  }

  void _tick() {
    final e = eng!;
    if (paused) return;
    if (e.state == 'ht') {
      timer?.cancel();
      _halfTime();
      return;
    }
    if (e.finished) {
      timer?.cancel();
      _finish();
      return;
    }
    final evs = e.step();
    for (final ev in evs) {
      if (ev.type == 'goal') {
        flash = 'GOAL! ${ev.side == 0 ? e.ctx.homeName : e.ctx.awayName}';
        flashUntil = e.tick + 6;
      } else if (ev.type == 'red') {
        flash = 'Red card';
        flashUntil = e.tick + 4;
      } else if (ev.type == 'var') {
        flash = 'VAR check';
        flashUntil = e.tick + 4;
      }
    }
    if (e.tick > flashUntil) flash = null;
    if (mounted) setState(() {});
  }

  Future<void> _halfTime() async {
    final e = eng!;
    final choice = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text('${e.extraTime ? 'Break' : 'Half-time'}: ${e.home.goals}-${e.away.goals}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Give a team talk:'),
          for (var i = 0; i < talkNames.length; i++)
            ListTile(dense: true, title: Text(talkNames[i]), onTap: () => Navigator.pop(c, i)),
          ListTile(dense: true, title: const Text('Say nothing'), onTap: () => Navigator.pop(c, -1)),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice != null && choice >= 0) {
      talkReaction = e.teamTalk(userSide, choice, AppScope.read(context).game!.manager.attrs[2].toDouble());
      toast(context, talkReaction!);
    }
    e.resumeAfterHalfTime();
    _startTimer();
    setState(() {});
  }

  void _finish() {
    if (result != null) return;
    final app = AppScope.read(context);
    final e = eng!;
    if (!e.finished) e.runToEnd();
    result = e.result();
    app.finishUserMatch(f, result!, hs!, as!);
    if (mounted) setState(() => phase = 'post');
  }

  Future<void> _subs() async {
    final e = eng!;
    final side = e.sides[userSide];
    if (side.subsUsed >= 5) {
      toast(context, 'All substitutions used.');
      return;
    }
    paused = true;
    final outId = await showModalBottomSheet<int>(context: context, builder: (c) => ListView(children: [
      const ListTile(title: Text('Substitute: who comes off?')),
      for (final m in side.onPitch)
        ListTile(
          title: Text(m.p.name),
          subtitle: Text('${m.pos.code} · condition ${m.cond.round()}% · rating ${m.rating.toStringAsFixed(1)}${m.injured ? ' · injured' : ''}'),
          onTap: () => Navigator.pop(c, m.p.id),
        ),
    ]));
    if (outId != null && mounted) {
      final used = side.all.map((m) => m.p.id).toSet();
      final inId = await showModalBottomSheet<int>(context: context, builder: (c) => ListView(children: [
        const ListTile(title: Text('Who comes on?')),
        for (final p in side.bench.where((p) => !used.contains(p.id)))
          ListTile(title: Text(p.name), subtitle: Text(p.positionsLabel()), trailing: Stars(starsFor(p.ca), size: 12), onTap: () => Navigator.pop(c, p.id)),
      ]));
      if (inId != null) {
        final ok = e.substitute(userSide, outId, inId);
        if (!ok && mounted) toast(context, 'Substitution not possible.');
      }
    }
    paused = false;
    if (mounted) setState(() {});
  }

  Future<void> _quickTactics() async {
    final e = eng!;
    final t = e.sides[userSide].tactic.copy();
    paused = true;
    await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) {
      Widget row(String label, int v, List<String> names, void Function(int) on) => Row(children: [
            Expanded(child: Text(label)),
            DropdownButton<int>(value: v, items: [for (var i = 0; i < names.length; i++) DropdownMenuItem(value: i, child: Text(names[i]))],
                onChanged: (x) => set(() => on(x!))),
          ]);
      return AlertDialog(
        title: const Text('Touchline instructions'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            row('Formation', t.formation.clamp(0, formations.length - 1), [for (final fm in formations) fm.name], (x) {
              t.formation = x;
              t.resetRoles();
            }),
            row('Mentality', t.mentality, mentalityNames, (x) => t.mentality = x),
            row('Tempo', t.tempo, scale5, (x) => t.tempo = x),
            row('Pressing', t.pressing, scale5, (x) => t.pressing = x),
            row('Defensive line', t.defLine, scale5, (x) => t.defLine = x),
            row('Width', t.width, widthNames, (x) => t.width = x),
            row('Passing', t.passing, passingNames, (x) => t.passing = x),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            e.setTactic(userSide, t);
            Navigator.pop(c);
          }, child: const Text('Apply')),
        ],
      );
    }));
    paused = false;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final c = g.comps[f.compId]!;
    return PopScope(
      canPop: phase != 'live',
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirm(context, 'Leave the match?', 'The rest of the match will be simulated instantly.', ok: 'Leave')) {
          timer?.cancel();
          _finish();
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(c.name), actions: [
          if (phase == 'live')
            IconButton(icon: Icon(paused ? Icons.play_arrow : Icons.pause), onPressed: () => setState(() => paused = !paused)),
        ]),
        body: switch (phase) {
          'pre' => _pre(g, c),
          'live' => _live(g),
          _ => MatchReportBody(fixtureId: f.id, onDone: () => Navigator.pop(context)),
        },
      ),
    );
  }

  Widget _pre(GameState g, Competition c) {
    final s = AppScope.of(context).sim!;
    final opp = f.home == g.userTeamId ? f.away : f.home;
    final oppSheet = Selector.select(s.poolFor(opp, national), s.tacticFor(opp, national), rotate: false);
    final mySheet = Selector.select(s.poolFor(g.userTeamId, national), s.tacticFor(g.userTeamId, national), rotate: false);
    final ro = Selector.ratings(oppSheet), rm = Selector.ratings(mySheet);
    final oppTactic = s.tacticFor(opp, national);
    return ListView(children: [
      SectionCard(
        child: Column(children: [
          Text('${GameDate.formatLong(f.day)}${f.neutral ? ' · neutral venue' : ''}'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Column(children: [teamCrest(g, f.home, national, size: 54), Text(g.teamName(f.home, national), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))])),
            const Text('vs'),
            Expanded(child: Column(children: [teamCrest(g, f.away, national, size: 54), Text(g.teamName(f.away, national), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))])),
          ]),
        ]),
      ),
      SectionCard(
        title: 'Scouting the opponent',
        child: Column(children: [
          KV('Formation', oppTactic.formation < formations.length ? formations[oppTactic.formation].name : 'Custom'),
          KV('Style', styleNames[oppTactic.style.clamp(0, styleNames.length - 1)]),
          for (final k in ['att', 'mid', 'def'])
            KV(const {'att': 'Attack', 'mid': 'Midfield', 'def': 'Defence'}[k]!,
                'You ${rm[k]!.toStringAsFixed(1)} · Them ${ro[k]!.toStringAsFixed(1)}',
                color: rm[k]! >= ro[k]! ? Colors.green : Colors.red),
          const SizedBox(height: 6),
          Text('Danger men: ${oppSheet.starters.whereType<Player>().toList().map((p) => p).toList().fold<List<Player>>([], (l, p) => l..add(p)).where((p) => p.pos.line == 3 || p.pos == Pos.amc).map((p) => p.last).take(3).join(', ')}'),
        ]),
      ),
      SectionCard(
        title: 'Your line-up',
        trailing: TextButton(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => TacticsScreen(national: national)));
            setState(() {});
          },
          child: const Text('Tactics')),
        child: Column(children: [
          for (var i = 0; i < 11; i++)
            if (mySheet.starters[i] != null)
              KV('${mySheet.tactic.slots[i].pos.code}  ${mySheet.starters[i]!.name}', '${mySheet.starters[i]!.condition.round()}%'),
        ]),
      ),
      SectionCard(
        title: 'Pre-match team talk',
        child: Wrap(spacing: 6, children: [
          for (var i = 0; i < talkNames.length; i++)
            ChoiceChip(label: Text(talkNames[i]), selected: preTalk == i, onSelected: (v) => setState(() => preTalk = v ? i : -1)),
        ]),
      ),
      SectionCard(
        title: 'How do you want to follow the match?',
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('Result'), icon: Icon(Icons.flash_on)),
            ButtonSegment(value: 1, label: Text('Text'), icon: Icon(Icons.notes)),
            ButtonSegment(value: 2, label: Text('Tactical'), icon: Icon(Icons.analytics_outlined)),
            ButtonSegment(value: 3, label: Text('2D'), icon: Icon(Icons.sports_soccer)),
          ],
          selected: {view},
          onSelectionChanged: (s) => setState(() => view = s.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(onPressed: _kickOff, icon: const Icon(Icons.play_arrow), label: const Text('Kick off')),
      ),
    ]);
  }

  Widget _live(GameState g) {
    final e = eng!;
    final cs = Theme.of(context).colorScheme;
    final homeColor = national ? Colors.blue : Color(g.clubs[f.home]?.color1 ?? 0xFF1565C0);
    var awayColor = national ? Colors.red : Color(g.clubs[f.away]?.color1 ?? 0xFFC62828);
    if ((homeColor.toARGB32() - awayColor.toARGB32()).abs() < 0x202020) awayColor = Colors.white;
    final frame = e.frames.isEmpty ? null : e.frames.last;
    final stats = e.home.statLine(e.away);
    final astats = e.away.statLine(e.home);
    return Column(children: [
      Container(
        color: cs.surfaceContainerHigh,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Row(children: [
          Expanded(child: Text(e.ctx.homeName, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(10)),
            child: Text('${e.home.goals} - ${e.away.goals}', style: TextStyle(color: cs.onPrimary, fontSize: 22, fontWeight: FontWeight.w900)),
          ),
          Expanded(child: Text(e.ctx.awayName, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text("${e.displayMinute}'  ${e.state == 'et' ? '(extra time)' : ''}${e.state == 'pens' ? 'Penalties' : ''}  ${MatchContext.weatherNames[e.ctx.weather]}",
            style: TextStyle(color: cs.outline)),
      ),
      if (view == 3 && frame != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: MatchPitch(
            home: e.home.tactic.slots, away: e.away.tactic.slots, homeColor: homeColor, awayColor: awayColor,
            ballX: frame.x, ballY: frame.y, possession: frame.side, flash: flash),
        ),
      if (view == 2)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(children: [
            for (final i in [0, 1, 2, 4, 6, 13, 14])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  SizedBox(width: 44, child: Text(i == 4 ? (stats[i] / 100).toStringAsFixed(2) : '${stats[i]}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  Expanded(child: Column(children: [
                    Text(MatchReport.statNames[i].replaceAll(' (x100)', ''), style: const TextStyle(fontSize: 11)),
                    Bar(stats[i] + astats[i] == 0 ? 0.5 : stats[i] / (stats[i] + astats[i]), height: 5),
                  ])),
                  SizedBox(width: 44, child: Text(i == 4 ? (astats[i] / 100).toStringAsFixed(2) : '${astats[i]}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
              ),
          ]),
        ),
      const Divider(),
      Expanded(
        child: ListView(
          reverse: false,
          children: [
            for (final ev in e.events.reversed.where((x) => view == 1 || x.type != 'chance' || true).take(80))
              ListTile(
                dense: true,
                leading: SizedBox(width: 34, child: Text("${ev.minute}'", style: const TextStyle(fontWeight: FontWeight.w700))),
                title: Text(ev.text, style: TextStyle(fontWeight: ev.type == 'goal' ? FontWeight.w800 : FontWeight.normal,
                    color: ev.type == 'goal' ? cs.primary : null)),
                trailing: Icon(_evIcon(ev.type), size: 16),
              ),
          ],
        ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _subs, icon: const Icon(Icons.swap_vert), label: Text('Subs (${e.sides[userSide].subsUsed}/5)'))),
            const SizedBox(width: 6),
            Expanded(child: OutlinedButton.icon(onPressed: _quickTactics, icon: const Icon(Icons.tune), label: const Text('Tactics'))),
            const SizedBox(width: 6),
            Expanded(child: OutlinedButton.icon(onPressed: () {
              timer?.cancel();
              _finish();
            }, icon: const Icon(Icons.skip_next), label: const Text('Skip'))),
          ]),
        ),
      ),
    ]);
  }

  IconData _evIcon(String t) => switch (t) {
        'goal' => Icons.sports_soccer,
        'yellow' => Icons.square,
        'red' => Icons.square,
        'sub' => Icons.swap_vert,
        'injury' => Icons.healing,
        'var' => Icons.tv,
        'save' => Icons.back_hand_outlined,
        _ => Icons.circle_outlined,
      };
}

/// Report of a played match (from the stored [MatchReport]).
class MatchReportScreen extends StatelessWidget {
  final int fixtureId;
  const MatchReportScreen({super.key, required this.fixtureId});
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Match report')), body: MatchReportBody(fixtureId: fixtureId));
  }
}

class MatchReportBody extends StatelessWidget {
  final int fixtureId;
  final VoidCallback? onDone;
  const MatchReportBody({super.key, required this.fixtureId, this.onDone});

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final f = g.fixtures[fixtureId];
    if (f == null) return const EmptyState(Icons.info_outline, 'This match is no longer in the records.');
    final c = g.comps[f.compId];
    final nat = c?.national ?? false;
    final rep = g.reports[f.id];
    final cs = Theme.of(context).colorScheme;
    final goals = <Widget>[];
    for (var i = 0; i + 2 < f.goals.length; i += 3) {
      final p = g.players[f.goals[i]];
      final side = f.goals[i + 2] % 2;
      goals.add(Align(
        alignment: side == 0 ? Alignment.centerLeft : Alignment.centerRight,
        child: Text("${p?.shortName ?? 'Own goal'} ${f.goals[i + 1]}'"),
      ));
    }
    return ListView(children: [
      SectionCard(
        child: Column(children: [
          Text('${c?.name ?? ''} · ${GameDate.formatLong(f.day)}', style: TextStyle(color: cs.outline)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Column(children: [teamCrest(g, f.home, nat, size: 44), Text(g.teamName(f.home, nat), textAlign: TextAlign.center)])),
            Text('${f.hg} - ${f.ag}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
            Expanded(child: Column(children: [teamCrest(g, f.away, nat, size: 44), Text(g.teamName(f.away, nat), textAlign: TextAlign.center)])),
          ]),
          if (f.pensH >= 0) Text('Penalties ${f.pensH}-${f.pensA}'),
          if (f.extraTime && f.pensH < 0) const Text('After extra time'),
          if (f.attendance > 0) Text('Attendance ${f.attendance}', style: TextStyle(color: cs.outline, fontSize: 12)),
          const SizedBox(height: 8),
          ...goals,
        ]),
      ),
      if (rep != null)
        SectionCard(
          title: 'Statistics',
          child: Column(children: [
            for (var i = 0; i < MatchReport.statNames.length && i < rep.statsH.length; i++)
              Row(children: [
                SizedBox(width: 48, child: Text(i == 4 ? (rep.statsH[i] / 100).toStringAsFixed(2) : '${rep.statsH[i]}', style: const TextStyle(fontWeight: FontWeight.w700))),
                Expanded(child: Text(MatchReport.statNames[i].replaceAll(' (x100)', ''), textAlign: TextAlign.center)),
                SizedBox(width: 48, child: Text(i == 4 ? (rep.statsA[i] / 100).toStringAsFixed(2) : '${rep.statsA[i]}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
          ]),
        ),
      if (rep != null && rep.ratings.isNotEmpty)
        SectionCard(
          title: 'Player ratings',
          child: Column(children: [
            for (final e in (rep.ratings.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
              if (g.players[e.key] != null)
                InkWell(
                  onTap: () => openPlayer(context, e.key),
                  child: KV('${g.players[e.key]!.name}${e.key == rep.motm ? '  ★' : ''}', e.value.toStringAsFixed(1),
                      color: e.value >= 7.5 ? Colors.green : (e.value < 6.0 ? Colors.red : null)),
                ),
          ]),
        ),
      if (rep != null)
        SectionCard(
          title: 'Key events',
          child: Column(children: [
            for (final ev in rep.events.where((e) => const ['goal', 'red', 'yellow', 'sub', 'injury', 'var', 'pen'].contains(e[1])))
              KV("${ev[0]}'", '${ev[3]}'),
          ]),
        ),
      if (onDone != null)
        Padding(padding: const EdgeInsets.all(16), child: FilledButton(onPressed: onDone, child: const Text('Continue'))),
    ]);
  }
}
