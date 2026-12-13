# The Old Ones: design doc (v0.2)

Status: PLANNING. The prototype mod is written and passes offline checks, but has **never been loaded in Civ VI**.
Everything marked ❓ is unverified. Prototype: `prototype/OldOnes/` (its README has the in-game test steps).

## 1. Vision
One player is **The Old Ones**: an elder god's cult sleeping beneath the sea. Everyone else plays a normal civ (human or AI) and
knows something is out there, but not where, or what it wants. The Old Ones can win in three different ways:

- **Shadow Cabal:** never wake. Quietly bend the world's leaders until nearly all of them fall in line.
- **The Summoning:** harvest Dread from the deep places of the world and complete a ritual that calls the god, with a channel the world can interrupt.
- **Conquest:** wake on a set turn, rise from the sea and take the world by force.

The tension is that the paths pull against each other: waking forfeits the Cabal, the ritual shows the world where you are, and
the Cabal is destroyed by being noticed.

Design pillars: (1) **dread before the war**: omens, sightings and rumours so others can prepare; (2) **meaningful choices from
turn 1** for every path; (3) **multiplayer-safe from day one**; (4) **works for any number of humans and with AI civs**, because
it is meant for the Steam Workshop; (5) **reuse base-game art**; (6) **data-driven lore packs**, so another Old One is mostly a data file.

## 2. Game mode setup
### 2.1 Who is the Old Ones? (setup)
- The mod adds a normal selectable civilization, **The Old Ones**, with leader **Cthulhu**. **Whoever picks that leader is the Old Ones player.**
  The engine only lets one player hold a given leader, so there is exactly one Old Ones player. No special slot logic.
- Advanced Setup options (all under "Advanced Options"):
  | Option | Default | Notes |
  |---|---|---|
  | The Old Ones (mode on/off) | on | Gates the data changes that must exist at database-load time (stealth rules). The script logs a warning if the civ is picked with the mode off |
  | Awakening Turn (Standard speed) | 200 | Scaled by game speed (section 2.3) |
  | Path: Shadow Cabal / Summoning / Conquest | all on | Host can turn any path off |
  | Disable Religious victory | on | Section 2.4 |
- **Player counts:** minimum is the Old Ones plus one other civ. Any mix works: Old Ones (human) + any number of other humans + any
  number of AI civs. Old Ones human vs only AI is a supported solo mode and is the easiest way to playtest.
- If the mode is on and nobody picks the Old Ones, the script stays idle and the game is a normal game (Religious off).

### 2.2 Can the Old Ones be AI-controlled?
- **MVP: the Old Ones are meant for a human.** The hidden-movement game is the point and the engine AI knows nothing about it.
- **Safety net (in the prototype):** if the Old Ones civ ends up AI-controlled (for example from a Random leader pick), the script runs an
  **Autopilot**: every cadence it spends Whispers by a fixed, seeded policy (call a Deep One, send dreams), uses the lair as the single
  emergence site, and awakens normally. The result is an AI "boss" that sleeps and then wakes at the set turn. How the engine AI
  moves the hidden units is ❓ (test F).
- **Stretch goal:** a real AI Old Ones (scripted unit movement toward harvest sites and weak coasts, influence play). Not for the first release.
- ❓ Whether Random leader selection can be made to skip the Old Ones. If not, document "Do not pick Random with AI slots" and rely on Autopilot.

### 2.3 Scaling by game speed and table size
Authored numbers are **Standard speed, six major civs**. The script scales them; nothing is hard-coded to a turn number.
| Speed | `GameSpeeds.CostMultiplier` (base data) | Awakening turn 200 becomes | Whisper cadence 5 becomes |
|---|---|---|---|
| Online | 50 | 100 | 3 |
| Quick | 67 | 134 | 3 |
| **Standard** | **100** | **200** | **5** |
| Epic | 150 | 300 | 8 |
| Marathon | 300 | 600 | 15 |
- **Turn counts, cadences, channel and hold lengths, harvest depletion, and Dread/gold costs** scale by `CostMultiplier / 100` (`ScaleTurns`).
  Per-turn income is not scaled, because the number of turns changes instead.
