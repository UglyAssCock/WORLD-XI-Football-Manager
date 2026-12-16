# Architecture

```
assets/db/open_world/*.txt  ──►  WorldPack (lib/data)  ◄── JSON pack overlay
                                      │
                                      ▼
                         WorldGenerator (seeded)  ──►  GameState
                                                          │
                     WorldSim.advanceDay() drives every system, one day at a time
     ┌──────────────┬──────────────┬─────────────┬──────────────┬──────────────┐
 SeasonManager  International   MatchEngine /   ClubOps,       Careers, Awards,
 (domestic +    Manager         QuickSim        Transfers,     NationalTeams,
 continental)   (tournaments)                   Development,   Medical
                                                Economy
                                                          │
                                   SaveCodec ─► SaveStore (SQLite, chunked, backup)
                                                          │
                          AppController (ChangeNotifier) ─► Flutter UI (lib/ui)
```

## Layers

- `lib/core`: date arithmetic (days since 2000-01-01), deterministic RNG
  (`Rng`, `Rng.derive(seed, a, b, c)` for independent reproducible streams),
  money/ordinal formatting.
- `lib/models`: plain data classes with compact JSON: nations, clubs,
  competitions (stages, groups, ties, fixtures), players (53 attributes,
  position familiarity, contracts, loans, injuries, stats, history), staff,
  manager, messages, news, offers, tactics.
- `lib/data/world_pack.dart`: reads the text database, validates it, applies
  JSON overlays (see DATABASE.md).
- `lib/engine/world`: `WorldGenerator` builds the world from a pack and a
  seed; `GameState` holds everything plus indexes; `WorldSim` is the daily
  loop and the glue between systems.
- `lib/engine/competition`: `CompetitionEngine` (round robins, Swiss
  pairings, group and knockout draws, tables and tie-breakers, aggregates),
  `SeasonManager` (league seasons, cups, promotion/relegation/play-offs,
  continental qualification and editions, coefficients, world club events),
  `InternationalManager` (qualifiers, finals, friendlies, ratings).
- `lib/engine/match`: `MatchEngine` (tick-based, about 20 s per tick, with
  events, frames for the 2D view, xG, cards, injuries, VAR, substitutions,
  team talks and in-match AI), `QuickSim` (calibrated Poisson model for
  background matches), `Selector` (picks line-ups and benches).
- `lib/engine/systems`: economy and finances, transfers and contracts,
  player development and retirement, injuries, national team selection,
  careers (jobs, sackings, press, challenges), awards.
- `lib/persistence`: `SaveCodec` (JSON → gzip with a `WXI1` header and CRC32,
  validation and repair of dangling references, version migration) and
  `SaveStore` (SQLite via sqflite; saves split into 512 KB chunks, written in
  one transaction, previous version kept as `<slot>~bak`, reads verified and
  recovered from the backup).
- `lib/ui`: `AppController` (preferences, saves, world generation and
  loading in background isolates, the Continue loop), `app.dart` (theme,
  exit guard, tutorial gate), screens and widgets.

## Simulation levels

Settings → Simulation detail chooses how matches outside your own are
played: level 1 uses the quick model everywhere, level 2 adds the full engine
for your league, level 3 for every top division. Your own matches always use
the full engine. All levels are deterministic for a given save.

## Determinism

Every random decision draws from `Rng.derive(seed, day, a, b)` so the same
save advanced the same way gives the same results, and tests can reproduce
any season. The match engine works on copies of tactics so in-match changes
never leak into stored club tactics.

## Calendar

The world starts on 1 January 2026 and is simulated to 1 July 2026 before
the career begins. Each nation's season starts in its configured month;
calendar-year leagues (Brazil, Japan, USA, …) and August–May leagues run side
by side. International windows (March, June, September, October, November)
pause club fixtures; clashes are resolved by competition priority.
