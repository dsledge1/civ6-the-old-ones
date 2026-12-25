#!/usr/bin/env python3
"""Multi-Lore & AI Boss Monte Carlo balance simulator for The Old Ones v0.4.

Simulates both LORE_PACK_CTHULHU (250 runs/config) and LORE_PACK_NYARLATHOTEP (150 runs/config)
across Standard & Online speeds, 3/6/8 players, all 5 focused win paths, and AI_BOSS mode
(14,400 total simulated games), loading parameters live from SQL via SQLite.
Outputs: docs/BALANCE_SIM_REPORT.md
"""
import math, os, random, sqlite3, statistics

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
REPORT = os.path.join(REPO, "docs", "BALANCE_SIM_REPORT.md")

SPEEDS = [("Standard", 100), ("Online", 50)]
PLAYER_COUNTS = [3, 6, 8]
STRATEGIES = ["CABAL", "RITUAL", "CONQUEST", "SUNKEN_AGE", "DREAMING", "AI_BOSS"]
V03_BASELINE_STD6 = {"CABAL": ("T236", "19.2%"), "RITUAL": ("T127", "89.6%"), "CONQUEST": ("T225", "100.0%"), "SUNKEN_AGE": ("T71", "100.0%"), "DREAMING": ("T247", "0.0%")}

def load_packs():
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    for rel in ("Data/OldOnes_LorePackSchema.sql", "Data/LorePack_Cthulhu.sql", "Data/LorePack_Nyarlathotep.sql"):
        db.executescript(open(os.path.join(MOD, rel), encoding="utf-8").read())
    packs = {}
    for r in db.execute("SELECT * FROM OldOnes_LorePacks"):
        d = dict(r)
        preps = {p["Kind"]: dict(p) for p in db.execute("SELECT * FROM OldOnes_PrepOptions WHERE LorePackType=?", (d["LorePackType"],))}
        d["_preps"] = preps
        packs[d["LorePackType"]] = d
    return packs

def scale_turns(n, speed_pct):
    return max(1, int(math.floor(n * speed_pct / 100.0 + 0.5)))

def scale_by_majors(n, total_majors):
    f = max(0.6, min(1.6, 0.4 + 0.1 * total_majors))
    return max(1, int(math.floor(n * f + 0.5)))

def add_exposure(cur, delta, mult_pct):
    if delta > 0 and mult_pct != 100:
        delta = max(1, int(math.floor(delta * mult_pct / 100.0 + 0.5)))
    return max(0, min(100, cur + delta))

