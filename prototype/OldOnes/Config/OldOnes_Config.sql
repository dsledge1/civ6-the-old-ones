-- Front-end (configuration database): 4 Elder Gods (Cthulhu, Nyarlathotep, Hastur, Yog-Sothoth) + Secret Cultist & Endgame options (v0.6). UNTESTED.
INSERT INTO Players (Domain, CivilizationType, LeaderType, CivilizationName, CivilizationIcon, LeaderName, LeaderIcon,
    CivilizationAbilityName, CivilizationAbilityDescription, CivilizationAbilityIcon,
    LeaderAbilityName, LeaderAbilityDescription, LeaderAbilityIcon, Portrait, PortraitBackground)
SELECT d.Domain, 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_CTHULHU', 'LOC_CIVILIZATION_OLDONES_NAME',
    'ICON_CIVILIZATION_OLDONES', 'LOC_LEADER_OLDONES_CTHULHU_NAME', 'ICON_LEADER_OLDONES_CTHULHU',
    'LOC_TRAIT_CIVILIZATION_OLDONES_NAME', 'LOC_TRAIT_CIVILIZATION_OLDONES_DESCRIPTION', 'ICON_CIVILIZATION_OLDONES',
    'LOC_TRAIT_LEADER_OLDONES_CTHULHU_NAME', 'LOC_TRAIT_LEADER_OLDONES_CTHULHU_DESCRIPTION', 'ICON_LEADER_OLDONES_CTHULHU',
    'OldOnes_Loading_Cthulhu.dds', 'OldOnes_Fallback_Cthulhu.dds'
FROM (SELECT 'Players:StandardPlayers' AS Domain
      UNION ALL SELECT 'Players:Expansion1_Players'
      UNION ALL SELECT 'Players:Expansion2_Players') d;

INSERT INTO Players (Domain, CivilizationType, LeaderType, CivilizationName, CivilizationIcon, LeaderName, LeaderIcon,
    CivilizationAbilityName, CivilizationAbilityDescription, CivilizationAbilityIcon,
    LeaderAbilityName, LeaderAbilityDescription, LeaderAbilityIcon, Portrait, PortraitBackground)
SELECT d.Domain, 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_NYARLATHOTEP', 'LOC_CIVILIZATION_OLDONES_NAME',
    'ICON_CIVILIZATION_OLDONES', 'LOC_LEADER_OLDONES_NYARLATHOTEP_NAME', 'ICON_LEADER_OLDONES_NYARLATHOTEP',
    'LOC_TRAIT_CIVILIZATION_OLDONES_NAME', 'LOC_TRAIT_CIVILIZATION_OLDONES_DESCRIPTION', 'ICON_CIVILIZATION_OLDONES',
    'LOC_TRAIT_LEADER_OLDONES_NYARLATHOTEP_NAME', 'LOC_TRAIT_LEADER_OLDONES_NYARLATHOTEP_DESCRIPTION', 'ICON_LEADER_OLDONES_NYARLATHOTEP',
    'OldOnes_Loading_Nyarlathotep.dds', 'OldOnes_Fallback_Nyarlathotep.dds'
FROM (SELECT 'Players:StandardPlayers' AS Domain
      UNION ALL SELECT 'Players:Expansion1_Players'
      UNION ALL SELECT 'Players:Expansion2_Players') d;


INSERT INTO Players (Domain, CivilizationType, LeaderType, CivilizationName, CivilizationIcon, LeaderName, LeaderIcon,
    CivilizationAbilityName, CivilizationAbilityDescription, CivilizationAbilityIcon,
    LeaderAbilityName, LeaderAbilityDescription, LeaderAbilityIcon, Portrait, PortraitBackground)
