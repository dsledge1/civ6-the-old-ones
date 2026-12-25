-- Lore Pack 3: Hastur, The King in Yellow (data-driven multi-lore pack #3). UNTESTED in game.
-- Unique mechanic: The Play in Two Acts / Yellow Sign Contagion.
-- Bonus Madness from Theater Squares & Holy Sites (+28), passive Madness contagion (+4/turn) between linked cities,
-- favors The Dreaming & Shadow Cabal, Pallid Mask awakened unit, Carcosa Rising Historic Moment banner,
-- THEATRICAL AI Boss archetype, and 16 distinct Hastur omens across Tiers 1-4.

INSERT INTO OldOnes_LorePacks (
    LorePackType, Name, CivilizationType, LeaderType, LairUnitType, RisenTerrainType,
    WhisperEveryNTurns, WhispersPerStep,
    RitualDreadTarget, RitualChannelTurns,
    CabalAlignedSway, CabalAlignedPercent, CabalHoldTurns, CabalExposureLimit,
    ConquestCapitalsPercent,
    SunkenFloodPercent, SunkenHoldTurns, SunkenMinRifts, SunkenRiftCO2PerTurn, SunkenRiftFloodRadius,
    DreamingCityPercent, DreamingHoldTurns, DreamingCityThreshold, DreamingMadnessDecay, DreamingDistrictBonus, DreamWeaveSplash,
    TithePerInfluenceLevel, MaxInfluenceLevel, ExposureMultiplierPct, PurgeBasePercent, PurgePerExposure,
    OmenWeightTime, OmenWeightDread, OmenWeightSway, OmenWeightSites, OmenWeightMadness, OmenExposureBonus,
    AwakenWaveCount, AwakenWaveIntervalTurns, AIBossStyle,
    MadnessContagionPerTurn, AwakeningBannerDDS
) VALUES (
    'LORE_PACK_HASTUR', 'LOC_LORE_PACK_HASTUR_NAME', 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_HASTUR',
    'UNIT_OLDONES_LAIR', 'TERRAIN_PLAINS',
    4, 1,
    2100, 9,
    72, 75, 9, 65,
    50,
    55, 9, 3, 2, 3,
    65, 10, 75, 1, 20, 18,
    1, 3, 85, 1, 13,
    25, 10, 20, 10, 35, 10,
    3, 5, 'THEATRICAL',
    2, 'OldOnes_Carcosa_Banner.dds'
);

INSERT INTO OldOnes_WinConditions (
    LorePackType, WinConditionType, ConfigKey, Name, Description, Category,
    Weight, RequiresAwakened, ForfeitedOnAwaken, EnabledByDefault, SortIndex
) VALUES
 ('LORE_PACK_HASTUR', 'WIN_DREAMING',   'OLDONES_PATH_DREAMING',   'LOC_WIN_DREAMING_NAME',   'LOC_WIN_DREAMING_DESC',   'PSIONIC',    155, 0, 0, 1, 1),
 ('LORE_PACK_HASTUR', 'WIN_CABAL',      'OLDONES_PATH_CABAL',      'LOC_WIN_CABAL_NAME',      'LOC_WIN_CABAL_DESC',      'DIPLOMATIC', 130, 0, 1, 1, 2),
 ('LORE_PACK_HASTUR', 'WIN_CONQUEST',   'OLDONES_PATH_CONQUEST',   'LOC_WIN_CONQUEST_NAME',   'LOC_WIN_CONQUEST_DESC',   'MILITARY',   95,  1, 0, 1, 3),
 ('LORE_PACK_HASTUR', 'WIN_RITUAL',     'OLDONES_PATH_RITUAL',     'LOC_WIN_RITUAL_NAME',     'LOC_WIN_RITUAL_DESC',     'ARCANE',     85,  0, 0, 1, 4),
 ('LORE_PACK_HASTUR', 'WIN_SUNKEN_AGE', 'OLDONES_PATH_SUNKEN_AGE', 'LOC_WIN_SUNKEN_AGE_NAME', 'LOC_WIN_SUNKEN_AGE_DESC', 'ECOLOGICAL', 70,  0, 0, 1, 5);

INSERT INTO OldOnes_PrepOptions (PrepOptionType, LorePackType, Name, Description, Kind, Cost, UnitType, Amount, MaxUses, Path, SortIndex) VALUES
 ('PREP_HAS_CULTIST',      'LORE_PACK_HASTUR', 'LOC_PREP_HAS_CULTIST_NAME',      'LOC_PREP_HAS_CULTIST_DESC',      'SPAWN_UNIT',   1, 'UNIT_OLDONES_CULTIST',  0,  0, 'DREAMING',   1),
 ('PREP_HAS_DEEP_ONE',     'LORE_PACK_HASTUR', 'LOC_PREP_HAS_DEEP_ONE_NAME',     'LOC_PREP_HAS_DEEP_ONE_DESC',     'SPAWN_UNIT',   1, 'UNIT_OLDONES_DEEP_ONE', 0,  0, 'ANY',        2),
 ('PREP_HAS_YELLOW_PLAY',  'LORE_PACK_HASTUR', 'LOC_PREP_HAS_YELLOW_PLAY_NAME',  'LOC_PREP_HAS_YELLOW_PLAY_DESC',  'DREAM_WEAVE',  1, NULL,                    42, 0, 'DREAMING',   3),
 ('PREP_HAS_INFILTRATE',   'LORE_PACK_HASTUR', 'LOC_PREP_HAS_INFILTRATE_NAME',   'LOC_PREP_HAS_INFILTRATE_DESC',   'INFILTRATE',   1, NULL,                    1,  0, 'CABAL',      4),
 ('PREP_HAS_MASQUERADE',   'LORE_PACK_HASTUR', 'LOC_PREP_HAS_MASQUERADE_NAME',   'LOC_PREP_HAS_MASQUERADE_DESC',   'LEADER_DREAM', 1, NULL,                    22, 0, 'CABAL',      5),
 ('PREP_HAS_MARK_SITE',    'LORE_PACK_HASTUR', 'LOC_PREP_HAS_MARK_SITE_NAME',    'LOC_PREP_HAS_MARK_SITE_DESC',    'MARK_SITE',    1, NULL,                    0,  0, 'CONQUEST',   6),
 ('PREP_HAS_CARCOSA_HYMN', 'LORE_PACK_HASTUR', 'LOC_PREP_HAS_CARCOSA_HYMN_NAME', 'LOC_PREP_HAS_CARCOSA_HYMN_DESC', 'DREAD',        1, NULL,                    17, 0, 'RITUAL',     7),
 ('PREP_HAS_LAKE_HALI',    'LORE_PACK_HASTUR', 'LOC_PREP_HAS_LAKE_HALI_NAME',    'LOC_PREP_HAS_LAKE_HALI_DESC',    'OPEN_RIFT',    3, NULL,                    1,  0, 'SUNKEN_AGE', 8);

INSERT INTO OldOnes_HarvestSources (LorePackType, SourceKind, SourceType, DreadPerTurn, DepletionTurns) VALUES
 ('LORE_PACK_HASTUR', 'TERRAIN',        'TERRAIN_OCEAN',          1, 30),
 ('LORE_PACK_HASTUR', 'TERRAIN',        'TERRAIN_PLAINS_MOUNTAIN',3, 25),
 ('LORE_PACK_HASTUR', 'TERRAIN',        'TERRAIN_GRASS_MOUNTAIN', 2, 20),
 ('LORE_PACK_HASTUR', 'FEATURE',        'FEATURE_LAKE',           3, 25),
 ('LORE_PACK_HASTUR', 'NATURAL_WONDER', 'ANY',                    4, 20);

INSERT INTO OldOnes_DreadEvents (LorePackType, EventType, Dread) VALUES
 ('LORE_PACK_HASTUR', 'PILLAGE', 20);

INSERT INTO OldOnes_EmergenceSpawns (LorePackType, UnitType, CountPerSite, WaveNumber) VALUES
 ('LORE_PACK_HASTUR', 'UNIT_OLDONES_PALLID_MASK', 2, 1),
 ('LORE_PACK_HASTUR', 'UNIT_OLDONES_SPAWN',       1, 1),
 ('LORE_PACK_HASTUR', 'UNIT_OLDONES_PALLID_MASK', 1, 2),
 ('LORE_PACK_HASTUR', 'UNIT_OLDONES_STAR_SPAWN',  1, 3);

INSERT INTO OldOnes_AwakenUpgrades (LorePackType, FromUnitType, ToUnitType) VALUES
 ('LORE_PACK_HASTUR', 'UNIT_OLDONES_DEEP_ONE', 'UNIT_OLDONES_PALLID_MASK');

INSERT INTO OldOnes_Catastrophes (LorePackType, RandomEventType, TargetKind, Count) VALUES
 ('LORE_PACK_HASTUR', 'RANDOM_EVENT_HURRICANE_CAT_5', 'COASTAL_CITY', 4),
 ('LORE_PACK_HASTUR', 'RANDOM_EVENT_DROUGHT_EXTREME', 'COASTAL_CITY', 3);

INSERT INTO OldOnes_OmenTiers (LorePackType, Tier, Name, MinLevel, MaxLevel, CadenceTurns, OverlayTintHex, OverlayAlpha, SoundEvent) VALUES
 ('LORE_PACK_HASTUR', 1, 'LOC_OMEN_TIER_1_NAME', 0,  24, 11, '3A321C', 10, 'Play_OldOnes_Omen_Tier1'),
 ('LORE_PACK_HASTUR', 2, 'LOC_OMEN_TIER_2_NAME', 25, 49, 7,  '544420', 20, 'Play_OldOnes_Hastur_Masquerade'),
 ('LORE_PACK_HASTUR', 3, 'LOC_OMEN_TIER_3_NAME', 50, 74, 5,  '70521E', 32, 'Play_OldOnes_Hastur_Masquerade'),
 ('LORE_PACK_HASTUR', 4, 'LOC_OMEN_TIER_4_NAME', 75, 100, 3, '883020', 46, 'Play_OldOnes_Omen_Tier4');

-- 16 Distinct Hastur (The King in Yellow) Omens across Tiers 1-4
INSERT INTO OldOnes_Omens (
    OmenType, LorePackType, Tier, Kind, Weight, Name, Description, Icon,
    RequiresExpansion, FallbackOmenType, EffectType, EffectArg, EffectMagnitude, MadnessDelta,
    OverlayPreset, SoundEvent, IsFinale
) VALUES
 ('OMEN_HAS_T1_ACT_ONE_FOLIO',  'LORE_PACK_HASTUR', 1, 'NOTIFY',       14, 'LOC_OMEN_HAS_T1_FOLIO_NAME',   'LOC_OMEN_HAS_T1_FOLIO_DESC',   'ICON_NOTIFICATION_NATURAL_WONDER_DISCOVERED', NULL, NULL, 'MADNESS_SURGE',   NULL, 5,  6,  'SUBTLE_FOG', 'Play_OldOnes_Omen_Tier1', 0),
 ('OMEN_HAS_T1_YELLOW_SIGN',    'LORE_PACK_HASTUR', 1, 'NOTIFY',       12, 'LOC_OMEN_HAS_T1_SIGN_NAME',    'LOC_OMEN_HAS_T1_SIGN_DESC',    'ICON_NOTIFICATION_SPY_ENEMY_CAPTURED',        NULL, NULL, 'NONE',            NULL, 0,  5,  'NONE',       'Play_OldOnes_Omen_Tier1', 0),
 ('OMEN_HAS_T1_MIST_HALI',      'LORE_PACK_HASTUR', 1, 'VISUAL_AUDIO', 12, 'LOC_OMEN_HAS_T1_HALI_NAME',    'LOC_OMEN_HAS_T1_HALI_DESC',    'ICON_NOTIFICATION_DISCOVER_CONTINENT',        NULL, NULL, 'NONE',            NULL, 0,  4,  'SUBTLE_FOG', 'Play_OldOnes_Omen_Tier1', 0),
 ('OMEN_HAS_T1_AMBER_INK',      'LORE_PACK_HASTUR', 1, 'REAL_EFFECT',  12, 'LOC_OMEN_HAS_T1_INK_NAME',     'LOC_OMEN_HAS_T1_INK_DESC',     'ICON_NOTIFICATION_RESOURCE_DISCOVERED',       NULL, NULL, 'MADNESS_SURGE',   NULL, 6,  7,  'NONE',       'Play_OldOnes_Omen_Tier1', 0),

 ('OMEN_HAS_T2_THEATER_ENCORE', 'LORE_PACK_HASTUR', 2, 'REAL_EFFECT',  15, 'LOC_OMEN_HAS_T2_ENCORE_NAME',  'LOC_OMEN_HAS_T2_ENCORE_DESC',  'ICON_NOTIFICATION_NATURAL_WONDER_DISCOVERED', NULL, NULL, 'MADNESS_SURGE',   NULL, 10, 11, 'SUBTLE_FOG', 'Play_OldOnes_Hastur_Masquerade', 0),
 ('OMEN_HAS_T2_PALLID_TROUPE',  'LORE_PACK_HASTUR', 2, 'VISUAL_AUDIO', 14, 'LOC_OMEN_HAS_T2_TROUPE_NAME',  'LOC_OMEN_HAS_T2_TROUPE_DESC',  'ICON_NOTIFICATION_SPY_ENEMY_CAPTURED',        NULL, NULL, 'MADNESS_SURGE',   NULL, 9,  10, 'DEEP_FOG',   'Play_OldOnes_Hastur_Masquerade', 0),
 ('OMEN_HAS_T2_TWIN_SUNS',      'LORE_PACK_HASTUR', 2, 'NOTIFY',       12, 'LOC_OMEN_HAS_T2_SUNS_NAME',    'LOC_OMEN_HAS_T2_SUNS_DESC',    'ICON_NOTIFICATION_BARBARIANS_SIGHTED',        NULL, NULL, 'EXPOSURE_WHISPER',NULL, 2,  8,  'SUBTLE_FOG', 'Play_OldOnes_Omen_Tier2', 0),
 ('OMEN_HAS_T2_HYADES_CHOIR',   'LORE_PACK_HASTUR', 2, 'REAL_EFFECT',  12, 'LOC_OMEN_HAS_T2_HYADES_NAME',  'LOC_OMEN_HAS_T2_HYADES_DESC',  'ICON_NOTIFICATION_RESOURCE_DISCOVERED',       NULL, NULL, 'COAST_YIELD_DIP', NULL, 1,  8,  'SUBTLE_FOG', 'Play_OldOnes_Omen_Tier2', 0),

 ('OMEN_HAS_T3_ACT_TWO_OPENS',  'LORE_PACK_HASTUR', 3, 'VISUAL_AUDIO', 16, 'LOC_OMEN_HAS_T3_ACTTWO_NAME',  'LOC_OMEN_HAS_T3_ACTTWO_DESC',  'ICON_NOTIFICATION_NATURAL_WONDER_DISCOVERED', NULL, NULL, 'MADNESS_SURGE',   NULL, 16, 16, 'ABYSSAL_PULSE','Play_OldOnes_Hastur_Masquerade',0),
 ('OMEN_HAS_T3_NO_MASK_BALL',   'LORE_PACK_HASTUR', 3, 'REAL_EFFECT',  14, 'LOC_OMEN_HAS_T3_BALL_NAME',    'LOC_OMEN_HAS_T3_BALL_DESC',    'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'MADNESS_SURGE',   NULL, 14, 15, 'DEEP_FOG',   'Play_OldOnes_Hastur_Masquerade', 0),
 ('OMEN_HAS_T3_BLACK_STARS',    'LORE_PACK_HASTUR', 3, 'REAL_EFFECT',  14, 'LOC_OMEN_HAS_T3_STARS_NAME',   'LOC_OMEN_HAS_T3_STARS_DESC',   'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'SCRIPT_QUAKE',    NULL, 1,  13, 'ABYSSAL_PULSE','Play_OldOnes_Omen_Tier3', 0),
 ('OMEN_HAS_T3_GOLDEN_TEMPEST', 'LORE_PACK_HASTUR', 3, 'REAL_EFFECT',  12, 'LOC_OMEN_HAS_T3_TEMPEST_NAME', 'LOC_OMEN_HAS_T3_TEMPEST_DESC', 'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          'EXPANSION2', 'OMEN_HAS_T3_BLACK_STARS', 'GS_DISASTER', 'RANDOM_EVENT_HURRICANE_CAT_5', 1, 12, 'ABYSSAL_PULSE', 'Play_OldOnes_Omen_Tier3', 0),

 ('OMEN_HAS_T4_TATTERED_KING',  'LORE_PACK_HASTUR', 4, 'REAL_EFFECT',  16, 'LOC_OMEN_HAS_T4_KING_NAME',    'LOC_OMEN_HAS_T4_KING_DESC',    'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'MADNESS_SURGE',   NULL, 20, 20, 'CRIMSON_VIGNETTE', 'Play_OldOnes_Hastur_Masquerade', 0),
 ('OMEN_HAS_T4_CARCOSA_SHORES', 'LORE_PACK_HASTUR', 4, 'VISUAL_AUDIO', 15, 'LOC_OMEN_HAS_T4_SHORES_NAME',  'LOC_OMEN_HAS_T4_SHORES_DESC',  'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'MADNESS_SURGE',   NULL, 18, 18, 'CRIMSON_VIGNETTE', 'Play_OldOnes_Omen_Tier4', 0),
 ('OMEN_HAS_T4_CASSILDA_SONG',  'LORE_PACK_HASTUR', 4, 'REAL_EFFECT',  14, 'LOC_OMEN_HAS_T4_SONG_NAME',    'LOC_OMEN_HAS_T4_SONG_DESC',    'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'SCRIPT_QUAKE',    NULL, 2,  16, 'CRIMSON_VIGNETTE', 'Play_OldOnes_Hastur_Masquerade', 0),
 ('OMEN_HAS_T4_FINALE',         'LORE_PACK_HASTUR', 4, 'VISUAL_AUDIO', 100,'LOC_OMEN_HAS_T4_FINALE_NAME',  'LOC_OMEN_HAS_T4_FINALE_DESC',  'ICON_NOTIFICATION_CITY_UNDER_SIEGE',          NULL, NULL, 'MADNESS_SURGE',   NULL, 24, 24, 'CRIMSON_VIGNETTE', 'Play_OldOnes_Awakening_Horn', 1);
