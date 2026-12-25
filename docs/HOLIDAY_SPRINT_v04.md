# The Old Ones — v0.4 Creative Assets, Second Lore Pack & AI Boss Mode

Branch: `holiday-sprint/v03-playable-slice` (continuing from v0.3; `design/v2`, PR #1, and `main` remain untouched).

---

## 1. Civ VI–Style Visual Asset Pack (`tools/build_assets.py` + `Data/OldOnes_Icons.xml`)
- **37 uncompressed 32-bit BGRA `.dds` files** (standard 128-byte DDS header, validated byte-for-byte by `tools/validate.py`):
  - `ICON_ATLAS_OLDONES_LEADERS` (256..32 px): sculpted-painterly Civ VI–style circular portraits for **Cthulhu** (slot 0) and **Nyarlathotep** (slot 1).
  - `ICON_ATLAS_OLDONES_CIV` (256..22 px): flat two-tone Civ VI–style Old Ones emblem.
  - `ICON_ATLAS_OLDONES_UNITS` (256..22 px): Sunken Lair, Deep One, Cultist, Spawn of Cthulhu, Star-Spawn, and Faceless Herald in Civ VI antique-gold / sea-teal / parchment palette.
  - `ICON_ATLAS_OLDONES_ACTIONS` (256..22 px): Whispers, Dread, Abyssal Rift, Dream-Weave, Sanity Purge, and Infiltrate.
  - `Art/Overlays/OldOnes_Awakening_Banner.dds` (1024×576): sepia-ink parchment Historic Moment banner for R'lyeh Rising.
  - **4 translucent 2D screen-edge Omen overlays** (1280×720 BGRA `.dds`): `OldOnes_Overlay_T1_Whispers.dds` through `OldOnes_Overlay_T4_Rising.dds` (center stays 100% transparent).
- Contact sheet preview: `docs/ASSET_PREVIEW.png`.

## 2. Synthesized Wwise-Ready `.wav` Audio Pack (`tools/build_audio.py` + `prototype/OldOnes/Audio/`)
- **8 non-clipping 44.1 kHz 16-bit PCM `.wav` sound effects** (-1.5 dBFS peak, deterministic DSP):
  - `OldOnes_Omen_T1_Whisper.wav` (2.8s), `OldOnes_Omen_T2_Portent.wav` (3.5s), `OldOnes_Omen_T3_Rupture.wav` (4.0s), `OldOnes_Omen_T4_Rising.wav` (5.0s)
  - `OldOnes_Awakening_Horn.wav` (6.0s), `OldOnes_Action_Infiltrate.wav` (1.6s), `OldOnes_Action_Rift.wav` (2.2s), `OldOnes_Action_Ritual.wav` (3.0s)
- Includes `Audio/OldOnes_SFX.ini` loader template and `Audio/WWISE_BUILD_GUIDE.md` (5-minute packing steps for **Wwise 2015.1.9**).

## 3. Second Playable Lore Pack — Nyarlathotep (`Data/LorePack_Nyarlathotep.sql`)
- Proves the data-driven multi-lore architecture end-to-end with zero hardcoded Cthulhu assumptions:
  - Leader: `LEADER_OLDONES_NYARLATHOTEP` (The Crawling Chaos), unique awakened unit `UNIT_OLDONES_FACELESS_HERALD` (Combat 78, Moves 4).
  - Gameplay twist: 30% less Exposure gain (`ExposureMultiplierPct = 70`), higher Shadow Cabal & Dreaming leverage (`DreamWeaveSplash = 32`), weighted win paths, and **16 distinct Nyarlathotep omens** across Tiers 1–4 (46 total omens across both packs).
  - Selectable via `OLDONES_LORE_PACK` setup option or leader selection.

## 4. Custom Preparation Step Dashboard & AI-Held Boss Mode
- **Dashboard UI (`UI/OldOnes_PrepPanel.xml` + `.lua`):** Dynamic leader portrait + civ emblem header, visual progress bars (Dread, Exposure, Omen Tension), **Cultist Network Tracker** (Aligned civs, Infiltrated cities, Dreaming cities, active Rifts, prepared Sites), next-tier Omen preview, `.dds` 2D overlays, Awakening Historic Moment banner, and Wwise `UI.PlaySound` hooks.
- **AI-Held Boss Mode (`Scripts/OldOnes_AIBoss.lua`):** Deterministic, MP-safe AI strategist enabling co-op human play against an AI Old One. Adapts to active Lore Pack (`ABYSSAL` for Cthulhu; `MANIPULATOR` for Nyarlathotep).

## 5. Verification Summary (100% Offline Pass; Live Civ VI Still Untested)
- **`tools/validate.py`:** PASS — 55 modinfo files, 10 gameplay SQL files vs base schema, 2 Lore Packs, 10 WinConditions, 46 Omens, 4 Lua 5.1 scripts, **211/211** `LOC_` tags, **37/37** BGRA `.dds` files, **8/8** 44.1 kHz `.wav` files.
- **`tools/run_lua_tests.py`:** **53 passed, 0 failed** across 12 suites (including Nyarlathotep Lore Pack switching, Faceless Herald Awakening, and 60-turn 2-client deterministic MP sync for BOTH Cthulhu and Nyarlathotep AI Bosses).
- **`tools/balance_sim.py`:** **14,400 simulated games** across both Lore Packs + AI Boss Mode (`docs/BALANCE_SIM_REPORT.md`). Standard 6p Cthulhu medians moved from v0.3 (`SUNKEN_AGE` T71, `RITUAL` T127) to v0.4 (`SUNKEN_AGE` **T164**, `RITUAL` **T188**, `AI_BOSS` **T203**, `CONQUEST` **T228**, `CABAL` **T245**, `DREAMING` **T248**).
