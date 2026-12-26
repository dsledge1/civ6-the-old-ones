# The Old Ones — Family Game Night Quick-Start Host Guide (v0.5)

Welcome to **The Old Ones** for Civilization VI! This guide gets a 3-player (or larger) Steam multiplayer lobby running in under 10 minutes — either **1v2 Asymmetric (Human Old One)** or **3-Player Co-op vs AI Boss**.

> **Note:** v0.5 has passed 100% of offline schema, Lua, multiplayer lockstep fuzz, and balance checks, and is ready for its first live Civilization VI PC test.

---

## 1. Install the Mod (All Players)
Every player in the Steam multiplayer lobby needs the exact same mod folder:
1. Copy `prototype/OldOnes` from this repo into your Civ VI Mods folder on Windows:
   `Documents\My Games\Sid Meier's Civilization VI\Mods\OldOnes\`
   *(Verify `OldOnes.modinfo` sits directly inside `Mods\OldOnes\`, not nested twice.)*
2. Launch **Civilization VI** -> **Additional Content** -> **Mods** -> confirm **The Old Ones** is **Enabled**.
3. Restart to the Main Menu once so all 38 `.dds` icon atlases and overlays index cleanly.

---

## 2. Lobby Setup — Mode A: 3-Player Asymmetric (1 Human Old One vs 2 Human Civs)
1. **Multiplayer** -> **Internet (Unified PC Play)** or **LAN** -> **Create Game**.
2. Recommended settings for a 2-3 hour family session:
   - **Game Speed:** `Online` (Awakening scales automatically to **Turn 100**; use `Standard` for Turn 200).
   - **Map:** `Continents and Islands` or `Small Continents` (plenty of ocean & coastal cities for Rifts and Deep Ones).
   - **Map Size:** `Tiny` (4 players) or `Small` (6 players, adding 2-3 AI civs for richer Shadow Cabal & Dreaming play).
   - **Ruleset:** `Expansion: Gathering Storm` (unlocks real coastal flooding & climate disasters; base game / Rise & Fall also supported via fallbacks).
3. **Advanced Setup -> The Old Ones options:**
   - `The Old Ones Mode`: **ON**
   - `Lore Pack`: Choose **Cthulhu**, **Nyarlathotep**, or **Hastur**
   - `Awakening Turn`: `200` (scales to 100 on Online speed)
   - `Omens Engine`: **ON** (4-tier atmospheric warnings + 2D screen-edge overlays)
   - `R12 Victory Protection`: **ON** (lets human civs win Domination/Culture cleanly before Awakening)
4. **Player Slots:**
   - **Host (or volunteer):** Select **The Old Ones** and pick **Cthulhu**, **Nyarlathotep**, or **Hastur**.
   - **Family Players:** Pick any standard Civilization VI leaders.

---

## 3. Lobby Setup — Mode B: 3-Player Co-op vs AI-Held Elder God Boss
Want everyone on the same side fighting an unseen cosmic threat together?
1. Use the exact same lobby settings as Mode A.
2. Assign all human players to standard Civ VI leaders (optionally on the same Team).
3. Set one **AI slot** to **The Old Ones** and pick your boss:
   - **Cthulhu (`ABYSSAL` AI):** Opens Abyssal Rifts, floods coasts, and builds toward the Summoning Ritual.
   - **Nyarlathotep (`MANIPULATOR` AI):** Builds a covert Cultist network, pushes Shadow Cabal when Exposure is low, and pivots to The Dreaming if hunted.
   - **Hastur (`THEATRICAL` AI):** Stages the Yellow Play in Theater Squares, spreads passive Madness contagion, and summons Pallid Masks on Awakening.
4. The AI Boss runs deterministically in lockstep on every client and resolves Mid-Game World Crises automatically.

---

## 4. Elder God Quick-Reference Cards

| Elder God | Signature Playstyle | Best Win Paths | Unique Awakened Unit | Awakening Banner |
|---|---|---|---|---|
| **Cthulhu** *(Leader 0)* | Abyssal Rifts, coastal flooding, Deep One swarms | **The Sunken Age**, **Summoning Ritual**, **Conquest** | **Star-Spawn** & **Spawn of Cthulhu** | R'lyeh Rising |
| **Nyarlathotep** *(Leader 1)* | 30% lower Exposure, covert court manipulation | **Shadow Cabal**, **The Dreaming** | **Faceless Herald** (78 CS, 4 Moves) | R'lyeh Rising |
| **Hastur** *(Leader 2)* | Bonus Madness from Theater Squares & Holy Sites + passive Yellow Sign Contagion | **The Dreaming**, **Shadow Cabal** | **Pallid Mask** (74 CS, 5 Moves) | Carcosa Rising |

### Mid-Game World Crises & Cultist Ranks
- **4 World Crises** trigger once per game as tension escalates (*Innsmouth Investigation*, *Tide of Dead Leviathans*, *The Forbidden Play Opens*, *Schism of the Hidden Choir*). Choose **Suppress & Conceal** (lower Exposure) or **Escalate & Harvest** (big gains, but triggers a rival World Response!).
- **Cultist Ranks:** Infiltrations and Dream-Weaves earn XP, promoting your cult from **Initiate (Rank 1)** -> **Acolyte (Rank 2: +25% Sway/Madness)** -> **High Priest (Rank 3: +55% Sway/Madness, +5 Exposure tension)**.

---

## 5. Optional 5-Minute Wwise Audio Pack
The mod ships with **10 ready-to-pack 44.1 kHz 16-bit PCM `.wav` files** under `prototype/OldOnes/Audio/`.
- The mod works silently out of the box if you skip this step.
- To enable custom whispers, bronze horns, crisis bells, and Hastur's haunted waltz in-game, follow `prototype/OldOnes/Audio/WWISE_BUILD_GUIDE.md` using **Wwise 2015.1.9** (the exact version Civ VI requires).

---

## 6. Troubleshooting & Reading Logs
If anything looks off during your first live test:
1. Open `Documents\My Games\Sid Meier's Civilization VI\Logs\`
2. Check **`Database.log`** for any SQL errors on load.
3. Check **`Lua.log`** and search for `[OldOnes]` — every turn, Omen, Crisis, AI Boss action, and Awakening wave logs cleanly there.
4. Use the in-game **Debug Ping** button in the Old Ones Preparation Panel to confirm multiplayer script operations are syncing across all clients.

---

## Wave 4 (v0.6) Additions for Game Night
- **4th Elder God — Yog-Sothoth, The Key and the Gate:** Spawns the **Dunwich Horror** (hidden planar stalker traversing mountains & ocean) and links open Abyssal Rifts into **Planar Gateways** (+25% ritual/phase-shift power).
- **Optional Secret Cultist Traitor Mode:** Enable **Secret Cultist Mode** in the lobby setup (3–6 players) to secretly assign one rival player as an Old Ones collaborator with covert sabotage operations (*Drain Sanity*, *Open Coastal Gate*, *Leak Intel*) and an **Inquisition Unmask Vote** for loyal players.
- **Post-Awakening Sanity Collapse Endgame:** After Awakening, the world escalates through 4 Collapse Stages with Corrupted Wonders, Dynamic Map Mutations, and an **Elder Sign Counter-Alliance** for surviving civs.
- **Prep Dashboard Toggle:** Click the pinned **Old Ones** toggle button on the right edge of the HUD at any time from Turn 1 to open/collapse the Preparation Dashboard, unlock Eldritch Arcana, or promote your 3 unique Eldritch Governors.
