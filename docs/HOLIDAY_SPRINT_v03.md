# The Old Ones — v0.3 Holiday Sprint Vertical Slice

Branch: `holiday-sprint/v03-playable-slice` (branched from `design/v2`; `design/v2` and `main` remain untouched).

This branch builds a full offline-tested vertical slice on top of the v0.2 design: five data-driven Old Ones win conditions, a 4-tier / 30-omen data-driven Omens engine, multi-wave Awakening catastrophes, concrete Risk R12 mitigation, an expanded schema/SQL/XML/Lua validator, a 43-assertion offline Lua test suite (including a 60-turn 2-client deterministic multiplayer sync test), and a 7,500-game Monte Carlo balance simulator.

---

## 1. Five Data-Driven Win Conditions (`OldOnes_WinConditions`)

All five win conditions are registered per lore pack in `Data/OldOnes_LorePackSchema.sql` (`OldOnes_WinConditions`) and `Data/LorePack_Cthulhu.sql`, with matching setup toggles in `Config/OldOnes_Config.sql` and `Victories` rows in `Data/OldOnes_R12_VictoryFix.sql`. Future lore packs (e.g., Nyarlathotep, Dagon, Hastur) can enable, disable, or re-weight any subset purely in SQL without touching Lua.

| # | Win Condition | Category | Timing | Core Mechanic | Counterplay |
|---|---|---|---|---|---|
| 1 | **Shadow Cabal** (`WIN_CABAL`) | Diplomatic | Pre-awakening (forfeited on Awaken) | Cultists infiltrate foreign cities (+Influence) and whisper to capitals (+Leader Sway). Hold >=75% living majors at >=65 Sway with Exposure <60 for 10 scaled turns. | Human **Investigate** action (gold -> purges city Influence, +10 Exposure); AI probabilistic purges scaling with Exposure. |
| 2 | **Summoning Ritual** (`WIN_RITUAL`) | Resource | Pre- or post-awakening | Gather Dread from Deep One harvesting (ocean, mountains, reefs, volcanoes, natural wonders), raids, Send Dreams, and influenced city tithes. At threshold, start an 8-turn channel at a prepared site (revealed to all). | Moving any enemy unit onto the channel plot **interrupts** the ritual and halves stored Dread. |
| 3 | **Conquest of the Deep** (`WIN_CONQUEST`) | Military | Post-awakening | After R'lyeh rises and waves of Spawn emerge at prepared sites, conquer and hold >=50% of foreign original capitals. | Naval/land defense, destroying prepared emergence sites / capturing R'lyeh and eliminating all Old Ones units. |
| 4 | **The Sunken Age** (`WIN_SUNKEN_AGE`) *(NEW)* | Ecological | Pre- or post-awakening | Spend 2 Whispers on water to open **Abyssal Rifts** (`OPEN_RIFT`) that accelerate global CO2/sea-level rise and coastal flooding. Hold >=40% flooded coastal tiles with >=3 active Rifts for 8 scaled turns. | Human **Seal Abyssal Rift** action (gold -> closes Rift, +12 Exposure); AI naval rift-sealing once flood >=25%; Flood Barriers / Carbon Recapture. |
| 5 | **The Dreaming** (`WIN_DREAMING`) *(NEW)* | Psionic / Cultural | Pre- or post-awakening | Cultists cast **Weave the Dream** (`DREAM_WEAVE`: +35 Madness, +15 bonus if city has a Theater Square or Holy Site), reinforced by passive spread from influenced cities and Omens. Hold >=60% of foreign cities at >=75 Madness for 10 scaled turns. | Human **Sanity Purge** action (gold -> -50 Madness, +8 Exposure); passive Madness decay on uninfluenced cities; AI sanity purges. |

---

## 2. Data-Driven Omens Engine (`Scripts/OldOnes_Omens.lua`)

