-- The Old Ones: lore-pack schema v2 (custom tables in the gameplay database). UNTESTED in game.
-- Every Old One (Cthulhu, Hastur, ...) is one row in OldOnes_LorePacks plus rows in the child tables.
-- ALL turn counts and costs below are authored for STANDARD speed and ~6 major civs.
-- The Lua script scales them: turns/costs by GameSpeeds.CostMultiplier/100, and a few totals by the number of major civs.

CREATE TABLE IF NOT EXISTS OldOnes_LorePacks (
    LorePackType         TEXT NOT NULL PRIMARY KEY,
    Name                 TEXT NOT NULL,             -- LOC_ tag
    CivilizationType     TEXT NOT NULL,
    LeaderType           TEXT NOT NULL,
    LairUnitType         TEXT NOT NULL,             -- hidden immobile "home base" unit (non-elimination anchor)
    RisenTerrainType     TEXT NOT NULL DEFAULT 'TERRAIN_GRASS',
    WhisperEveryNTurns   INTEGER NOT NULL DEFAULT 5,   -- cadence of preparation steps (Standard turns)
    WhispersPerStep      INTEGER NOT NULL DEFAULT 1,
    -- Path: Summoning ritual (resource = Dread)
    RitualDreadTarget    INTEGER NOT NULL DEFAULT 300, -- Dread needed to begin the channel (Standard, 6 majors)
    RitualChannelTurns   INTEGER NOT NULL DEFAULT 8,   -- channel length (Standard turns); enemies can interrupt
    -- Path: Shadow Cabal (resource = Sway per civ, Exposure overall)
    CabalAlignedSway     INTEGER NOT NULL DEFAULT 70,  -- a civ counts as Aligned at this Sway (0-100)
    CabalAlignedPercent  INTEGER NOT NULL DEFAULT 75,  -- % of living major civs that must be Aligned
    CabalHoldTurns       INTEGER NOT NULL DEFAULT 10,  -- turns to hold the Concord (Standard turns)
    CabalExposureLimit   INTEGER NOT NULL DEFAULT 60,  -- Exposure must stay below this to win
    -- Path: Conquest (after the Awakening)
    ConquestCapitalsPercent INTEGER NOT NULL DEFAULT 50,
    -- Influence economy
    TithePerInfluenceLevel INTEGER NOT NULL DEFAULT 1, -- Dread per turn per influence level of a city
    MaxInfluenceLevel    INTEGER NOT NULL DEFAULT 3,
    -- Counterplay (AI cities are purged by script; humans use the Investigate action)
    PurgeBasePercent     INTEGER NOT NULL DEFAULT 2,   -- % per turn per influenced AI city at 0 Exposure
    PurgePerExposure     INTEGER NOT NULL DEFAULT 20   -- extra % per turn at 100 Exposure
);

-- Choices offered at each preparation step.
-- Kind: SPAWN_UNIT (UnitType at the lair)       MARK_SITE (emergence/ritual site at the selected unit's water plot)
--       DREAD (+Amount Dread)                    INFILTRATE (selected Cultist next to a foreign city: +1 influence level)
--       LEADER_DREAM (selected Cultist next to a foreign capital: +Amount leader Sway, capped)
CREATE TABLE IF NOT EXISTS OldOnes_PrepOptions (
    PrepOptionType  TEXT NOT NULL PRIMARY KEY,
    LorePackType    TEXT NOT NULL,
    Name            TEXT NOT NULL,
    Description     TEXT,
    Kind            TEXT NOT NULL,
    Cost            INTEGER NOT NULL DEFAULT 1,   -- in Whispers
    UnitType        TEXT,
    Amount          INTEGER NOT NULL DEFAULT 0,
    MaxUses         INTEGER NOT NULL DEFAULT 0,   -- 0 = unlimited
    Path            TEXT,                          -- CABAL | RITUAL | CONQUEST | ANY (display only)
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
    LorePackType  TEXT NOT NULL,
    EventType     TEXT NOT NULL,   -- PILLAGE | KILL
    Dread         INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (LorePackType, EventType)
);

-- What emerges at each prepared site on awakening.
CREATE TABLE IF NOT EXISTS OldOnes_EmergenceSpawns (
    LorePackType  TEXT NOT NULL,
    UnitType      TEXT NOT NULL,
    CountPerSite  INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (LorePackType, UnitType)
);

-- Pre-awakening hidden units and the visible units they turn into on awakening.
CREATE TABLE IF NOT EXISTS OldOnes_AwakenUpgrades (
    LorePackType  TEXT NOT NULL,
    FromUnitType  TEXT NOT NULL,
    ToUnitType    TEXT NOT NULL,
    PRIMARY KEY (LorePackType, FromUnitType)
);

-- Global catastrophe on awakening. RandomEventType must exist in RandomEvents (Gathering Storm).
CREATE TABLE IF NOT EXISTS OldOnes_Catastrophes (
    LorePackType     TEXT NOT NULL,
    RandomEventType  TEXT NOT NULL,
    Count            INTEGER NOT NULL DEFAULT 1,
    Target           TEXT NOT NULL DEFAULT 'COASTAL_CITIES',
    PRIMARY KEY (LorePackType, RandomEventType)
);