SELECT d.Domain, 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_HASTUR', 'LOC_CIVILIZATION_OLDONES_NAME',
    'ICON_CIVILIZATION_OLDONES', 'LOC_LEADER_OLDONES_HASTUR_NAME', 'ICON_LEADER_OLDONES_HASTUR',
    'LOC_TRAIT_CIVILIZATION_OLDONES_NAME', 'LOC_TRAIT_CIVILIZATION_OLDONES_DESCRIPTION', 'ICON_CIVILIZATION_OLDONES',
    'LOC_TRAIT_LEADER_OLDONES_HASTUR_NAME', 'LOC_TRAIT_LEADER_OLDONES_HASTUR_DESCRIPTION', 'ICON_LEADER_OLDONES_HASTUR',
    'OldOnes_Loading_Hastur.dds', 'OldOnes_Fallback_Hastur.dds'
FROM (SELECT 'Players:StandardPlayers' AS Domain
      UNION ALL SELECT 'Players:Expansion1_Players'
      UNION ALL SELECT 'Players:Expansion2_Players') d;


INSERT INTO Players (Domain, CivilizationType, LeaderType, CivilizationName, CivilizationIcon, LeaderName, LeaderIcon,
    CivilizationAbilityName, CivilizationAbilityDescription, CivilizationAbilityIcon,
    LeaderAbilityName, LeaderAbilityDescription, LeaderAbilityIcon, Portrait, PortraitBackground)
SELECT d.Domain, 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_YOG_SOTHOTH', 'LOC_CIVILIZATION_OLDONES_NAME',
    'ICON_CIVILIZATION_OLDONES', 'LOC_LEADER_OLDONES_YOG_SOTHOTH_NAME', 'ICON_LEADER_OLDONES_YOG_SOTHOTH',
    'LOC_TRAIT_CIVILIZATION_OLDONES_NAME', 'LOC_TRAIT_CIVILIZATION_OLDONES_DESCRIPTION', 'ICON_CIVILIZATION_OLDONES',
    'LOC_TRAIT_LEADER_OLDONES_YOG_SOTHOTH_NAME', 'LOC_TRAIT_LEADER_OLDONES_YOG_SOTHOTH_DESCRIPTION', 'ICON_LEADER_OLDONES_YOG_SOTHOTH',
    'OldOnes_Loading_YogSothoth.dds', 'OldOnes_Fallback_YogSothoth.dds'
FROM (SELECT 'Players:StandardPlayers' AS Domain
      UNION ALL SELECT 'Players:Expansion1_Players'
      UNION ALL SELECT 'Players:Expansion2_Players') d;