def simulate_one(pack, speed_pct, total_majors, strategy, rng):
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

    whispers, dread, exposure = 0, 0, 0
    deep_ones, cultists, sites, rifts, co2 = 1, 0, 0, 0, 0
    awakened = False
    cabal_hold = sunken_hold = dream_hold = channel_start = capitals_held = 0
    max_omen_tier = 1
    tier_turns = {2: None, 3: None, 4: None}
    interruptions = purges = rifts_sealed = 0

    for turn in range(1, max_turn + 1):
        if turn in (scale_turns(55, speed_pct), scale_turns(120, speed_pct)):
            for i in range(other_majors):
                if len(influence[i]) < 5:
                    influence[i].append(0); madness[i].append(0.0)
                    psychic_city[i].append(rng.random() < 0.45)

        if exposure > 0 and turn % 3 == 0: exposure = max(0, exposure - 1)

        if not awakened:
            if rng.random() < 0.0035 * (deep_ones + cultists):
                exposure = add_exposure(exposure, 12, exp_mult)
            if turn % whisper_cadence == 0: whispers += pack["WhispersPerStep"]

            eff_strat = strategy
            if strategy == "AI_BOSS":
                if pack["AIBossStyle"] == "MANIPULATOR":
                    eff_strat = "CABAL" if exposure < 45 else "DREAMING"
                else:
                    eff_strat = "SUNKEN_AGE" if rifts < pack["SunkenMinRifts"] else "RITUAL"

            while whispers >= 1:
                spent = False
                if eff_strat == "CABAL":
                    if cultists < max(2, other_majors // 2):
                        cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(influence[i])):
                                if influence[i][c] < pack["MaxInfluenceLevel"]:
                                    score = (0 if c == 0 else 10) + influence[i][c]
                                    if best is None or score < best[0]: best = (score, i, c)
                        if best is not None:
                            _, i, c = best
                            influence[i][c] += 1; whispers -= 1; spent = True
                        else:
                            i = min(range(other_majors), key=lambda k: leader_sway[k])
                            leader_sway[i] = min(40, leader_sway[i] + leader_amt); whispers -= 1; spent = True
                elif eff_strat == "RITUAL":
                    if deep_ones < 4:
                        deep_ones += 1; whispers -= 1; spent = True
                    elif sites < 1:
                        sites += 1; whispers -= 1; spent = True
                    else:
                        dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "CONQUEST":
                    if sites < site_cap:
                        sites += 1; whispers -= 1; spent = True
                    elif deep_ones < 5:
                        deep_ones += 1; whispers -= 1; spent = True
                    else:
                        dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "SUNKEN_AGE":
                    if rifts < rift_cap and whispers >= rift_cost:
                        rifts += 1; co2 += 30; whispers -= rift_cost; spent = True
                    elif rifts < rift_cap:
                        break
                    elif deep_ones < 3:
                        deep_ones += 1; whispers -= 1; spent = True
                    else:
                        dread += dread_amt; whispers -= 1; spent = True
                elif eff_strat == "DREAMING":
                    if cultists < max(2, other_majors // 2):
                        cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(madness[i])):
                                if madness[i][c] < pack["DreamingCityThreshold"] + 15:
                                    prio = (0 if psychic_city[i][c] else 5) + madness[i][c] / 20.0
                                    if best is None or prio < best[0]: best = (prio, i, c)
                        if best is not None:
                            _, i, c = best
                            bonus = pack["DreamingDistrictBonus"] if psychic_city[i][c] else 0
                            madness[i][c] = min(100.0, madness[i][c] + dream_amt + bonus)
                            for oc in range(len(madness[i])):
                                if oc != c: madness[i][oc] = min(100.0, madness[i][oc] + dream_splash)
                            whispers -= 1; spent = True
                        else:
                            madness[0][0] = min(100.0, madness[0][0] + dream_amt); whispers -= 1; spent = True
                if not spent: break
            dread += int(round(deep_ones * (1.4 + rng.random() * 0.4)))

        total_cities = dreaming_cities = 0
        madness_sum = 0.0
        for i in range(other_majors):
            if turn % 2 == 0 and leader_sway[i] > 0: leader_sway[i] -= 1
            is_human_civ = (i == 0)
            for c in range(len(influence[i])):
                total_cities += 1
                lvl = influence[i][c]
                if lvl > 0:
                    dread += lvl * pack["TithePerInfluenceLevel"]
                    madness[i][c] = min(100.0, madness[i][c] + lvl * 2)
                    if not is_human_civ:
                        chance = pack["PurgeBasePercent"] + int(exposure * pack["PurgePerExposure"] / 100)
                        if rng.randrange(100) < chance: influence[i][c] -= 1; purges += 1
                    elif exposure >= 15 and rng.random() < 0.015:
                        influence[i][c] = 0; exposure = add_exposure(exposure, 10, exp_mult); purges += 1
                else:
                    if madness[i][c] > 0: madness[i][c] = max(0.0, madness[i][c] - pack["DreamingMadnessDecay"])
                if madness[i][c] >= 65:
                    p_chance = (madness[i][c] / 25.0 + exposure / 12.0) / 100.0
                    if rng.random() < p_chance:
                        madness[i][c] = max(0.0, madness[i][c] - (50 if is_human_civ else 30))
                        if is_human_civ: exposure = add_exposure(exposure, 8, exp_mult)
                        purges += 1
                madness_sum += madness[i][c]
                if madness[i][c] >= pack["DreamingCityThreshold"]: dreaming_cities += 1

        if rifts > 0: co2 += rifts * pack["SunkenRiftCO2PerTurn"]
        flood_pct = min(100, int(100 * co2 / max(1, sunken_target_co2)))
        if rifts > 0 and flood_pct >= 20:
            seal_chance = (exposure / 12.0 + flood_pct / 20.0) / 100.0
            if rng.random() < seal_chance:
                rifts -= 1; exposure = add_exposure(exposure, 8, exp_mult); rifts_sealed += 1

        if not awakened:
            sways = []
            for i in range(other_majors):
                have = sum((3 if c == 0 else 1) * influence[i][c] for c in range(len(influence[i])))
                maxv = sum((3 if c == 0 else 1) * pack["MaxInfluenceLevel"] for c in range(len(influence[i])))
                sways.append(min(100, int(100 * have / maxv) + leader_sway[i]))
            avg_sway = sum(sways) / max(1, len(sways))
            avg_mad = madness_sum / max(1, total_cities)
            omen_lvl = int(round(
                min(1.0, turn / max(1, awaken_turn)) * pack["OmenWeightTime"] +
                min(1.0, dread / max(1, ritual_target)) * pack["OmenWeightDread"] +
                min(1.0, avg_sway / 100.0) * pack["OmenWeightSway"] +
                min(1.0, sites / max(1, site_cap)) * pack["OmenWeightSites"] +
                min(1.0, avg_mad / 100.0) * pack["OmenWeightMadness"] +
                min(1.0, exposure / 100.0) * pack["OmenExposureBonus"]
            ))
            tier = 1 if omen_lvl < 25 else (2 if omen_lvl < 50 else (3 if omen_lvl < 75 else 4))
            if tier > max_omen_tier:
                max_omen_tier = tier
                for k in (2, 3, 4):
                    if tier >= k and tier_turns[k] is None: tier_turns[k] = turn
            if turn % max(3, scale_turns(12 - tier * 2, speed_pct)) == 0:
                ti = rng.randrange(other_majors); tc = rng.randrange(len(madness[ti]))
                madness[ti][tc] = min(100.0, madness[ti][tc] + 3 * tier)
                if tier >= 2: co2 += 4 * tier

            aligned = sum(1 for sw in sways if sw >= pack["CabalAlignedSway"])
            need_aligned = math.ceil(other_majors * pack["CabalAlignedPercent"] / 100.0)
            if aligned >= need_aligned and exposure < pack["CabalExposureLimit"]:
                cabal_hold += 1
                if cabal_hold >= cabal_hold_need: return ("CABAL", turn, tier_turns, interruptions + purges + rifts_sealed)
            else: cabal_hold = 0

        if strategy != "CONQUEST":
            if channel_start == 0:
                if dread >= ritual_target and sites >= 1: channel_start = turn
            else:
                if rng.random() < 0.045: dread //= 2; channel_start = 0; interruptions += 1
                elif turn - channel_start >= ritual_channel_need: return ("RITUAL", turn, tier_turns, interruptions + purges + rifts_sealed)

        if flood_pct >= pack["SunkenFloodPercent"] and rifts >= pack["SunkenMinRifts"]:
            sunken_hold += 1
            if sunken_hold >= sunken_hold_need: return ("SUNKEN_AGE", turn, tier_turns, interruptions + purges + rifts_sealed)
        else: sunken_hold = 0

        need_dream = max(1, math.ceil(total_cities * pack["DreamingCityPercent"] / 100.0))
        if dreaming_cities >= need_dream:
            dream_hold += 1
            if dream_hold >= dream_hold_need: return ("DREAMING", turn, tier_turns, interruptions + purges + rifts_sealed)
        else: dream_hold = 0

        if not awakened and turn >= awaken_turn: awakened = True; cabal_hold = 0
        if awakened:
            army_power = 0.028 + 0.008 * sites + min(0.03, dread / 10000.0)
            if rng.random() < army_power: capitals_held += 1
            need_caps = max(1, math.ceil(other_majors * pack["ConquestCapitalsPercent"] / 100.0))
            if capitals_held >= need_caps: return ("CONQUEST", turn, tier_turns, interruptions + purges + rifts_sealed)

    return ("NONE", max_turn, tier_turns, interruptions + purges + rifts_sealed)

