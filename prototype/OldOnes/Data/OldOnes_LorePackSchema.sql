-- The Old Ones: lore-pack schema v3 (custom tables in the gameplay database). UNTESTED in game.
-- Every Old One (Cthulhu, Hastur, Nyarlathotep, Dagon, ...) is one row in OldOnes_LorePacks plus rows in child tables.
-- ALL turn counts and costs below are authored for STANDARD speed and ~6 major civs.
-- The Lua script scales them: turns/costs by GameSpeeds.CostMultiplier/100, and totals by living major civ count.

CREATE TABLE IF NOT EXISTS OldOnes_LorePacks (
    LorePackType            TEXT NOT NULL PRIMARY KEY,
    Name                    TEXT NOT NULL,             -- LOC_ tag
    CivilizationType        TEXT NOT NULL,
    LeaderType              TEXT NOT NULL,
    LairUnitType            TEXT NOT NULL,             -- hidden immobile "home base" unit (non-elimination anchor)
    RisenTerrainType        TEXT NOT NULL DEFAULT 'TERRAIN_GRASS',
    WhisperEveryNTurns      INTEGER NOT NULL DEFAULT 5,   -- cadence of preparation steps (Standard turns)
    WhispersPerStep         INTEGER NOT NULL DEFAULT 1,
    -- Path 1: Summoning Ritual (resource = Dread)
    RitualDreadTarget       INTEGER NOT NULL DEFAULT 300, -- Dread needed to begin the channel (Standard, 6 majors)
    RitualChannelTurns      INTEGER NOT NULL DEFAULT 8,   -- channel length (Standard turns); enemies can interrupt
    -- Path 2: Shadow Cabal (resource = Sway per civ, Exposure overall)
    CabalAlignedSway        INTEGER NOT NULL DEFAULT 70,  -- a civ counts as Aligned at this Sway (0-100)
    CabalAlignedPercent     INTEGER NOT NULL DEFAULT 75,  -- % of living major civs that must be Aligned
    CabalHoldTurns          INTEGER NOT NULL DEFAULT 10,  -- turns to hold the Concord (Standard turns)
    CabalExposureLimit      INTEGER NOT NULL DEFAULT 60,  -- Exposure must stay below this to win
    -- Path 3: Conquest (after the Awakening)
    ConquestCapitalsPercent INTEGER NOT NULL DEFAULT 50,
    -- Path 4: The Sunken Age (ecological / sea-level cataclysm)
    SunkenFloodPercent      INTEGER NOT NULL DEFAULT 40,  -- % of world coastal tiles flooded/submerged
    SunkenHoldTurns         INTEGER NOT NULL DEFAULT 8,   -- turns to hold flooded threshold (Standard turns)
    SunkenMinRifts          INTEGER NOT NULL DEFAULT 2,   -- minimum active Abyssal Rifts required
    SunkenRiftCO2PerTurn    INTEGER NOT NULL DEFAULT 18,  -- climate pressure per active Abyssal Rift per turn
    SunkenRiftFloodRadius   INTEGER NOT NULL DEFAULT 3,   -- coastal tiles pressured around each rift
    -- Path 5: The Dreaming (collective madness / cultural-psionic inversion)
    DreamingCityPercent     INTEGER NOT NULL DEFAULT 60,  -- % of living major-civ cities simultaneously Dreaming
    DreamingHoldTurns       INTEGER NOT NULL DEFAULT 10,  -- turns to hold the Collective Dream (Standard turns)
    DreamingCityThreshold   INTEGER NOT NULL DEFAULT 75,  -- Madness (0-100) required for a city to be Dreaming
    DreamingMadnessDecay    INTEGER NOT NULL DEFAULT 1,   -- passive Madness decay per turn when not reinforced
    DreamingDistrictBonus   INTEGER NOT NULL DEFAULT 10,  -- extra Madness if city has Theater Square or Holy Site
    -- Influence economy
    TithePerInfluenceLevel  INTEGER NOT NULL DEFAULT 1,   -- Dread per turn per influence level of a city
    MaxInfluenceLevel       INTEGER NOT NULL DEFAULT 3,
    -- Counterplay (AI cities are purged by script; humans use Investigate / Sanity Purge / Seal Rift)
    PurgeBasePercent        INTEGER NOT NULL DEFAULT 2,   -- % per turn per influenced AI city at 0 Exposure
    PurgePerExposure        INTEGER NOT NULL DEFAULT 20,  -- extra % per turn at 100 Exposure
    -- Omens intensity driver weights (sum to 100; Exposure adds a small capped bonus)
    OmenWeightTime          INTEGER NOT NULL DEFAULT 35,
    OmenWeightDread         INTEGER NOT NULL DEFAULT 20,
    OmenWeightSway          INTEGER NOT NULL DEFAULT 15,
    OmenWeightSites         INTEGER NOT NULL DEFAULT 15,
    OmenWeightMadness       INTEGER NOT NULL DEFAULT 15,
    OmenExposureBonus       INTEGER NOT NULL DEFAULT 10,  -- max bonus to Omen Level at 100 Exposure
    -- Awakening multi-wave pacing
    AwakenWaveCount         INTEGER NOT NULL DEFAULT 3,
    AwakenWaveIntervalTurns INTEGER NOT NULL DEFAULT 5
);

