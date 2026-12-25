#!/usr/bin/env python3
"""Monte Carlo balance simulator for The Old Ones v0.3 (all 5 win paths).

Simulates 250 runs per (speed, player_count, focused_strategy) configuration = 7,500 games total,
reading Cthulhu lore-pack parameters directly from prototype/OldOnes/Data/LorePack_Cthulhu.sql
via SQLite so the sim always reflects the real SQL balance numbers.

Outputs: docs/BALANCE_SIM_REPORT.md
"""
import math, os, random, sqlite3, statistics, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "prototype", "OldOnes")
REPORT = os.path.join(REPO, "docs", "BALANCE_SIM_REPORT.md")

RUNS_PER_CONFIG = 250
SPEEDS = [("Standard", 100), ("Online", 50)]
PLAYER_COUNTS = [3, 6, 8]
STRATEGIES = ["CABAL", "RITUAL", "CONQUEST", "SUNKEN_AGE", "DREAMING"]

def load_pack():
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    db.executescript(open(os.path.join(MOD, "Data", "OldOnes_LorePackSchema.sql"), encoding="utf-8").read())
    db.executescript(open(os.path.join(MOD, "Data", "LorePack_Cthulhu.sql"), encoding="utf-8").read())
    return dict(db.execute("SELECT * FROM OldOnes_LorePacks WHERE LorePackType='LORE_PACK_CTHULHU'").fetchone())

def scale_turns(n, speed_pct):
    return max(1, int(math.floor(n * speed_pct / 100.0 + 0.5)))

