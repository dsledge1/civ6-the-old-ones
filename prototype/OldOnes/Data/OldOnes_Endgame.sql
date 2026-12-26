-- The Old Ones v0.6: Post-Awakening Global Sanity Collapse, Counter-Alliances & Dynamic Map Mutations.
INSERT INTO OldOnes_EndgameStages (StageLevel, Name, Description, MinCollapsePoints, MadnessPerTurn, FloodPerTurn, CoalitionBonus, SoundEvent) VALUES
 (1, 'LOC_ENDGAME_S1_NAME', 'LOC_ENDGAME_S1_DESC', 0,   2, 12, 5,  'Play_OldOnes_Sanity_Collapse'),
 (2, 'LOC_ENDGAME_S2_NAME', 'LOC_ENDGAME_S2_DESC', 100, 4, 24, 12, 'Play_OldOnes_Sanity_Collapse'),
 (3, 'LOC_ENDGAME_S3_NAME', 'LOC_ENDGAME_S3_DESC', 220, 6, 38, 20, 'Play_OldOnes_Sanity_Collapse'),
 (4, 'LOC_ENDGAME_S4_NAME', 'LOC_ENDGAME_S4_DESC', 360, 9, 55, 30, 'Play_OldOnes_Awakening_Horn');

INSERT INTO OldOnes_MapMutations (MutationType, Name, Description, MinStage, EffectKind, Magnitude) VALUES
 ('MUT_COASTAL_SUBSIDENCE', 'LOC_MUT_SUBSIDENCE_NAME', 'LOC_MUT_SUBSIDENCE_DESC', 1, 'COASTAL_SUBSIDENCE', 2),
 ('MUT_OBSIDIAN_MONOLITH',  'LOC_MUT_MONOLITH_NAME',   'LOC_MUT_MONOLITH_DESC',   2, 'OBSIDIAN_MONOLITH',  1),
 ('MUT_ELDRITCH_STORM',     'LOC_MUT_STORM_NAME',      'LOC_MUT_STORM_DESC',      3, 'ELDRITCH_STORM',     3);
