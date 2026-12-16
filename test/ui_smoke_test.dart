// Builds every main screen against a generated world and taps through tabs,
// failing on any exception or layout overflow.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:world_xi/engine/world/game_state.dart';
import 'package:world_xi/engine/world/world_generator.dart';
import 'package:world_xi/engine/world/world_sim.dart';
import 'package:world_xi/ui/app.dart';
import 'package:world_xi/ui/app_controller.dart';
import 'package:world_xi/ui/screens/career_screen.dart';
import 'package:world_xi/ui/screens/club_screen.dart';
import 'package:world_xi/ui/screens/competition_screen.dart';
import 'package:world_xi/ui/screens/editor_screen.dart';
import 'package:world_xi/ui/screens/game_shell.dart';
import 'package:world_xi/ui/screens/inbox_screen.dart';
import 'package:world_xi/ui/screens/match_screen.dart';
import 'package:world_xi/ui/screens/new_game_screen.dart';
import 'package:world_xi/ui/screens/start_screen.dart';
import 'package:world_xi/ui/screens/player_screen.dart';
import 'package:world_xi/ui/screens/settings_screen.dart';
import 'package:world_xi/ui/screens/tactics_screen.dart';
import 'package:world_xi/ui/screens/transfers_screen.dart';
import 'package:world_xi/ui/screens/tutorial_screen.dart';
import 'package:world_xi/ui/screens/world_screen.dart';
import 'package:world_xi/ui/theme.dart';

import 'support/test_world.dart';

late GameState g;
late WorldSim s;
late AppController app;

Future<void> pumpScreen(WidgetTester t, Widget w, {ThemeMode mode = ThemeMode.light}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.625;
  await t.pumpWidget(AppScope(
    controller: app,
    child: MaterialApp(
      theme: AppTheme.build(accentColors[0], Brightness.light),
      darkTheme: AppTheme.build(accentColors[0], Brightness.dark),
      themeMode: mode,
      home: w,
    ),
  ));
  await t.pump(const Duration(milliseconds: 50));
}

