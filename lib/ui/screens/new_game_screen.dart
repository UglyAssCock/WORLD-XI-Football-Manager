import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/world_pack.dart';
import '../../engine/world/game_state.dart';
import '../../engine/world/world_generator.dart';
import '../../models/misc.dart';
import '../../models/people.dart';
import '../../models/tactics.dart';
import '../../models/world.dart';
import '../app.dart';
import '../widgets/common.dart';

const _modeText = {
  GameMode.career: 'Choose any club in the world and start your career there.',
  GameMode.unemployed: 'Start without a job and apply for vacancies to prove yourself.',
  GameMode.nationalTeam: 'Take charge of a national team only.',
  GameMode.createClub: 'Design your own club and enter it into a league of your choice.',
  GameMode.customDatabase: 'Play with a database pack imported in Settings > Database.',
  GameMode.challenge: 'Pick a scenario with a specific objective.',
  GameMode.historical: 'A what-if world: veteran-heavy squads and inflated expectations. True historical databases can be imported as packs.',
  GameMode.sandbox: 'No sackings and free editing of the world. For experimenting.',
};

class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key});
  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  int step = 0;
  GameMode mode = GameMode.career;
  String challengeId = challenges.first.id;
  final first = TextEditingController(text: 'Alex');
  final last = TextEditingController(text: 'Morgan');
  int nationIdx = 0;
  int birthYear = 1988;
  int qualification = 2;
  int playingCareer = 2;
  int philosophy = 1;
  int formation = 0;
  int style = 1;
  final attrs = List<int>.filled(MA.count, 10);
  int difficulty = 1;
  int dbSize = 1;
  bool fictional = false;
  int seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
  WorldPack? pack;
  // Create-a-club
  final clubName = TextEditingController(text: 'Athletic Union');
  final clubShort = TextEditingController(text: 'Athletic');
  int clubNation = 0;
  int clubTier = 1;
  int color1 = 0xFF1B3A6B, color2 = 0xFFFFFFFF;
  int badge = 1;
  int squadQuality = 1;
  int expectation = 1;

  int get pointsBudget => 100 + qualification * 6 + playingCareer * 4;
  int get pointsUsed => attrs.fold(0, (a, b) => a + b);

  @override
  void initState() {
    super.initState();
    AppScope.read(context).loadPack().then((p) {
      if (!mounted) return;
      setState(() {
        pack = p;
        nationIdx = math.max(0, p.nations.indexWhere((n) => n.code == 'ENG'));
        clubNation = nationIdx;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Game mode', 'Your manager', 'World & difficulty', if (mode == GameMode.createClub) 'Your club'];
    return Scaffold(
      appBar: AppBar(title: Text('New game · ${titles[step]}')),
      body: pack == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.only(bottom: 100), children: [
              LinearProgressIndicator(value: (step + 1) / titles.length),
              if (step == 0) ..._modeStep(),
              if (step == 1) ..._managerStep(),
              if (step == 2) ..._worldStep(),
              if (step == 3) ..._clubStep(),
            ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            if (step > 0) OutlinedButton(onPressed: () => setState(() => step--), child: const Text('Back')),
            const Spacer(),
            FilledButton(
              onPressed: pack == null ? null : () => step < titles.length - 1 ? setState(() => step++) : _start(),
              child: Text(step < titles.length - 1 ? 'Next' : 'Create world'),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _modeStep() => [
        for (final m in GameMode.values)
          Card(
            child: RadioListTile<GameMode>(
              value: m,
              groupValue: mode,
              onChanged: (v) => setState(() => mode = v!),
              title: Text(m.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_modeText[m]!),
            ),
          ),
        if (mode == GameMode.challenge)
          SectionCard(
            title: 'Challenge',
            child: Column(children: [
              for (final c in challenges)
                RadioListTile<String>(
                  value: c.id, groupValue: challengeId, onChanged: (v) => setState(() => challengeId = v!),
                  title: Text(c.name), subtitle: Text(c.description), dense: true),
            ]),
          ),
        if (mode == GameMode.customDatabase && AppScope.of(context).packOverride == null)
          const SectionCard(
            child: Text('No custom database pack is installed. Import one in Settings > Database first; '
                'otherwise the built-in Open World database is used.'),
          ),
      ];

  List<Widget> _managerStep() {
    final nations = pack!.nations;
    return [
      SectionCard(
        title: 'Identity',
        child: Column(children: [
          Row(children: [
            Expanded(child: TextField(controller: first, decoration: const InputDecoration(labelText: 'First name'))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: last, decoration: const InputDecoration(labelText: 'Last name'))),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: nationIdx,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nationality'),
            items: [for (var i = 0; i < nations.length; i++) DropdownMenuItem(value: i, child: Text(nations[i].name))],
            onChanged: (v) => setState(() => nationIdx = v!),
          ),
          const SizedBox(height: 12),
          Row(children: [
            const Text('Year of birth'),
            Expanded(
              child: Slider(value: birthYear.toDouble(), min: 1950, max: 1998, divisions: 48, label: '$birthYear',
                  onChanged: (v) => setState(() => birthYear = v.round())),
            ),
            Text('$birthYear'),
          ]),
        ]),
      ),
      SectionCard(
        title: 'Background',
        child: Column(children: [
          _drop('Coaching qualification', qualification, UserManager.qualNames, (v) => qualification = v),
          _drop('Playing career', playingCareer, UserManager.careerNames, (v) => playingCareer = v),
          _drop('Philosophy', philosophy, UserManager.philosophies, (v) => philosophy = v),
          _drop('Preferred formation', formation, [for (final f in formations) f.name], (v) => formation = v),
          _drop('Preferred style', style, styleNames, (v) => style = v),
        ]),
      ),
      SectionCard(
        title: 'Attributes',
        trailing: Text('${pointsBudget - pointsUsed} pts left',
            style: TextStyle(color: pointsUsed > pointsBudget ? Colors.red : null, fontWeight: FontWeight.w700)),
        child: Column(children: [
          for (var i = 0; i < MA.count; i++)
            Row(children: [
              Expanded(child: Text(MA.names[i])),
              IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: attrs[i] > 1 ? () => setState(() => attrs[i]--) : null),
              SizedBox(width: 26, child: Text('${attrs[i]}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: attrColor(context, attrs[i])))),
              IconButton(icon: const Icon(Icons.add_circle_outline),
                  onPressed: attrs[i] < 20 && pointsUsed < pointsBudget ? () => setState(() => attrs[i]++) : null),
            ]),
        ]),
      ),
    ];
  }

  Widget _drop(String label, int value, List<String> items, void Function(int) set) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<int>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [for (var i = 0; i < items.length; i++) DropdownMenuItem(value: i, child: Text(items[i]))],
          onChanged: (v) => setState(() => set(v!)),
        ),
      );

  List<Widget> _worldStep() => [
        SectionCard(
          title: 'Difficulty',
          child: SegmentedButton<int>(
            segments: [for (var i = 0; i < 4; i++) ButtonSegment(value: i, label: Text(GameSettings.difficultyNames[i]))],
            selected: {difficulty},
            onSelectionChanged: (s) => setState(() => difficulty = s.first),
          ),
        ),
        SectionCard(
          title: 'Database size',
          child: Column(children: [
            for (final (i, n, d) in [
              (0, 'Compact', 'Top divisions everywhere, fewer lower leagues. Fastest.'),
              (1, 'Standard', 'Main pyramids with several divisions in major nations.'),
              (2, 'Large', 'Extended lower divisions. Slower on older phones.'),
            ])
              RadioListTile<int>(value: i, groupValue: dbSize, onChanged: (v) => setState(() => dbSize = v!),
                  title: Text(n), subtitle: Text(d), dense: true),
          ]),
        ),
        SectionCard(
          title: 'World',
          child: Column(children: [
            SwitchListTile(
              value: fictional, onChanged: (v) => setState(() => fictional = v),
              title: const Text('Fully fictional world'),
              subtitle: const Text('Invented nation and city names as well.'),
              contentPadding: EdgeInsets.zero),
            Row(children: [
              Expanded(child: Text('World seed: $seed')),
              TextButton(onPressed: () => setState(() => seed = math.Random().nextInt(0x7fffffff)), child: const Text('Randomise')),
            ]),
          ]),
        ),
      ];

  static const _palette = [0xFF1B3A6B, 0xFFC62828, 0xFF2E7D32, 0xFF000000, 0xFFFFFFFF, 0xFFF9A825, 0xFF6A1B9A,
    0xFF00838F, 0xFFEF6C00, 0xFF795548, 0xFF90CAF9, 0xFF880E4F];

  List<Widget> _clubStep() {
    final nations = pack!.nations.where((n) => pack!.leagues.any((l) => l.code == n.code)).toList();
    final nIdx = nations.indexWhere((n) => n.code == pack!.nations[clubNation].code);
    final nat = nations[nIdx < 0 ? 0 : nIdx];
    final tiers = pack!.leagues.where((l) => l.code == nat.code).length;
    return [
      SectionCard(
        title: 'Identity',
        child: Column(children: [
          Center(child: Crest(color1: color1, color2: color2, shape: badge, initials: clubShort.text.isEmpty ? '?' : clubShort.text.substring(0, math.min(3, clubShort.text.length)).toUpperCase(), size: 72)),
          const SizedBox(height: 12),
          TextField(controller: clubName, decoration: const InputDecoration(labelText: 'Club name'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          TextField(controller: clubShort, decoration: const InputDecoration(labelText: 'Short name'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: Text('Primary colour')),
          Wrap(children: [for (final c in _palette) _swatch(c, color1 == c, () => setState(() => color1 = c))]),
          const Align(alignment: Alignment.centerLeft, child: Text('Secondary colour')),
          Wrap(children: [for (final c in _palette) _swatch(c, color2 == c, () => setState(() => color2 = c))]),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Round')), ButtonSegment(value: 1, label: Text('Shield')),
              ButtonSegment(value: 2, label: Text('Diamond')), ButtonSegment(value: 3, label: Text('Square')),
            ],
            selected: {badge % 4},
            onSelectionChanged: (s) => setState(() => badge = s.first),
          ),
        ]),
      ),
      SectionCard(
        title: 'League & ambition',
        child: Column(children: [
          DropdownButtonFormField<String>(
            initialValue: nat.code,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Country'),
            items: [for (final n in nations) DropdownMenuItem(value: n.code, child: Text(n.name))],
            onChanged: (v) => setState(() {
              clubNation = pack!.nations.indexWhere((n) => n.code == v);
              clubTier = 1;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: clubTier.clamp(1, math.max(1, tiers)),
            decoration: const InputDecoration(labelText: 'Starting division'),
            items: [for (var t = 1; t <= math.max(1, tiers); t++) DropdownMenuItem(value: t, child: Text(pack!.leagues.where((l) => l.code == nat.code).elementAtOrNull(t - 1)?.name ?? 'Tier $t'))],
            onChanged: (v) => setState(() => clubTier = v!),
          ),
          const SizedBox(height: 12),
          _drop('Squad quality', squadQuality, ['Weak for the division', 'Average', 'Strong for the division'], (v) => squadQuality = v),
          _drop('Board expectations', expectation, ['Patient', 'Normal', 'Demanding'], (v) => expectation = v),
        ]),
      ),
    ];
  }

  Widget _swatch(int c, bool sel, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32, height: 32, margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle,
              border: Border.all(width: sel ? 3 : 1, color: sel ? Theme.of(context).colorScheme.primary : Colors.grey)),
        ),
      );

  Future<void> _start() async {
    final app = AppScope.read(context);
    final settings = GameSettings()..applyDifficulty(difficulty);
    settings.mode = mode;
    settings.dbSize = dbSize;
    if (mode == GameMode.challenge) settings.challengeId = challengeId;
    if (mode == GameMode.sandbox) settings.sandboxEdit = true;
    if (mode == GameMode.customDatabase) settings.database = 'custom';
    final m = UserManager(
      first: first.text.trim().isEmpty ? 'Alex' : first.text.trim(),
      last: last.text.trim().isEmpty ? 'Morgan' : last.text.trim(),
      nationId: nationIdx,
      birthDay: GameDate.fromYmd(birthYear, 6, 15),
      qualification: qualification, playingCareer: playingCareer, philosophy: philosophy,
      formation: formation, style: style, attrs: Uint8List.fromList(attrs),
      reputation: 8.0 + qualification * 5 + playingCareer * 4 + (difficulty == 0 ? 8 : 0),
    );
    CreateClubSpec? spec;
    if (mode == GameMode.createClub) {
      final n = pack!.nations[clubNation];
      spec = CreateClubSpec(
        name: clubName.text.trim().isEmpty ? 'Athletic Union' : clubName.text.trim(),
        shortName: clubShort.text.trim().isEmpty ? 'Athletic' : clubShort.text.trim(),
        nationId: clubNation, city: n.cities.isEmpty ? n.name : n.cities.first,
        color1: color1, color2: color2, badgeShape: badge,
        stadium: '${clubShort.text.trim()} Park', capacity: 8000, reputation: 30, tier: clubTier,
        balance: 2000000, squadQuality: squadQuality, boardExpectation: expectation,
      );
    }
    final opt = NewGameOptions(seed: seed, dbSize: dbSize, fictional: fictional,
        settings: settings, manager: m, createClub: spec);
    try {
      final g = await app.generateWorld(opt);
      if (mode == GameMode.historical) _historicalTwist(g);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobPickerScreen(g: g)));
    } catch (e) {
      if (mounted) toast(context, 'World generation failed: $e');
    }
  }

  /// What-if world: older squads and higher board expectations.
  void _historicalTwist(GameState g) {
    for (final p in g.players.values) {
      if (p.age(g.day) < 22 && p.squad == 0) p.birthDay -= 365 * 4;
    }
    for (final c in g.clubs.values) {
      c.boardPatience = math.max(20, c.boardPatience - 15);
    }
  }
}

/// Chooses the starting job after the world has been generated.
class JobPickerScreen extends StatefulWidget {
  final GameState g;
  const JobPickerScreen({super.key, required this.g});
  @override
  State<JobPickerScreen> createState() => _JobPickerScreenState();
}

class _JobPickerScreenState extends State<JobPickerScreen> {
  int nation = -1;
  int tier = 0;
  String query = '';

  GameState get g => widget.g;

  @override
  void initState() {
    super.initState();
    nation = g.nations.indexWhere((n) => n.code == 'ENG');
    if (nation < 0) nation = 0;
    final mode = g.settings.mode;
    if (mode == GameMode.createClub) {
      final id = int.tryParse(g.records['createdClub'] ?? '');
      if (id != null) WidgetsBinding.instance.addPostFrameCallback((_) => _begin(clubId: id));
    } else if (mode == GameMode.unemployed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
    } else if (mode == GameMode.challenge) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _begin(clubId: _challengeClub()));
    }
  }

  int _challengeClub() {
    final id = g.settings.challengeId;
    final clubs = g.clubs.values.toList();
    List<Club> inTier(int t) => clubs.where((c) {
          final l = g.comps[c.leagueId];
          return l != null && l.tier == t && g.nations[c.nationId].clubStrength > 55;
        }).toList();
    final r = math.Random(g.seed);
    switch (id) {
      case 'survive':
        final l = inTier(1)..sort((a, b) => a.reputation.compareTo(b.reputation));
        return l[r.nextInt(math.min(10, l.length))].id;
      case 'rise':
        final maxTier = clubs.map((c) => g.comps[c.leagueId]?.tier ?? 1).reduce(math.max);
        final l = inTier(maxTier);
        return (l.isEmpty ? clubs : l)[r.nextInt((l.isEmpty ? clubs : l).length)].id;
      case 'giant':
        final l = inTier(2)..sort((a, b) => b.reputation.compareTo(a.reputation));
        return l.first.id;
      case 'continental':
        final l = inTier(1)..sort((a, b) => b.reputation.compareTo(a.reputation));
        return l[math.min(l.length - 1, 8 + r.nextInt(8))].id;
      default:
        final l = inTier(1);
        return l[r.nextInt(l.length)].id;
    }
  }

  Future<void> _begin({int? clubId, int? ntId}) async {
    final app = AppScope.read(context);
    final nav = Navigator.of(context);
    final name = '${g.manager.name} ${GameDate.year(g.day)}';
    await app.beginCareer(g, name, (s) {
      g.manager.unemployedSince = g.day;
      if (clubId != null) {
        // Clear the AI manager and appoint the user.
        s.careers.acceptJob(clubId);
      }
      if (ntId != null) s.careers.acceptJob(ntId, national: true);
      if (g.settings.mode == GameMode.challenge) g.settings.challengeStartDay = g.day;
      if (clubId == null && ntId == null) {
        g.addMessage(MsgCat.job, 'Welcome to the world of management',
            'You are currently without a club. Visit the Job Centre to apply for vacancies. Clubs will also approach you as your reputation grows.',
            priority: 1, action: 'jobs');
      }
    });
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final mode = g.settings.mode;
    if (mode == GameMode.createClub || mode == GameMode.unemployed || mode == GameMode.challenge) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final national = mode == GameMode.nationalTeam;
    return Scaffold(
      appBar: AppBar(title: Text(national ? 'Choose a national team' : 'Choose your club')),
      body: national ? _nations() : _clubs(),
    );
  }

  Widget _nations() {
    final list = List<Nation>.from(g.nations)..sort((a, b) => b.elo.compareTo(a.elo));
    final filtered = list.where((n) => n.name.toLowerCase().contains(query)).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search nations'),
            onChanged: (v) => setState(() => query = v.toLowerCase())),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: filtered.length,
          itemBuilder: (c, i) {
            final n = filtered[i];
            return ListTile(
              leading: Crest.nation(n, size: 32),
              title: Text(n.name),
              subtitle: Text('${n.confed} · Elo ${n.elo.round()}'),
              trailing: Stars(n.ntBase / 20),
              onTap: () => _begin(ntId: n.id),
            );
          },
        ),
      ),
    ]);
  }

  Widget _clubs() {
    final nations = g.nations.where((n) => n.leagueIds.isNotEmpty).toList()..sort((a, b) => a.name.compareTo(b.name));
    final n = g.nations[nation];
    final leagues = n.leagueIds.map((id) => g.comps[id]!).toList();
    final t = tier.clamp(0, math.max(0, leagues.length - 1)).toInt();
    final clubs = leagues.isEmpty
        ? <Club>[]
        : (leagues[t].participants.map((id) => g.clubs[id]).whereType<Club>().toList()
          ..sort((a, b) => b.reputation.compareTo(a.reputation)));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: nation,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Country'),
              items: [for (final x in nations) DropdownMenuItem(value: x.id, child: Text(x.name))],
              onChanged: (v) => setState(() {
                nation = v!;
                tier = 0;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: t,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Division'),
              items: [for (var i = 0; i < leagues.length; i++) DropdownMenuItem(value: i, child: Text(leagues[i].name))],
              onChanged: (v) => setState(() => tier = v!),
            ),
          ),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: clubs.length,
          itemBuilder: (c, i) {
            final cl = clubs[i];
            return ListTile(
              leading: Crest.club(cl, size: 34),
              title: Text(cl.name),
              subtitle: Text('Budget ${money(cl.transferBudget)} · ${cl.stadiumName} (${cl.capacity})'),
              trailing: Stars(cl.reputation / 20),
              onTap: () async {
                final ok = await confirm(context, cl.name,
                    'Reputation ${cl.reputation.toStringAsFixed(0)}/100\nBalance ${money(cl.balance)}\n'
                    'Transfer budget ${money(cl.transferBudget)}\nVision: ${Club.visions[cl.vision]}\n\nTake the job?',
                    ok: 'Take job');
                if (ok) _begin(clubId: cl.id);
              },
            );
          },
        ),
      ),
    ]);
  }
}

