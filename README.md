# World XI Football Manager

An Android-first football management game written in Flutter. You manage clubs
and national teams in a simulated football world that covers all 211 FIFA
member associations, with domestic league pyramids, cups, continental club
competitions, a world club competition and international tournaments, all
running side by side, season after season.

The game ships with an **original, generated database** ("World XI Open
World"). It contains no copied proprietary data: club and player names are
generated, and there are no real crests, kits or photos. See
[docs/LICENSING.md](docs/LICENSING.md) for exactly what is and is not real.

## Status: what is in this build

Everything listed here exists in the code and is exercised by the automated
tests (see "Tests" below).

**World and competitions**
- 211 nations in 6 confederations; league pyramids for 130+ divisions defined
  in the data pack, generated pyramids for all other nations.
- Three database sizes (compact, standard, large) that control how many
  divisions are simulated; a fictional-names option.
- Leagues with configurable clubs, rounds, promotion, promotion play-offs,
  relegation, relegation play-offs, points deductions and foreign-player limits.
- Domestic cups with byes and seeded draws, super cups.
- Continental club competitions for UEFA, CONMEBOL, CONCACAF, CAF, AFC and OFC:
  qualifying rounds, Swiss-style league phase, group stages, two-legged
  knockouts, extra time, penalties, continental super cups, a world club
  competition, coefficients that decide entry slots, and full history.
- International football: World Cup and confederation championships with
  qualifiers, finals with groups and best third-placed teams, friendlies in
  international windows, Elo-style national ratings.

**Management**
- Manager creation (name, nationality, licence, playing career, attribute
  points), difficulty levels, eight game modes: Career, Unemployed, National
  Team, Create-a-Club, Custom Database, Challenge (7 scenarios), Historical
  "what-if", Sandbox (no sackings, in-game player/club editor).
- Job centre with applications, job offers, sackings, resignations, contract
  renewals, national team jobs (alongside or instead of a club job).
- Squad, reserves, youth and loans; player profiles with 53 attributes
  (masked until scouted), positions and familiarity, morale, condition,
  injuries, suspensions, career history, transfer history.
- Tactics: 11 preset formations plus custom formations, style presets,
  team instructions (mentality, tempo, width, passing, pressing, defensive
  line, offside trap, counter-press and more), roles, duties and player
  instructions per slot, set-piece routines and takers, captains.
- Training schedules, intensity, individual focus and position retraining.
- Transfers: bids, counter-offers, loans with options/obligations,
  installments, sell-on clauses, add-ons, swaps, release clauses, free agents,
  contract negotiation (wage, length, bonuses, role, release clause),
  AI clubs buying and selling all through the year in their windows.
- Scouting assignments and reports, shortlist.
- Finances: matchday, season tickets, broadcasting, sponsorship, merchandise,
  prize money, wages, staff, facilities, debt and interest, monthly reports,
  financial fair play warnings, transfer embargoes, administration.
- Facilities and stadium projects, staff hiring and dismissal, youth intake.
- Board confidence and objectives, supporters, dressing room, press
  conferences, team meetings, trophies, records, legends, hall of fame,
  awards (player/young player/goalkeeper/manager of the year, league awards,
  golden boot, player of the month).

**Matches**
- A tick-based match engine (about 20 seconds per tick) with possession,
  build-up, through balls, crosses, set pieces, shots with expected goals,
  goalkeepers, blocks, fouls, cards, injuries, VAR checks, offsides, fatigue,
  weather, pitch condition, home advantage and in-game AI management.
- Four ways to follow your matches: instant result, text commentary,
  tactical (live stats) and a 2D pitch view. Substitutions, touchline
  instructions and team talks before the match and at half-time.
- Every other match in the world is played with a calibrated statistical
  simulation; you choose the detail level in Settings.
- Match reports with statistics, ratings and man of the match.

**App**
- Theme selector: System Default (تلقائي حسب النظام) / Light (فاتح) /
  Dark (داكن), plus eight accent colours.
- First-launch tutorial (skip / replay from Settings).
- Exit confirmation on the main screen ("هل تريد الخروج من التطبيق؟" with
  stay / exit), autosave before leaving.
- Settings tile "تقييم التطبيق" that opens the app's Google Play page.
- Saves: multiple named slots in SQLite, checksummed and compressed, written
  in one transaction with the previous version kept as a backup; automatic
  recovery from the backup; autosave every N days; save-format versioning.
- Database packs: import a JSON pack in Settings, validated before use.

## Honest limitations

- The bundled database is generated. It is not a real-world database and
  does not pretend to be one. Real data can be imported as a pack where you
  have the rights to it (see [docs/DATABASE.md](docs/DATABASE.md)).
- Lower divisions that are regionalised in reality are modelled as single
  national divisions.
- There is no online play, no audio and no 3D match view.
- English is the only interface language apart from the Arabic strings named
  above.
- Simulation speed depends on the device: on a desktop CPU one game year of
  the compact world takes about 30 seconds; expect several times that on a
  mid-range phone. The larger database sizes are slower again.
- The app is debug-signed. Publishing to Google Play needs your own upload
  key and a review of the trademark notes in docs/LICENSING.md.

## Build

Requirements: Flutter 3.50 or newer, Android SDK (compileSdk 36, minSdk 24),
Java 17.

```bash
flutter pub get
flutter analyze
flutter test                      # unit, simulation and widget tests
flutter build apk --release       # build/app/outputs/flutter-apk/app-release.apk
```

To sign for Play, create `android/key.properties` and a release
`signingConfig` in `android/app/build.gradle.kts` (see the Flutter
documentation on app signing). The Play listing id used by the rating tile is
`com.worldxi.world_xi`; change it in `lib/ui/screens/settings_screen.dart` if
you publish under another id.

## Tests

| File | What it covers |
| --- | --- |
| `test/engine_test.dart` | data pack validation, RNG and dates, world generation and determinism, fictional mode, match engine determinism and calibration (goals, home advantage, draws, shots), knockout resolution, interactive match (half-time, subs, team talks), quick-sim calibration, league table integrity, fixture lists, transfers, asking prices, development, injuries, save codec (round trip, corruption detection), save store (atomic writes, backup recovery, rename, delete), a full season (champions, cups, continental winners, promotion and relegation), careers, Create-a-Club |
| `test/ui_smoke_test.dart` | builds every screen (light and dark), taps through all tabs, plays a live match in the 2D view to the report, runs the new-game wizard, sandbox editors |
| `test/long_run_test.dart` | simulates six seasons of the whole world and checks population, finances, competitions and save/load stay sound |
| `test/smoke_test.dart` | 18-month simulation with timing output |

The long-run test takes a few minutes; run it on its own with
`flutter test test/long_run_test.dart`.

## Documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the code is organised.
- [docs/DATABASE.md](docs/DATABASE.md): data pack format, import and validation.
- [docs/LICENSING.md](docs/LICENSING.md): data sources and licensing rules.