- **Table size:** the Ritual's Dread target and the cap on emergence sites scale with the number of living major civs (`ScaleByMajors`: x1.0 at six civs,
  x0.7 at three, capped 0.6 to 1.6). Cabal thresholds are percentages of living majors, so they scale on their own.
- ❓ How the script reads the speed: `GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()].CostMultiplier`; on failure it falls back to 100 and logs.
  The log line at load prints the speed percentage actually used (test E).

### 2.4 Other civs' victories
- **Enabled for normal civs:** Domination, Science, Culture, Diplomatic (Gathering Storm), Score. **Religious is disabled by default.**
- **How:** the option "Disable Religious victory" (default on) loads `UPDATE Victories SET EnabledByDefault = 0 WHERE VictoryType = 'VICTORY_RELIGIOUS'`.
  `Victories.EnabledByDefault` is a real column in the base schema. ❓ Whether the setup screen then shows it unticked and whether a host can tick it back;
  fallback: the README tells hosts to untick it. The Lua script can read `Game.IsVictoryEnabled` (listed in the API reference) and log a warning.
- **Known conflict (R12):** the Old Ones are a real major civ. *Domination* needs every other major gone, so it is impossible while the Old Ones hide.
  *Culture* compares tourism between civs, and a city-less civ may block it. Mitigation, in order: (a) accept it (Domination only really starts after the awakening,
  which is thematic); (b) test on a throwaway game with the console; (c) replace Domination/Culture for non-Old-Ones players with script-checked equivalents
  using `Game.SetWinningTeam`. Decide after test E.
- **Old Ones defeat:** after the awakening, capturing or razing R'lyeh and killing all Old Ones units eliminates them, and normal victory rules resume.

### 2.5 Dependencies and graceful degradation (Workshop)
| Feature | Needs | Without it |
|---|---|---|
| Core mode (hidden lair, stealth, prep, Cabal, Ritual, awakening, war) | Base game | n/a |
| Awakening catastrophe (hurricanes, 1000-year floods) | Gathering Storm | Script finds no `RandomEvents` table and skips it; the awakening still emerges and declares war |
| Civ in the setup screen | Base, Rise and Fall, or Gathering Storm rulesets | One `Players` row per ruleset domain ❓ |
| Dread from natural wonders | Base natural wonders; some are DLC | Fewer harvest sites |
| Leader Pass/NFP content | Not required | n/a |
Workshop page text lists "Gathering Storm recommended". Whether to declare expansions as hard `References` in the modinfo is ❓ (a wrong ID blocks loading, so the prototype
does not). Everyone in a multiplayer game must have the same mod version and ruleset.

