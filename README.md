# The Old Ones: a Civilization VI game mode

**One player is an elder god sleeping beneath the sea. Everyone else has to find out before it wakes.**

The Old Ones are a separate civilization that plays from turn 1 with no city. Their units move hidden in parallel with everyone else:
under the ocean and through mountains, where no other civ can follow. Every few turns they prepare in secret. They can win three ways:

- **Shadow Cabal:** never wake. Quietly turn the world's leaders until almost all of them fall in line.
- **The Summoning:** harvest Dread from reefs, trenches, mountains and natural wonders, then complete a ritual. The world can break the ritual if it finds the site.
- **Conquest:** on the Awakening turn, R'lyeh rises, forces emerge at the sites you prepared, storms and floods hit coastal cities, and you are at war with everyone.

Everyone else plays normal Civilization VI: all victories on except Religious (off by default, because it is tedious).

> **Status: prototype, work in progress.** The design is written and the skeleton mod passes offline checks, but it has **not yet been loaded in the game**.
> Nothing here is balanced or tested. Expect rough edges. See [docs/DESIGN.md](docs/DESIGN.md).

## Features (planned and in the prototype)
- Works with **any number of human players** and with **AI civs** in the game. Turn counts and costs scale with **game speed** (Standard is the balance target).
- Multiplayer-safe: every custom action goes through the game's synced player-operation path, not UI-side state changes.
- **Data-driven lore packs:** the Cthulhu pack is a set of SQL data rows. More Old Ones can be added without touching the scripts.
- Gathering Storm recommended (the awakening catastrophe uses its disasters). Everything else works without it.
- Reuses Civilization VI's existing art. **No Firaxis assets are included in this repository.**

## Install (prototype)
1. Copy the [prototype/OldOnes](prototype/OldOnes) folder into `Documents\My Games\Sid Meier's Civilization VI\Mods\`.
2. Enable **The Old Ones (prototype)** in Additional Content -> Mods.
3. Setup: choose **The Old Ones / Cthulhu** as one player's civ, and tick **The Old Ones** in Advanced Setup.
A Steam Workshop release is planned once the prototype tests pass. See [prototype/OldOnes/README.md](prototype/OldOnes/README.md) for the in-game tests and what to send back.

## Repository layout
- `docs/DESIGN.md`: full design, research notes with sources, risks, open questions
- `prototype/OldOnes/`: the mod (modinfo, SQL, XML, Lua)
- `tools/validate.py`: offline checks (XML, SQL vs the base-game schema, Lua syntax, text tags). Downloads the public base-game schema into a git-ignored cache; nothing is copied into the repo.

## Contributing
Issues and playtest reports are welcome, especially Lua.log excerpts from the prototype tests.

## License
MIT, see [LICENSE](LICENSE). Not affiliated with or endorsed by Firaxis Games or 2K. *Sid Meier's Civilization* is a trademark of Take-Two Interactive.
Cthulhu and R'lyeh come from H. P. Lovecraft's 1928 story, which is in the public domain; this mod does not use trademarked game-line names.