- **30 Cthulhu Omens** across **4 escalating tiers** (`OldOnes_OmenTiers` & `OldOnes_Omens` in `Data/LorePack_Cthulhu.sql`):
  - **Tier I — Whispers (0–24, 8 omens, every 12 Standard turns):** Faint subsea tremor, dead fish washing ashore (coastal yield dip), birds fleeing coasts, shared fever dreams, carved driftwood, breathless tide, wandering compasses, dirge beneath the hull.
  - **Tier II — Portents (25–49, 8 omens, every 8 Standard turns):** River running backwards, coastal earthquake (notification + minor scripted improvement pillage), pale sea-fog (2D edge-vignette overlay), chalk sigils/graffiti, sunken bells, secret concord rumors, abandoned lighthouses, black coral bloom.
  - **Tier III — Ruptures (50–74, 7 omens, every 5 Standard turns):** Constellations drift (`RANDOM_EVENT_METEOR_SHOWER` with non-GS fallback), sleeper's dreams leaking into dispatches, cyclone out of season, unbound tides, ghost ships, boiling trench, cities casually called by ancient names.
  - **Tier IV — The Rising (75–100, 7 omens, every 3 Standard turns + scripted Finale):** All volcanoes erupting in unison (`GS_ALL_VOLCANOES` with earthquake fallback), crimson sea banner/vignette, endless shroud fog, great upheaval, thousand-year surge, march of sleepwalkers, and the scripted pre-awakening climax (`OMEN_CTHULHU_T4_FINALE`).
- **Deterministic Intensity Driver:** Combines Time (35%), Dread (20%), average Sway (15%), prepared Sites (15%), average Madness (15%), plus up to +10 Exposure bonus. Tiers rise monotonically (never regress).
- **Civ VI Engine Reality Compliance:**
  - **Audio:** `UI.PlaySound(eventName)` hooks in `UI/OldOnes_PrepPanel.lua` (wrapped in `pcall`), documented for Wwise `2015.1.9` soundbanks (safe no-op until `.bnk` files are packed).
  - **Visuals:** 2D UI banner (`OmenBanner`) and 2D screen-edge tint/vignette (`OmenVignette`) + Gathering Storm disasters. Does **not** rely on unsupported global ocean shaders, 3D atmospheric fog, or camera shake.
  - **MP Safety:** All rolls run in Gameplay context via `Game.GetRandNum` and fixed numeric loops (no `pairs()`, no `math.random`). Chosen omens are written to synced Game properties (`OO_OMEN_LAST_*`, `OO_OMEN_LOG`); UI scripts only read and render.

---

## 3. Awakening Catastrophe, Stealth/Mountains & Risk R12 Solution

- **Multi-Wave Awakening (`DoAwaken` + `TickAwakeningWaves`):**
  - Wave 1 on the scaled Awakening turn: raises R'lyeh as a real city (converting terrain via `TerrainBuilder.SetTerrainType`, founding city, removing lair unit), upgrades hidden Deep Ones to Spawn, spawns Wave 1 + Dread-bonus Spawn across all prepared sites, declares permanent war (`DeclareWarOn` + `NeverMakePeaceWith`) on all living majors, triggers the Awakening banner/horn, and fires GS catastrophes targeting volcanoes, coastal cities, and river cities (with graceful fallback when Gathering Storm is absent).
  - Follow-up Waves 2 and 3 emerge every `ScaleTurns(5)` turns at prepared sites.
- **Hidden Undersea & Mountain Movement:**
  - Primary modifier approach lives in `Data/OldOnes_Units.sql` + `Data/OldOnes_StealthRules.sql` (stripping `CLASS_REVEAL_STEALTH` from land units while keeping naval raiders/destroyers as late-game counterplay).
  - Modularized fallback `Data/OldOnes_MountainsFallback.sql` (mountains passable globally, denied via `GameModifiers` to all non-`CLASS_OLDONES_DEEP` units) remains validated against the base-game schema and ready to toggle in `OldOnes.modinfo` if Test M1 fails in live Civ VI.
- **Risk R12 Solution (Domination & Culture Victory while Old Ones Hide):**
  - **Failure mode:** Because the Old Ones are a real major civ with 0 cities before Awakening, Civ VI's engine Domination check (own every other original capital) and Culture check (foreign tourists > every other major's domestic tourists) can soft-lock or misfire.
  - **Mitigation (`Data/OldOnes_R12_VictoryFix.sql` + `CheckNonOldOnesVictories` in `OldOnes_Gameplay.lua`):** When `OLDONES_R12_MITIGATION` is enabled (default on) and the Old Ones are unawakened, Gameplay Lua evaluates Domination and Culture strictly across *living non-Old-Ones major civs*, awarding `VICTORY_CONQUEST` or `VICTORY_CULTURE` via `Game.SetWinningTeam` if achieved. The moment R'lyeh rises on Awakening, the bypass turns off and the Old Ones rejoin normal victory pools cleanly.

