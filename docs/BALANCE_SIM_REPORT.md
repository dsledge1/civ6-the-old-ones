# The Old Ones v0.6 - 4-Lore-Pack & AI Boss Balance Simulation Report

Offline Monte Carlo simulator hydrated directly from SQLite (all 3 Lore Packs, Crises, Cultist Ranks, Yellow Sign Contagion).
**Total simulated games:** 28,800 (200 runs x 4 Lore Packs x 2 speeds x 3 player counts x 6 strategies).

## LORE_PACK_CTHULHU (AI Boss: ABYSSAL, Exposure: 100%, Contagion: +0/t)

| Speed | Players | Strategy | Win% | Primary% | Median Turn | P10-P90 | Avg Disruptions |
|---|---:|---|---:|---:|---:|---|---:|
| Standard | 3p | CABAL | 100.0% | 0.0% | T210 | T202-T238 | 80.9 |
| Standard | 3p | RITUAL | 100.0% | 88.0% | T137 | T136-T203 | 0.4 |
| Standard | 3p | CONQUEST | 100.0% | 100.0% | T207 | T201-T224 | 0.0 |
| Standard | 3p | SUNKEN_AGE | 100.0% | 87.5% | T118 | T116-T205 | 2.8 |
| Standard | 3p | DREAMING | 100.0% | 71.5% | T45 | T37-T217 | 36.0 |
| Standard | 3p | AI_BOSS | 100.0% | 100.0% | T115 | T115-T166 | 2.4 |
| Standard | 6p | CABAL | 96.5% | 0.0% | T243 | T217-T282 | 67.4 |
| Standard | 6p | RITUAL | 100.0% | 74.0% | T188 | T188-T246 | 0.3 |
| Standard | 6p | CONQUEST | 99.5% | 99.5% | T227 | T212-T252 | 0.0 |
| Standard | 6p | SUNKEN_AGE | 100.0% | 96.5% | T140 | T140-T155 | 2.5 |
| Standard | 6p | DREAMING | 97.5% | 0.0% | T244 | T220-T290 | 81.1 |
| Standard | 6p | AI_BOSS | 100.0% | 100.0% | T175 | T168-T248 | 3.7 |
| Standard | 8p | CABAL | 95.5% | 0.0% | T261 | T230-T295 | 64.5 |
| Standard | 8p | RITUAL | 96.0% | 1.5% | T256 | T224-T290 | 0.0 |
| Standard | 8p | CONQUEST | 100.0% | 100.0% | T231 | T215-T253 | 0.0 |
| Standard | 8p | SUNKEN_AGE | 100.0% | 99.5% | T135 | T134-T136 | 1.6 |
| Standard | 8p | DREAMING | 96.0% | 0.0% | T260 | T229-T299 | 60.3 |
| Standard | 8p | AI_BOSS | 96.0% | 96.0% | T225 | T201-T278 | 4.6 |
| Online | 3p | CABAL | 97.0% | 0.0% | T110 | T101-T135 | 67.5 |
| Online | 3p | RITUAL | 100.0% | 99.5% | T52 | T52-T74 | 0.2 |
| Online | 3p | CONQUEST | 99.5% | 99.5% | T108 | T101-T125 | 0.0 |
| Online | 3p | SUNKEN_AGE | 100.0% | 99.5% | T37 | T37-T45 | 0.5 |
| Online | 3p | DREAMING | 100.0% | 100.0% | T18 | T18-T24 | 2.8 |
| Online | 3p | AI_BOSS | 100.0% | 100.0% | T36 | T36-T45 | 0.5 |
| Online | 6p | CABAL | 70.0% | 0.0% | T138 | T116-T156 | 67.1 |
| Online | 6p | RITUAL | 100.0% | 96.5% | T70 | T70-T102 | 0.2 |
| Online | 6p | CONQUEST | 95.0% | 95.0% | T127 | T112-T146 | 0.0 |
| Online | 6p | SUNKEN_AGE | 100.0% | 100.0% | T53 | T52-T53 | 0.5 |
| Online | 6p | DREAMING | 68.0% | 2.5% | T134 | T114-T155 | 99.1 |
| Online | 6p | AI_BOSS | 99.5% | 99.5% | T61 | T60-T69 | 1.0 |
| Online | 8p | CABAL | 46.5% | 0.0% | T140 | T121-T156 | 60.6 |
| Online | 8p | RITUAL | 92.5% | 82.5% | T82 | T82-T120 | 0.2 |
| Online | 8p | CONQUEST | 92.5% | 92.5% | T130 | T115-T151 | 0.0 |
| Online | 8p | SUNKEN_AGE | 100.0% | 100.0% | T53 | T53-T53 | 0.7 |
| Online | 8p | DREAMING | 53.5% | 0.0% | T142 | T127-T156 | 92.6 |
| Online | 8p | AI_BOSS | 99.5% | 99.5% | T78 | T76-T89 | 1.3 |

