# The Old Ones (Civ VI Mod) — Code Review Guide

## Repo & Branch to Review

- **Repository:** https://github.com/dsledge1/civ6-the-old-ones (public, MIT)
- **Active branch:** `holiday-sprint/v03-playable-slice` (v0.7.0, built on `23cdbc1`)
- **Branch rules:** Please open PRs or leave review comments against `holiday-sprint/v03-playable-slice` (do not target or push to `main`, and leave `design/v2` / PR #1 untouched).
- **Current focus:** Make the core Cthulhu experience rock-solid, bug-free, and fun in live Civ VI (including Steam multiplayer) before adding any more leaders.

## What the Mod Does

An asymmetric Civilization VI (Gathering Storm) game mode where one human player plays **The Old Ones** from Turn 1 with no normal city—starting from a hidden **Sunken R'lyeh** naval lair with a hidden **Deep One** and **Cultist**. Pre-Awakening, units traverse ocean and mountains, ignore Zone of Control, stay out of normal diplomacy/envoys, harvest **Whispers** and **Dread**, infiltrate cities, build **Sway** with rival leaders, prepare coastal **Emergence Sites**, and trigger escalating global **Omens**. At Turn 200 (default), the **3-Stage Awakening Crisis** triggers: R'lyeh surfaces, waves of Spawn erupt at prepared sites, permanent war begins, and the Old Ones race rivals across 5 data-driven victory paths (Shadow Cabal, Summoning Ritual, Conquest, Sunken Age, The Dreaming). Lore packs are data-driven SQL (Cthulhu is the primary live-tested pack; Hastur, Nyarlathotep, and Yog-Sothoth are also defined).

## Codebase Map (~6,582 lines)

- **Gameplay Lua (`prototype/OldOnes/Scripts/`):**
  - `OldOnes_Gameplay.lua` (1,775 lines) — core state machine, lair survival without a city, Whispers/Dread economy, `GameEvents` handlers (`OldOnes_DoPrep`, `OldOnes_Ping`, `OldOnes_Investigate`, `OldOnes_SanityPurge`, `OldOnes_SealRift`), pre-Awakening Envoy/damage cleanup, 3-Stage Awakening Crisis, and 5 Dynamic World Reaction Events.
  - `OldOnes_Omens.lua` (302 lines) — 78 escalating omens across 4 tiers.
  - `OldOnes_AIBoss.lua` (235), `OldOnes_Crises.lua` (184), `OldOnes_SecretCultist.lua` (140), `OldOnes_Endgame.lua` (120) — optional AI Boss, mid-game crises, Secret Cultist traitor mode, and post-Awakening sanity collapse.
- **UI (`prototype/OldOnes/UI/`):**
  - `OldOnes_PrepPanel.lua` (371) & `OldOnes_PrepPanel.xml` (107) — HUD-reparented Prep Panel (`[Actions]` | `[Network & Sway]` tabs), network-safe `UI.RequestPlayerOperation(..., PlayerOperations.EXECUTE_SCRIPT, params)` dispatch, dismissible `OmenBanner`, and pre-Awakening diplomacy popup suppression.
- **SQL, Text & Manifest (`prototype/OldOnes/`):**
  - `Data/OldOnes_LorePackSchema.sql` (249), `Data/LorePack_Cthulhu.sql` (119) + 3 other lore packs, `Data/OldOnes_Units.sql` (95), `Data/OldOnes_Civ.sql` (77), `Data/OldOnes_Promotions.sql` (68 — custom 7-promotion `PROMOTION_CLASS_OLDONES_DEEP` tree), `Text/OldOnes_Text.xml` (543), `OldOnes.modinfo`, plus 46 `.dds` and 12 `.wav` assets.
- **Offline Test & Validation Suite (`tools/`):**
  - `python3 tools/validate.py` — manifest, SQL vs. Civ VI schema, 469/469 `en_US` text tags, asset integrity, and live-playtest regression checks.
  - `python3 tools/run_lua_tests.py` — 19 suites, 110/110 passing.
  - `python3 tools/run_mp_fuzz_tests.py` — 160-campaign multiplayer determinism & Save→Reload fuzz harness (7,040 turn hashes, 0 desyncs).

## Live Civ VI Test Status

- **Verified live (v0.6.1–v0.6.2):** Mod loads with 0 SQL/Lua errors; Create Game portrait & icons render; Turn-1 Coast + Ocean movement works; Prep Panel renders, hides/shows cleanly, and `Call a Deep One` executes via `EXECUTE_SCRIPT`; Omen banner fires; Zone of Control is ignored; pre-Awakening Barbarian damage heals back to full.
- **New in v0.7.0 (`23cdbc1`, passes offline tests, not yet live-tested):**
  1. `LoadScreen` 1920×1080 `BackgroundImage` fix for Dawn of Man top-line clipping.
  2. `[Actions]` | `[Network & Sway]` tab, per-civ Sway/Infiltration readout, action feedback toast, and invalid-target Whisper guard.
  3. Placed City-State Envoy subtraction (`ChangeTokensReceived` / `RemoveTokens`).
  4. Best-effort Barbarian peace call (`Players[63]:GetDiplomacy():MakePeace`).
  5. Custom `PROMOTION_CLASS_OLDONES_DEEP` 7-promotion tree replacing Scout promotions.
  6. 3-Stage Awakening Crisis and 5 Dynamic World Reaction Events.
- **Not yet live-tested:** 2-PC Steam multiplayer sync and full Turn-200 Awakening playthrough.

## Known Civ VI Engine Constraints

- `MODIFIER_PLAYER_UNIT_ADJUST_HIDDEN_VISIBILITY` is still revealed at 1-tile adjacency in Civ VI's C++ DLL, and Barbarian (Player 63) hostility is hardcoded.
- `HasMet` fires in C++ when a unit reveals another civ's unit/territory, and Gameplay Lua exposes no `Unmeet` API.
- Clicking Cthulhu's top-right leader icon falls back to Cleopatra's 3D model behind Cthulhu's 2D art until a `.dep`/`.blp` package is cooked with the Windows Civ VI Development Tools.

## Highest-Value Review Areas

1. **Real Civ VI API vs. mocked test harness:** Our offline Lua tests mock the Civ VI engine, so real-engine API mismatches are the #1 bug source (for example, `PlayerOperations.PARAM_MOD` was `nil` in live Civ VI). Please scrutinize v0.7.0's Civ VI API calls—especially `GetInfluence():ChangeTokensReceived` / `RemoveTokens`, `Players[63]:GetDiplomacy():MakePeace`, `DiplomacyManager.CloseSession`, `LoadScreen` `BackgroundImage` names, and every `ModifierType`/`Name`/`Value` in `OldOnes_Promotions.sql` and `OldOnes_Units.sql`.
2. **Multiplayer determinism & Save→Reload safety (`OldOnes_Gameplay.lua`):** Check `Game.SetProperty`/`GetProperty` serialization, any non-deterministic `pairs()` iteration over player/city/plot tables, `EXECUTE_SCRIPT` payload validation, and mid-game save/load state restoration.
3. **Gameplay ↔ UI contract & HUD performance (`OldOnes_PrepPanel.lua`):** Verify every `OO_*` property key matches between Gameplay and UI, check edge cases when clicking Prep buttons with no unit/city selected, and check whether `Refresh()` on `GameCoreEventPublishComplete` does unnecessary work every frame.
4. **`OldOnes_Gameplay.lua` maintainability & silent failures:** At 1,775 lines, audit for overly broad `pcall` blocks that could silently swallow real bugs, duplicated helpers, or subtle interactions between `OldOnes_Gameplay.lua` and the 5 side scripts.
5. **Pre-Awakening stealth & diplomacy isolation:** Any cleaner Civ VI-native SQL/Lua patterns to prevent Barbarian targeting, City-State first-meet Envoys, or premature major-civ contact.
