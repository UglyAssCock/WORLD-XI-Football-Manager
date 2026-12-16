import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';
import '../engine/world/game_state.dart';
import '../models/competition.dart';
import '../models/people.dart';
import 'app.dart';
import 'screens/club_screen.dart';
import 'screens/competition_screen.dart';
import 'screens/player_screen.dart';

/// Convenience access for screens.
extension GameX on GameState {
  int get userTeamId => manager.clubId >= 0 ? manager.clubId : manager.nationalTeamId;
  bool get userIsNational => manager.clubId < 0 && manager.nationalTeamId >= 0;

  List<Fixture> teamFixtures(int team, bool national) {
    final l = fixtures.values.where((f) {
      final c = comps[f.compId];
      return c != null && c.national == national && f.involves(team);
    }).toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    return l;
  }

  String fixtureLine(Fixture f) {
    final c = comps[f.compId];
    final nat = c?.national ?? false;
    final score = f.played ? '${f.hg}-${f.ag}' : 'v';
    var extra = '';
    if (f.pensH >= 0) extra = ' (${f.pensH}-${f.pensA} pens)';
    if (f.extraTime && f.pensH < 0) extra = ' (aet)';
    return '${teamName(f.home, nat)} $score ${teamName(f.away, nat)}$extra';
  }

  String compLabel(Competition c) => '${c.name} ${GameDate.seasonLabel(c.season, c.calendarYear)}';
}

Color kitColor(GameState g, Player p) {
  final c = g.clubs[p.clubId];
  return c == null ? Colors.blueGrey : Color(c.color1);
}

void openPlayer(BuildContext context, int id) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(playerId: id)));
}

void openClub(BuildContext context, int id) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => ClubScreen(clubId: id)));
}

void openCompetition(BuildContext context, int id) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => CompetitionScreen(compId: id)));
}

GameState gameOf(BuildContext context) => AppScope.of(context).game!;

/// Text with an age suffix for players.
String playerAgePos(GameState g, Player p) => '${p.positionsLabel()} · ${p.age(g.day)} yrs';
