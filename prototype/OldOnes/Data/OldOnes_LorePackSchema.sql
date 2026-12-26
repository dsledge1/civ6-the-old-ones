-- The Old Ones: lore-pack schema v4 (custom tables in the gameplay database). UNTESTED in game.
-- Supports multiple data-driven Lore Packs (LORE_PACK_CTHULHU, LORE_PACK_NYARLATHOTEP, ...).
-- ALL turn counts and costs below are authored for STANDARD speed and ~6 major civs.

CREATE TABLE IF NOT EXISTS OldOnes_LorePacks (
    LorePackType            TEXT NOT NULL PRIMARY KEY,
    Name                    TEXT NOT NULL,
    CivilizationType        TEXT NOT NULL,
    LeaderType              TEXT NOT NULL,
    LairUnitType            TEXT NOT NULL,
    RisenTerrainType        TEXT NOT NULL DEFAULT 'TERRAIN_GRASS',
    WhisperEveryNTurns      INTEGER NOT NULL DEFAULT 3,
    WhispersPerStep         INTEGER NOT NULL DEFAULT 1,
    -- Path 1: Summoning Ritual (resource = Dread)
    RitualDreadTarget       INTEGER NOT NULL DEFAULT 1850,
    RitualChannelTurns      INTEGER NOT NULL DEFAULT 8,
    -- Path 2: Shadow Cabal (resource = Sway per civ, Exposure overall)
    CabalAlignedSway        INTEGER NOT NULL DEFAULT 60,
    CabalAlignedPercent     INTEGER NOT NULL DEFAULT 65,
    CabalHoldTurns          INTEGER NOT NULL DEFAULT 10,
    CabalExposureLimit      INTEGER NOT NULL DEFAULT 60,
    -- Path 3: Conquest (after the Awakening)
    ConquestCapitalsPercent INTEGER NOT NULL DEFAULT 50,
    -- Path 4: The Sunken Age (ecological / sea-level cataclysm)
    SunkenFloodPercent      INTEGER NOT NULL DEFAULT 50,
    SunkenHoldTurns         INTEGER NOT NULL DEFAULT 8,
    SunkenMinRifts          INTEGER NOT NULL DEFAULT 3,
    SunkenRiftCO2PerTurn    INTEGER NOT NULL DEFAULT 3,
    SunkenRiftFloodRadius   INTEGER NOT NULL DEFAULT 3,
    -- Path 5: The Dreaming (collective madness / cultural-psionic inversion)
    DreamingCityPercent     INTEGER NOT NULL DEFAULT 60,
    DreamingHoldTurns       INTEGER NOT NULL DEFAULT 10,
    DreamingCityThreshold   INTEGER NOT NULL DEFAULT 75,
    DreamingMadnessDecay    INTEGER NOT NULL DEFAULT 1,
    DreamingDistrictBonus   INTEGER NOT NULL DEFAULT 15,
    DreamWeaveSplash        INTEGER NOT NULL DEFAULT 15,  -- Madness splash to other cities of same civ
    -- Influence & Exposure economy
    TithePerInfluenceLevel  INTEGER NOT NULL DEFAULT 1,
    MaxInfluenceLevel       INTEGER NOT NULL DEFAULT 2,
    ExposureMultiplierPct   INTEGER NOT NULL DEFAULT 100, -- 70 for Nyarlathotep (harder to expose)
    PurgeBasePercent        INTEGER NOT NULL DEFAULT 0,
    PurgePerExposure        INTEGER NOT NULL DEFAULT 15,
    -- Omens intensity driver weights
    OmenWeightTime          INTEGER NOT NULL DEFAULT 35,
    OmenWeightDread         INTEGER NOT NULL DEFAULT 20,
    OmenWeightSway          INTEGER NOT NULL DEFAULT 15,
    OmenWeightSites         INTEGER NOT NULL DEFAULT 15,
    OmenWeightMadness       INTEGER NOT NULL DEFAULT 15,
    OmenExposureBonus       INTEGER NOT NULL DEFAULT 10,
    -- Awakening multi-wave pacing & AI Boss strategy profile
    AwakenWaveCount         INTEGER NOT NULL DEFAULT 3,
    AwakenWaveIntervalTurns INTEGER NOT NULL DEFAULT 5,
    AIBossStyle             TEXT NOT NULL DEFAULT 'ABYSSAL', -- ABYSSAL | MANIPULATOR | THEATRICAL
    MadnessContagionPerTurn INTEGER NOT NULL DEFAULT 0,      -- Passive Madness spread to linked cities (Hastur Yellow Sign)
    AwakeningBannerDDS      TEXT NOT NULL DEFAULT 'OldOnes_Awakening_Banner.dds',
    PlanarGateBonus         INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS OldOnes_WinConditions (
    LorePackType      TEXT NOT NULL,
    WinConditionType  TEXT NOT NULL,
    ConfigKey         TEXT NOT NULL,
    Name              TEXT NOT NULL,
    Description       TEXT NOT NULL,
    Category          TEXT NOT NULL,
    Weight            INTEGER NOT NULL DEFAULT 100,
    RequiresAwakened  INTEGER NOT NULL DEFAULT 0,
    ForfeitedOnAwaken INTEGER NOT NULL DEFAULT 0,
    EnabledByDefault  INTEGER NOT NULL DEFAULT 1,
    SortIndex         INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (LorePackType, WinConditionType)
);

CREATE TABLE IF NOT EXISTS OldOnes_PrepOptions (
    PrepOptionType  TEXT NOT NULL PRIMARY KEY,
    LorePackType    TEXT NOT NULL,
    Name            TEXT NOT NULL,
    Description     TEXT,
    Kind            TEXT NOT NULL,
    Cost            INTEGER NOT NULL DEFAULT 1,
    UnitType        TEXT,
    Amount          INTEGER NOT NULL DEFAULT 0,
    MaxUses         INTEGER NOT NULL DEFAULT 0,
    Path            TEXT,
    SortIndex       INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS OldOnes_HarvestSources (
    LorePackType   TEXT NOT NULL,
    SourceKind     TEXT NOT NULL,
    SourceType     TEXT NOT NULL,
    DreadPerTurn   INTEGER NOT NULL DEFAULT 1,
    DepletionTurns INTEGER NOT NULL DEFAULT 30,
    PRIMARY KEY (LorePackType, SourceKind, SourceType)
);

CREATE TABLE IF NOT EXISTS OldOnes_DreadEvents (
    LorePackType TEXT NOT NULL,
    EventType    TEXT NOT NULL,
    Dread        INTEGER NOT NULL,
    PRIMARY KEY (LorePackType, EventType)
);

CREATE TABLE IF NOT EXISTS OldOnes_EmergenceSpawns (
    LorePackType TEXT NOT NULL,
    UnitType     TEXT NOT NULL,
    CountPerSite INTEGER NOT NULL DEFAULT 1,
    WaveNumber   INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (LorePackType, UnitType, WaveNumber)
);

CREATE TABLE IF NOT EXISTS OldOnes_AwakenUpgrades (
    LorePackType TEXT NOT NULL,
    FromUnitType TEXT NOT NULL,
    ToUnitType   TEXT NOT NULL,
    PRIMARY KEY (LorePackType, FromUnitType)
);

CREATE TABLE IF NOT EXISTS OldOnes_Catastrophes (
    LorePackType    TEXT NOT NULL,
    RandomEventType TEXT NOT NULL,
    TargetKind      TEXT NOT NULL DEFAULT 'COASTAL_CITY',
    Count           INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (LorePackType, RandomEventType)
);

CREATE TABLE IF NOT EXISTS OldOnes_OmenTiers (
    LorePackType   TEXT NOT NULL,
    Tier           INTEGER NOT NULL,
    Name           TEXT NOT NULL,
    MinLevel       INTEGER NOT NULL,
    MaxLevel       INTEGER NOT NULL,
    CadenceTurns   INTEGER NOT NULL,
    OverlayTintHex TEXT NOT NULL DEFAULT '000000',
    OverlayAlpha   INTEGER NOT NULL DEFAULT 0,
    SoundEvent     TEXT,
    PRIMARY KEY (LorePackType, Tier)
);

CREATE TABLE IF NOT EXISTS OldOnes_Omens (
    OmenType          TEXT NOT NULL PRIMARY KEY,
    LorePackType      TEXT NOT NULL,
    Tier              INTEGER NOT NULL,
    Kind              TEXT NOT NULL,
    Weight            INTEGER NOT NULL DEFAULT 10,
    Name              TEXT NOT NULL,
    Description       TEXT NOT NULL,
    Icon              TEXT NOT NULL DEFAULT 'ICON_NOTIFICATION_BARBARIANS_SIGHTED',
    RequiresExpansion TEXT,
    FallbackOmenType  TEXT,
    EffectType        TEXT NOT NULL DEFAULT 'NONE',
    EffectArg         TEXT,
    EffectMagnitude   INTEGER NOT NULL DEFAULT 0,
    MadnessDelta      INTEGER NOT NULL DEFAULT 0,
    OverlayPreset     TEXT NOT NULL DEFAULT 'NONE',
    SoundEvent        TEXT,
    IsFinale          INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS OldOnes_Crises (
    CrisisType         TEXT NOT NULL PRIMARY KEY,
    Name               TEXT NOT NULL,
    Description        TEXT NOT NULL,
    TriggerKind        TEXT NOT NULL, -- EXPOSURE | FLOOD | MADNESS | CULT_NETWORK
    TriggerThreshold   INTEGER NOT NULL,
    SuppressName       TEXT NOT NULL,
    SuppressDesc       TEXT NOT NULL,
    EscalateName       TEXT NOT NULL,
    EscalateDesc       TEXT NOT NULL,
    WorldResponseName  TEXT NOT NULL,
    SoundEvent         TEXT NOT NULL DEFAULT 'Play_OldOnes_Crisis_Alert',
    SortIndex          INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS OldOnes_CultistRanks (
    RankLevel       INTEGER NOT NULL PRIMARY KEY,
    Name            TEXT NOT NULL,
    MinXP           INTEGER NOT NULL,
    SwayBonusPct    INTEGER NOT NULL DEFAULT 0,
    MadnessBonusPct INTEGER NOT NULL DEFAULT 0,
    ExposureExtra   INTEGER NOT NULL DEFAULT 0
);

-- v0.6: Unique Eldritch Governors (Base/R&F/GS safe custom tables)
CREATE TABLE IF NOT EXISTS OldOnes_Governors (
    GovernorType   TEXT NOT NULL PRIMARY KEY,
    Name           TEXT NOT NULL,
    Title          TEXT NOT NULL,
    Description    TEXT NOT NULL,
    FocusDomain    TEXT NOT NULL, -- FLOOD | ARCANA | PLANAR
    SortIndex      INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS OldOnes_GovernorPromotions (
    PromotionType  TEXT NOT NULL PRIMARY KEY,
    GovernorType   TEXT NOT NULL,
    Tier           INTEGER NOT NULL, -- 1..3 (2 per tier = 6 per governor)
    Name           TEXT NOT NULL,
    Description    TEXT NOT NULL,
    EffectKind     TEXT NOT NULL,
    EffectValue    INTEGER NOT NULL DEFAULT 0,
    CostDread      INTEGER NOT NULL DEFAULT 80
);

-- v0.6: Old Ones-Exclusive Eldritch Arcana & Forbidden Lore Progression
CREATE TABLE IF NOT EXISTS OldOnes_Arcana (
    ArcanaType     TEXT NOT NULL PRIMARY KEY,
    Branch         TEXT NOT NULL, -- ARCANA_TECH | FORBIDDEN_LORE
    Tier           INTEGER NOT NULL, -- 1..3
    Name           TEXT NOT NULL,
    Description    TEXT NOT NULL,
    PrereqArcana   TEXT,
    CostDread      INTEGER NOT NULL DEFAULT 100,
    EffectKind     TEXT NOT NULL,
    EffectValue    INTEGER NOT NULL DEFAULT 0,
    SortIndex      INTEGER NOT NULL DEFAULT 0
);

-- v0.6: Secret Cultist Among Players (Traitor/Infiltration Mode)
CREATE TABLE IF NOT EXISTS OldOnes_SecretCultistOps (
    OpType          TEXT NOT NULL PRIMARY KEY,
    Name            TEXT NOT NULL,
    Description     TEXT NOT NULL,
    CooldownTurns   INTEGER NOT NULL DEFAULT 6,
    SuspicionDelta  INTEGER NOT NULL DEFAULT 15,
    EffectKind      TEXT NOT NULL,
    EffectValue     INTEGER NOT NULL DEFAULT 0
);

-- v0.6: Post-Awakening Global Sanity Collapse & Map-Mutation Endgame
CREATE TABLE IF NOT EXISTS OldOnes_EndgameStages (
    StageLevel        INTEGER NOT NULL PRIMARY KEY,
    Name              TEXT NOT NULL,
    Description       TEXT NOT NULL,
    MinCollapsePoints INTEGER NOT NULL,
    MadnessPerTurn    INTEGER NOT NULL DEFAULT 2,
    FloodPerTurn      INTEGER NOT NULL DEFAULT 10,
    CoalitionBonus    INTEGER NOT NULL DEFAULT 0,
    SoundEvent        TEXT NOT NULL DEFAULT 'Play_OldOnes_Sanity_Collapse'
);

CREATE TABLE IF NOT EXISTS OldOnes_MapMutations (
    MutationType   TEXT NOT NULL PRIMARY KEY,
    Name           TEXT NOT NULL,
    Description    TEXT NOT NULL,
    MinStage       INTEGER NOT NULL DEFAULT 1,
    EffectKind     TEXT NOT NULL, -- COASTAL_SUBSIDENCE | OBSIDIAN_MONOLITH | ELDRITCH_STORM
    Magnitude      INTEGER NOT NULL DEFAULT 1
);
