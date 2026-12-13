-- Lore pack: Cthulhu (first pack). Pure data; a new Old One = a new file like this one + a civ/leader.
-- Numbers are PLACEHOLDERS authored for Standard speed, 6 majors. Balance after the first playtests.
INSERT INTO OldOnes_LorePacks (LorePackType, Name, CivilizationType, LeaderType, LairUnitType, RisenTerrainType,
    WhisperEveryNTurns, WhispersPerStep, RitualDreadTarget, RitualChannelTurns,
    CabalAlignedSway, CabalAlignedPercent, CabalHoldTurns, CabalExposureLimit, ConquestCapitalsPercent,
    TithePerInfluenceLevel, MaxInfluenceLevel, PurgeBasePercent, PurgePerExposure) VALUES
 ('LOREPACK_CTHULHU', 'LOC_LOREPACK_CTHULHU_NAME', 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_CTHULHU', 'UNIT_OLDONES_LAIR', 'TERRAIN_GRASS',
    5, 1, 300, 8,
    70, 75, 10, 60, 50,
    1, 3, 2, 20);

INSERT INTO OldOnes_PrepOptions (PrepOptionType, LorePackType, Name, Description, Kind, Cost, UnitType, Amount, MaxUses, Path, SortIndex) VALUES
 ('PREP_CTHULHU_DEEP_ONE',     'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_DEEP_ONE_NAME',     'LOC_PREP_CTHULHU_DEEP_ONE_DESC',     'SPAWN_UNIT',   1, 'UNIT_OLDONES_DEEP_ONE', 0,  0, 'ANY',      10),
 ('PREP_CTHULHU_CULTIST',      'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_CULTIST_NAME',      'LOC_PREP_CTHULHU_CULTIST_DESC',      'SPAWN_UNIT',   1, 'UNIT_OLDONES_CULTIST',  0,  0, 'CABAL',    20),
 ('PREP_CTHULHU_INFILTRATE',   'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_INFILTRATE_NAME',   'LOC_PREP_CTHULHU_INFILTRATE_DESC',   'INFILTRATE',   1, NULL,                    1,  0, 'CABAL',    30),
 ('PREP_CTHULHU_LEADER_DREAM', 'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_LEADER_DREAM_NAME', 'LOC_PREP_CTHULHU_LEADER_DREAM_DESC', 'LEADER_DREAM', 2, NULL,                    15, 0, 'CABAL',    40),
 ('PREP_CTHULHU_DREAMS',       'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_DREAMS_NAME',       'LOC_PREP_CTHULHU_DREAMS_DESC',       'DREAD',        1, NULL,                    10, 0, 'RITUAL',   50),
 ('PREP_CTHULHU_SITE',         'LOREPACK_CTHULHU', 'LOC_PREP_CTHULHU_SITE_NAME',         'LOC_PREP_CTHULHU_SITE_DESC',         'MARK_SITE',    2, NULL,                    0,  6, 'RITUAL',   60);

-- Dread harvesting: trenches/open ocean, reefs, mountains, volcanoes, natural wonders.
-- FEATURE_REEF / FEATURE_VOLCANO names are base-game feature types (verify on load: Database.log).
INSERT INTO OldOnes_HarvestSources (LorePackType, SourceKind, SourceType, DreadPerTurn, DepletionTurns) VALUES
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_OCEAN',          1, 40),
 ('LOREPACK_CTHULHU', 'FEATURE',       'FEATURE_REEF',           2, 30),
 ('LOREPACK_CTHULHU', 'FEATURE',       'FEATURE_VOLCANO',        2, 30),
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_GRASS_MOUNTAIN',  1, 30),
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_PLAINS_MOUNTAIN', 1, 30),
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_DESERT_MOUNTAIN', 1, 30),
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_TUNDRA_MOUNTAIN', 1, 30),
 ('LOREPACK_CTHULHU', 'TERRAIN',       'TERRAIN_SNOW_MOUNTAIN',   1, 30),
 ('LOREPACK_CTHULHU', 'NATURAL_WONDER','ANY',                     4, 25);

INSERT INTO OldOnes_DreadEvents (LorePackType, EventType, Dread) VALUES
 ('LOREPACK_CTHULHU', 'PILLAGE', 3),
 ('LOREPACK_CTHULHU', 'KILL',    5);

INSERT INTO OldOnes_EmergenceSpawns (LorePackType, UnitType, CountPerSite) VALUES
 ('LOREPACK_CTHULHU', 'UNIT_OLDONES_SPAWN', 2),
 ('LOREPACK_CTHULHU', 'UNIT_OLDONES_STAR_SPAWN', 1);

INSERT INTO OldOnes_AwakenUpgrades (LorePackType, FromUnitType, ToUnitType) VALUES
 ('LOREPACK_CTHULHU', 'UNIT_OLDONES_DEEP_ONE', 'UNIT_OLDONES_SPAWN');

-- Gathering Storm random events (both names appear in the Fandom GS RandomEvents data module).
-- Without Gathering Storm the RandomEvents table has no such rows and the script skips them.
INSERT INTO OldOnes_Catastrophes (LorePackType, RandomEventType, Count, Target) VALUES
 ('LOREPACK_CTHULHU', 'RANDOM_EVENT_HURRICANE_CAT_5', 4, 'COASTAL_CITIES'),
 ('LOREPACK_CTHULHU', 'RANDOM_EVENT_FLOOD_1000_YEAR', 3, 'COASTAL_CITIES');
