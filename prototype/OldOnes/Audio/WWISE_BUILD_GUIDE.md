# Wwise 2015.1.9 Soundbank Build Guide — The Old Ones v0.4

Civilization VI's audio engine requires **Audiokinetic Wwise 2015.1.9 (build 5624)** to compile `.wav` files into `.bnk` soundbanks (newer Wwise versions will crash Civ VI on load).

## Included Ready-to-Pack `.wav` Assets (44.1 kHz, 16-bit PCM)

| File | Wwise Event Name (called via `UI.PlaySound`) | Duration | Use |
|---|---|---:|---|
| `OldOnes_Omen_T1_Whisper.wav` | `Play_OldOnes_Omen_Tier1` | 2.8s | Tier 1 Whispers omens |
| `OldOnes_Omen_T2_Portent.wav` | `Play_OldOnes_Omen_Tier2` | 3.5s | Tier 2 Portents omens |
| `OldOnes_Omen_T3_Rupture.wav` | `Play_OldOnes_Omen_Tier3` | 4.0s | Tier 3 Ruptures omens |
| `OldOnes_Omen_T4_Rising.wav` | `Play_OldOnes_Omen_Tier4` | 5.0s | Tier 4 The Rising omens |
| `OldOnes_Awakening_Horn.wav` | `Play_OldOnes_Awakening_Horn` | 6.0s | R'lyeh / Awakening climax |
| `OldOnes_Action_Infiltrate.wav` | `Play_OldOnes_Action_Infiltrate` | 1.6s | Infiltrate / Cultist UI action |
| `OldOnes_Action_Rift.wav` | `Play_OldOnes_Action_Rift` | 2.2s | Open Abyssal Rift UI action |
| `OldOnes_Hastur_Masquerade.wav` | `Play_OldOnes_Hastur_Masquerade` | Hastur eerie waltz-chime & velvet swell |
| `OldOnes_Crisis_Alert.wav` | `Play_OldOnes_Crisis_Alert` | Mid-Game World Crisis brass & bell sting |
| `OldOnes_Action_Ritual.wav` | `Play_OldOnes_Action_Ritual` | 3.0s | Ritual / Dream-Weave UI action |

## 5-Minute Packing Steps (Windows PC)
1. Install **Wwise 2015.1.9** via Audiokinetic Launcher (Archive -> 2015.1.9).
2. Create a new Wwise project (`OldOnes_Audio`), platform `Windows`.
3. Import all 8 `.wav` files from `prototype/OldOnes/Audio/` into `Actor-Mixer Hierarchy -> Default Work Unit` as SFX objects.
4. For each SFX, right-click -> **New Event -> Play** and rename the Event to the exact `Wwise Event Name` in the table above.
5. Switch to the **SoundBank** layout, create a SoundBank named `OldOnes_SFX`, drag all 8 Events into `OldOnes_SFX`, and click **Generate**.
6. Copy the generated `OldOnes_SFX.bnk` + `OldOnes_SFX.ini` into `prototype/OldOnes/Platforms/Windows/audio/` and add the `<UpdateAudio>` action in ModBuddy.
7. Until the `.bnk` is packed, `UI.PlaySound` calls in `OldOnes_PrepPanel.lua` are safely wrapped in `pcall` and silently no-op.
