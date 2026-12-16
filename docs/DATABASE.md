# Database packs

The game world is generated from a **data pack**: nations, league pyramids,
cups, club and national-team competitions and name pools. The generator
turns a pack into clubs, players, staff and fixtures using a seed, so the
same pack and seed always give the same world.

## The built-in pack ("World XI Open World")

Text files in `assets/db/open_world/`, one record per line, fields separated
by `|`, lines starting with `#` are comments. Every file documents its own
columns in its header.

| File | Contents |
| --- | --- |
| `nations.txt` | `CODE|Name|Confederation|ClubLeagueStrength|NationalTeamStrength|NamePools|SeasonStartMonth|Cities` for all 211 FIFA member associations. `NamePools` is `pool` or weighted `pool:70,pool:30`. `SeasonStartMonth` below 7 means a calendar-year season. |
| `leagues.txt` | `CODE|Tier|Name|Clubs|Legs|AutoPromoted|PlayoffTeams|Relegated|RelegationPlayoff|ExtendedOnly|ForeignLimit|Reputation`. Nations without entries get a pyramid generated from their strength. `ExtendedOnly=1` divisions are only simulated with the large database. |
| `cups.txt` | `CODE|Cup name|Super cup name|Tiers included (0 = all)`. |
| `competitions.txt` | `CLUB` (continental club competitions: slot bands by nation coefficient rank, protected direct entrants, format `swiss`/`groups`/`knockout`), `SUPER` (continental super cups), `WORLDCLUB` and `NATION` (international tournaments: period, first year, finals size, qualification `groups`/`elo`/`invite`, slots per confederation). |
| `names.txt` | `pool|first names|last names` used to generate people. |

Strength and reputation values are original game-balance estimates, not
official rankings.

## JSON packs (import in the app)

Settings → Database → Import database pack. Paste the JSON. The pack is
applied **on top of** the built-in pack, validated, and only accepted when
it has no errors; the list of problems is shown otherwise. Imported packs
take effect for new games; existing saves keep the world they were created
with. "Copy current pack" puts the active pack on the clipboard as JSON so
you can edit it elsewhere; "Remove imported pack" restores the built-in data.

```json
{
  "format": "worldxi-pack",
  "formatVersion": 1,
  "id": "my-pack",
  "name": "My league pack",
  "version": "1.0",
  "license": "CC BY 4.0 – my own data",
  "names": { "xx": { "first": ["Ana", "Bo"], "last": ["Example", "Sample"] } },
  "nations": [
    { "code": "ENG", "name": "England", "confed": "UEFA", "strength": 95,
      "nt": 88, "pools": "en", "month": 8, "cities": ["London", "Leeds"] }
  ],
  "leagues": [
    { "code": "ENG", "tier": 1, "name": "Top Division", "clubs": 20, "legs": 2,
      "autoPromoted": 0, "playoffTeams": 0, "relegated": 3,
      "relegationPlayoff": false, "extended": false, "foreignLimit": -1,
      "reputation": 95 }
  ],
  "clubs": [
    { "name": "Example Town FC", "nation": "ENG", "city": "Example Town",
      "tier": 1, "reputation": 70, "stadium": "Example Park",
      "capacity": 30000, "founded": 1890, "color1": 4294198070, "color2": 4294967295 }
  ],
  "players": [
    { "first": "Sam", "last": "Example", "nation": "ENG", "club": "Example Town FC",
      "position": "ST", "birthYear": 2001, "ca": 140, "pa": 155,
      "attributes": { "finishing": 16, "pace": 15 } }
  ]
}
```

Rules:

- A nation in `nations` replaces the built-in nation with the same code.
- If a pack lists any league for a nation, **all** of that nation's built-in
  leagues are replaced, so list the whole pyramid. Tiers must run 1, 2, 3…
  without gaps.
- `clubs` are placed in their division first; the generator fills any
  remaining places with generated clubs. Players listed for a club are added
  to its squad; squads are completed with generated players. Missing
  attributes are generated around the given `ca`.
- Values are range-checked: strengths and reputations 0–100, abilities
  1–200, attributes 1–20, 4–40 clubs per division, no division may promote
  and relegate more clubs than it has.
- `formatVersion` newer than the app supports is rejected.

## Saves and versioning

Saves store the generated world, not the pack, so a save never changes when
the pack changes. Each save records its format version; older formats are
migrated on load (`SaveCodec.migrate`), newer ones are refused rather than
misread. See ARCHITECTURE.md for the save file layout.
