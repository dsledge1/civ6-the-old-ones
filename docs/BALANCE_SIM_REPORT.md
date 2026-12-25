# The Old Ones v0.4 — Multi-Lore & AI Boss Monte Carlo Balance Report

- **Total simulated games:** **14,400** (Cthulhu: 250 runs/config; Nyarlathotep: 150 runs/config)
- **Parameters source:** Live SQLite load of `LorePack_Cthulhu.sql` + `LorePack_Nyarlathotep.sql`
- **Modes:** All 5 focused win paths + **AI_BOSS** co-op mode across Standard & Online speeds and 3, 6, 8 players

## v0.3 vs v0.4 Before/After Comparison (Cthulhu, Standard 6p, Awaken T200)

| Win Path | v0.3 Median (Primary %) | v0.4 Median (Primary %) | Change & Tuning Impact |
|---|---|---|---|
| **CABAL** | T236 (19.2%) | **T245** (0.0%) | Lowered AlignedSway 65->60 & Aligned% 75->65, slower Leader Sway decay |
| **RITUAL** | T127 (89.6%) | **T188** (70.0%) | Raised RitualDreadTarget 1300->1850 so Ritual lands in late pre-awakening |
| **CONQUEST** | T225 (100.0%) | **T228** (100.0%) | Unchanged post-awakening crisis window right after T200 |
| **SUNKEN_AGE** | T71 (100.0%) | **T164** (96.4%) | Rift cost 2->3, CO2/turn 4->3, Flood% 40->50, targetCO2 2400->3400 |
| **DREAMING** | T247 (0.0%) | **T248** (0.0%) | Added Collective Dream +15 splash to sibling cities so 6p-8p Dreaming is viable |

## LORE_PACK_CTHULHU (250 runs/config)

### Standard Speed (100%, Awaken T200)

| Players | Strategy | Win Rate | Primary % | Median | P25-P75 | T2/T3/T4 Omens | Avg Counterplay |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 7.6% | T201 | T92-T212 | 40 / 82 / 184 | 54.0 |
| 3 | **RITUAL** | 100.0% | 90.4% | T137 | T136-T197 | 62 / 136 / - | 0.4 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T208 | T202-T217 | 37 / 104 / 193 | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 88.4% | T148 | T147-T171 | 93 / 172 / - | 2.8 |
| 3 | **DREAMING** | 100.0% | 88.0% | T49 | T45-T57 | 48 / 144 / - | 17.8 |
| 3 | **AI_BOSS** | 100.0% | 100.0% | T147 | T146-T171 | 77 / 147 / - | 2.8 |
| 6 | **CABAL** | 97.2% | 0.0% | T245 | T229-T266 | 61 / 117 / 199 | 97.2 |
| 6 | **RITUAL** | 100.0% | 70.0% | T188 | T188-T217 | 78 / 163 / - | 0.3 |
| 6 | **CONQUEST** | 100.0% | 100.0% | T228 | T217-T241 | 44 / 123 / 198 | 0.0 |
| 6 | **SUNKEN_AGE** | 99.6% | 96.4% | T164 | T164-T166 | 106 / 187 / - | 2.3 |
| 6 | **DREAMING** | 96.8% | 0.0% | T248 | T230-T264 | 84 / 176 / - | 61.1 |
| 6 | **AI_BOSS** | 100.0% | 100.0% | T203 | T197-T233 | 90 / 175 / - | 3.5 |
| 8 | **CABAL** | 89.6% | 0.0% | T259 | T241-T282 | 72 / 142 / - | 97.7 |
| 8 | **RITUAL** | 98.8% | 0.0% | T259 | T242-T277 | 86 / 177 / - | 0.0 |
| 8 | **CONQUEST** | 100.0% | 100.0% | T230 | T222-T241 | 47 / 134 / - | 0.0 |
| 8 | **SUNKEN_AGE** | 99.6% | 99.6% | T150 | T150-T151 | 116 / 187 / - | 1.7 |
| 8 | **DREAMING** | 92.8% | 0.0% | T258 | T239-T277 | 96 / 192 / - | 35.0 |
| 8 | **AI_BOSS** | 98.4% | 98.4% | T245 | T234-T268 | 96 / 187 / - | 3.6 |