## LORE_PACK_NYARLATHOTEP (AI Boss: MANIPULATOR, Exposure: 70%, Contagion: +0/t)

| Speed | Players | Strategy | Win% | Primary% | Median Turn | P10-P90 | Avg Disruptions |
|---|---:|---|---:|---:|---:|---|---:|
| Standard | 3p | CABAL | 100.0% | 0.0% | T212 | T201-T241 | 81.7 |
| Standard | 3p | RITUAL | 100.0% | 63.5% | T167 | T166-T224 | 0.4 |
| Standard | 3p | CONQUEST | 100.0% | 100.0% | T208 | T201-T226 | 0.0 |
| Standard | 3p | SUNKEN_AGE | 100.0% | 84.5% | T177 | T173-T208 | 2.8 |
| Standard | 3p | DREAMING | 100.0% | 99.0% | T40 | T36-T52 | 6.7 |
| Standard | 3p | AI_BOSS | 100.0% | 100.0% | T81 | T67-T160 | 34.9 |
| Standard | 6p | CABAL | 97.5% | 0.0% | T245 | T221-T283 | 74.6 |
| Standard | 6p | RITUAL | 99.0% | 0.0% | T238 | T215-T276 | 0.0 |
| Standard | 6p | CONQUEST | 100.0% | 100.0% | T226 | T211-T253 | 0.0 |
| Standard | 6p | SUNKEN_AGE | 100.0% | 79.5% | T208 | T206-T246 | 3.0 |
| Standard | 6p | DREAMING | 96.5% | 0.0% | T249 | T222-T286 | 95.8 |
| Standard | 6p | AI_BOSS | 98.0% | 98.0% | T241 | T217-T283 | 101.2 |
| Standard | 8p | CABAL | 93.5% | 0.0% | T260 | T233-T295 | 69.3 |
| Standard | 8p | RITUAL | 98.5% | 0.0% | T255 | T228-T298 | 0.0 |
| Standard | 8p | CONQUEST | 100.0% | 100.0% | T231 | T214-T261 | 0.0 |
| Standard | 8p | SUNKEN_AGE | 100.0% | 99.5% | T192 | T190-T193 | 2.6 |
| Standard | 8p | DREAMING | 92.5% | 0.0% | T257 | T230-T298 | 75.5 |
| Standard | 8p | AI_BOSS | 93.0% | 93.0% | T264 | T232-T302 | 81.6 |
| Online | 3p | CABAL | 97.5% | 0.0% | T105 | T59-T128 | 60.2 |
| Online | 3p | RITUAL | 100.0% | 95.0% | T65 | T65-T94 | 0.3 |
| Online | 3p | CONQUEST | 100.0% | 100.0% | T108 | T101-T122 | 0.0 |
| Online | 3p | SUNKEN_AGE | 100.0% | 99.5% | T58 | T56-T68 | 0.9 |
| Online | 3p | DREAMING | 100.0% | 100.0% | T14 | T14-T16 | 1.4 |
| Online | 3p | AI_BOSS | 100.0% | 100.0% | T34 | T30-T36 | 7.8 |
| Online | 6p | CABAL | 68.0% | 0.0% | T132 | T115-T151 | 80.2 |
| Online | 6p | RITUAL | 95.0% | 81.0% | T87 | T87-T130 | 0.2 |
| Online | 6p | CONQUEST | 95.5% | 95.5% | T126 | T110-T147 | 0.0 |
| Online | 6p | SUNKEN_AGE | 100.0% | 100.0% | T78 | T76-T79 | 1.0 |
| Online | 6p | DREAMING | 87.0% | 63.5% | T50 | T34-T144 | 58.1 |
| Online | 6p | AI_BOSS | 74.5% | 74.5% | T125 | T68-T150 | 97.7 |
| Online | 8p | CABAL | 48.5% | 0.0% | T143 | T126-T155 | 66.0 |
| Online | 8p | RITUAL | 92.5% | 80.0% | T103 | T103-T136 | 0.2 |
| Online | 8p | CONQUEST | 92.0% | 92.0% | T130 | T114-T152 | 0.0 |
| Online | 8p | SUNKEN_AGE | 100.0% | 100.0% | T76 | T74-T77 | 1.1 |
| Online | 8p | DREAMING | 46.0% | 0.0% | T143 | T120-T154 | 105.0 |
| Online | 8p | AI_BOSS | 55.0% | 55.0% | T142 | T125-T155 | 104.7 |