-- Data-driven registry of win conditions enabled/weighted for each lore pack.
-- Future packs (Nyarlathotep, Dagon, Hastur) can disable or re-weight paths purely in SQL.
CREATE TABLE IF NOT EXISTS OldOnes_WinConditions (
    LorePackType      TEXT NOT NULL,
    WinConditionType  TEXT NOT NULL,             -- WIN_CABAL | WIN_RITUAL | WIN_CONQUEST | WIN_SUNKEN_AGE | WIN_DREAMING
    ConfigKey         TEXT NOT NULL,             -- Parameters.ConfigurationId toggle
    Name              TEXT NOT NULL,             -- LOC_ tag
    Description       TEXT NOT NULL,             -- LOC_ tag
    Category          TEXT NOT NULL,             -- DIPLOMATIC | RESOURCE | MILITARY | ECOLOGICAL | PSIONIC
    Weight            INTEGER NOT NULL DEFAULT 100,
    RequiresAwakened  INTEGER NOT NULL DEFAULT 0,
    ForfeitedOnAwaken INTEGER NOT NULL DEFAULT 0,
    EnabledByDefault  INTEGER NOT NULL DEFAULT 1,
    SortIndex         INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (LorePackType, WinConditionType)
);

-- Choices offered at each preparation step.
-- Kind: SPAWN_UNIT (UnitType at the lair)       MARK_SITE (emergence/ritual site at the selected unit's water plot)
--       DREAD (+Amount Dread)                    INFILTRATE (selected Cultist next to a foreign city: +1 influence level)
--       LEADER_DREAM (selected Cultist next to a foreign capital: +Amount leader Sway, capped)
--       OPEN_RIFT (selected unit on water: opens an Abyssal Rift accelerating sea-level rise)
--       DREAM_WEAVE (selected Cultist next to a foreign city: +Amount Madness, +bonus for Theater/Holy Site)
CREATE TABLE IF NOT EXISTS OldOnes_PrepOptions (
    PrepOptionType  TEXT NOT NULL PRIMARY KEY,
    LorePackType    TEXT NOT NULL,
    Name            TEXT NOT NULL,
    Description     TEXT,
    Kind            TEXT NOT NULL,
    Cost            INTEGER NOT NULL DEFAULT 1,   -- in Whispers
    UnitType        TEXT,
    Amount          INTEGER NOT NULL DEFAULT 0,
    MaxUses         INTEGER NOT NULL DEFAULT 0,   -- 0 = unlimited (or dynamic cap)
    Path            TEXT,                          -- CABAL | RITUAL | CONQUEST | SUNKEN_AGE | DREAMING | ANY
    SortIndex       INTEGER NOT NULL DEFAULT 0
);

-- Where Dread is harvested. A hidden Old Ones unit that ends its turn on a matching plot yields DreadPerTurn.
-- A plot is exhausted after DepletionTurns (Standard turns) of harvesting.
-- SourceKind: TERRAIN | FEATURE | NATURAL_WONDER (SourceType ignored; Features.NaturalWonder=1)
CREATE TABLE IF NOT EXISTS OldOnes_HarvestSources (
    LorePackType   TEXT NOT NULL,
    SourceKind     TEXT NOT NULL,
    SourceType     TEXT NOT NULL,
    DreadPerTurn   INTEGER NOT NULL DEFAULT 1,
    DepletionTurns INTEGER NOT NULL DEFAULT 30,
    PRIMARY KEY (LorePackType, SourceKind, SourceType)
);

-- Dread from violence (prototype: pillage only; kills are an open API question).
CREATE TABLE IF NOT EXISTS OldOnes_DreadEvents (
    LorePackType TEXT NOT NULL,
    EventType    TEXT NOT NULL,                   -- PILLAGE
    Dread        INTEGER NOT NULL,
    PRIMARY KEY (LorePackType, EventType)
);

-- Units spawned at each prepared emergence site when the Old Ones awaken (and in subsequent waves).
CREATE TABLE IF NOT EXISTS OldOnes_EmergenceSpawns (
    LorePackType TEXT NOT NULL,
    UnitType     TEXT NOT NULL,
    CountPerSite INTEGER NOT NULL DEFAULT 1,
    WaveNumber   INTEGER NOT NULL DEFAULT 1,      -- 1 = Awakening turn, 2+ = follow-up waves
    PRIMARY KEY (LorePackType, UnitType, WaveNumber)
);

-- Existing hidden units that transform into stronger forms on awakening.
CREATE TABLE IF NOT EXISTS OldOnes_AwakenUpgrades (
    LorePackType TEXT NOT NULL,
    FromUnitType TEXT NOT NULL,
    ToUnitType   TEXT NOT NULL,
    PRIMARY KEY (LorePackType, FromUnitType)
);

-- Gathering Storm random events fired on awakening (ignored if GS is not active).
CREATE TABLE IF NOT EXISTS OldOnes_Catastrophes (
    LorePackType    TEXT NOT NULL,
    RandomEventType TEXT NOT NULL,
    TargetKind      TEXT NOT NULL DEFAULT 'COASTAL_CITY', -- COASTAL_CITY | VOLCANO | RIVER_CITY
    Count           INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (LorePackType, RandomEventType)
);

-- Escalation tiers for the data-driven Omens engine (per lore pack).
-- OverlayTintHex / OverlayAlpha drive optional 2D UI edge-vignette tinting (within Civ VI UI limits).
-- SoundEvent names are Wwise 2015.1.9 event hooks played via UI.PlaySound (safe no-op if bank absent).
CREATE TABLE IF NOT EXISTS OldOnes_OmenTiers (
    LorePackType   TEXT NOT NULL,
    Tier           INTEGER NOT NULL,              -- 1..4
    Name           TEXT NOT NULL,                 -- LOC_ tag
    MinLevel       INTEGER NOT NULL,              -- 0..100
    MaxLevel       INTEGER NOT NULL,              -- 0..100
    CadenceTurns   INTEGER NOT NULL,              -- Standard-speed turns between omens
    OverlayTintHex TEXT NOT NULL DEFAULT '000000',
    OverlayAlpha   INTEGER NOT NULL DEFAULT 0,    -- 0..100
    SoundEvent     TEXT,
    PRIMARY KEY (LorePackType, Tier)
);

-- Data-driven Omen catalog per lore pack.
-- Kind: REAL_EFFECT | NOTIFY | VISUAL_AUDIO
-- EffectType: NONE | GS_DISASTER | GS_ALL_VOLCANOES | SCRIPT_QUAKE | COAST_YIELD_DIP | MADNESS_SURGE | EXPOSURE_WHISPER | RIFT_SURGE
CREATE TABLE IF NOT EXISTS OldOnes_Omens (
    OmenType          TEXT NOT NULL PRIMARY KEY,
    LorePackType      TEXT NOT NULL,
    Tier              INTEGER NOT NULL,           -- 1..4
    Kind              TEXT NOT NULL,              -- REAL_EFFECT | NOTIFY | VISUAL_AUDIO
    Weight            INTEGER NOT NULL DEFAULT 10,
    Name              TEXT NOT NULL,              -- LOC_ tag
    Description       TEXT NOT NULL,              -- LOC_ tag
    Icon              TEXT NOT NULL DEFAULT 'ICON_NOTIFICATION_BARBARIANS_SIGHTED',
    RequiresExpansion TEXT,                       -- NULL | EXPANSION2
    FallbackOmenType  TEXT,                       -- used if RequiresExpansion is absent
    EffectType        TEXT NOT NULL DEFAULT 'NONE',
    EffectArg         TEXT,                       -- e.g. RANDOM_EVENT_VOLCANO_CATASTROPHIC
    EffectMagnitude   INTEGER NOT NULL DEFAULT 0,
    MadnessDelta      INTEGER NOT NULL DEFAULT 0, -- Madness added to target city (or all coastal cities if negative/global)
    OverlayPreset     TEXT NOT NULL DEFAULT 'NONE', -- NONE | SUBTLE_FOG | DEEP_FOG | CRIMSON_VIGNETTE | ABYSSAL_PULSE
    SoundEvent        TEXT,                       -- Wwise 2015.1.9 UI.PlaySound event name
    IsFinale          INTEGER NOT NULL DEFAULT 0  -- 1 = scripted pre-awakening climax omen
);
