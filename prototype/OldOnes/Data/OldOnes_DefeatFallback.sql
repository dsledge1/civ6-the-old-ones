-- FALLBACK for test A2 only (NOT loaded by default). UNTESTED.
-- If the hidden FoundCity lair unit does NOT keep the Old Ones alive, this patches the data-driven default defeat
-- (Victories.xml: DEFEAT_DEFAULT -> DEFAULT_DEFEAT_REQUIREMENTS -> REQUIREMENT_PLAYER_DEFAULT_DEFEAT) so a player who
-- owns a marker tech is never defeated by it. There is no "player is civ X" requirement (CivFanatics 2017), so we use
-- the documented dummy-tech workaround: Lua grants TECH_OLDONES_MARK to the Old Ones at game start (TO VERIFY the
-- Lua call: Players[id]:GetTechs():SetTech(index, true)). Hide the tech from the tree in a later UI pass.
INSERT INTO Types (Type, Kind) VALUES ('TECH_OLDONES_MARK', 'KIND_TECH');
INSERT INTO Technologies (TechnologyType, Name, Cost, EraType, UITreeRow) VALUES
 ('TECH_OLDONES_MARK', 'LOC_TECH_OLDONES_MARK_NAME', 999999, 'ERA_FUTURE', -3);

INSERT INTO Requirements (RequirementId, RequirementType, Inverse) VALUES
 ('OLDONES_REQ_NOT_MARKED', 'REQUIREMENT_PLAYER_HAS_TECHNOLOGY', 1);
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
 ('OLDONES_REQ_NOT_MARKED', 'TechnologyType', 'TECH_OLDONES_MARK');
-- DEFAULT_DEFEAT_REQUIREMENTS is REQUIREMENTSET_TEST_ALL, so adding this means "default defeat AND not the Old Ones".
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
 ('DEFAULT_DEFEAT_REQUIREMENTS', 'OLDONES_REQ_NOT_MARKED');
