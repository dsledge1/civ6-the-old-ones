-- The Old Ones v0.6: Optional "Secret Cultist Among Players" Traitor/Infiltration Mode.
INSERT INTO OldOnes_SecretCultistOps (OpType, Name, Description, CooldownTurns, SuspicionDelta, EffectKind, EffectValue) VALUES
 ('SC_OP_DRAIN_SANITY', 'LOC_SC_OP_SANITY_NAME', 'LOC_SC_OP_SANITY_DESC', 5, 16, 'MADNESS_WAVE', 22),
 ('SC_OP_COASTAL_GATE', 'LOC_SC_OP_GATE_NAME',   'LOC_SC_OP_GATE_DESC',   6, 20, 'FLOOD_SURGE',  180),
 ('SC_OP_LEAK_INTEL',   'LOC_SC_OP_INTEL_NAME',  'LOC_SC_OP_INTEL_DESC',  4, 12, 'DREAD_SIPHON', 90);
