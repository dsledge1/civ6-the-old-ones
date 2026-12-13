-- Old Ones units + stealth and deep-movement abilities. UNTESTED.
-- Art: these new UnitTypes need art. Plan: a Units.artdef that points them at existing base-game assets
-- (submarine / scout / spec ops), built with ModBuddy on a Windows PC. Until then they may render without a model.

INSERT INTO Types (Type, Kind) VALUES
 ('UNIT_OLDONES_LAIR',       'KIND_UNIT'),
 ('UNIT_OLDONES_DEEP_ONE',   'KIND_UNIT'),
 ('UNIT_OLDONES_CULTIST',    'KIND_UNIT'),
 ('UNIT_OLDONES_SPAWN',      'KIND_UNIT'),
 ('UNIT_OLDONES_STAR_SPAWN', 'KIND_UNIT'),
 ('ABILITY_OLDONES_HIDDEN',        'KIND_ABILITY'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'KIND_ABILITY');

INSERT INTO Tags (Tag, Vocabulary) VALUES
 ('CLASS_OLDONES_HIDDEN', 'ABILITY_CLASS'),
 ('CLASS_OLDONES_DEEP',   'ABILITY_CLASS');

-- Lair: immobile, hidden, sea-domain unit with FoundCity=1. The base defeat rule (Victories.xml) is
-- "0 settlers and never built a city, OR 0 cities", so a living FoundCity unit should keep a city-less player alive.
-- TO VERIFY: that the engine counts a SEA-domain FoundCity unit as a "settler" for REQUIREMENT_PLAYER_DEFAULT_DEFEAT.
-- Sea domain means it can never actually found a city on water by accident.
INSERT INTO Units (UnitType, Name, Description, BaseSightRange, BaseMoves, Combat, Domain, FormationClass, Cost, FoundCity, CanCapture, CanTrain, TraitType, ZoneOfControl, CanEarnExperience) VALUES
 ('UNIT_OLDONES_LAIR', 'LOC_UNIT_OLDONES_LAIR_NAME', 'LOC_UNIT_OLDONES_LAIR_DESCRIPTION', 2, 0, 0, 'DOMAIN_SEA', 'FORMATION_CLASS_CIVILIAN', 1, 1, 0, 0, 'TRAIT_CIVILIZATION_OLDONES_UNITS', 0, 0);

-- Deep One: hidden land unit that walks through mountains and swims (embarked) across ocean.
INSERT INTO Units (UnitType, Name, Description, BaseSightRange, BaseMoves, Combat, Domain, FormationClass, Cost, PromotionClass, CanTrain, TraitType, ZoneOfControl) VALUES
 ('UNIT_OLDONES_DEEP_ONE', 'LOC_UNIT_OLDONES_DEEP_ONE_NAME', 'LOC_UNIT_OLDONES_DEEP_ONE_DESCRIPTION', 2, 3, 25, 'DOMAIN_LAND', 'FORMATION_CLASS_LAND_COMBAT', 60, 'PROMOTION_CLASS_RECON', 0, 'TRAIT_CIVILIZATION_OLDONES_UNITS', 0);

-- Cultist: hidden civilian; later milestone uses it to spread corruption in foreign lands.
INSERT INTO Units (UnitType, Name, Description, BaseSightRange, BaseMoves, Domain, FormationClass, Cost, CanCapture, CanTrain, TraitType) VALUES
 ('UNIT_OLDONES_CULTIST', 'LOC_UNIT_OLDONES_CULTIST_NAME', 'LOC_UNIT_OLDONES_CULTIST_DESCRIPTION', 2, 3, 'DOMAIN_LAND', 'FORMATION_CLASS_CIVILIAN', 40, 0, 0, 'TRAIT_CIVILIZATION_OLDONES_UNITS');

-- Awakened (visible) forces.
INSERT INTO Units (UnitType, Name, Description, BaseSightRange, BaseMoves, Combat, Domain, FormationClass, Cost, PromotionClass, CanTrain, TraitType, ZoneOfControl) VALUES
 ('UNIT_OLDONES_SPAWN',      'LOC_UNIT_OLDONES_SPAWN_NAME',      'LOC_UNIT_OLDONES_SPAWN_DESCRIPTION',      2, 3, 65, 'DOMAIN_LAND', 'FORMATION_CLASS_LAND_COMBAT', 300, 'PROMOTION_CLASS_MELEE', 0, 'TRAIT_CIVILIZATION_OLDONES_UNITS', 1),
 ('UNIT_OLDONES_STAR_SPAWN', 'LOC_UNIT_OLDONES_STAR_SPAWN_NAME', 'LOC_UNIT_OLDONES_STAR_SPAWN_DESCRIPTION', 3, 3, 85, 'DOMAIN_LAND', 'FORMATION_CLASS_LAND_COMBAT', 600, 'PROMOTION_CLASS_MELEE', 0, 'TRAIT_CIVILIZATION_OLDONES_UNITS', 1);