def pctile(vals, p):
    if not vals: return 0
    s = sorted(vals)
    return s[min(len(s) - 1, max(0, int(round((len(s) - 1) * p))))]

def main():
    packs = load_packs()
    rng = random.Random(20261225)
    plan = [("LORE_PACK_CTHULHU", 250), ("LORE_PACK_NYARLATHOTEP", 150)]
    total_games = sum(runs * len(SPEEDS) * len(PLAYER_COUNTS) * len(STRATEGIES) for _, runs in plan)
    results = {}
    for pack_id, runs in plan:
        pack = packs[pack_id]
        for sp_name, sp_pct in SPEEDS:
            for players in PLAYER_COUNTS:
                for strat in STRATEGIES:
                    win_turns, primary_wins, t2, t3, t4, dis = [], 0, [], [], [], []
                    for _ in range(runs):
                        wp, wt, tt, dcnt = simulate_one(pack, sp_pct, players, strat, rng)
                        if wp != "NONE": win_turns.append(wt)
                        if wp == strat or (strat == "AI_BOSS" and wp != "NONE"): primary_wins += 1
                        if tt[2]: t2.append(tt[2])
                        if tt[3]: t3.append(tt[3])
                        if tt[4]: t4.append(tt[4])
                        dis.append(dcnt)
                    results[(pack_id, sp_name, players, strat)] = (
                        100.0 * len(win_turns) / runs,
                        100.0 * primary_wins / runs,
                        int(statistics.median(win_turns)) if win_turns else 0,
                        pctile(win_turns, 0.25), pctile(win_turns, 0.75),
                        f"{int(statistics.median(t2)) if t2 else '-'} / {int(statistics.median(t3)) if t3 else '-'} / {int(statistics.median(t4)) if t4 else '-'}",
                        sum(dis) / len(dis)
                    )

    out = ["# The Old Ones v0.4 — Multi-Lore & AI Boss Monte Carlo Balance Report", ""]
    out.append(f"- **Total simulated games:** **{total_games:,}** (Cthulhu: 250 runs/config; Nyarlathotep: 150 runs/config)")
    out.append("- **Parameters source:** Live SQLite load of `LorePack_Cthulhu.sql` + `LorePack_Nyarlathotep.sql`")
    out.append("- **Modes:** All 5 focused win paths + **AI_BOSS** co-op mode across Standard & Online speeds and 3, 6, 8 players")
    out.append("")
    out.append("## v0.3 vs v0.4 Before/After Comparison (Cthulhu, Standard 6p, Awaken T200)")
    out.append("")
    out.append("| Win Path | v0.3 Median (Primary %) | v0.4 Median (Primary %) | Change & Tuning Impact |")
    out.append("|---|---|---|---|")
    notes = {
        "CABAL": "Lowered AlignedSway 65->60 & Aligned% 75->65, slower Leader Sway decay",
        "RITUAL": "Raised RitualDreadTarget 1300->1850 so Ritual lands in late pre-awakening",
        "CONQUEST": "Unchanged post-awakening crisis window right after T200",
        "SUNKEN_AGE": "Rift cost 2->3, CO2/turn 4->3, Flood% 40->50, targetCO2 2400->3400",
        "DREAMING": "Added Collective Dream +15 splash to sibling cities so 6p-8p Dreaming is viable",
    }
    for s in ("CABAL", "RITUAL", "CONQUEST", "SUNKEN_AGE", "DREAMING"):
        v3t, v3p = V03_BASELINE_STD6[s]
        wr, pr, med, *_ = results[("LORE_PACK_CTHULHU", "Standard", 6, s)]
        out.append(f"| **{s}** | {v3t} ({v3p}) | **T{med}** ({pr:.1f}%) | {notes[s]} |")
    out.append("")

    for pack_id, runs in plan:
        out.append(f"## {pack_id} ({runs} runs/config)")
        out.append("")
        for sp_name, sp_pct in SPEEDS:
            out.append(f"### {sp_name} Speed ({sp_pct}%, Awaken T{scale_turns(200, sp_pct)})")
            out.append("")
            out.append("| Players | Strategy | Win Rate | Primary % | Median | P25-P75 | T2/T3/T4 Omens | Avg Counterplay |")
            out.append("|---:|---|---:|---:|---:|---|---|---:|")
            for players in PLAYER_COUNTS:
                for strat in STRATEGIES:
                    wr, pr, med, p25, p75, om, dis = results[(pack_id, sp_name, players, strat)]
                    out.append(f"| {players} | **{strat}** | {wr:.1f}% | {pr:.1f}% | T{med} | T{p25}-T{p75} | {om} | {dis:.1f} |")
            out.append("")

    with open(REPORT, "w", encoding="utf-8") as f: f.write("\n".join(out))
    print(f"Wrote {REPORT} ({total_games:,} simulated games)")
    for pack_id, _ in plan:
        print(f"--- {pack_id} Standard 6p ---")
        for strat in STRATEGIES:
            wr, pr, med, *_ = results[(pack_id, "Standard", 6, strat)]
            print(f"  {strat:11s}: win={wr:5.1f}% primary={pr:5.1f}% median=T{med}")

if __name__ == "__main__":
    main()