## LORE_PACK_HASTUR (AI Boss: THEATRICAL, Exposure: 85%, Contagion: +2/t)

| Speed | Players | Strategy | Win% | Primary% | Median Turn | P10-P90 | Avg Disruptions |
|---|---:|---|---:|---:|---:|---|---:|
| Standard | 3p | CABAL | 100.0% | 0.0% | T212 | T201-T237 | 94.4 |
| Standard | 3p | RITUAL | 100.0% | 67.5% | T157 | T157-T216 | 0.3 |
| Standard | 3p | CONQUEST | 100.0% | 100.0% | T209 | T201-T224 | 0.0 |
| Standard | 3p | SUNKEN_AGE | 100.0% | 75.5% | T182 | T177-T217 | 3.3 |
| Standard | 3p | DREAMING | 100.0% | 59.0% | T49 | T41-T226 | 44.6 |
| Standard | 3p | AI_BOSS | 100.0% | 100.0% | T200 | T45-T225 | 46.7 |
| Standard | 6p | CABAL | 99.0% | 0.0% | T244 | T218-T285 | 85.7 |
| Standard | 6p | RITUAL | 100.0% | 0.5% | T239 | T217-T280 | 0.0 |
| Standard | 6p | CONQUEST | 100.0% | 100.0% | T224 | T211-T252 | 0.0 |
| Standard | 6p | SUNKEN_AGE | 99.5% | 77.5% | T211 | T208-T247 | 3.3 |
| Standard | 6p | DREAMING | 97.0% | 0.0% | T246 | T220-T288 | 112.2 |
| Standard | 6p | AI_BOSS | 97.0% | 97.0% | T242 | T220-T280 | 79.5 |
| Standard | 8p | CABAL | 92.0% | 0.0% | T262 | T231-T300 | 83.3 |
| Standard | 8p | RITUAL | 96.5% | 0.0% | T252 | T227-T284 | 0.0 |
| Standard | 8p | CONQUEST | 100.0% | 100.0% | T230 | T217-T253 | 0.0 |
| Standard | 8p | SUNKEN_AGE | 100.0% | 99.0% | T193 | T192-T196 | 2.9 |
| Standard | 8p | DREAMING | 96.5% | 0.0% | T259 | T229-T300 | 109.0 |
| Standard | 8p | AI_BOSS | 91.5% | 91.5% | T259 | T236-T296 | 77.7 |
| Online | 3p | CABAL | 97.0% | 0.0% | T111 | T101-T136 | 79.3 |
| Online | 3p | RITUAL | 100.0% | 95.5% | T61 | T60-T87 | 0.3 |
| Online | 3p | CONQUEST | 99.5% | 99.5% | T108 | T101-T125 | 0.0 |
| Online | 3p | SUNKEN_AGE | 100.0% | 99.0% | T60 | T56-T68 | 1.0 |
| Online | 3p | DREAMING | 100.0% | 99.5% | T22 | T20-T26 | 4.2 |
| Online | 3p | AI_BOSS | 100.0% | 100.0% | T22 | T20-T26 | 9.0 |
| Online | 6p | CABAL | 71.5% | 0.0% | T136 | T117-T154 | 82.8 |
| Online | 6p | RITUAL | 97.5% | 79.5% | T81 | T81-T133 | 0.2 |
| Online | 6p | CONQUEST | 93.5% | 93.5% | T125 | T110-T144 | 0.0 |
| Online | 6p | SUNKEN_AGE | 100.0% | 100.0% | T80 | T77-T81 | 1.2 |
| Online | 6p | DREAMING | 71.0% | 0.0% | T137 | T117-T153 | 105.9 |
| Online | 6p | AI_BOSS | 69.5% | 69.5% | T134 | T116-T155 | 74.6 |
| Online | 8p | CABAL | 46.5% | 0.0% | T141 | T125-T158 | 75.7 |
| Online | 8p | RITUAL | 93.5% | 77.5% | T95 | T95-T136 | 0.2 |
| Online | 8p | CONQUEST | 93.0% | 93.0% | T130 | T117-T151 | 0.0 |
| Online | 8p | SUNKEN_AGE | 100.0% | 100.0% | T76 | T75-T78 | 1.2 |
| Online | 8p | DREAMING | 42.0% | 0.0% | T146 | T124-T158 | 108.1 |
| Online | 8p | AI_BOSS | 44.0% | 44.0% | T140 | T125-T154 | 75.2 |