INSERT INTO Parameters (ParameterId, Name, Description, Domain, DefaultValue, ConfigurationGroup, ConfigurationId,
    GroupId, Visible, ReadOnly, SupportsSinglePlayer, SupportsLANMultiplayer, SupportsInternetMultiplayer,
    SupportsHotSeat, SupportsPlayByCloud, ChangeableAfterGameStart, ChangeableAfterPlayByCloudMatchCreate, SortIndex) VALUES
 ('OLDONES_MODE',            'LOC_OLDONES_MODE_NAME',            'LOC_OLDONES_MODE_DESC',            'bool', 1, 'Game', 'OLDONES_MODE',            'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3000),
 ('OLDONES_LORE_PACK',       'LOC_OLDONES_LORE_PACK_NAME',       'LOC_OLDONES_LORE_PACK_DESC',       'OldOnesLorePack', 'LORE_PACK_CTHULHU', 'Game', 'OLDONES_LORE_PACK', 'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3001),
 ('OLDONES_AWAKEN_TURN',     'LOC_OLDONES_AWAKEN_TURN_NAME',     'LOC_OLDONES_AWAKEN_TURN_DESC',     'OldOnesAwakenTurn', 200, 'Game', 'OLDONES_AWAKEN_TURN', 'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3002),
 ('OLDONES_PATH_CABAL',      'LOC_OLDONES_PATH_CABAL_NAME',      'LOC_OLDONES_PATH_CABAL_DESC',      'bool', 1, 'Game', 'OLDONES_PATH_CABAL',      'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3003),
 ('OLDONES_PATH_RITUAL',     'LOC_OLDONES_PATH_RITUAL_NAME',     'LOC_OLDONES_PATH_RITUAL_DESC',     'bool', 1, 'Game', 'OLDONES_PATH_RITUAL',     'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3004),
 ('OLDONES_PATH_CONQUEST',   'LOC_OLDONES_PATH_CONQUEST_NAME',   'LOC_OLDONES_PATH_CONQUEST_DESC',   'bool', 1, 'Game', 'OLDONES_PATH_CONQUEST',   'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3005),
 ('OLDONES_PATH_SUNKEN_AGE', 'LOC_OLDONES_PATH_SUNKEN_AGE_NAME', 'LOC_OLDONES_PATH_SUNKEN_AGE_DESC', 'bool', 1, 'Game', 'OLDONES_PATH_SUNKEN_AGE', 'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3006),
 ('OLDONES_PATH_DREAMING',   'LOC_OLDONES_PATH_DREAMING_NAME',   'LOC_OLDONES_PATH_DREAMING_DESC',   'bool', 1, 'Game', 'OLDONES_PATH_DREAMING',   'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3007),
 ('OLDONES_OMENS_ENABLED',   'LOC_OLDONES_OMENS_ENABLED_NAME',   'LOC_OLDONES_OMENS_ENABLED_DESC',   'bool', 1, 'Game', 'OLDONES_OMENS_ENABLED',   'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3008),
 ('OLDONES_R12_MITIGATION',  'LOC_OLDONES_R12_MITIGATION_NAME',  'LOC_OLDONES_R12_MITIGATION_DESC',  'bool', 1, 'Game', 'OLDONES_R12_MITIGATION',  'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3009),
 ('OLDONES_NO_RELIGIOUS',        'LOC_OLDONES_NO_RELIGIOUS_NAME',        'LOC_OLDONES_NO_RELIGIOUS_DESC',        'bool', 1, 'Game', 'OLDONES_NO_RELIGIOUS',        'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3010),
 ('OLDONES_SECRET_CULTIST_MODE', 'LOC_OLDONES_SECRET_CULTIST_NAME',      'LOC_OLDONES_SECRET_CULTIST_DESC',      'bool', 0, 'Game', 'OLDONES_SECRET_CULTIST_MODE', 'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3011),
 ('OLDONES_ENDGAME_COLLAPSE',    'LOC_OLDONES_ENDGAME_COLLAPSE_NAME',    'LOC_OLDONES_ENDGAME_COLLAPSE_DESC',    'bool', 1, 'Game', 'OLDONES_ENDGAME_COLLAPSE',    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3012);

INSERT INTO DomainRanges (Domain, MinimumValue, MaximumValue) VALUES ('OldOnesAwakenTurn', 20, 500);

INSERT INTO DomainValues (Domain, Value, Name, Description, SortIndex) VALUES
 ('OldOnesLorePack', 'LORE_PACK_CTHULHU',      'LOC_LORE_PACK_CTHULHU_NAME',      'LOC_LORE_PACK_CTHULHU_DESC',      1),
 ('OldOnesLorePack', 'LORE_PACK_NYARLATHOTEP', 'LOC_LORE_PACK_NYARLATHOTEP_NAME', 'LOC_LORE_PACK_NYARLATHOTEP_DESC', 2),
 ('OldOnesLorePack', 'LORE_PACK_HASTUR',       'LOC_LORE_PACK_HASTUR_NAME',       'LOC_LORE_PACK_HASTUR_DESC',       3),
 ('OldOnesLorePack', 'LORE_PACK_YOG_SOTHOTH',  'LOC_LORE_PACK_YOG_SOTHOTH_NAME',  'LOC_LORE_PACK_YOG_SOTHOTH_DESC',  4);

-- Family Crisis Preset (default ON): guarantees the Awakening reveal by turning pre-Awakening milestones into invasion bonuses.
INSERT INTO Parameters (ParameterId, Name, Description, Domain, DefaultValue, ConfigurationGroup, ConfigurationId, GroupId, SortIndex) VALUES
 ('OLDONES_FAMILY_CRISIS', 'LOC_OLDONES_FAMILY_CRISIS_NAME', 'LOC_OLDONES_FAMILY_CRISIS_DESC', 'bool', 1, 'Game', 'OLDONES_FAMILY_CRISIS', 'GameOptions', 1005);
