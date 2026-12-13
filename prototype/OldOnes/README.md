# The Old Ones: prototype mod (UNTESTED)

Status: **written and checked offline on a Linux machine. It has never been loaded in Civ VI.** `python3 tools/validate.py` confirms
well-formed XML, real base-game table and column names for the gameplay SQL, Lua syntax, modinfo file references, and localization tags.
It cannot confirm engine behaviour. Lines marked `TO VERIFY` in the code use API names or arguments that no source confirmed.

## Risks this prototype is meant to answer
| Risk | Question | Approach | Confidence before testing |
|---|---|---|---|
| A. Hidden lair | Can a player with no city stay alive all game? | Hidden, immobile, sea-domain lair unit with `FoundCity=1` (fallback A2: patch the defeat rule) | Medium-high |
| B. Stealth + deep movement | Can Old Ones units move unseen through ocean and mountains? | Base stealth modifier; land units lose reveal-stealth; valid-terrain modifiers (fallback M2) | Stealth high; mountains medium; "nobody can detect" low (adjacent units and naval reveal units still can) |
| C. Multiplayer-safe UI | Can a custom button change state without desyncs? | `UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, {OnStart=...})` -> `GameEvents.*` | Medium-high |
| E. Speed and AI | Do speed scaling, AI civs and the engine's first-meet behave? | `GameSpeeds.CostMultiplier` scaling; test with AI civs | Medium |

## Install
1. Copy the `OldOnes` folder to `Documents\My Games\Sid Meier's Civilization VI\Mods\OldOnes`. For multiplayer, every player needs the identical folder.
2. Turn on logging in `Documents\My Games\Sid Meier's Civilization VI\AppOptions.txt`: `EnableTuner 1` and `LoggingEnabled 1`. Logs go to the `Logs` folder next to it: `Lua.log` has every `[OldOnes]` line;
   `Database.log` and `Modding.log` show SQL and load errors.
3. Civ VI -> Additional Content -> Mods -> enable **The Old Ones (prototype)**.
4. Create Game -> choose **The Old Ones / Cthulhu** for yourself. In Advanced Setup tick **The Old Ones**, leave the path options on, and keep **Disable Religious victory** on.
   Set **Awakening Turn** to 10 for quick tests. Small map, 2 AI civs, Standard speed.

If the game will not start or the civ is missing: Database.log and Modding.log have the one-line error. That is a data fix.

## Recommended setup (for players)
- Gathering Storm ruleset recommended (the awakening catastrophe needs it; everything else works without it).
- Exactly one player picks Cthulhu. Do not leave an AI slot on Random: it could roll the Old Ones.
- Religious victory should be unticked (the mod unticks it by default; if your setup screen still shows it, untick it).
- Everyone needs the same mod version and ruleset.

## Test A: hidden lair and non-elimination
Play 3 turns.
- Pass: turn 1 Lua.log shows `Lair placed at x y` and `Removing starting unit UNIT_SETTLER` (and the warrior). Each turn shows `ALIVE CHECK alive=true cities=0 lair=true`. You are still in the game on turn 3.
- Fail: defeat screen or `alive=false`. Then **test A2**: uncomment the `OldOnes_DefeatFallback` block in `OldOnes.modinfo` (it also needs a Lua line granting `TECH_OLDONES_MARK`; open an issue).
- Also note whether an AI unit parked next to the lair attacks it.

## Test B: stealth and deep movement
- **B1 stealth** (hotseat, or a second PC): a second human, or an AI Scout, 2+ tiles away. Pass: they do not see your Deep One. An *adjacent* unit revealing it is expected.
- **M1 mountains:** move the Deep One onto a mountain. Pass: the path preview allows it. Fail: then **test M2**: uncomment the `OldOnes_MountainsFallback` block and retry; pass if the Deep One can enter and a normal Warrior can't.
- **Ocean:** move the Deep One into deep ocean on turn 1-5 with no tech. Pass: it can.

## Test C: multiplayer-safe UI action (2 PCs, LAN or Steam)
- Both players press **Ping (MP sync test)** on different turns. Pass: the same count on both PCs and identical `PING from player N count=K roll=R` lines in both Lua.logs, no out-of-sync message after 10+ turns.
- Old Ones player presses **Send Dreams** when a Whisper is available (first at turn 5). Pass: Dread rises on the panel; both logs show `DoPrep applied PREP_CTHULHU_DREAMS`.

## Test D: awakening
With **Awakening Turn** 10: mark a site (needs 2 Whispers and a unit on water) before turn 10. On turn 10 Lua.log should show emergence, the unit upgrade, the terrain change and city, war on everyone, and (with Gathering Storm) the catastrophe. Each step logs `ok=true/false`. Every `false` is a `TO VERIFY` API.

## Test E: speed scaling and AI civs
- Run the same setup at **Online** and **Standard**. The load line prints `speed% = 50` / `100` and `awaken turn = ...`. Pass: Online awakens at half the Standard turn, and Whisper cadence log lines show `every 3 turns` vs `every 5 turns`.
- With AI civs: record what happens at the first **Sighting** (`SIGHTING:` line): does an AI greeting, delegation or denounce appear? Does Lua.log show `ISOLATION` problems?
- After awakening, check the AI civs are at war with you and that they attack Spawn.
- Setup screen: is Religious victory unticked by default?
- Optional console check: does Culture or Domination victory still work with a hidden Old Ones? (design risk R12)

## Test F: AI-controlled Old Ones (boss mode)
Give the Old Ones civ to an AI slot. Lua.log should say `Autopilot stub will spend Whispers` and Whispers should be spent automatically; the awakening happens at the scheduled turn.

## Test G: Dread and Cabal logs
- Move a Deep One onto ocean, a reef, a mountain: Lua.log shows `Dread +N (harvest)`.
- Recruit a Cultist, walk it next to a foreign city, press **Infiltrate a City**: log shows `INFILTRATE ... influence -> 1` and later `Dread +N (tithe ...)`; every turn `Sway civ N = ...`.
- As a second human, select your own city and press **Investigate selected city**: log shows `INVESTIGATE:`.

## Files
- `OldOnes.modinfo`: load order, criteria, fallbacks (commented out)
- `Config/OldOnes_Config.sql`: setup-screen civ and options
- `Data/OldOnes_LorePackSchema.sql`, `Data/LorePack_Cthulhu.sql`: data-driven lore pack (win-path thresholds, options, harvest sources)
- `Data/OldOnes_Civ.sql`, `Data/OldOnes_Units.sql`: civ, leader, units, stealth and deep-movement abilities
- `Data/OldOnes_StealthRules.sql`: mode-only, land units lose reveal-stealth
- `Data/OldOnes_NoReligiousVictory.sql`: optional rule
- `Data/OldOnes_MountainsFallback.sql`, `Data/OldOnes_DefeatFallback.sql`: fallbacks M2 / A2
- `Scripts/OldOnes_Gameplay.lua`: all game-state logic (synced)
- `UI/OldOnes_PrepPanel.xml/.lua`: the panel (local only; sends requests)

Known gaps: no unit art yet (new unit types may render without a model until an artdef points at base assets), no leader art, scoreboard and diplomacy-ribbon hiding not done,
custom Victories rows not done (victories are only logged), Sway-tier modifiers and Vigilance not done.