Future<void> tapTabs(WidgetTester t) async {
  final tabs = find.byType(Tab);
  final n = tabs.evaluate().length;
  for (var i = 0; i < n; i++) {
    await t.ensureVisible(find.byType(Tab).at(i));
    await t.pumpAndSettle();
    await t.tap(find.byType(Tab).at(i));
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(() async {
    final w = await makeWorld(seed: 11);
    g = w.$1;
    s = w.$2;
    s.simulateUntil(WorldGenerator.careerStart);
    final club = g.clubs.values.where((c) => c.leagueId >= 0 && g.comps[c.leagueId]!.tier == 1).first;
    s.careers.acceptJob(club.id);
    app = AppController()
      ..tutorialSeen = true
      ..game = g
      ..sim = s;
    // Play a few weeks so tables, reports and news have content.
    for (var i = 0; i < 70; i++) {
      s.advanceDay(userMatchesAuto: true);
    }
  });

  testWidgets('game shell tabs', (t) async {
    await pumpScreen(t, const GameShell());
    for (final l in ['Inbox', 'Squad', 'Leagues', 'More', 'Home']) {
      await t.tap(find.text(l).last);
      await t.pumpAndSettle();
      final e = t.takeException();
      if (e != null) fail('Tab $l: $e');
    }
  });

  testWidgets('dark theme home', (t) async {
    await pumpScreen(t, const GameShell(), mode: ThemeMode.dark);
  });

  testWidgets('tutorial', (t) async {
    await pumpScreen(t, TutorialScreen(onDone: () {}));
  });

  testWidgets('club screen (own)', (t) async {
    await pumpScreen(t, ClubScreen(clubId: g.manager.clubId));
    await tapTabs(t);
  });

  testWidgets('club screen (other)', (t) async {
    final other = g.clubs.keys.firstWhere((id) => id != g.manager.clubId);
    await pumpScreen(t, ClubScreen(clubId: other));
    await tapTabs(t);
  });

  testWidgets('competition screens', (t) async {
    final c = g.comps[g.clubs[g.manager.clubId]!.leagueId]!;
    await pumpScreen(t, CompetitionScreen(compId: c.id));
    await tapTabs(t);
    final cont = g.comps.values.firstWhere((c) => c.confed.isNotEmpty && c.stages.isNotEmpty && !c.national, orElse: () => c);
    await pumpScreen(t, CompetitionScreen(compId: cont.id));
    await tapTabs(t);
    await pumpScreen(t, const Scaffold(body: CompetitionsHub()));
    for (final l in ['Nations', 'Continental', 'International', 'Mine']) {
      await t.tap(find.text(l).last);
      await t.pumpAndSettle();
    }
  });

  testWidgets('player screen', (t) async {
    final own = g.squadOf(g.manager.clubId).first;
    await pumpScreen(t, PlayerScreen(playerId: own.id));
    await tapTabs(t);
    final other = g.players.values.firstWhere((p) => p.clubId >= 0 && p.clubId != g.manager.clubId);
    await pumpScreen(t, PlayerScreen(playerId: other.id));
    await tapTabs(t);
  });

  testWidgets('sandbox editors', (t) async {
    final p = g.squadOf(g.manager.clubId).first;
    await pumpScreen(t, PlayerEditorScreen(p: p));
    await t.tap(find.byIcon(Icons.add).first);
    await t.pump();
    await pumpScreen(t, ClubEditorScreen(c: g.clubs[g.manager.clubId]!));
    expect(t.takeException(), isNull);
  });

  testWidgets('tactics and training', (t) async {
    await pumpScreen(t, const TacticsScreen());
    await tapTabs(t);
    await pumpScreen(t, const TrainingScreen());
  });

  testWidgets('transfers', (t) async {
    await pumpScreen(t, const TransfersScreen());
    await tapTabs(t);
  });

  testWidgets('inbox, world, career, jobs, settings', (t) async {
    await pumpScreen(t, const Scaffold(body: InboxScreen()));
    if (g.inbox.isNotEmpty) {
      await pumpScreen(t, MessageScreen(messageId: g.inbox.last.id));
    }
    await pumpScreen(t, const WorldScreen());
    await tapTabs(t);
    await pumpScreen(t, const CareerScreen());
    await pumpScreen(t, const JobCentreScreen());
    await pumpScreen(t, const SettingsScreen());
  });

  testWidgets('match screen: pre-match, live and report', (t) async {
    final f = s.nextUserFixture()!;
    while (g.day < f.day) {
      s.advanceDay(userMatchesAuto: false);
    }
    await pumpScreen(t, MatchScreen(fixtureId: f.id));
    await t.scrollUntilVisible(find.text('2D'), 300);
    await t.tap(find.text('2D'));
    await t.pump();
    await t.scrollUntilVisible(find.text('Kick off'), 300);
    await t.pump();
    await t.tap(find.text('Kick off'));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.tap(find.text('Skip'));
    await t.pumpAndSettle();
    expect(g.fixtures[f.id]!.played, isTrue);
    final pf = g.fixtures[f.id]!;
    expect(find.text('${pf.hg} - ${pf.ag}'), findsOneWidget);
    expect(t.takeException(), isNull);
    await pumpScreen(t, MatchReportScreen(fixtureId: f.id));
  });

  testWidgets('start screen and new game wizard', (t) async {
    final fresh = AppController()..tutorialSeen = true;
    final keep = app;
    app = fresh;
    await pumpScreen(t, const StartScreen());
    expect(t.takeException(), isNull);
    await pumpScreen(t, const NewGameScreen());
    await t.runAsync(() => fresh.loadPack());
    await t.pump(const Duration(milliseconds: 100));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      final next = find.text('Next');
      if (next.evaluate().isEmpty) break;
      await t.tap(next);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    expect(find.text('Create world'), findsOneWidget);
    app = keep;
  });
}
