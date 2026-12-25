# The Old Ones — v0.5 Wave 3 Summary (Hastur, World Crises, MP Fuzz & Telemetry Page)

Branch: `holiday-sprint/v03-playable-slice` (continuing from v0.4; `design/v2`, PR #1, and `main` untouched).

---

## 1. Third Complete Data-Driven Lore Pack — Hastur, The King in Yellow
- **SQL & Schema (`Data/LorePack_Hastur.sql`, `OldOnes_LorePackSchema.sql`, `OldOnes_Civ.sql`, `OldOnes_Units.sql`, `OldOnes_Config.sql`):**
  - Leader: `LEADER_OLDONES_HASTUR` (atlas slot 2), unique awakened unit `UNIT_OLDONES_PALLID_MASK` (Combat 74, Moves 5).
  - Signature mechanic: **The Play in Two Acts / Yellow Sign Contagion** — bonus Madness from Theater Squares & Holy Sites (+20), passive `MadnessContagionPerTurn` between linked cities, `THEATRICAL` AI Boss archetype, and **16 unique Hastur omens** across Tiers 1-4 (**62 total data-driven omens** across all 3 packs).
- **Civ VI-Style Assets & Audio:**
  - `tools/build_assets.py` expanded to **38 uncompressed 32-bit BGRA `.dds` files** (adding Hastur leader portrait across 7 sizes, Pallid Mask unit icon across 7 sizes, and `Art/Overlays/OldOnes_Carcosa_Banner.dds` 1024x576 sepia-parchment Historic Moment banner). Preview updated in `docs/ASSET_PREVIEW.png`.
  - `tools/build_audio.py` expanded to **10 non-clipping 44.1 kHz 16-bit PCM `.wav` SFX** (adding `OldOnes_Hastur_Masquerade.wav` and `OldOnes_Crisis_Alert.wav`).

## 2. Dynamic Mid-Game World Crises & 3-Rank Cultist Faction Escalation
- **`Scripts/OldOnes_Crises.lua` + `Data/OldOnes_Crises.sql`:**
  - **4 deterministic, MP-safe Mid-Game World Crises** (*The Innsmouth Investigation*, *Tide of Dead Leviathans*, *The Forbidden Play Opens*, *Schism of the Hidden Choir*) with synced **Suppress & Conceal** vs **Escalate & Harvest** player operations and rival World Responses.
  - **3-Rank Cultist Escalation** (*Initiate -> Acolyte -> High Priest*) scaling Sway & Madness output while adding Exposure tension.
  - Wired into `OldOnes_Gameplay.lua`, `OldOnes_AIBoss.lua` (deterministic AI Boss Crisis resolution), and `UI/OldOnes_PrepPanel.xml/.lua` (live Crisis Banner + Cultist Rank tracker + dynamic Awakening Banner DDS).

## 3. Automated Multiplayer Desync & Save-Load Fuzz Suite (`tools/run_mp_fuzz_tests.py`)
- Executes **120 randomized multi-seed campaigns** (40 Cthulhu, 40 Nyarlathotep, 40 Hastur; Human + AI Boss; Standard + Online speeds) across 2 independent `fengari` Lua VMs with **mid-campaign Save -> JSON Serialize -> Fresh-VM Reload -> Continue** checkpoints.
- **Caught & fixed 3 real bugs** before live testing: `cultistCount` nil typo & `PickTargetForeignCity` signature in Hastur's `THEATRICAL` AI Boss, plus a subtle post-omen `PublishNetworkSummary()` Save/Reload state-sync bug in `OldOnes_Gameplay.lua`!
- **Final result:** **120/120 campaigns PASS — 5,280 turn hashes checked, 120 Save->Reloads, 0 desyncs**.

## 4. Interactive Campaign-Replay & Balance-Telemetry Visualizer Page
- **21,600-game Monte Carlo simulation** (`tools/balance_sim.py`) across all 3 Lore Packs + AI Boss Mode (`docs/BALANCE_SIM_REPORT.md` & `docs/telemetry_v05.json`).
- Interactive Page: **[The Old Ones v0.5 — Campaign Replay & Balance Telemetry](https://cursor.com/canvas/store-549aa213-94bd-4330-aaa1-855d82e2c8b5/17d373aa-2406-447c-a2ab-613af3250ad5)** with turn scrubber / play-pause replay for all 3 Elder Gods, live charts, event timeline, and filterable 3-pack balance table.

## 5. Turnkey Family Game Night Guide
- Written in plain English at `docs/FAMILY_GAME_NIGHT_GUIDE.md`.

## 6. Offline Verification Summary (100% Pass; Live Civ VI Still Pending)
- `python3 tools/validate.py`: **PASS** (59 modinfo files, 12 gameplay SQL vs base schema, 3 Lore Packs, 15 WinConditions, 62 Omens, 4 Crises, 3 Cultist Ranks, 9 Players rows, 5 Lua 5.1 files, **298/298** `LOC_` tags, **38/38** `.dds`, **10/10** `.wav`).
- `python3 tools/run_lua_tests.py`: **66 passed, 0 failed** across 14 suites.
- `python3 tools/run_mp_fuzz_tests.py`: **120/120 campaigns PASS** (5,280 turn hashes, 120 Save->Reloads, **0 desyncs**).
- `python3 tools/balance_sim.py`: **21,600 simulated games** (all 3 Lore Packs & AI Boss tuned to Standard 6p medians **T140-T249**).
