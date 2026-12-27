# The Old Ones (v0.14.1) — 1-Page Family Multiplayer Playbook

A quick, table-ready guide for a **3-4 player Steam multiplayer** session where **1 human plays Cthulhu** and the rest of the family plays normal civilizations trying to uncover and stop the Awakening.

---

## 1. Recommended Lobby Setup
- **Mod:** The Old Ones (`v0.14.1`) enabled on every player's PC (verify `v0.14.1` in Additional Content).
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


---

## 4. What is new for the family trial (v0.14.1)

### Eldritch Boons
Cthulhu is offered a choice of Eldritch Boons as omen progress rises. Each boon is a one-time preparation reward. Defenders do not pick boons.

### Defender Investigation Dossier
Investigations and related defender actions add coordinate-free clues to the Investigation Dossier in `[Chronicle]` (Seas, Coastline, or Interior). Use the dossier to talk through where the cult is stirring without revealing exact tiles.

### Coalition Directives
Defenders can spend shared Coalition Resolve on three team-wide directives: **Martial Curfew**, **Arcane Lighthouse**, and **Sacred Ward**. They share a cooldown, so the defenders should agree before spending. The panel shows **Last Directive:** followed by the most recent directive name.

### Dark Prophecies
Cthulhu follows a three-step quest: **First Blood of the Deep**, **When the Stars Align**, and **The Sunken Choir**. Stage 2 completes with at least one boon plus two rifts, Omen Tier III, or the Awakening, so a short family game can still reach Stage 3.

### Deep One promotions
Deep Ones use their own promotion class: **Abyssal Swimmer** (+2 Movement), **Silent Stalker** (+1 attack per turn), **Tidal Mend** (+5 heal per turn), **Dread Visage** (+4 Combat Strength), and **Herald of R'lyeh** (+2 Sight). The older Eldritch tree stays on the Dunwich Horror.

### High Priest of R'lyeh
Cthulhu can spend Dread on the **High Priest of the Deep**, High Priest of R'lyeh, from the **High Priest** button on the Cthulhu Actions tab (not the vanilla governor screen). The button shows the next unlockable promotion and is hidden for defenders, when banished, and after all six are unlocked:
- **Keeper of the Sunken Vault:** +2 Whispers and +2 Dread
- **Voice of the Dreaming:** +3 Whispers
- **Abyssal Tithe:** +8 Dread
- **Shroud of Innsmouth:** -4 Exposure
- **Call of the Deep:** one Deep One at the sunken lair
- **Herald of Awakening:** +4 Whispers and +6 Dread

### 3-Phase post-Awakening raid boss
After Awakening, `[Chronicle]` shows the raid-boss phase:
1. **Phase I: The Awakening** begins when Cthulhu awakens.
2. **Phase II: The Rising Tide** begins on the first post-Awakening Counter-Ritual, or 15 turns after Awakening. A Tidal Surge adds +12 Madness to rival coastal cities and +10 Dread.
3. **Phase III: The Final Convergence** begins on the second post-Awakening Counter-Ritual. Cthulhu gains +4 Whispers and an emergency unit near R'lyeh, and the Chronicle says **ONE ELDER SIGN REMAINS!** The third post-Awakening Counter-Ritual is still the Elder Sign Banishment.


---

## 5. Wave 12 additions (v0.13.0)

### Forbidden Tomes
Cthulhu can study five Forbidden Tomes in order from the **Study** button on the Actions tab. Each volume costs Whispers and, after the first, Dread:
1. **The Pnakotic Manuscripts** (2 Whispers): +1 Whisper every 8 turns.
2. **The Book of Dagon** (3 Whispers, 20 Dread): +2 Dread per Emergence Site each turn.
3. **Unaussprechlichen Kulten** (3 Whispers, 35 Dread): Enthrall Mortal gives +10 bonus Dread and -5 Exposure.
4. **De Vermis Mysteriis** (4 Whispers, 50 Dread): +2 Madness each turn in infiltrated cities.
5. **The Necronomicon** (5 Whispers, 80 Dread): +1 Star Spawn at Awakening, or at R'lyeh if already awakened, plus +20% Dread on Dark Prophecy and Ritual milestones.

Each study writes an omen in `[Chronicle]` and a coordinate-free Dossier clue for defenders.

### Dual-branch High Priest picker
When two High Priest promotions are unlockable at once, both buttons appear, so Cthulhu can choose *Voice of the Dreaming* or *Abyssal Tithe*, and later *Shroud of Innsmouth* or *Call of the Deep*.

### Defender City Sanity Crises
When a defender city reaches Madness 50, that defender sees a **City Sanity Crisis** banner:
- **Quarantine & Burn Tomes** costs 100 Gold, lowers that city's Madness by 25, and adds 10 Coalition Resolve.
- **Study the Visions** is free, adds 5 Madness, adds 20 Coalition Resolve, and adds a Dossier clue.
Only the owning defender can resolve it, and a cooldown follows.


## 6. Wave 13 additions (v0.14.1)

### Sunken Star-Chart
The sky turns through six constellations, one every 12 turns on Standard speed (scaled by game speed, never shorter than 4 turns):

1. **The Drowned Crown** — +25% Whisper generation.
2. **The Hollow Eye** — +25% Madness from Weave the Dream and Forbidden Tomes.
3. **The Sunken Maw** — Emergence Sites, Abyssal Rifts, and Ritual preparations cost 20% fewer Whispers.
4. **The Shattered Lantern** — defenders gain 50% more Coalition Resolve from Sanity Crises and Expeditions, and Abyssal Expeditions cost 25% less Gold.
5. **The Pale Eclipse** — +1 Dread each turn.
6. **The Great Conjunction** — the Stars Are Right. Once per conjunction, Cthulhu can **Accelerate the Awakening** (before Awakening only: 10 turns sooner, +15 Dread) or **Deepen the Veil** (+100 Whispers, -15 Coalition Resolve, +15 Madness in the most troubled rival city).

Cthulhu always sees the current constellation. Defenders see it once the first omen has been recorded. A shift is written once in the Chronicle.

### Defender Abyssal Expeditions
From Omen Tier II, or with 2 Dossier clues, a defender who is not on the Old Ones team can launch an expedition. Each defender then waits 15 turns on Standard speed (scaled by game speed, never shorter than 4 turns).

- **Chart the Abyssal Trench** costs 150 Gold (112 during the Shattered Lantern). It records the bearing and distance to the nearest prepared emergence site, or to sunken R'lyeh, and adds 15 Coalition Resolve (22 during the Shattered Lantern) when the Coalition can gain Resolve.
- **Disrupt the Ley-Lines** needs Omen Tier III or the Awakening. It costs 200 Gold (150 during the Shattered Lantern) and drains 40 Whispers. Before the Awakening it delays it by 3 turns, up to 12 turns across the whole game. After the Awakening it adds 25 Coalition Resolve (37 during the Shattered Lantern).
