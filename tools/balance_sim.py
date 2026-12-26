#!/usr/bin/env python3
"""3-Lore-Pack & AI Boss Monte Carlo balance simulator + Telemetry Exporter for The Old Ones v0.5."""
import json, math, os, random, sqlite3, statistics

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
REPORT = os.path.join(REPO, "docs", "BALANCE_SIM_REPORT.md")
TELEMETRY = os.path.join(REPO, "docs", "telemetry_v06.json")

SPEEDS = [("Standard", 100), ("Online", 50)]
PLAYER_COUNTS = [3, 6, 8]
STRATEGIES = ["CABAL", "RITUAL", "CONQUEST", "SUNKEN_AGE", "DREAMING", "AI_BOSS"]

def load_packs():
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    for rel in ("Data/OldOnes_LorePackSchema.sql", "Data/LorePack_Cthulhu.sql", "Data/LorePack_Nyarlathotep.sql", "Data/LorePack_Hastur.sql", "Data/LorePack_YogSothoth.sql", "Data/OldOnes_Crises.sql", "Data/OldOnes_Governors.sql", "Data/OldOnes_Arcana.sql", "Data/OldOnes_SecretCultist.sql", "Data/OldOnes_Endgame.sql"):
        db.executescript(open(os.path.join(MOD, rel), encoding="utf-8").read())
    packs = {}
    for r in db.execute("SELECT * FROM OldOnes_LorePacks ORDER BY LorePackType"):
        d = dict(r)
        d["_preps"] = {p["Kind"]: dict(p) for p in db.execute("SELECT * FROM OldOnes_PrepOptions WHERE LorePackType=?", (d["LorePackType"],))}
        packs[d["LorePackType"]] = d
    return packs

def scale_turns(n, speed_pct): return max(1, int(math.floor(n * speed_pct / 100.0 + 0.5)))
def scale_by_majors(n, total_majors): return max(1, int(math.floor(n * max(0.6, min(1.6, 0.4 + 0.1 * total_majors)) + 0.5)))
def add_exposure(cur, delta, mult_pct):
    if delta > 0 and mult_pct != 100: delta = max(1, int(math.floor(delta * mult_pct / 100.0 + 0.5)))
    return max(0, min(100, cur + delta))
def cultist_rank(xp):
    if xp >= 75: return (3, "High Priest", 55, 55, 5)
    if xp >= 30: return (2, "Acolyte", 25, 25, 2)
    return (1, "Initiate", 0, 0, 0)