### Online Speed (50%, Awaken T100)

| Players | Strategy | Win Rate | Primary % | Median | P25-P75 | T2/T3/T4 Omens | Avg Counterplay |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 88.0% | T44 | T42-T48 | 22 / 42 / 80 | 7.9 |
| 3 | **RITUAL** | 100.0% | 99.2% | T52 | T52-T52 | 28 / 70 / - | 0.2 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T108 | T103-T116 | 18 / 46 / - | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 99.6% | T66 | T65-T66 | 42 / 74 / - | 0.8 |
| 3 | **DREAMING** | 100.0% | 100.0% | T18 | T18-T20 | 22 / - / - | 1.5 |
| 3 | **AI_BOSS** | 100.0% | 100.0% | T64 | T64-T65 | 36 / 68 / - | 0.9 |
| 6 | **CABAL** | 72.4% | 0.0% | T131 | T119-T143 | 31 / 56 / 97 | 83.1 |
| 6 | **RITUAL** | 99.6% | 98.8% | T70 | T70-T70 | 35 / 86 / - | 0.2 |
| 6 | **CONQUEST** | 92.8% | 92.8% | T127 | T117-T138 | 21 / 56 / 99 | 0.0 |
| 6 | **SUNKEN_AGE** | 100.0% | 99.6% | T74 | T73-T75 | 50 / 88 / - | 1.0 |
| 6 | **DREAMING** | 82.0% | 68.0% | T50 | T46-T72 | 38 / 80 / - | 35.0 |
| 6 | **AI_BOSS** | 100.0% | 100.0% | T86 | T86-T88 | 42 / 79 / - | 1.1 |
| 8 | **CABAL** | 47.2% | 0.0% | T145 | T133-T152 | 36 / 66 / 100 | 90.0 |
| 8 | **RITUAL** | 90.8% | 81.2% | T82 | T82-T82 | 38 / 79 / - | 0.2 |
| 8 | **CONQUEST** | 89.2% | 89.2% | T129 | T121-T137 | 24 / 62 / - | 0.0 |
| 8 | **SUNKEN_AGE** | 100.0% | 100.0% | T69 | T68-T69 | 56 / - / - | 0.7 |
| 8 | **DREAMING** | 27.6% | 3.6% | T143 | T128-T149 | 42 / 90 / - | 61.8 |
| 8 | **AI_BOSS** | 95.6% | 95.6% | T100 | T98-T102 | 46 / 86 / - | 1.5 |

## LORE_PACK_NYARLATHOTEP (150 runs/config)

### Standard Speed (100%, Awaken T200)

