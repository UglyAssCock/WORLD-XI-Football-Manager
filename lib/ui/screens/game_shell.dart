import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/competition.dart';
import '../../models/misc.dart';
import '../app.dart';
import '../app_controller.dart';
import '../helpers.dart';
import '../widgets/common.dart';
import 'career_screen.dart';
import 'club_screen.dart';
import 'competition_screen.dart';
import 'inbox_screen.dart';
import 'match_screen.dart';
import 'settings_screen.dart';
import 'squad_screen.dart';
import 'tactics_screen.dart';
import 'transfers_screen.dart';
import 'world_screen.dart';

class GameShell extends StatefulWidget {
  const GameShell({super.key});
  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  int tab = 0;

  Future<void> continueGame() async {
    final app = AppScope.read(context);
    final reason = await app.continueGame();
    if (!mounted) return;
    if (reason == StopReason.userMatch) {
      final f = app.sim!.userFixtureToday();
      if (f != null) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => MatchScreen(fixtureId: f.id)));
      }
    } else if (reason == StopReason.message) {
      setState(() => tab = 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final unread = g.inbox.where((m) => !m.read).length;
    final pages = [
      HomeDashboard(onContinue: continueGame),
      const InboxScreen(),
      const SquadScreen(),
      const CompetitionsHub(),
      MoreMenu(onContinue: continueGame),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g.userClub?.name ?? g.userNation?.name ?? 'Unemployed', style: const TextStyle(fontSize: 18)),
          Text(GameDate.formatLong(g.day), style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: continueGame,
              icon: Icon(app.sim!.userFixtureToday() != null ? Icons.sports_soccer : Icons.fast_forward_rounded),
              label: Text(app.sim!.userFixtureToday() != null ? 'Match' : 'Continue'),
            ),
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.inbox_outlined)),
            selectedIcon: const Icon(Icons.inbox), label: 'Inbox'),
          const NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Squad'),
          const NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: 'Leagues'),
          const NavigationDestination(icon: Icon(Icons.apps), label: 'More'),
        ],
      ),
    );
  }
}