---

## 4. Offline Verification Results

All three offline suites pass 100% on this branch:
1. **`python3 tools/validate.py`** — **ALL PASS**:
   - 3/3 XML & `.modinfo` well-formed; all 15 mod files referenced & listed cleanly.
   - 9/9 gameplay SQL files pass against Civ VI's real `01_GameplaySchema.sql`.
   - Cross-checks pass: 5 win conditions, 5 `Victories` rows, 4 Omen tiers covering 0–100 cleanly, 30 Omens (including 1 scripted Finale), 3 Awakening spawn waves, 5 custom units, all front-end config keys.
   - 3/3 Lua files pass Lua 5.1 syntax check (`luaparse`).
   - **153/153** `LOC_` tags defined in `Text/OldOnes_Text.xml`.
2. **`python3 tools/run_lua_tests.py`** (executes real `OldOnes_Omens.lua` & `OldOnes_Gameplay.lua` in `fengari` Lua VM hydrated from SQLite) — **43 passed, 0 failed** across 10 suites:
   - Turn 1 lair & non-elimination, speed scaling, all 5 win paths + counterplay (Investigate, Ritual interrupt, Seal Rift, Sanity Purge), Omens escalation & Finale, multi-wave Awakening + GS catastrophes, R12 Domination & Culture checks, and a **60-turn 2-client deterministic MP sync test** (59/59 turn state hashes byte-for-byte identical).
3. **`python3 tools/balance_sim.py`** — **7,500 simulated games** across Standard & Online speeds and 3, 6, and 8 players; full tables and tuning recommendations in `docs/BALANCE_SIM_REPORT.md`.

---

## 5. Assumptions & `TO VERIFY` Live Civ VI APIs

Everything below is clearly tagged `TO VERIFY` in code and needs live verification once tested in Civ VI:
- `GameConfiguration.GetGameSpeedType()` hash lookup into `GameInfo.GameSpeeds` and `GameConfiguration.GetValue(key)`
- `TerrainBuilder.SetTerrainType(plot, terrainIndex)` mid-game terrain conversion & multiplayer redraw
- `Player:GetCities():Create(x, y)` founding R'lyeh in Gameplay context
- `UnitManager.InitUnit` / `UnitManager.InitUnitValidAdjacentHex` / `UnitManager.Kill`
- `PlayerDiplomacy:SetHasMet` / `DeclareWarOn` / `NeverMakePeaceWith` exact argument lists
- `GameRandomEvents.ApplyEvent({ EventType, X, Y })` argument table & simultaneous multi-volcano calls in Gathering Storm
- `GameClimate.AddCO2(amount)` (Sunken Age climate hook; falls back cleanly to internal CO2 tracker)
- `ImprovementBuilder.SetImprovementPillaged(plot, true)` (scripted earthquake omen)
- `City:GetDistricts():HasDistrict(index)`, `City:IsOriginalCapital()`, `City:GetOriginalOwner()`
- `Player:GetCulture():GetTouristsTo()` / `GetStaycationers()` (R12 Culture check)
- `Game.SetWinningTeam(teamID, victoryIndex)` with custom `VICTORY_OLDONES_*` rows
- `Events.GameCoreEventPublishComplete` refresh cadence in `UI/OldOnes_PrepPanel.lua`

---

## 6. How to Test in Live Civ VI

1. Copy `prototype/OldOnes` into your Civ VI `Mods` directory.
2. Enable **The Old Ones (v0.3 prototype)** in Additional Content; start a game with **The Old Ones** mode ticked (and optionally lower Awakening Turn to 25–30 for a quick test).
3. Run tests A–G from `prototype/OldOnes/README.md`, plus:
   - **Omen check:** advance turns and confirm `[OldOnes:Omens]` lines in `Lua.log` and top-center Omen banner rendering.
   - **Sunken Age / Dreaming check:** click **Open Abyssal Rift** on water and **Weave the Dream** next to a foreign city; verify counterplay buttons (**Investigate**, **Sanity Purge**, **Seal Rift**) appear for non-Old-Ones players.
   - **MP Sync check:** press **Ping** from two PCs in the same lobby and confirm identical counters/rolls in both `Lua.log` files.
