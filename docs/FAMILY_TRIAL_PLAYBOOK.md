# The Old Ones (v0.9.1) — 1-Page Family Multiplayer Playbook

A quick, table-ready guide for a **3-4 player Steam multiplayer** session where **1 human plays Cthulhu** and the rest of the family plays normal civilizations trying to uncover and stop the Awakening.

---

## 1. Recommended Lobby Setup
- **Mod:** The Old Ones (`v0.9.1`) enabled on every player's PC (verify `v0.9.1` in Additional Content).
- **Ruleset:** Gathering Storm (Standard or Online speed).
- **Game Setup Preset:**
  - **Old Ones Mode:** Enabled
  - **Family Crisis Mode (`OLDONES_FAMILY_CRISIS`):** **ON** *(guarantees a dramatic Awakening + 18-turn Standard / 10-turn Online post-Awakening response window so no one gets blind-sided by an early stealth win)*.
  - **Awaken Turn:** `200` on Standard speed (`100` on Online speed).
  - **Map:** Continents & Islands or Archipelago (plenty of ocean and coastal cities for Deep Ones, Rifts, and R'lyeh).
- **Player Slots & Teams:** Slot 1 picks **Cthulhu (The Old Ones)** on **Team 1**; for a true shared cooperative win, put all family defenders together on **Team 2** (in a Free-For-All lobby, Civ VI's engine can only crown one team, so Elder Sign Banishment awards victory to the top post-Awakening Coalition contributor's team).

---

## 2. 5-Minute Pre-Game Steam MP Checklist
1. **Sync identical mod folder** (`Documents\My Games\Sid Meier's Civilization VI\Mods\OldOnes`) to every player's PC.
2. **Start Turn 1** and open the **Old Ones Panel** (top-right toggle button):
   - **Cthulhu player** sees `[Actions]`, `[Network & Sway]`, and `[Chronicle]` tabs, Sunken R'lyeh hidden under the ocean, and unscouted rivals hidden as `+ N unexplored realms remain`.
   - **Defender players** see their counterplay buttons (`Investigate`, `Sanity Purge`, `Seal Rift`) and `[Chronicle]`, with Cthulhu's identity hidden until Awakening.
3. **Verify private pins (Turn 6+):** When Cthulhu prepares an Emergence Site or opens an Abyssal Rift, a private Map Pin (`SetVisibility(localPlayer)`) appears on Cthulhu's map only — confirm defenders do **not** see it.
4. **Confirm no desyncs** through Turn 10 (Whispers tick every 5 turns on Standard / 3 turns on Online).

---

## 3. Quick Role Reference

### Playing Cthulhu (The Sleeper)
- **Early Game (Pre-Awakening):** Stay hidden beneath the sea and mountains. Earn **Whispers** every few turns and scout rival civs within 4 tiles to reveal them in `[Network & Sway]`.
- **Core Preparations:**
  - **Prepare Emergence Site / Open Abyssal Rift:** Marks coastal launch sites and raises Flood % (drops a private Map Pin + camera-jump side notification).
  - **Infiltrate / Weave the Dream / Whisper to a Leader:** Builds Sway and Madness in rival cities.
  - **Enthrall Mortal (2 Whispers):** Brainwashes a rival non-city land unit within 2 tiles (never Settlers pre-Awakening or Great People) into a Cultist Thrall (`+10 Dread`, `+15 Exposure`, leaves a mystery clue in the World Chronicle!).
- **Awakening Turn:** Sunken R'lyeh rises, the **Global Catastrophe Shockwave** batters coastal forces near up to 4 Emergence Sites, waves of Spawn & Star Spawn emerge, and total war begins.

### Playing the Family Defenders
- **Investigate / Sanity Purge / Seal Rift:** Root out cult cells, calm Madness, and seal Abyssal Rifts. Every action raises **Exposure** and feeds **Arcane Coalition Resolve**.
- **Arcane Coalition Counter-Rituals (unlocks at 50% Exposure or Awakening):**
  - Cooperate with **Channel Counter-Ritual** (gold cost scales with game speed, 4-turn personal cooldown) + Investigate/Seal/Cleanse to push shared Coalition Resolve to **100/100**.
  - Each Counter-Ritual strips **-15 Dread**, delays Cthulhu's active victory hold/ritual by **+3 turns**, and strikes active Spawn/Star Spawn (`-25 HP`, 1 HP floor).
- **Two Ways to Win Together:**
  1. **Capture or raze R'lyeh** after Awakening to banish Cthulhu.
  2. **Elder Sign Banishment:** Unleash **3 Arcane Counter-Rituals after Awakening** (tracked live in `[Chronicle]` as `Elder Sign Banishment: X/3`) to seal Cthulhu beneath the abyss! When defenders share a Team, every family member wins together; in FFA lobbies, victory goes to the top post-Awakening Coalition contributor's team.