class HomeDashboard extends StatelessWidget {
  final VoidCallback onContinue;
  const HomeDashboard({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = app.game!;
    final s = app.sim!;
    final club = g.userClub;
    final nat = g.userIsNational;
    final team = g.userTeamId;
    final next = s.nextUserFixture();
    final recent = team < 0 ? <Fixture>[] : (g.teamFixtures(team, nat).where((f) => f.played).toList().reversed.take(5).toList());
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      if (team < 0)
        SectionCard(
          title: 'Unemployed',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Reputation ${g.manager.reputation.toStringAsFixed(0)}/100. Apply for jobs in the Job Centre or wait for clubs to approach you.'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JobCentreScreen())),
              icon: const Icon(Icons.work_outline), label: const Text('Job Centre')),
          ]),
        ),
      if (next != null)
        SectionCard(
          title: next.day == g.day ? 'Match today' : 'Next match',
          child: InkWell(
            onTap: next.day == g.day ? onContinue : null,
            child: Column(children: [
              Text('${g.comps[next.compId]?.name ?? ''} · ${GameDate.formatLong(next.day)}',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Column(children: [
                  teamCrest(g, next.home, nat, size: 48),
                  const SizedBox(height: 6),
                  Text(g.teamName(next.home, nat), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ])),
                Text(next.neutral ? 'N' : 'vs', style: TextStyle(fontSize: 20, color: cs.outline)),
                Expanded(child: Column(children: [
                  teamCrest(g, next.away, nat, size: 48),
                  const SizedBox(height: 6),
                  Text(g.teamName(next.away, nat), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ])),
              ]),
              if (next.day == g.day) ...[
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: onContinue, icon: const Icon(Icons.sports_soccer), label: const Text('Go to match')),
              ],
            ]),
          ),
        ),
      if (club != null) _boardCard(context, g, club),
      if (club != null) _tableSnippet(context, g, club.leagueId, club.id),
      if (recent.isNotEmpty)
        SectionCard(
          title: 'Recent results',
          child: Column(children: [
            for (final f in recent)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: FormPill(f.resultFor(team)),
                title: Text(g.fixtureLine(f)),
                subtitle: Text('${g.comps[f.compId]?.name ?? ''} · ${GameDate.short(f.day)}'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MatchReportScreen(fixtureId: f.id))),
              ),
          ]),
        ),
      SectionCard(
        title: 'Latest news',
        child: Column(children: [
          for (final n in g.news.take(5))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.article_outlined),
              title: Text(n.headline),
              subtitle: Text(GameDate.short(n.day)),
            ),
          if (g.news.isEmpty) const Text('No news yet.'),
        ]),
      ),
    ]);
  }

  Widget _boardCard(BuildContext context, dynamic g, dynamic club) {
    final conf = club.boardConfidence as double;
    return SectionCard(
      title: 'Club status',
      child: Column(children: [
        Row(children: [
          const Expanded(child: Text('Board confidence')),
          Text('${conf.round()}%', style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        Bar(conf / 100, color: conf > 60 ? Colors.green : (conf > 35 ? Colors.orange : Colors.red)),
        const SizedBox(height: 10),
        Row(children: [
          const Expanded(child: Text('Supporters')),
          Text('${(club.fanSatisfaction as double).round()}%', style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        Bar((club.fanSatisfaction as double) / 100),
        const SizedBox(height: 10),
        KV('Balance', money(club.balance)),
        KV('Transfer budget', money(club.transferBudget)),
        KV('League objective', '${ordinal(club.targetPosition)} or better'),
      ]),
    );
  }

  Widget _tableSnippet(BuildContext context, dynamic g, int leagueId, int clubId) {
    final c = g.comps[leagueId] as Competition?;
    if (c == null || c.stages.isEmpty) return const SizedBox.shrink();
    final rows = AppScope.of(context).sim!.ce.sorted(c, c.stages.first.groups.first);
    final idx = rows.indexWhere((r) => r.team == clubId);
    final from = (idx - 2).clamp(0, (rows.length - 5).clamp(0, rows.length));
    final view = rows.skip(from).take(5).toList();
    return SectionCard(
      title: c.name,
      trailing: TextButton(onPressed: () => openCompetition(context, c.id), child: const Text('Full table')),
      child: Column(children: [
        for (var i = 0; i < view.length; i++)
          Container(
            color: view[i].team == clubId ? Theme.of(context).colorScheme.primaryContainer : null,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(children: [
              SizedBox(width: 26, child: Text('${from + i + 1}')),
              Expanded(child: Text(g.clubs[view[i].team]?.name ?? '?', overflow: TextOverflow.ellipsis)),
              SizedBox(width: 30, child: Text('${view[i].p}', textAlign: TextAlign.end)),
              SizedBox(width: 36, child: Text('${view[i].gd}', textAlign: TextAlign.end)),
              SizedBox(width: 36, child: Text('${view[i].pts - view[i].deduction}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
      ]),
    );
  }
}

class MoreMenu extends StatelessWidget {
  final VoidCallback onContinue;
  const MoreMenu({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    final g = gameOf(context);
    final hasClub = g.userClub != null;
    final items = <(IconData, String, Widget Function())>[
      if (hasClub) (Icons.dashboard_customize_outlined, 'Tactics', () => const TacticsScreen()),
      if (hasClub) (Icons.fitness_center, 'Training', () => const TrainingScreen()),
      if (hasClub) (Icons.swap_horiz, 'Transfers', () => const TransfersScreen()),
      if (hasClub) (Icons.stadium_outlined, 'My club', () => ClubScreen(clubId: g.manager.clubId)),
      if (g.manager.nationalTeamId >= 0) (Icons.flag_outlined, 'National team', () => const NationalTeamScreen()),
      (Icons.work_outline, 'Job centre', () => const JobCentreScreen()),
      (Icons.person_outline, 'My career', () => const CareerScreen()),
      (Icons.public, 'World', () => const WorldScreen()),
      (Icons.settings_outlined, 'Settings', () => const SettingsScreen()),
    ];
    return GridView.count(
      crossAxisCount: 3,
      padding: const EdgeInsets.all(12),
      children: [
        for (final (icon, label, page) in items)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 30, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Label for message categories.
String msgCatLabel(MsgCat c) => c.label;
