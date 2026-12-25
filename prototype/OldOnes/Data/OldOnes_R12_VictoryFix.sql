-- Risk R12 Mitigation: Custom Victory rows & non-Old-Ones Domination/Culture victory protection. UNTESTED.
--
-- Problem (DESIGN.md Risk R12):
--   Because the Old Ones are a real major civ that hides with zero cities before the Awakening:
--   1. Domination Victory checks whether one player owns every original capital. While the Old Ones
--      have no capital (or are hidden), engine Domination can either misfire or soft-lock.
--   2. Culture Victory compares Foreign Tourists against every other living major civ's Domestic Tourists.
--      A cityless hidden major civ can skew or block engine Culture victory checks.
--
-- Mitigation implemented in v0.3:
--   1. Define explicit Victories rows for each Old Ones win path so Game.SetWinningTeam(...) can
--      reference valid Victories.Index entries once verified in-game.
--   2. In OldOnes_Gameplay.lua (CheckNonOldOnesVictories), while Old Ones are UN-AWAKENED and
--      OLDONES_R12_MITIGATION is enabled, evaluate Domination and Culture among living non-Old-Ones
--      major civs only, excluding the hidden Old Ones. Once R'lyeh rises on Awakening, the Old Ones
--      re-enter both normal Domination (R'lyeh is a real capital) and Culture pools cleanly.

INSERT INTO Types (Type, Kind) VALUES
 ('VICTORY_OLDONES_CABAL',      'KIND_VICTORY'),
 ('VICTORY_OLDONES_RITUAL',     'KIND_VICTORY'),
 ('VICTORY_OLDONES_CONQUEST',   'KIND_VICTORY'),
 ('VICTORY_OLDONES_SUNKEN_AGE', 'KIND_VICTORY'),
 ('VICTORY_OLDONES_DREAMING',   'KIND_VICTORY');

-- RequirementSetId points to a dummy never-auto-met set; OldOnes_Gameplay.lua triggers these via Game.SetWinningTeam.
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
 ('OLDONES_REQSET_SCRIPT_VICTORY', 'REQUIREMENTSET_TEST_ALL');

INSERT INTO Victories (VictoryType, Name, Blurb, RequirementSetId, EnabledByDefault, OneMoreTurn, CriticalPercentage) VALUES
 ('VICTORY_OLDONES_CABAL',      'LOC_VICTORY_OLDONES_CABAL_NAME',      'LOC_VICTORY_OLDONES_CABAL_BLURB',      'OLDONES_REQSET_SCRIPT_VICTORY', 1, 1, 75),
 ('VICTORY_OLDONES_RITUAL',     'LOC_VICTORY_OLDONES_RITUAL_NAME',     'LOC_VICTORY_OLDONES_RITUAL_BLURB',     'OLDONES_REQSET_SCRIPT_VICTORY', 1, 1, 80),
 ('VICTORY_OLDONES_CONQUEST',   'LOC_VICTORY_OLDONES_CONQUEST_NAME',   'LOC_VICTORY_OLDONES_CONQUEST_BLURB',   'OLDONES_REQSET_SCRIPT_VICTORY', 1, 1, 75),
 ('VICTORY_OLDONES_SUNKEN_AGE', 'LOC_VICTORY_OLDONES_SUNKEN_AGE_NAME', 'LOC_VICTORY_OLDONES_SUNKEN_AGE_BLURB', 'OLDONES_REQSET_SCRIPT_VICTORY', 1, 1, 75),
 ('VICTORY_OLDONES_DREAMING',   'LOC_VICTORY_OLDONES_DREAMING_NAME',   'LOC_VICTORY_OLDONES_DREAMING_BLURB',   'OLDONES_REQSET_SCRIPT_VICTORY', 1, 1, 75);
