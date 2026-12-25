# The Old Ones v0.3 — Monte Carlo Balance Simulation Report

- **Runs per configuration:** 250 (30 configurations = **7,500 simulated games**)
- **Parameters source:** `prototype/OldOnes/Data/LorePack_Cthulhu.sql` (live SQLite load)
- **Speeds:** Standard (100%, Awaken T200) and Online (50%, Awaken T100)
- **Player counts:** 3, 6, and 8 total major civs (1 Old Ones + 1 human rival + remaining AI majors)

## Standard Speed (100%, Awaken Turn 200)

| Players | Focused Strategy | Win Rate | Primary Path % | Median Win Turn | P25-P75 | T2/T3/T4 Omen Turns | Avg Counterplay Events |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 99.2% | T36 | T36-T36 | 30 / 74 / 177 | 2.1 |
| 3 | **RITUAL** | 100.0% | 95.6% | T94 | T93-T134 | 50 / 134 / - | 0.5 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T206 | T202-T215 | 30 / 82 / 196 | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 100.0% | T64 | T64-T64 | 71 / - / - | 0.5 |
| 3 | **DREAMING** | 100.0% | 0.0% | T211 | T204-T223 | 76 / 172 / - | 44.4 |
| 6 | **CABAL** | 96.4% | 19.2% | T236 | T216-T258 | 42 / 86 / - | 104.0 |
| 6 | **RITUAL** | 100.0% | 89.6% | T127 | T127-T183 | 64 / 163 / - | 0.4 |
| 6 | **CONQUEST** | 100.0% | 100.0% | T225 | T217-T236 | 36 / 101 / 197 | 0.0 |
| 6 | **SUNKEN_AGE** | 100.0% | 100.0% | T71 | T71-T71 | 73 / - / - | 0.6 |
| 6 | **DREAMING** | 98.0% | 0.0% | T247 | T233-T268 | 96 / 191 / - | 42.6 |
| 8 | **CABAL** | 94.0% | 0.0% | T262 | T242-T277 | 49 / 98 / - | 129.1 |
| 8 | **RITUAL** | 99.2% | 72.4% | T149 | T149-T230 | 72 / 177 / - | 0.3 |
| 8 | **CONQUEST** | 100.0% | 100.0% | T230 | T221-T242 | 41 / 111 / 198 | 0.0 |
| 8 | **SUNKEN_AGE** | 100.0% | 100.0% | T65 | T65-T65 | - / - / - | 0.4 |
| 8 | **DREAMING** | 92.0% | 0.0% | T259 | T243-T278 | 105 / 195 / - | 30.5 |

## Online Speed (50%, Awaken Turn 100)

| Players | Focused Strategy | Win Rate | Primary Path % | Median Win Turn | P25-P75 | T2/T3/T4 Omen Turns | Avg Counterplay Events |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 100.0% | T22 | T22-T22 | 19 / - / - | 0.4 |
| 3 | **RITUAL** | 100.0% | 100.0% | T42 | T42-T42 | 24 / 71 / - | 0.1 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T108 | T103-T116 | 17 / 41 / 94 | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 100.0% | T28 | T28-T28 | 37 / - / - | 0.2 |
| 3 | **DREAMING** | 96.0% | 0.0% | T113 | T106-T126 | 38 / 86 / - | 27.7 |
| 6 | **CABAL** | 90.4% | 65.6% | T52 | T50-T116 | 27 / 48 / 99 | 38.3 |
| 6 | **RITUAL** | 99.6% | 98.4% | T56 | T56-T56 | 31 / 76 / - | 0.2 |
| 6 | **CONQUEST** | 92.0% | 92.0% | T126 | T118-T137 | 20 / 50 / 99 | 0.0 |
| 6 | **SUNKEN_AGE** | 100.0% | 100.0% | T32 | T32-T32 | - / - / - | 0.2 |
| 6 | **DREAMING** | 56.4% | 0.0% | T137 | T128-T149 | 48 / 98 / - | 35.4 |
| 8 | **CABAL** | 49.6% | 0.4% | T142 | T131-T151 | 31 / 54 / 98 | 104.4 |
| 8 | **RITUAL** | 99.2% | 96.8% | T65 | T64-T65 | 34 / 84 / - | 0.2 |
| 8 | **CONQUEST** | 94.4% | 94.4% | T131 | T122-T138 | 23 / 55 / 94 | 0.0 |
| 8 | **SUNKEN_AGE** | 100.0% | 100.0% | T30 | T30-T30 | - / - / - | 0.2 |
| 8 | **DREAMING** | 32.4% | 0.0% | T143 | T133-T155 | 52 / 98 / - | 27.3 |

## Key Pacing Observations & Tuning Recommendations

### Standard Speed, 6-Player Baseline
- **CABAL:** 96.4% overall win rate (19.2% via primary path), median win turn **T236**.
- **RITUAL:** 100.0% overall win rate (89.6% via primary path), median win turn **T127**.
- **CONQUEST:** 100.0% overall win rate (100.0% via primary path), median win turn **T225**.
- **SUNKEN_AGE:** 100.0% overall win rate (100.0% via primary path), median win turn **T71**.
- **DREAMING:** 98.0% overall win rate (0.0% via primary path), median win turn **T247**.

### Concrete Tuning Recommendations for v0.4 Playtesting
1. **The Sunken Age (`SunkenRiftCO2PerTurn` = 18, `SunkenFloodPercent` = 40):** Verify pacing against Summoning Ritual; if Sunken Age finishes before Turn 100 on Standard 6p, raise `targetCO2` from 1800 to 2600 or `SunkenMinRifts` from 2 to 3 so coastal civs have time to unlock Flood Barriers.
2. **The Dreaming (`DreamingCityThreshold` = 75, `DreamingCityPercent` = 60):** On larger maps (8p), Cultists scale well with Theater Square/Holy Site adjacency (+10 bonus). Consider a mid-game defender city project (*Wards of Reason*) to reduce Madness globally.
3. **Shadow Cabal vs. Exposure:** AI purges and human Investigate actions keep Cabal from running away uncontested; if 3-player Cabal finishes too fast, raise `CabalAlignedSway` from 70 to 75.
4. **Summoning Ritual:** Enemy interruption halving Dread creates dramatic swing turns; tie Ritual start to a loud Tier 4 omen banner + horn sting so defenders know where to intercept.
5. **Omens Pacing:** Tier 2 triggers in early-mid game, Tier 3 in mid-late game, and Tier 4 shortly before Awakening or late-game climaxes—giving defenders fair warning without spoiling the lair.