INSERT INTO TypeTags (Type, Tag) VALUES
 ('UNIT_OLDONES_LAIR',     'CLASS_OLDONES_HIDDEN'),
 ('UNIT_OLDONES_DEEP_ONE', 'CLASS_OLDONES_HIDDEN'),
 ('UNIT_OLDONES_DEEP_ONE', 'CLASS_OLDONES_DEEP'),
 ('UNIT_OLDONES_CULTIST',  'CLASS_OLDONES_HIDDEN'),
 ('UNIT_OLDONES_SPAWN',      'CLASS_OLDONES_DEEP'),
 ('UNIT_OLDONES_STAR_SPAWN', 'CLASS_OLDONES_DEEP'),
 ('ABILITY_OLDONES_HIDDEN',        'CLASS_OLDONES_HIDDEN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'CLASS_OLDONES_DEEP');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
 ('ABILITY_OLDONES_HIDDEN',        'LOC_ABILITY_OLDONES_HIDDEN_NAME',        'LOC_ABILITY_OLDONES_HIDDEN_DESCRIPTION'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'LOC_ABILITY_OLDONES_DEEP_MOVEMENT_NAME', 'LOC_ABILITY_OLDONES_DEEP_MOVEMENT_DESCRIPTION');

-- Stealth: same modifier the base-game ABILITY_STEALTH uses (UNIT_HIDDEN_VISIBILITY, arg Hidden=true).
-- Base behaviour: hidden from units more than 1 hex away unless the viewer has SeeHidden (ABILITY_SEE_HIDDEN).
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
 ('OLDONES_HIDDEN_VISIBILITY', 'MODIFIER_PLAYER_UNIT_ADJUST_HIDDEN_VISIBILITY');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
 ('OLDONES_HIDDEN_VISIBILITY', 'Hidden', 'true');
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
 ('ABILITY_OLDONES_HIDDEN', 'OLDONES_HIDDEN_VISIBILITY');

-- Deep movement: valid terrain for ocean + all mountains (EFFECT_ADJUST_UNIT_VALID_TERRAIN is what Cartography uses
-- for ocean), ignore embark/disembark cost, ignore terrain cost.
-- TO VERIFY (test M1 in README): whether Valid=true overrides Terrains.Impassable=1 on mountains.
-- If not, load Data/OldOnes_MountainsFallback.sql (test M2).
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
 ('OLDONES_VALID_OCEAN',            'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_VALID_GRASS_MOUNTAIN',   'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_VALID_PLAINS_MOUNTAIN',  'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_VALID_DESERT_MOUNTAIN',  'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_VALID_TUNDRA_MOUNTAIN',  'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_VALID_SNOW_MOUNTAIN',    'MODIFIER_PLAYER_UNIT_ADJUST_VALID_TERRAIN'),
 ('OLDONES_IGNORE_TERRAIN_COST',    'MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_TERRAIN_COST'),
 ('OLDONES_IGNORE_SHORES',          'MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_SHORES');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
 ('OLDONES_VALID_OCEAN',           'TerrainType', 'TERRAIN_OCEAN'),          ('OLDONES_VALID_OCEAN',           'Valid', 'true'),
 ('OLDONES_VALID_GRASS_MOUNTAIN',  'TerrainType', 'TERRAIN_GRASS_MOUNTAIN'), ('OLDONES_VALID_GRASS_MOUNTAIN',  'Valid', 'true'),
 ('OLDONES_VALID_PLAINS_MOUNTAIN', 'TerrainType', 'TERRAIN_PLAINS_MOUNTAIN'),('OLDONES_VALID_PLAINS_MOUNTAIN', 'Valid', 'true'),
 ('OLDONES_VALID_DESERT_MOUNTAIN', 'TerrainType', 'TERRAIN_DESERT_MOUNTAIN'),('OLDONES_VALID_DESERT_MOUNTAIN', 'Valid', 'true'),
 ('OLDONES_VALID_TUNDRA_MOUNTAIN', 'TerrainType', 'TERRAIN_TUNDRA_MOUNTAIN'),('OLDONES_VALID_TUNDRA_MOUNTAIN', 'Valid', 'true'),
 ('OLDONES_VALID_SNOW_MOUNTAIN',   'TerrainType', 'TERRAIN_SNOW_MOUNTAIN'),  ('OLDONES_VALID_SNOW_MOUNTAIN',   'Valid', 'true'),
 ('OLDONES_IGNORE_TERRAIN_COST',   'Ignore', 'true'), ('OLDONES_IGNORE_TERRAIN_COST', 'Type', 'ALL'), -- same args as base MOD_IGNORE_TERRAIN_COST
 ('OLDONES_IGNORE_SHORES',         'Ignore', 'true');   -- same args as base KNARR_IGNORE_EMBARK_DISEMBARK_COST
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_OCEAN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_GRASS_MOUNTAIN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_PLAINS_MOUNTAIN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_DESERT_MOUNTAIN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_TUNDRA_MOUNTAIN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_VALID_SNOW_MOUNTAIN'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_IGNORE_TERRAIN_COST'),
 ('ABILITY_OLDONES_DEEP_MOVEMENT', 'OLDONES_IGNORE_SHORES');