def simulate_one(pack, speed_pct, total_majors, strategy, rng, record_replay=False):
    other_majors = total_majors - 1
    awaken_turn = scale_turns(200, speed_pct)
    max_turn = scale_turns(320, speed_pct)
    whisper_cadence = scale_turns(pack["WhisperEveryNTurns"], speed_pct)
    ritual_target = scale_by_majors(scale_turns(pack["RitualDreadTarget"], speed_pct), total_majors)
    ritual_channel_need = scale_turns(pack["RitualChannelTurns"], speed_pct)
    cabal_hold_need = scale_turns(pack["CabalHoldTurns"], speed_pct)
    sunken_hold_need = scale_turns(pack["SunkenHoldTurns"], speed_pct)
    dream_hold_need = scale_turns(pack["DreamingHoldTurns"], speed_pct)
    sunken_target_co2 = scale_by_majors(scale_turns(3400, speed_pct), total_majors)
    rift_cap = max(3, int(math.ceil(other_majors * 0.75)))
    site_cap = max(3, other_majors)
    exp_mult = pack["ExposureMultiplierPct"]
    contagion = pack.get("MadnessContagionPerTurn", 0) or 0
    planar_bonus = pack.get("PlanarGateBonus", 0) or 0
    preps = pack["_preps"]
    rift_cost = preps["OPEN_RIFT"]["Cost"]
    dream_amt = preps["DREAM_WEAVE"]["Amount"]
    leader_amt = preps["LEADER_DREAM"]["Amount"]
    dread_amt = preps["DREAD"]["Amount"]
    dream_splash = pack["DreamWeaveSplash"]
    influence = [[0, 0, 0] for _ in range(other_majors)]
    madness = [[0.0, 0.0, 0.0] for _ in range(other_majors)]
    leader_sway = [0 for _ in range(other_majors)]
    psychic_city = [[(c == 0) for c in range(3)] for _ in range(other_majors)]
    whispers = dread = exposure = 0
    deep_ones, cultists, sites, rifts, co2 = 1, 0, 0, 0, 0
    cultist_xp, prev_rank = 0, 1
    crises_done = set()
    awakened = False
    cabal_hold = sunken_hold = dream_hold = channel_start = capitals_held = 0
    max_omen_tier = 1
    tier_turns = {2: None, 3: None, 4: None}
    interruptions = purges = rifts_sealed = 0
    frames, events = [], []
    for turn in range(1, max_turn + 1):
        if turn in (scale_turns(55, speed_pct), scale_turns(120, speed_pct)):
            for i in range(other_majors):
                if len(influence[i]) < 5:
                    influence[i].append(0); madness[i].append(0.0); psychic_city[i].append(rng.random() < 0.45)
        if exposure > 0 and turn % 3 == 0: exposure = max(0, exposure - 1)
        if not awakened:
            if rng.random() < 0.0035 * (deep_ones + cultists): exposure = add_exposure(exposure, 12, exp_mult)
            if turn % whisper_cadence == 0: whispers += pack["WhispersPerStep"]
            eff_strat = strategy
            if strategy == "AI_BOSS":
                if pack["AIBossStyle"] == "PLANAR": eff_strat = "SUNKEN_AGE" if rifts < 2 else "RITUAL"
                elif pack["AIBossStyle"] == "THEATRICAL": eff_strat = "DREAMING" if exposure < 55 else "CABAL"
                elif pack["AIBossStyle"] == "MANIPULATOR": eff_strat = "CABAL" if exposure < 45 else "DREAMING"
                else: eff_strat = "SUNKEN_AGE" if rifts < pack["SunkenMinRifts"] else "RITUAL"
            rk_lvl, rk_name, sway_b, mad_b, exp_x = cultist_rank(cultist_xp)
            while whispers >= 1:
                spent = False
                if eff_strat == "CABAL":
                    if cultists < max(2, other_majors // 2): cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(influence[i])):
                                if influence[i][c] < pack["MaxInfluenceLevel"]:
                                    sc = (0 if c == 0 else 10) + influence[i][c]
                                    if best is None or sc < best[0]: best = (sc, i, c)
                        if best is not None:
                            _, i, c = best; influence[i][c] += 1; cultist_xp += 18
                            exposure = add_exposure(exposure, 3 + exp_x, exp_mult); whispers -= 1; spent = True
                        else:
                            i = min(range(other_majors), key=lambda k: leader_sway[k])
                            leader_sway[i] = min(45, leader_sway[i] + int(leader_amt * (100 + sway_b) / 100))
                            cultist_xp += 10; whispers -= 1; spent = True
                elif eff_strat == "RITUAL":
                    if deep_ones < 4: deep_ones += 1; whispers -= 1; spent = True
                    elif sites < 1: sites += 1; whispers -= 1; spent = True
                    else: dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "CONQUEST":
                    if sites < site_cap: sites += 1; whispers -= 1; spent = True
                    elif deep_ones < 5: deep_ones += 1; whispers -= 1; spent = True
                    else: dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "SUNKEN_AGE":
                    if rifts < rift_cap and whispers >= rift_cost: rifts += 1; co2 += 30; whispers -= rift_cost; spent = True
                    elif rifts < rift_cap: break
                    elif deep_ones < 3: deep_ones += 1; whispers -= 1; spent = True
                    else: dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "DREAMING":
                    if cultists < max(2, other_majors // 2): cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(madness[i])):
                                if madness[i][c] < pack["DreamingCityThreshold"] + 15:
                                    pr = (0 if psychic_city[i][c] else 5) + madness[i][c] / 20.0
                                    if best is None or pr < best[0]: best = (pr, i, c)
                        if best is not None:
                            _, i, c = best
                            bonus = pack["DreamingDistrictBonus"] if psychic_city[i][c] else 0
                            madness[i][c] = min(100.0, madness[i][c] + int((dream_amt + bonus) * (100 + mad_b) / 100))
                            for oc in range(len(madness[i])):
                                if oc != c: madness[i][oc] = min(100.0, madness[i][oc] + dream_splash)
                            cultist_xp += 15
                            if exp_x > 0: exposure = add_exposure(exposure, exp_x, exp_mult)
                            whispers -= 1; spent = True
                        else:
                            madness[0][0] = min(100.0, madness[0][0] + dream_amt); whispers -= 1; spent = True
                if not spent: break
            dread += int(round(deep_ones * (1.4 + rng.random() * 0.4)))
            new_rk, new_rk_name, _, _, _ = cultist_rank(cultist_xp)
            if new_rk > prev_rank:
                prev_rank = new_rk
                if record_replay: events.append({"turn": turn, "kind": "CULT", "title": f"Cultist Promoted: {new_rk_name}", "detail": f"Rank {new_rk} ({cultist_xp} XP)"})
        total_cities = dreaming_cities = 0; madness_sum = 0.0
        for i in range(other_majors):
            if turn % 2 == 0 and leader_sway[i] > 0: leader_sway[i] -= 1
            is_human_civ = (i == 0); has_carrier = False
            for c in range(len(influence[i])):
                total_cities += 1; lvl = influence[i][c]
                if lvl > 0:
                    dread += lvl * pack["TithePerInfluenceLevel"]; madness[i][c] = min(100.0, madness[i][c] + lvl * 2); has_carrier = True
                    if not is_human_civ:
                        if rng.randrange(100) < pack["PurgeBasePercent"] + int(exposure * pack["PurgePerExposure"] / 100): influence[i][c] -= 1; purges += 1
                    elif exposure >= 15 and rng.random() < 0.015: influence[i][c] = 0; exposure = add_exposure(exposure, 10, exp_mult); purges += 1
                else:
                    if madness[i][c] > 0: madness[i][c] = max(0.0, madness[i][c] - pack["DreamingMadnessDecay"])
                if madness[i][c] >= 40: has_carrier = True
                if madness[i][c] >= 65:
                    if rng.random() < (madness[i][c] / 25.0 + exposure / 12.0) / 100.0:
                        madness[i][c] = max(0.0, madness[i][c] - (50 if is_human_civ else 30))
                        if is_human_civ: exposure = add_exposure(exposure, 8, exp_mult)
                        purges += 1
            if contagion > 0 and has_carrier:
                for c in range(len(madness[i])):
                    if madness[i][c] < 95: madness[i][c] = min(100.0, madness[i][c] + contagion * 0.45)
            for c in range(len(madness[i])):
                madness_sum += madness[i][c]
                if madness[i][c] >= pack["DreamingCityThreshold"]: dreaming_cities += 1
        if rifts > 0:
            co2 += rifts * pack["SunkenRiftCO2PerTurn"]
            if planar_bonus > 0 and rifts >= 2: dread += max(1, int((rifts - 1) * planar_bonus / 5))
        flood_pct = min(100, int(100 * co2 / max(1, sunken_target_co2)))
        if rifts > 0 and flood_pct >= 20:
            if rng.random() < (exposure / 12.0 + flood_pct / 20.0) / 100.0: rifts -= 1; exposure = add_exposure(exposure, 8, exp_mult); rifts_sealed += 1
        sways = [min(100, int(100 * sum((3 if c == 0 else 1) * influence[i][c] for c in range(len(influence[i]))) / sum((3 if c == 0 else 1) * pack["MaxInfluenceLevel"] for c in range(len(influence[i])))) + leader_sway[i]) for i in range(other_majors)]
        avg_sway = sum(sways) / max(1, len(sways)); max_sway = max(sways) if sways else 0; avg_mad = madness_sum / max(1, total_cities)
        if not awakened:
            if "INNSMOUTH" not in crises_done and exposure >= 35:
                crises_done.add("INNSMOUTH")
                if exposure >= 50: exposure = max(0, exposure - 14); act = "Suppress & Conceal"
                else: dread += 140; exposure = add_exposure(exposure, 12, exp_mult); act = "Escalate & Harvest"
                if record_replay: events.append({"turn": turn, "kind": "CRISIS", "title": "Crisis: Innsmouth Investigation", "detail": f"Resolved via {act}"})
            elif "LEVIATHANS" not in crises_done and flood_pct >= 20:
                crises_done.add("LEVIATHANS"); co2 += 300; dread += 100; exposure = add_exposure(exposure, 8, exp_mult)
                if record_replay: events.append({"turn": turn, "kind": "CRISIS", "title": "Crisis: Tide of Dead Leviathans", "detail": "Escalated (+Tide Surge, World Quarantine)"})
            elif "PLAY" not in crises_done and total_cities > 0 and (100 * dreaming_cities / total_cities) >= 25:
                crises_done.add("PLAY")
                for i in range(other_majors):
                    for c in range(len(madness[i])): madness[i][c] = min(100.0, madness[i][c] + 10)
                exposure = add_exposure(exposure, 10, exp_mult)
                if record_replay: events.append({"turn": turn, "kind": "CRISIS", "title": "Crisis: The Forbidden Play Opens", "detail": "Command Performance (+Madness, World Censors)"})
            elif "SCHISM" not in crises_done and (cultists >= 3 or max_sway >= 50):
                crises_done.add("SCHISM"); cultist_xp += 25; exposure = max(0, exposure - 10)
                if record_replay: events.append({"turn": turn, "kind": "CRISIS", "title": "Crisis: Schism of the Hidden Choir", "detail": "Silent Discipline (-10 Exposure, +25 XP)"})
            omen_lvl = int(round(min(1.0, turn/max(1,awaken_turn))*pack["OmenWeightTime"] + min(1.0, dread/max(1,ritual_target))*pack["OmenWeightDread"] + min(1.0, avg_sway/100.0)*pack["OmenWeightSway"] + min(1.0, sites/max(1,site_cap))*pack["OmenWeightSites"] + min(1.0, avg_mad/100.0)*pack["OmenWeightMadness"] + min(1.0, exposure/100.0)*pack["OmenExposureBonus"]))
            tier = 1 if omen_lvl < 25 else (2 if omen_lvl < 50 else (3 if omen_lvl < 75 else 4))
            if tier > max_omen_tier:
                max_omen_tier = tier
                for k in (2, 3, 4):
                    if tier >= k and tier_turns[k] is None:
                        tier_turns[k] = turn
                        if record_replay: events.append({"turn": turn, "kind": "OMEN", "title": f"Omen Escalation -> Tier {k}", "detail": f"Global Omen Tension crossed {omen_lvl}/100"})
            if turn % max(3, scale_turns(12 - tier * 2, speed_pct)) == 0:
                ti = rng.randrange(other_majors); tc = rng.randrange(len(madness[ti])); madness[ti][tc] = min(100.0, madness[ti][tc] + 3 * tier)
                if tier >= 2: co2 += 4 * tier
        else: tier = 4
        inf_c = sum(1 for row in influence for lvl in row if lvl > 0)
        eg_st = 0 if not awakened else min(4, 1 + (turn - awaken_turn) // 12)
        cw_n = 0 if not awakened else max(1, min(4, rifts + 1))
        sc_susp = min(100, int(exposure * 0.9 + (turn // 18) * 6))
        sc_unm = (sc_susp >= 68)
        if record_replay and (turn == 1 or turn % 4 == 0 or turn == awaken_turn):
            frames.append({"turn": turn, "dread": dread, "whispers": whispers, "sway": round(avg_sway, 1), "madness": round(avg_mad, 1), "flood": flood_pct, "exposure": exposure, "omenTier": tier, "cultRank": prev_rank, "awakened": awakened, "rifts": rifts, "sites": sites, "infCities": inf_c, "dreamCities": dreaming_cities, "totalCities": total_cities, "endgameStage": eg_st, "corruptWonders": cw_n, "scSuspicion": sc_susp, "scUnmasked": sc_unm})
        def finish(wp):
            if record_replay:
                frames.append({"turn": turn, "dread": dread, "whispers": whispers, "sway": round(avg_sway, 1), "madness": round(avg_mad, 1), "flood": flood_pct, "exposure": exposure, "omenTier": tier, "cultRank": prev_rank, "awakened": awakened, "rifts": rifts, "sites": sites, "infCities": inf_c, "dreamCities": dreaming_cities, "totalCities": total_cities, "endgameStage": eg_st, "corruptWonders": cw_n, "scSuspicion": sc_susp, "scUnmasked": sc_unm})
                events.append({"turn": turn, "kind": "VICTORY", "title": f"Victory: {wp}", "detail": f"Achieved on Turn {turn}"})
            return (wp, turn, tier_turns, interruptions + purges + rifts_sealed, frames, events)
        if not awakened:
            if sum(1 for sw in sways if sw >= pack["CabalAlignedSway"]) >= math.ceil(other_majors * pack["CabalAlignedPercent"] / 100.0) and exposure < pack["CabalExposureLimit"]:
                cabal_hold += 1
                if cabal_hold >= cabal_hold_need: return finish("CABAL")
            else: cabal_hold = 0
        if strategy != "CONQUEST":
            if channel_start == 0:
                if dread >= ritual_target and sites >= 1: channel_start = turn
            else:
                if rng.random() < 0.045: dread //= 2; channel_start = 0; interruptions += 1
                elif turn - channel_start >= ritual_channel_need: return finish("RITUAL")
        if flood_pct >= pack["SunkenFloodPercent"] and rifts >= pack["SunkenMinRifts"]:
            sunken_hold += 1
            if sunken_hold >= sunken_hold_need: return finish("SUNKEN_AGE")
        else: sunken_hold = 0
        if dreaming_cities >= max(1, math.ceil(total_cities * pack["DreamingCityPercent"] / 100.0)):
            dream_hold += 1
            if dream_hold >= dream_hold_need: return finish("DREAMING")
        else: dream_hold = 0
        if not awakened and turn >= awaken_turn:
            awakened = True; cabal_hold = 0
            if record_replay: events.append({"turn": turn, "kind": "AWAKEN", "title": "THE AWAKENING (Wave 1)", "detail": f"Elder God rises on Turn {turn}; total war!"})
        if awakened:
            if rng.random() < 0.028 + 0.008 * sites + min(0.03, dread / 10000.0): capitals_held += 1
            if capitals_held >= max(1, math.ceil(other_majors * pack["ConquestCapitalsPercent"] / 100.0)): return finish("CONQUEST")
    return finish("NONE")

def pctile(vals, p):
    if not vals: return 0
    s = sorted(vals); return s[min(len(s)-1, max(0, int(round((len(s)-1)*p))))]

def main():
    packs = load_packs(); rng = random.Random(20261225); runs_per = 200; total_games = 0; summary_rows = []
    md = ["# The Old Ones v0.6 - 4-Lore-Pack & AI Boss Balance Simulation Report", "", "Offline Monte Carlo simulator hydrated directly from SQLite (all 3 Lore Packs, Crises, Cultist Ranks, Yellow Sign Contagion).", ""]
    for lp_key in ("LORE_PACK_CTHULHU", "LORE_PACK_NYARLATHOTEP", "LORE_PACK_HASTUR", "LORE_PACK_YOG_SOTHOTH"):
        pack = packs[lp_key]
        md.append(f"## {lp_key} (AI Boss: {pack['AIBossStyle']}, Exposure: {pack['ExposureMultiplierPct']}%, Contagion: +{pack.get('MadnessContagionPerTurn',0)}/t)")
        md.append(""); md.append("| Speed | Players | Strategy | Win% | Primary% | Median Turn | P10-P90 | Avg Disruptions |"); md.append("|---|---:|---|---:|---:|---:|---|---:|")
        for sp_name, sp_pct in SPEEDS:
            for pc in PLAYER_COUNTS:
                for strat in STRATEGIES:
                    wins = primary = 0; turns, disr = [], []
                    for _ in range(runs_per):
                        total_games += 1; w, t, _, d, _, _ = simulate_one(pack, sp_pct, pc, strat, rng, False); disr.append(d)
                        if w != "NONE":
                            wins += 1; turns.append(t)
                            if w == strat or strat == "AI_BOSS": primary += 1
                    win_pct = round(100.0 * wins / runs_per, 1); prim_pct = round(100.0 * primary / runs_per, 1)
                    med = int(round(statistics.median(turns))) if turns else 0; p10, p90 = pctile(turns, 0.10), pctile(turns, 0.90); avg_d = round(sum(disr) / len(disr), 1)
                    md.append(f"| {sp_name} | {pc}p | {strat} | {win_pct:.1f}% | {prim_pct:.1f}% | T{med} | T{p10}-T{p90} | {avg_d:.1f} |")
                    summary_rows.append({"pack": lp_key, "speed": sp_name, "players": pc, "strategy": strat, "winPct": win_pct, "primaryPct": prim_pct, "medianTurn": med, "p10": p10, "p90": p90, "avgDisruptions": avg_d})
        md.append("")
    md.insert(3, f"**Total simulated games:** {total_games:,} ({runs_per} runs x 4 Lore Packs x 2 speeds x 3 player counts x 6 strategies).")
    open(REPORT, "w", encoding="utf-8").write("\n".join(md) + "\n")
    replays = []
    for lp_key, label, strat, rseed in (("LORE_PACK_CTHULHU", "Cthulhu - The Sunken Age", "SUNKEN_AGE", 101), ("LORE_PACK_NYARLATHOTEP", "Nyarlathotep - Shadow Cabal", "CABAL", 202), ("LORE_PACK_HASTUR", "Hastur - The Play in Two Acts", "DREAMING", 303), ("LORE_PACK_YOG_SOTHOTH", "Yog-Sothoth - Planar Gateways", "RITUAL", 404)):
        w, t, _, d, frames, events = simulate_one(packs[lp_key], 100, 6, strat, random.Random(rseed), True)
        replays.append({"pack": lp_key, "label": label, "strategy": strat, "winnerPath": w, "winTurn": t, "disruptions": d, "frames": frames, "events": events})
    open(TELEMETRY, "w", encoding="utf-8").write(json.dumps({"version": "v0.6", "totalGames": total_games, "runsPerConfig": runs_per, "summary": summary_rows, "replays": replays}, indent=2))
    print(f"Sim complete: {total_games:,} games -> {REPORT} & {TELEMETRY}")
    for rp in replays: print(f"  Replay {rp['pack']}: winner={rp['winnerPath']} at T{rp['winTurn']} ({len(rp['frames'])} frames, {len(rp['events'])} events)")

if __name__ == "__main__": main()
