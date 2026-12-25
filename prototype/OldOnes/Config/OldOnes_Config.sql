-- Front-end (configuration database): civ/leader selection + game setup options. UNTESTED.
-- Players columns copied from base Configuration/Data/Players.xml. Domains for expansions are TO VERIFY:
-- base rows use the default domain; Rise and Fall / Gathering Storm rulesets read 'Players:Expansion1_Players' /
-- 'Players:Expansion2_Players'. We insert one row per domain so the civ appears whichever ruleset the host picks.
INSERT INTO Players (Domain, CivilizationType, LeaderType, CivilizationName, CivilizationIcon, LeaderName, LeaderIcon,
    CivilizationAbilityName, CivilizationAbilityDescription, CivilizationAbilityIcon,
    LeaderAbilityName, LeaderAbilityDescription, LeaderAbilityIcon, Portrait, PortraitBackground)
SELECT d.Domain, 'CIVILIZATION_OLDONES', 'LEADER_OLDONES_CTHULHU', 'LOC_CIVILIZATION_OLDONES_NAME',
    'ICON_CIVILIZATION_UNKNOWN', 'LOC_LEADER_OLDONES_CTHULHU_NAME', 'ICON_LEADER_DEFAULT',
    'LOC_TRAIT_CIVILIZATION_OLDONES_NAME', 'LOC_TRAIT_CIVILIZATION_OLDONES_DESCRIPTION', 'ICON_CIVILIZATION_UNKNOWN',
    'LOC_TRAIT_LEADER_OLDONES_CTHULHU_NAME', 'LOC_TRAIT_LEADER_OLDONES_CTHULHU_DESCRIPTION', 'ICON_LEADER_DEFAULT',
    'LEADER_DEFAULT_NEUTRAL.dds', 'LEADER_DEFAULT_BACKGROUND'   -- art reuse placeholders; TO VERIFY names
FROM (SELECT 'Players:StandardPlayers' AS Domain
      UNION ALL SELECT 'Players:Expansion1_Players'
      UNION ALL SELECT 'Players:Expansion2_Players') d;

-- Game setup options (pattern from CivFanatics "HOWTO: Use Game Setup Options in your mod", 2021).
INSERT INTO Parameters (ParameterId, Name, Description, Domain, DefaultValue, ConfigurationGroup, ConfigurationId,
    GroupId, Visible, ReadOnly, SupportsSinglePlayer, SupportsLANMultiplayer, SupportsInternetMultiplayer,
    SupportsHotSeat, SupportsPlayByCloud, ChangeableAfterGameStart, ChangeableAfterPlayByCloudMatchCreate, SortIndex) VALUES
 ('OLDONES_MODE', 'LOC_OLDONES_MODE_NAME', 'LOC_OLDONES_MODE_DESC', 'bool', 1, 'Game', 'OLDONES_MODE',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3000),
 ('OLDONES_AWAKEN_TURN', 'LOC_OLDONES_AWAKEN_TURN_NAME', 'LOC_OLDONES_AWAKEN_TURN_DESC', 'OldOnesAwakenTurn', 200, 'Game', 'OLDONES_AWAKEN_TURN',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3001);

-- Win-path toggles, omens toggle, R12 mitigation, religious-victory rule (all Standard-speed baselines scaled in Lua).
INSERT INTO Parameters (ParameterId, Name, Description, Domain, DefaultValue, ConfigurationGroup, ConfigurationId,
    GroupId, Visible, ReadOnly, SupportsSinglePlayer, SupportsLANMultiplayer, SupportsInternetMultiplayer,
    SupportsHotSeat, SupportsPlayByCloud, ChangeableAfterGameStart, ChangeableAfterPlayByCloudMatchCreate, SortIndex) VALUES
 ('OLDONES_PATH_CABAL',      'LOC_OLDONES_PATH_CABAL_NAME',      'LOC_OLDONES_PATH_CABAL_DESC',      'bool', 1, 'Game', 'OLDONES_PATH_CABAL',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3002),
 ('OLDONES_PATH_RITUAL',     'LOC_OLDONES_PATH_RITUAL_NAME',     'LOC_OLDONES_PATH_RITUAL_DESC',     'bool', 1, 'Game', 'OLDONES_PATH_RITUAL',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3003),
 ('OLDONES_PATH_CONQUEST',   'LOC_OLDONES_PATH_CONQUEST_NAME',   'LOC_OLDONES_PATH_CONQUEST_DESC',   'bool', 1, 'Game', 'OLDONES_PATH_CONQUEST',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3004),
 ('OLDONES_PATH_SUNKEN_AGE', 'LOC_OLDONES_PATH_SUNKEN_AGE_NAME', 'LOC_OLDONES_PATH_SUNKEN_AGE_DESC', 'bool', 1, 'Game', 'OLDONES_PATH_SUNKEN_AGE',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3005),
 ('OLDONES_PATH_DREAMING',   'LOC_OLDONES_PATH_DREAMING_NAME',   'LOC_OLDONES_PATH_DREAMING_DESC',   'bool', 1, 'Game', 'OLDONES_PATH_DREAMING',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3006),
 ('OLDONES_OMENS_ENABLED',   'LOC_OLDONES_OMENS_ENABLED_NAME',   'LOC_OLDONES_OMENS_ENABLED_DESC',   'bool', 1, 'Game', 'OLDONES_OMENS_ENABLED',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3007),
 ('OLDONES_R12_MITIGATION',  'LOC_OLDONES_R12_MITIGATION_NAME',  'LOC_OLDONES_R12_MITIGATION_DESC',  'bool', 1, 'Game', 'OLDONES_R12_MITIGATION',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3008),
 ('OLDONES_NO_RELIGIOUS',    'LOC_OLDONES_NO_RELIGIOUS_NAME',    'LOC_OLDONES_NO_RELIGIOUS_DESC',    'bool', 1, 'Game', 'OLDONES_NO_RELIGIOUS',
    'AdvancedOptions', 1, 0, 1, 1, 1, 0, 0, 0, 0, 3009);

-- Integer range for the awaken-turn picker. TO VERIFY table/columns (DomainRanges is used by base turn-limit options).
INSERT INTO DomainRanges (Domain, MinimumValue, MaximumValue) VALUES ('OldOnesAwakenTurn', 20, 500);