| Players | Strategy | Win Rate | Primary % | Median | P25-P75 | T2/T3/T4 Omens | Avg Counterplay |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 41.3% | T88 | T84-T96 | 32 / 75 / 183 | 19.4 |
| 3 | **RITUAL** | 100.0% | 65.3% | T168 | T167-T202 | 88 / - / - | 0.3 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T207 | T202-T217 | 64 / 163 / - | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 16.7% | T211 | T204-T218 | 117 / - / - | 2.7 |
| 3 | **DREAMING** | 100.0% | 100.0% | T39 | T36-T44 | 40 / - / - | 3.6 |
| 3 | **AI_BOSS** | 100.0% | 100.0% | T86 | T84-T92 | 32 / 74 / - | 12.4 |
| 6 | **CABAL** | 98.7% | 0.0% | T241 | T225-T267 | 52 / 116 / - | 107.8 |
| 6 | **RITUAL** | 98.7% | 0.0% | T239 | T226-T251 | 105 / - / - | 0.0 |
| 6 | **CONQUEST** | 100.0% | 100.0% | T227 | T218-T240 | 72 / 180 / - | 0.0 |
| 6 | **SUNKEN_AGE** | 98.7% | 21.3% | T244 | T230-T256 | 130 / - / - | 3.3 |
| 6 | **DREAMING** | 97.3% | 1.3% | T243 | T228-T270 | 80 / 188 / - | 71.6 |
| 6 | **AI_BOSS** | 98.0% | 98.0% | T249 | T229-T270 | 52 / 116 / 195 | 111.9 |
| 8 | **CABAL** | 93.3% | 0.0% | T259 | T240-T278 | 72 / 148 / - | 111.4 |
| 8 | **RITUAL** | 97.3% | 0.0% | T256 | T237-T274 | 113 / - / - | 0.0 |
| 8 | **CONQUEST** | 100.0% | 100.0% | T231 | T222-T243 | 78 / 192 / - | 0.0 |
| 8 | **SUNKEN_AGE** | 100.0% | 94.0% | T215 | T214-T216 | 139 / - / - | 2.8 |
| 8 | **DREAMING** | 91.3% | 0.0% | T259 | T241-T279 | 96 / 200 / - | 47.8 |
| 8 | **AI_BOSS** | 92.0% | 92.0% | T260 | T240-T286 | 70 / 147 / - | 112.1 |

### Online Speed (50%, Awaken T100)

| Players | Strategy | Win Rate | Primary % | Median | P25-P75 | T2/T3/T4 Omens | Avg Counterplay |
|---:|---|---:|---:|---:|---|---|---:|
| 3 | **CABAL** | 100.0% | 99.3% | T42 | T40-T44 | 18 / 39 / - | 3.1 |
| 3 | **RITUAL** | 100.0% | 94.0% | T65 | T65-T65 | 40 / - / - | 0.3 |
| 3 | **CONQUEST** | 100.0% | 100.0% | T109 | T103-T118 | 30 / 82 / - | 0.0 |
| 3 | **SUNKEN_AGE** | 100.0% | 92.0% | T94 | T94-T97 | 54 / - / - | 1.5 |
| 3 | **DREAMING** | 100.0% | 100.0% | T18 | T18-T20 | 18 / - / - | 1.7 |
| 3 | **AI_BOSS** | 100.0% | 100.0% | T42 | T40-T42 | 18 / 39 / - | 2.9 |
| 6 | **CABAL** | 82.7% | 0.0% | T110 | T99-T133 | 30 / 58 / 97 | 66.0 |
| 6 | **RITUAL** | 89.3% | 77.3% | T87 | T87-T87 | 48 / - / - | 0.2 |
| 6 | **CONQUEST** | 96.7% | 96.7% | T127 | T118-T136 | 35 / 83 / - | 0.0 |
| 6 | **SUNKEN_AGE** | 98.7% | 94.7% | T108 | T106-T110 | 61 / - / - | 1.5 |
| 6 | **DREAMING** | 97.3% | 96.0% | T40 | T38-T46 | 34 / 86 / - | 14.3 |
| 6 | **AI_BOSS** | 84.0% | 84.0% | T107 | T100-T135 | 30 / 58 / 98 | 67.9 |
| 8 | **CABAL** | 36.7% | 0.0% | T140 | T131-T147 | 36 / 70 / - | 93.0 |
| 8 | **RITUAL** | 96.7% | 87.3% | T103 | T103-T103 | 52 / - / - | 0.1 |
| 8 | **CONQUEST** | 96.7% | 96.7% | T128 | T121-T138 | 38 / 89 / - | 0.0 |
| 8 | **SUNKEN_AGE** | 100.0% | 100.0% | T97 | T97-T98 | 67 / - / - | 1.2 |
| 8 | **DREAMING** | 60.7% | 47.3% | T82 | T74-T100 | 40 / 94 / - | 52.8 |
| 8 | **AI_BOSS** | 45.3% | 45.3% | T140 | T131-T149 | 36 / 70 / - | 90.3 |