## LORE_PACK_YOG_SOTHOTH (AI Boss: PLANAR, Exposure: 80%, Contagion: +0/t)

| Speed | Players | Strategy | Win% | Primary% | Median Turn | P10-P90 | Avg Disruptions |
|---|---:|---|---:|---:|---:|---|---:|
| Standard | 3p | CABAL | 100.0% | 0.0% | T211 | T201-T232 | 82.3 |
| Standard | 3p | RITUAL | 100.0% | 91.0% | T128 | T126-T185 | 0.4 |
| Standard | 3p | CONQUEST | 100.0% | 100.0% | T208 | T201-T225 | 0.0 |
| Standard | 3p | SUNKEN_AGE | 100.0% | 98.5% | T108 | T106-T128 | 1.8 |
| Standard | 3p | DREAMING | 100.0% | 22.0% | T206 | T45-T229 | 56.3 |
| Standard | 3p | AI_BOSS | 100.0% | 100.0% | T103 | T100-T159 | 1.7 |
| Standard | 6p | CABAL | 96.5% | 0.0% | T241 | T218-T282 | 74.3 |
| Standard | 6p | RITUAL | 100.0% | 69.5% | T172 | T172-T252 | 0.3 |
| Standard | 6p | CONQUEST | 100.0% | 100.0% | T225 | T211-T247 | 0.0 |
| Standard | 6p | SUNKEN_AGE | 100.0% | 100.0% | T129 | T128-T129 | 1.5 |
| Standard | 6p | DREAMING | 97.5% | 0.0% | T248 | T221-T283 | 52.3 |
| Standard | 6p | AI_BOSS | 100.0% | 100.0% | T137 | T133-T218 | 1.7 |
| Standard | 8p | CABAL | 91.5% | 0.0% | T261 | T229-T297 | 69.1 |
| Standard | 8p | RITUAL | 99.5% | 71.5% | T204 | T203-T264 | 0.3 |
| Standard | 8p | CONQUEST | 100.0% | 100.0% | T231 | T214-T257 | 0.0 |
| Standard | 8p | SUNKEN_AGE | 100.0% | 100.0% | T120 | T118-T120 | 1.5 |
| Standard | 8p | DREAMING | 93.5% | 0.0% | T258 | T231-T296 | 47.8 |
| Standard | 8p | AI_BOSS | 98.5% | 98.5% | T160 | T156-T262 | 1.8 |
| Online | 3p | CABAL | 98.0% | 0.0% | T109 | T101-T131 | 70.9 |
| Online | 3p | RITUAL | 100.0% | 100.0% | T47 | T46-T66 | 0.2 |
| Online | 3p | CONQUEST | 100.0% | 100.0% | T108 | T101-T126 | 0.0 |
| Online | 3p | SUNKEN_AGE | 100.0% | 100.0% | T33 | T33-T40 | 0.4 |
| Online | 3p | DREAMING | 100.0% | 97.0% | T22 | T20-T40 | 6.7 |
| Online | 3p | AI_BOSS | 100.0% | 100.0% | T41 | T40-T58 | 0.6 |
| Online | 6p | CABAL | 75.5% | 0.0% | T135 | T115-T154 | 78.3 |
| Online | 6p | RITUAL | 99.0% | 98.0% | T62 | T62-T88 | 0.2 |
| Online | 6p | CONQUEST | 95.0% | 95.0% | T125 | T111-T148 | 0.0 |
| Online | 6p | SUNKEN_AGE | 100.0% | 100.0% | T47 | T46-T47 | 0.5 |
| Online | 6p | DREAMING | 64.0% | 0.0% | T137 | T116-T157 | 66.1 |
| Online | 6p | AI_BOSS | 100.0% | 100.0% | T53 | T53-T75 | 0.5 |
| Online | 8p | CABAL | 44.5% | 0.0% | T145 | T126-T155 | 66.1 |
| Online | 8p | RITUAL | 93.0% | 88.0% | T72 | T72-T104 | 0.2 |
| Online | 8p | CONQUEST | 95.0% | 95.0% | T131 | T117-T149 | 0.0 |
| Online | 8p | SUNKEN_AGE | 100.0% | 100.0% | T47 | T45-T47 | 0.6 |
| Online | 8p | DREAMING | 48.0% | 0.0% | T136 | T124-T156 | 60.4 |
| Online | 8p | AI_BOSS | 98.5% | 98.5% | T61 | T61-T89 | 0.6 |

