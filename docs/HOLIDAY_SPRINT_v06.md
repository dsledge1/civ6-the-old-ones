# The Old Ones — Wave 4 (v0.6) Release Notes

**Branch:** `holiday-sprint/v03-playable-slice`  
**Scope:** Live Playtest Fixes + 4th Elder God (Yog-Sothoth) + Secret Cultist Traitor Mode + Post-Awakening Sanity Collapse Endgame + Deterministic Visual Replay Theater

---

## Part A — Live Civ VI Playtest Fixes
1. **Loading Screen & 2D Fallback Leader Art (replacing Cleopatra):**
   - Added `LoadingInfo` and `DiplomacyInfo` rows in `Data/OldOnes_Civ.sql` for all 4 leaders (Cthulhu, Nyarlathotep, Hastur, Yog-Sothoth).
   - Added `ArtDefs/FallbackLeaders.artdef` and baked 4 `OldOnes_Loading_*.dds` (512×512) + 4 `OldOnes_Fallback_*.dds` (1024×576) uncompressed 32-bit BGRA DDS textures, imported in both `FrontEndActions` and `InGameActions` in `OldOnes.modinfo`.
   - Expanded total DDS atlas & overlay assets to **46 verified files** (including distinct painterly portrait for Yog-Sothoth and unit slot 7 for the Dunwich Horror).
2. **Unique Eldritch Governors (`Data/OldOnes_Governors.sql`):**
   - Added 3 Old Ones–exclusive data-driven governors (`GOVERNOR_OLDONES_OBED_MARSH`, `GOVERNOR_OLDONES_ALHAZRED`, `GOVERNOR_OLDONES_WHATELEY`) with 6 custom promotions each (**18 promotions total**) stored in custom `OldOnes_Governors` / `OldOnes_GovernorPromotions` tables (100% compatible across Base Game, Rise & Fall, and Gathering Storm without mutating vanilla governor tables).
   - Unlocked deterministically in MP via `GameEvents.OldOnes_UnlockGovPromo`.
3. **Unique Eldritch Arcana & Forbidden Lore (`Data/OldOnes_Arcana.sql`):**
   - Added 12 Old Ones–exclusive doctrines (**6 Eldritch Arcana** + **6 Forbidden Lore**) unlocked via Dread through MP-safe `GameEvents.OldOnes_UnlockArcana`, giving the Old Ones player an authentic cosmic progression instead of vanilla Animal Husbandry / Pottery.
4. **Always-Visible Preparation Dashboard Toggle (`UI/OldOnes_PrepPanel.xml` & `.lua`):**
   - Added a pinned right-edge toggle button (`OldOnesToggleBtn`) so the Old Ones player can always open/collapse the Preparation Dashboard on Turn 1, plus inline Arcana, Governor, and Collapse Stage controls.

---

## Part B — Wave 4 (v0.6) Systems
1. **4th Elder God Lore Pack — Yog-Sothoth, The Key and the Gate (`Data/LorePack_YogSothoth.sql`):**
   - Leader: `LEADER_OLDONES_YOG_SOTHOTH` across all 3 rulesets (Base, R&F, GS; 12 `Players` rows total).
   - Unique Unit: **Dunwich Horror** (`UNIT_OLDONES_DUNWICH_HORROR`, Combat 76, Moves 5, hidden planar stalker traversing mountains & ocean).
   - Unique Mechanic: **Planar Gateways** (`PlanarGateBonus = 25`) — deterministic rift-linking bonus & unit phase-shift across open Rifts.
   - **16 Yog-Sothoth Omens** (bringing the mod to **78 omens total** across 4 Lore Packs) + `PLANAR` AI Boss personality in `Scripts/OldOnes_AIBoss.lua`.
2. **Optional "Secret Cultist Among Players" Traitor Mode (`Data/OldOnes_SecretCultist.sql` & `Scripts/OldOnes_SecretCultist.lua`):**
   - Front-end config toggle `OLDONES_SECRET_CULTIST_MODE` (for 3–6 player family multiplayer).
   - Deterministic MP-safe Turn-1 traitor assignment, 3 covert sabotage ops (`SC_OP_DRAIN_SANITY`, `SC_OP_COASTAL_GATE`, `SC_OP_LEAK_INTEL`), Inquisition Unmask Vote (`GameEvents.OldOnes_UnmaskVote`), and Shared Shadow Victory.
3. **Post-Awakening Global Sanity Collapse Endgame (`Data/OldOnes_Endgame.sql` & `Scripts/OldOnes_Endgame.lua`):**
   - Front-end config toggle `OLDONES_ENDGAME_COLLAPSE` (default ON).
   - 4 escalating Global Sanity Collapse stages, Elder Sign Counter-Alliance formation, Corrupted Wonders near Rifts (`GameEvents.OldOnes_CleanseWonder`), and 3 Dynamic Map-Mutation events (`MUT_COASTAL_SUBSIDENCE`, `MUT_OBSIDIAN_MONOLITH`, `MUT_ELDRITCH_STORM`) — 100% deterministic via `Game.GetRandNum` and `Game.SetProperty`.
4. **Audio (`tools/build_audio.py`):**
   - Expanded to **12 verified 44.1 kHz 16-bit PCM WAV files** (added `OldOnes_Planar_Gate.wav` and `OldOnes_Sanity_Collapse.wav`).
5. **Deterministic Turn-by-Turn Visual Replay Theater & 28,800-Game Balance Telemetry:**
   - Updated `tools/balance_sim.py` to simulate **28,800 games** across all 4 Elder Gods (144 configs) and export `docs/telemetry_v06.json`.
   - Upgraded the interactive Telemetry Page with a 61-hex SVG World Replay Theater (Play/Pause, 1x/2x/4x speed, turn scrubber, Awakening jump, coastal flooding, Planar Gateway ley-lines, Secret Cultist suspicion/unmasking, and Corrupted Wonders).

---

## Verification Summary (Offline, 100% Passing)
- `python3 tools/validate.py`: **PASS** — 17 gameplay SQL files vs real Civ VI schema, 4 Lore Packs, 20 WinConditions, 78 Omens, 4 Crises, 3 Cultist Ranks, 3 Governors / 18 Promotions, 12 Arcana, 3 Secret Cultist Ops, 4 Collapse Stages / 3 Map Mutations, 4/4 leaders complete in `Types`/`Leaders`/`CivilizationLeaders`/`LoadingInfo`/`DiplomacyInfo`, 12 `Players` rows, 7 Lua 5.1 files, **454/454 `LOC_` tags** with **0 missing `Language="en_US"`**, **46/46 `.dds`**, **12/12 `.wav`**.
- `python3 tools/run_lua_tests.py`: **83 passed, 0 failed** across 17 suites.
- `python3 tools/run_mp_fuzz_tests.py`: **160/160 randomized campaigns PASS** (40 per Elder God, Human + AI Boss, Secret Cultist + Post-Awakening Endgame), **7,040 turn hashes checked**, **160 mid-game Save→Reloads**, **0 desyncs**.