## 3. The Old Ones civ (Cthulhu pack)
| Element | Pre-awakening | Post-awakening |
|---|---|---|
| Home | **Sunken R'lyeh**: hidden, immobile lair unit at sea. While it lives, the Old Ones cannot be eliminated | R'lyeh rises as a real city on that tile |
| Deep One | Hidden land unit. Moves through ocean and mountains, ignores terrain and embark costs, weak (25). **Harvests Dread** on deep places | Becomes a **Spawn** (65) |
| Cultist | Hidden civilian. **Infiltrates** foreign cities and whispers to leaders (Cabal) | Stays as a saboteur |
| Spawn / Star-Spawn | n/a | Emerge at prepared sites (2 + 1 per site by default; stored Dread adds bonus Spawn) |
Pre-awakening the Old Ones have no gold, science or culture. Their currencies are **Whispers** (when you may act), **Dread** (the ritual resource),
**Sway** (how far a civ's leadership is turned) and **Exposure** (how much the world suspects).

## 4. Pre-awakening loop
### 4.1 The four numbers
| Name | What | Goes up from | Goes down from |
|---|---|---|---|
| **Whispers** | Action points | 1 every 5 turns (Standard) | Spending |
| **Dread** | Ritual progress, and bonus Spawn at awakening | Harvest (below), raids/pillage, influenced-city tithe, Send Dreams | Ritual interruption (halved), spending |
| **Sway** (per civ, 0-100) | How far that civ's leadership is bent | Influenced cities (capital counts triple), leader whispers (+15, fades 1/turn) | AI purges, human Investigate |
| **Exposure** (0-100) | How much the world suspects | Sightings (+20 first time a civ spots you), investigations that find a cell (+10) | -1 every 3 turns |

### 4.2 Preparation options (data, per lore pack)
| Option | Cost | Effect | Path |
|---|---|---|---|
| Call a Deep One | 1 | Hidden Deep One at the lair | Any |
| Recruit a Cultist | 1 | Hidden Cultist at the lair | Cabal |
| Infiltrate a City | 1 | Selected Cultist beside a foreign city: influence +1 (max 3) | Cabal |
| Whisper to a Leader | 2 | Selected Cultist beside a foreign capital: +15 Sway (fades) | Cabal |
| Send Dreams | 1 | +10 Dread | Ritual |
| Prepare Emergence Site | 2 (max = number of civs, min 3) | Marks the water tile under the selected unit. Also the ritual site | Ritual and Conquest |
Passive Dread income: a hidden Deep One that ends its turn on a source tile yields Dread each turn until the plot is exhausted
(exhaustion scales with speed; no regrowth in the prototype).
| Source | Dread/turn | Why it is interesting |
|---|---|---|
| Open ocean (deep) | 1 | Safe, boring, everywhere |
| Reef, volcano | 2 | Coastal, often near other civs |
| Mountains | 1 | Reachable only by Deep Ones |
| Natural wonder | 4 | Contested, usually visible to others |
Violence adds Dread: pillage +3 (kills +5 ❓ no known synced kill event, see R7).
Also planned (data rows, M3): **Whispering Idol** (hidden improvement adding Dread), **Drown a Fleet** (one-off storm), **Deeper Lair** (stronger awakening).

### 4.3 Early game: real choices for every path
Cadence is slow (about 10 Whispers by turn 50), so each one matters.
| If you want | Opening | Mid-game |
|---|---|---|
| **Cabal** | Cultist first. Walk it to the nearest foreign capital. Whisper to the leader, Infiltrate its cities. Keep Deep Ones away from other units | Hold Sway at 70+ on enough civs while Exposure stays below 60. Spread influence, not hits |
| **Summoning** | Deep One first, send it to the nearest reef or volcano. Send Dreams on spare Whispers | Several Deep Ones on deep places, mark a site far from everyone, protect it |
| **Conquest** | Deep One and site marks. Scout coastal cities. Raid for Dread | Mark one site per rival, stack Dread for bonus Spawn |
Every Whisper is a trade-off: a Cultist helps no ritual, a site helps no Cabal.

### 4.4 Interaction between paths
| If you... | Then |
|---|---|
| Awaken (scheduled or forced) | **Cabal is forfeited immediately.** Sway decays |
| Hold influenced cities | They pay **Dread** every turn, so Cabal feeds the Ritual |
| Get purged or investigated | **Exposure** rises, which threatens the Cabal limit and triggers AI Vigilance |
| Mark emergence sites | They double as ritual sites, so Ritual and Conquest share preparation |
| Stockpile Dread then awaken | +1 Spawn per 50 Dread at the first site (max 6): ritual effort is not wasted |
| Start the ritual channel | The site is revealed to everyone; the others can break it (section 9.2) |

## 5. Isolation rules (pre-awakening)
| Rule | How it is enforced | Confidence |
|---|---|---|
| No contact | Civ VI meets players by sight. Old Ones units are Hidden, so only an adjacent unit (or a unit with Reveal Stealth) sees them. They have no border or city to see. The script audits `HasMet` every turn and logs a **Sighting** (+20 Exposure) | Medium. Adjacency cannot be blocked, so a sighting is treated as an in-world event |
| No diplomacy | Needs contact. After a sighting, UI work (M2) suppresses the diplomacy screens for the Old Ones and filters them from the diplomacy ribbon and leader list until the awakening | Medium |
| No trade | No cities, so no routes; deals need contact | High |
| No scoreboard | UI-only replacement of World Rankings/ribbon lists that skips the Old Ones before awakening (display only, so it cannot desync) | Medium |
| Lobby | The lobby shows who picked the Old Ones; identity is public, location is secret | n/a |
❓ What the engine **AI** does with a first meeting with a city-less civ (greeting, delegation offers, denouncing). Test E records it. Fallback idea: pre-awakening "cold war"
(formally at war with everyone, so there is nothing to negotiate), at the cost of AI war-planning noise.

## 6. Hidden lair and non-elimination
Fact (base `Victories.xml`): `DEFEAT_DEFAULT` uses `REQUIREMENT_PLAYER_DEFAULT_DEFEAT`, commented "0 settlers and not built any cities, or 0 cities".
- **Plan A:** the lair is a sea-domain, immobile, hidden unit with `FoundCity=1`. On turn 1 the script places it in the sea (nearest water to the start) and removes the
  visible starting units.
- **Plan A2:** the defeat rule is data (TEST_ALL requirement set). Add an inverted "has marker tech" requirement, with Lua granting the tech. Civ VI has no civ-type requirement.
- **Risk:** other units next to the lair might attack it. It sits in deep ocean and is hidden; M2 adds a strong defence or makes it unattackable.

## 7. Stealth visibility and movement
**Key finding:** Civ VI has **no data table for new visibility classes**. Stealth is one boolean channel: `ABILITY_STEALTH` (Hidden) vs `ABILITY_SEE_HIDDEN` (SeeHidden).
Hidden units are seen only from 1 tile away unless the viewer has SeeHidden.
1. Old Ones units get their own copy of the Hidden ability.
2. In this mode **land units lose reveal-stealth** (the Scout is the early threat). Naval reveal units (Destroyer, Privateer, Submarine, ...) keep it. That is deliberate counterplay for the later game.
3. Adjacent units always reveal; treated as a Sighting.
4. On awakening, hidden units are swapped for visible Spawn, so stealth ends cleanly.
Movement: `EFFECT_ADJUST_UNIT_VALID_TERRAIN` for ocean and the five mountain terrains, plus ignore-terrain-cost and ignore-embark-cost, plus embark from turn 1.
❓ Whether Valid=true overrides Impassable on mountains. Fallback M2: mountains passable for everyone, denied to every unit without the Deep tag.

## 8. The Awakening
Order (the awakened flag is set first so it never runs twice):
1. **Cabal forfeited** (Sway no longer counts).
2. **Emergence** at every prepared site (plus Dread bonus Spawn).
3. **Upgrade** hidden Deep Ones to visible Spawn.
4. **R'lyeh rises**: lair tile becomes land and a city is founded.
5. **War**: meet and declare war on every major civ, never make peace (❓ all three calls).
6. **Catastrophe** (Gathering Storm): hurricanes and floods at random coastal cities via `GameRandomEvents.ApplyEvent` (❓ argument table). No known way to force sea-level rise; the API reference only has getters.
When: the scheduled turn (scaled by game speed). A stretch option lets the Old Ones awaken early on command.

## 9. Win paths
The three paths are **data-driven per lore pack** (thresholds are columns in `OldOnes_LorePacks`) and each can be disabled at setup.

### 9.1 Shadow Cabal (never manifest)
**Fantasy:** a quiet elite convincing every leader to fall in line.
- **Influence:** a Cultist beside a foreign city spends a Whisper to raise that city's influence 0 to 3. Cities pay Dread each turn per level.
- **Sway** of a civ = filled share of its influence capacity (capital counts triple) + leader whispers (up to 30, fading). A civ is **Aligned** at Sway 70.
- **Concord:** win when **75% of living major civs are Aligned** for **10 turns** (Standard) while **Exposure is below 60**. Breaking any condition resets the counter.
- **Hooks that need no engine support:** modifiers attached to a civ by Sway tier (`Player:AttachModifierByID` is in the API reference): tier 1 (30) institutions hollowed (small culture/science penalty);
  tier 2 (50) gold penalty; Aligned (70) the Old Ones see that civ's capital (visibility count ❓). Penalties make the Cabal visible to a watchful player.
- **World Congress / Diplomatic Favor (stretch ❓):** the API has `ChangeFavor`/`GetFavor`, but joining the Congress would reveal the Old Ones, so the first release does not use it.
  Idea: Aligned civs funnel Favor to a hidden proxy slot.
- **Counterplay:**
  - **AI civs:** each turn, an influenced city is purged with `2% + 0.2 x Exposure` chance (a seeded roll, same on all machines).
  - **Humans:** an **Investigate** button on a selected own city costs gold (scaled by speed). It purges a cell (+10 Exposure) or reports "clean".
  - **Vigilance:** at Exposure 40+ AI civs get a naval/coastal defence bonus (data modifier, M3); at 80+ a Hunt gives everyone an "armed" alert.
  - Strong human players can simply spot a Cultist standing beside their city: sighting plus purge.
- **Forfeited by awakening**, so the Cabal has a hard deadline: the scheduled turn. If the Concord is not held by then, the Old Ones must pivot.

### 9.2 The Summoning (resource win)
**Fantasy:** gather the world's dread until the stars are right.
- **Dread** from harvest tiles (4.2), raids, tithes, dreams. Target **300 Dread** at Standard and six civs (scaled by speed and table size).
- At the target, with at least one prepared site, the **channel** begins at the first site: **8 turns** (Standard). The Old Ones need one of their units on the site at the end.
- **The site is revealed to all players** when the channel starts. **Any other civ's unit on the site interrupts it**: Dread is halved and the channel resets.
- A stealth ritual before the awakening wins without ever waking; a ritual after the awakening is a race against a world already at war.
- The ritual may complete before or after the awakening. It does not forfeit the Cabal by itself, only revealing the site (Exposure rises in M2).

### 9.3 Conquest (after the awakening)
- Win when the Old Ones hold **at least half of the original capitals**, rebalanced from v0.1 (the old "corruption 100" path is removed; its job is now Dread and Sway).
- Dread gives bonus Spawn. Marked sites place the invasion.

### 9.4 For everyone else
Normal victories stay (Religious off). Banishing the Old Ones (take or raze R'lyeh and kill all their units) eliminates them and normal rules resume. A civ that delivers the final blow
gets a prestige reward (M3 cosmetic).

## 10. AI civs and the Old Ones
| Phase | What AI civs do |
|---|---|
| Normal play | Everything stock. AI civs are not told the Old Ones exist |
| Sighting | Engine first-meet logic runs (❓). A human Old Ones player's diplomacy screens are suppressed |
| Influenced cities | The script purges them by seeded roll; Exposure raises the chance |
| High Exposure | Vigilance bonus (data modifier) |
| Awakening | The script declares war on every major civ and forbids peace. After that, stock war AI (❓ it should treat Spawn like any enemy). Peace between the AI civs themselves is unchanged. Optional "Truce of Humanity" (all non-Old-Ones civs make peace) is a candidate setup option |
| City-states | Not forced into the war; they behave as stock. Engine response to an unmet or unmatched player is ❓ |
| Barbarians | Unchanged |
Human other-civs have the **Investigate** action. AI civs rely on the script.

## 11. Multiplayer safety architecture
Civ VI multiplayer is lockstep: every machine runs the gameplay script on the same inputs.
| Rule | Where |
|---|---|
| UI scripts never change game state. They send `UI.RequestPlayerOperation(localPlayer, PlayerOperations.EXECUTE_SCRIPT, {OnStart="Name", ...})` | UI panel |
| Gameplay script subscribes `GameEvents.Name.Add(fn(playerID, params))` and **validates everything** (right player, enough Whispers, legal plot, unit present) | gameplay script |
| Params are a **flat** table. Nested tables crashed the game | both |
| Randomness only from `Game.GetRandNum` | gameplay |
| Fixed iteration order (numeric loops, `ipairs`, `GameInfo` order), never `pairs()` | gameplay |
| State in `Game`/`Player` properties (saved and synced), not Lua globals | gameplay |
| Gameplay driven only by GameEvents, never UI events | gameplay |
| UI may read properties for display only | UI |
| No ExposedMembers/LuaEvents across contexts | n/a |
Any number of humans: each human's request is validated against their player ID, so two humans cannot act for each other. The Ping button (test C) checks counters and a synced roll across machines.

## 12. Lore-pack data schema (v2)
One pack = one civ/leader + rows (`Data/OldOnes_LorePackSchema.sql`):
- `OldOnes_LorePacks`: civ, leader, lair, cadence, **path thresholds** (ritual target and channel length, Cabal sway/percent/hold/exposure limit, conquest percent), tithe and purge rates.
- `OldOnes_PrepOptions`: Kind (SPAWN_UNIT, MARK_SITE, DREAD, INFILTRATE, LEADER_DREAM), cost in Whispers, unit, amount, max uses, display path.
- `OldOnes_HarvestSources`: TERRAIN, FEATURE or NATURAL_WONDER source with Dread per turn and depletion.
- `OldOnes_DreadEvents`: PILLAGE and KILL values.
- `OldOnes_EmergenceSpawns`, `OldOnes_AwakenUpgrades`, `OldOnes_Catastrophes`.
A second Old One (for example a plague king whose Dread comes from disease) is a new civ/leader plus a data file; Lua only changes for a new Kind.

## 13. Art reuse plan
| Need | Reuse | Cost |
|---|---|---|
| Deep One | Existing land recon or special-forces model | An artdef entry pointing at base assets |
| Cultist | Existing missionary or builder model | Same |
| Spawn / Star-Spawn | Giant Death Robot (Gathering Storm) and a melee model | Same |
| Lair, icons, leader screen | Placeholder base assets | Low; a few 2D icons later |
No Firaxis assets are copied into this repository; the mod only references what the installed game already has. Custom 3D art is out of scope for the first release.

## 14. Milestones
| When | Milestone | Done when |
|---|---|---|
| Done | **M0** design and prototype skeleton | Offline checks pass |
| Next | **M1 risk tests** (about 1 hour, in game): lair, stealth/mountains, MP ping, speed scaling, AI civs present | Pass/fail log per test |
| After M1 | **M2 core loop**: fix findings, isolation UI, Investigate, sighting handling, lair protection | Solo game playable to awakening |
| Then | **M3 victories**: custom Victories rows and end screens for the three paths, Sway modifiers, balance | Each path completable |
| Then | **M4 multi-player rehearsal**: 3 humans, AI civs, Standard and Online | No desync; a full game finishes |
| Release | Workshop page, screenshots, README, versioning | Public |
Cut order if late: Vigilance, Sway modifiers, scoreboard hiding, catastrophe.

## 15. Risks
| # | Risk | Likelihood | Mitigation |
|---|---|---|---|
| R1 | A city-less player is defeated anyway | Low-Med | Plan A2 |
| R2 | Sightings break isolation; engine AI reacts to the meeting | High | Treat as an event; test E; "cold war" fallback |
| R3 | Mountains stay impassable for our units | Med | Fallback M2 |
| R4 | EXECUTE_SCRIPT ops desync | Low-Med | Ping test C first |
| R5 | Start placement puts the Old Ones near another civ | Med | Turn-1 relocation; later furthest deep-ocean tile |
| R6 | Awakening APIs behave differently | Med | pcall + log; test D; fallbacks |
| R7 | No synced kill event for Dread from combat | Med | Pillage works; poll unit deaths each turn if needed |
| R8 | Players lack Gathering Storm | Low | Catastrophe skipped, rest unchanged |
| R9 | AI confused by a city-less player at war | Med | After awakening there is a real city |
| R10 | UI replacement files conflict with other UI mods | Low-Med | Document |
| R11 | New unit types show no model | High until artdefs | Hidden units barely matter |
| R12 | Domination/Culture victories blocked by the Old Ones | Med | Section 2.4 options |
| R13 | An AI slot rolls the Old Ones via Random | Med | Autopilot boss mode; documented |
| R14 | Cabal too strong or weak with AI/human mix | Med | All thresholds are data; log Sway every turn |
| R15 | Many humans make hiding harder | Med | Scales: more civs means higher Dread target but more stealth targets |

## 16. Open questions
1. In-game test session (about 1 hour): tests A-F in the prototype README.
2. Should human civs get omens (rumour notifications on high Exposure), or play blind until they spot a cultist?
3. For Domination/Culture victory with a hidden Old Ones, accept the block or add script replacements?
4. Is a boss-mode AI Old Ones (Autopilot) wanted as a supported feature?
5. Which second lore pack comes first?

## 17. Research notes
Legend: ✅ confirmed from game data or a quoted source; ⚠️ community report; ❓ to verify in game.
- ✅ **Synced UI to gameplay path.** `UI.RequestPlayerOperation(localPlayerID, PlayerOperations.EXECUTE_SCRIPT, kParameters)` with `kParameters.OnStart = "EventName"`, received by
  `GameEvents.EventName.Add(fn(playerID, params))`. LuaEvents no longer cross UI/Gameplay; nested tables crashed the game:
  https://forums.civfanatics.com/threads/change-to-modding-from-the-gathering-storm-patch.642080/page-2 ; same pattern:
  https://forums.civfanatics.com/threads/is-it-possible-to-add-a-custom-unitoperation-or-unitcommand.681233/
- ✅ **Desync rules:** https://forums.civfanatics.com/threads/gameplay-related-lua-scripts-in-multiplayer.626600/ ,
  https://forums.civfanatics.com/threads/terrainbuilder-getrandomnumber-vs-game-getrandnum-and-other-mp-desync-questions.672623/ ,
  https://forums.civfanatics.com/threads/how-to-avoid-multiplayer-desyncs.620471/
- ✅ **Game speed data** (base `GameSpeeds.xml` in the public game-file mirror https://github.com/mrobaczyk/civ6 ): CostMultiplier 300 Marathon, 150 Epic, 100 Standard, 67 Quick, 50 Online.
  `CostMultiplier` is a global percent applied to costs: https://forums.civfanatics.com/threads/game-speed-code-question.650028/ . ❓ Lua reading it as written.
- ✅ **Victories table** has `EnabledByDefault`; base ids VICTORY_SCORE, CONQUEST, CULTURE, RELIGIOUS, TECHNOLOGY (same mirror). ❓ Setup-screen effect. `Game.IsVictoryEnabled` and `Game.SetWinningTeam` are in
  Sukritact's Knowledge Base (https://github.com/Sukritact/Civilization-VI-Modding-Knowledge-Base ); argument lists ❓.
- ✅ **Stealth data** (base `UnitAbilities.xml` / `Units.xml`): `ABILITY_STEALTH` -> `UNIT_HIDDEN_VISIBILITY` (`MODIFIER_PLAYER_UNIT_ADJUST_HIDDEN_VISIBILITY`, Hidden=true); `ABILITY_SEE_HIDDEN` ->
  `MODIFIER_PLAYER_UNIT_ADJUST_SEE_HIDDEN` (SeeHidden=true), tag `CLASS_REVEAL_STEALTH` on Scout, Destroyer, Privateer, Submarine, Nuclear Sub, Sea Dog, U-Boat. Modifier list: https://civ6pedia.x0.com/guide/modifier03.html
- ✅ **Valid terrain:** `MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN` -> `EFFECT_ADJUST_UNIT_VALID_TERRAIN`; mountains are `Impassable="1"`. https://forums.civfanatics.com/threads/units-can-move-over-mountains-trait.637841/ ,
  fallback pattern https://www.reddit.com/r/civmoddingcentral/comments/16yp3ie/ . ❓ Valid=true beating Impassable.
- ✅ **Ignore costs:** base `MOD_IGNORE_TERRAIN_COST` (Ignore=true, Type=ALL) and `KNARR_IGNORE_EMBARK_DISEMBARK_COST` (`MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_SHORES`).
- ✅ **Defeat rule** is data-driven (`Defeats`, `DEFAULT_DEFEAT_REQUIREMENTS`, `REQUIREMENT_PLAYER_DEFAULT_DEFEAT`). ⚠️ A settler keeps a civ alive (older game, same rule shape):
  https://forums.civfanatics.com/threads/civs-with-no-cities-left-but-not-eliminated.531038/ . No civ-type requirement; dummy-tech workaround:
  https://forums.civfanatics.com/threads/how-to-detect-certain-civs-leaders-via-requirements-system.612913/ . ❓ A sea-domain FoundCity unit counting as a settler.
- ✅ **Lua objects** (Knowledge Base): Player (`IsAlive, IsHuman, IsMajor, GetProperty/SetProperty, AttachModifierByID, GetDiplomacy, GetCities, GetUnits, GetStartingPlot`),
  PlayerDiplomacy (`HasMet, SetHasMet, DeclareWarOn, MakePeaceWith, NeverMakePeaceWith, ChangeFavor, GetFavor`), Game (`GetRandNum, GetProperty/SetProperty`), UnitManager (`InitUnit, InitUnitValidAdjacentHex, Kill`),
  PlayerCities (`Create, GetCapitalCity, GetOriginalCapitalCity`), GameRandomEvents (`ApplyEvent`, script only), GameClimate (getters only). GameEvents include `OnGameTurnStarted, OnPillage, PlayerTurnStarted, UnitAddedToMap`.
  The Knowledge Base gives names without argument lists, so every argument list in our Lua is ❓.
- ⚠️ Declaring war from Lua was unclear in early Civ VI: https://forums.civfanatics.com/threads/lua-declaration-of-war.608181/ . `DeclareWarOn` is in the later API reference, ❓ args.
- ⚠️ `Teams:Meet` in older games always opened the leader greeting; first-meet popups may be unavoidable: https://forums.civfanatics.com/threads/any-way-for-civs-to-meet-without-the-diplo-screen-popup-in-lua.661291/
- ⚠️ Visibility counts: https://forums.civfanatics.com/threads/solved-changing-count-in-player-visibility-object-to-remove-improvement-visibility-outside-territory.694136/
- ⚠️ Unit abilities from Lua: https://forums.civfanatics.com/threads/new-abilities-control-via-xml-lua.654312/
- ✅ **Game setup options:** https://forums.civfanatics.com/threads/howto-use-game-setup-options-in-your-mod.667761/ . ❓ `GameConfiguration.GetValue` and the `DomainRanges` table.
- ✅ **UI context loading:** https://forums.civfanatics.com/threads/how-to-add-a-lua-script-with-a-ui-context.672425/ ; base UI files: https://github.com/civfanatics/Civ6-UIFiles
- ✅ **GS disasters:** `RANDOM_EVENT_HURRICANE_CAT_5`, `RANDOM_EVENT_FLOOD_1000_YEAR` (https://civilization.fandom.com/wiki/Module:Data/Civ6/GS/RandomEvents ). ❓ ApplyEvent arguments.
- Not used: custom UnitOperations (reported not working), ExposedMembers/LuaEvents for gameplay.