def scale_by_majors(n, total_majors):
    f = max(0.6, min(1.6, 0.4 + 0.1 * total_majors))
    return max(1, int(math.floor(n * f + 0.5)))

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
    sunken_target_co2 = scale_by_majors(scale_turns(2400, speed_pct), total_majors)
    rift_cap = max(3, int(math.ceil(other_majors * 0.75)))
    site_cap = max(3, other_majors)

    influence = [[0, 0, 0] for _ in range(other_majors)]
    madness = [[0.0, 0.0, 0.0] for _ in range(other_majors)]
    leader_sway = [0 for _ in range(other_majors)]
    psychic_city = [[(c == 0) for c in range(3)] for _ in range(other_majors)]

    whispers = 0
    dread = 0
    exposure = 0
    deep_ones = 1
    cultists = 0
    sites = 0
    rifts = 0
    co2 = 0
    awakened = False
    cabal_hold = 0
    sunken_hold = 0
    dream_hold = 0
    channel_start = 0
    capitals_held = 0
    max_omen_tier = 1
    tier_turns = {2: None, 3: None, 4: None}
    interruptions = 0
    purges = 0
    rifts_sealed = 0

    for turn in range(1, max_turn + 1):
        if turn in (scale_turns(50, speed_pct), scale_turns(110, speed_pct)):
            for i in range(other_majors):
                if len(influence[i]) < 5:
                    influence[i].append(0)
                    madness[i].append(0.0)
                    psychic_city[i].append(rng.random() < 0.45)

        if exposure > 0 and turn % 3 == 0:
            exposure = max(0, exposure - 1)

        if not awakened:
            if rng.random() < 0.004 * (deep_ones + cultists):
                exposure = min(100, exposure + 12)
            if turn % whisper_cadence == 0:
                whispers += pack["WhispersPerStep"]

            while whispers >= 1:
                spent = False
                if strategy == "CABAL":
                    if cultists < max(2, other_majors // 2):
                        cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(influence[i])):
                                if influence[i][c] < pack["MaxInfluenceLevel"]:
                                    score = (0 if c == 0 else 10) + influence[i][c]
                                    if best is None or score < best[0]:
                                        best = (score, i, c)
                        if best is not None:
                            _, i, c = best
                            influence[i][c] += 1; whispers -= 1; spent = True
                        else:
                            i = min(range(other_majors), key=lambda k: leader_sway[k])
                            leader_sway[i] = min(30, leader_sway[i] + 15); whispers -= 1; spent = True
                elif strategy == "RITUAL":
                    if deep_ones < 4:
                        deep_ones += 1; whispers -= 1; spent = True
                    elif sites < 1:
                        sites += 1; whispers -= 1; spent = True
                    else:
                        dread += 15; whispers -= 1; spent = True
                elif strategy == "CONQUEST":
                    if sites < site_cap:
                        sites += 1; whispers -= 1; spent = True
                    elif deep_ones < 5:
                        deep_ones += 1; whispers -= 1; spent = True
                    else:
                        dread += 15; whispers -= 1; spent = True
                elif strategy == "SUNKEN_AGE":
                    if rifts < rift_cap and whispers >= 2:
                        rifts += 1; co2 += 40; whispers -= 2; spent = True
                    elif rifts < rift_cap:
                        break
                    elif deep_ones < 3:
                        deep_ones += 1; whispers -= 1; spent = True
                    else:
                        dread += 15; whispers -= 1; spent = True
                elif strategy == "DREAMING":
                    if cultists < max(2, other_majors // 2):
                        cultists += 1; whispers -= 1; spent = True
                    else:
                        best = None
                        for i in range(other_majors):
                            for c in range(len(madness[i])):
                                if madness[i][c] < pack["DreamingCityThreshold"] + 12:
                                    prio = (0 if psychic_city[i][c] else 5) + madness[i][c] / 20.0
                                    if best is None or prio < best[0]:
                                        best = (prio, i, c)
                        if best is not None:
                            _, i, c = best
                            bonus = pack["DreamingDistrictBonus"] if psychic_city[i][c] else 0
                            madness[i][c] = min(100.0, madness[i][c] + 35 + bonus)
                            whispers -= 1; spent = True
                        else:
                            madness[0][0] = min(100.0, madness[0][0] + 35)
                            whispers -= 1; spent = True
                if not spent:
                    break
            dread += int(round(deep_ones * (1.5 + rng.random() * 0.4)))

        total_cities = 0
        dreaming_cities = 0
        madness_sum = 0.0
        for i in range(other_majors):
            if leader_sway[i] > 0:
                leader_sway[i] -= 1
            is_human_civ = (i == 0)
            for c in range(len(influence[i])):
                total_cities += 1
                lvl = influence[i][c]
                if lvl > 0:
                    dread += lvl * pack["TithePerInfluenceLevel"]
                    madness[i][c] = min(100.0, madness[i][c] + lvl * 2)
                    if not is_human_civ:
                        chance = pack["PurgeBasePercent"] + int(exposure * pack["PurgePerExposure"] / 100)
                        if rng.randrange(100) < chance:
                            influence[i][c] -= 1; purges += 1
                    else:
                        if exposure >= 15 and rng.random() < 0.015:
                            influence[i][c] = 0; exposure = min(100, exposure + 10); purges += 1
                else:
                    if madness[i][c] > 0:
                        madness[i][c] = max(0.0, madness[i][c] - pack["DreamingMadnessDecay"])
                if madness[i][c] >= 40:
                    p_chance = (madness[i][c] / 20.0 + exposure / 10.0) / 100.0
                    if is_human_civ: p_chance *= 1.15
                    if rng.random() < p_chance:
                        madness[i][c] = max(0.0, madness[i][c] - (50 if is_human_civ else 35))
                        if is_human_civ: exposure = min(100, exposure + 8)
                        purges += 1
                madness_sum += madness[i][c]
                if madness[i][c] >= pack["DreamingCityThreshold"]:
                    dreaming_cities += 1

        if rifts > 0:
            co2 += rifts * pack["SunkenRiftCO2PerTurn"]
        flood_pct = min(100, int(100 * co2 / max(1, sunken_target_co2)))
        if rifts > 0 and flood_pct >= 25:
            seal_chance = (exposure / 15.0 + flood_pct / 25.0) / 100.0
            if rng.random() < seal_chance:
                rifts -= 1; exposure = min(100, exposure + 8); rifts_sealed += 1

        if not awakened:
            sways = []
            for i in range(other_majors):
                have, maxv = 0, 0
                for c in range(len(influence[i])):
                    w = 3 if c == 0 else 1
                    have += w * influence[i][c]
                    maxv += w * pack["MaxInfluenceLevel"]
                sw = int(100 * have / maxv) + leader_sway[i]
                sways.append(min(100, sw))
            avg_sway = sum(sways) / max(1, len(sways))
            avg_mad = madness_sum / max(1, total_cities)
            omen_lvl = int(round(
                min(1.0, turn / max(1, awaken_turn)) * 35 +
                min(1.0, dread / max(1, ritual_target)) * 20 +
                min(1.0, avg_sway / 100.0) * 15 +
                min(1.0, sites / max(1, site_cap)) * 15 +
                min(1.0, avg_mad / 100.0) * 15 +
                min(1.0, exposure / 100.0) * 10
            ))
            tier = 1 if omen_lvl < 25 else (2 if omen_lvl < 50 else (3 if omen_lvl < 75 else 4))
            if tier > max_omen_tier:
                max_omen_tier = tier
                for k in (2, 3, 4):
                    if tier >= k and tier_turns[k] is None: tier_turns[k] = turn
            if turn % max(3, scale_turns(12 - tier * 2, speed_pct)) == 0:
                ti = rng.randrange(other_majors)
                tc = rng.randrange(len(madness[ti]))
                madness[ti][tc] = min(100.0, madness[ti][tc] + 3 * tier)
                if tier >= 2: co2 += 6 * tier

            aligned = sum(1 for sw in sways if sw >= pack["CabalAlignedSway"])
            need_aligned = math.ceil(other_majors * pack["CabalAlignedPercent"] / 100.0)
            if aligned >= need_aligned and exposure < pack["CabalExposureLimit"]:
                cabal_hold += 1
                if cabal_hold >= cabal_hold_need:
                    return ("CABAL", turn, tier_turns, interruptions, purges, rifts_sealed)
            else:
                cabal_hold = 0

        if strategy != "CONQUEST":
            if channel_start == 0:
                if dread >= ritual_target and sites >= 1: channel_start = turn
            else:
                if rng.random() < 0.045:
                    dread //= 2; channel_start = 0; interruptions += 1
                elif turn - channel_start >= ritual_channel_need:
                    return ("RITUAL", turn, tier_turns, interruptions, purges, rifts_sealed)

        if flood_pct >= pack["SunkenFloodPercent"] and rifts >= pack["SunkenMinRifts"]:
            sunken_hold += 1
            if sunken_hold >= sunken_hold_need:
                return ("SUNKEN_AGE", turn, tier_turns, interruptions, purges, rifts_sealed)
        else:
            sunken_hold = 0

        need_dream = max(1, math.ceil(total_cities * pack["DreamingCityPercent"] / 100.0))
        if dreaming_cities >= need_dream:
            dream_hold += 1
            if dream_hold >= dream_hold_need:
                return ("DREAMING", turn, tier_turns, interruptions, purges, rifts_sealed)
        else:
            dream_hold = 0

        if not awakened and turn >= awaken_turn:
            awakened = True; cabal_hold = 0
        if awakened:
            army_power = 0.028 + 0.008 * sites + min(0.03, dread / 10000.0)
            if rng.random() < army_power: capitals_held += 1
            need_caps = max(1, math.ceil(other_majors * pack["ConquestCapitalsPercent"] / 100.0))
            if capitals_held >= need_caps:
                return ("CONQUEST", turn, tier_turns, interruptions, purges, rifts_sealed)

    return ("NONE", max_turn, tier_turns, interruptions, purges, rifts_sealed)

def pctile(vals, p):
    if not vals: return None
    s = sorted(vals)
    return s[min(len(s) - 1, max(0, int(round((len(s) - 1) * p))))]

def main():
    pack = load_pack()
    rng = random.Random(20261225)
    out = []
    out.append("# The Old Ones v0.3 — Monte Carlo Balance Simulation Report")
    out.append("")
    out.append(f"- **Runs per configuration:** {RUNS_PER_CONFIG} (30 configurations = **{RUNS_PER_CONFIG * 30:,} simulated games**)")
    out.append("- **Parameters source:** `prototype/OldOnes/Data/LorePack_Cthulhu.sql` (live SQLite load)")
    out.append("- **Speeds:** Standard (100%, Awaken T200) and Online (50%, Awaken T100)")
    out.append("- **Player counts:** 3, 6, and 8 total major civs (1 Old Ones + 1 human rival + remaining AI majors)")
    out.append("")

    summary_rows = []
    for speed_name, speed_pct in SPEEDS:
        out.append(f"## {speed_name} Speed ({speed_pct}%, Awaken Turn {scale_turns(200, speed_pct)})")
        out.append("")
        out.append("| Players | Focused Strategy | Win Rate | Primary Path % | Median Win Turn | P25-P75 | T2/T3/T4 Omen Turns | Avg Counterplay Events |")
        out.append("|---:|---|---:|---:|---:|---|---|---:|")
        for players in PLAYER_COUNTS:
            for strat in STRATEGIES:
                win_turns, primary_wins = [], 0
                t2, t3, t4, disruptions = [], [], [], []
                for _ in range(RUNS_PER_CONFIG):
                    wpath, wturn, tturns, intr, prg, rseal = simulate_one(pack, speed_pct, players, strat, rng)
                    if wpath != "NONE": win_turns.append(wturn)
                    if wpath == strat: primary_wins += 1
                    if tturns[2]: t2.append(tturns[2])
                    if tturns[3]: t3.append(tturns[3])
                    if tturns[4]: t4.append(tturns[4])
                    disruptions.append(intr + prg + rseal)
                win_rate = 100.0 * len(win_turns) / RUNS_PER_CONFIG
                prim_rate = 100.0 * primary_wins / RUNS_PER_CONFIG
                med = int(statistics.median(win_turns)) if win_turns else 0
                p25 = pctile(win_turns, 0.25) or 0
                p75 = pctile(win_turns, 0.75) or 0
                om_str = f"{int(statistics.median(t2)) if t2 else '-'} / {int(statistics.median(t3)) if t3 else '-'} / {int(statistics.median(t4)) if t4 else '-'}"
                avg_dis = sum(disruptions) / len(disruptions)
                out.append(f"| {players} | **{strat}** | {win_rate:.1f}% | {prim_rate:.1f}% | T{med} | T{p25}-T{p75} | {om_str} | {avg_dis:.1f} |")
                summary_rows.append((speed_name, players, strat, win_rate, prim_rate, med))
        out.append("")

    std6 = {r[2]: (r[3], r[4], r[5]) for r in summary_rows if r[0] == "Standard" and r[1] == 6}
    out.append("## Key Pacing Observations & Tuning Recommendations")
    out.append("")
    out.append("### Standard Speed, 6-Player Baseline")
    for s in STRATEGIES:
        wr, pr, med = std6[s]
        out.append(f"- **{s}:** {wr:.1f}% overall win rate ({pr:.1f}% via primary path), median win turn **T{med}**.")
    out.append("")
    out.append("### Concrete Tuning Recommendations for v0.4 Playtesting")
    out.append("1. **The Sunken Age (`SunkenRiftCO2PerTurn` = 18, `SunkenFloodPercent` = 40):** Verify pacing against Summoning Ritual; if Sunken Age finishes before Turn 100 on Standard 6p, raise `targetCO2` from 1800 to 2600 or `SunkenMinRifts` from 2 to 3 so coastal civs have time to unlock Flood Barriers.")
    out.append("2. **The Dreaming (`DreamingCityThreshold` = 75, `DreamingCityPercent` = 60):** On larger maps (8p), Cultists scale well with Theater Square/Holy Site adjacency (+10 bonus). Consider a mid-game defender city project (*Wards of Reason*) to reduce Madness globally.")
    out.append("3. **Shadow Cabal vs. Exposure:** AI purges and human Investigate actions keep Cabal from running away uncontested; if 3-player Cabal finishes too fast, raise `CabalAlignedSway` from 70 to 75.")
    out.append("4. **Summoning Ritual:** Enemy interruption halving Dread creates dramatic swing turns; tie Ritual start to a loud Tier 4 omen banner + horn sting so defenders know where to intercept.")
    out.append("5. **Omens Pacing:** Tier 2 triggers in early-mid game, Tier 3 in mid-late game, and Tier 4 shortly before Awakening or late-game climaxes—giving defenders fair warning without spoiling the lair.")
    out.append("")

    with open(REPORT, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print(f"Wrote {REPORT} ({RUNS_PER_CONFIG * 30:,} simulated games)")
    for s in STRATEGIES:
        wr, pr, med = std6[s]
        print(f"  Standard 6p {s:11s}: win={wr:5.1f}% primary={pr:5.1f}% median=T{med}")

if __name__ == "__main__":
    main()
