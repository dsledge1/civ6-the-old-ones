# The Old Ones v0.7.0 · Cthulhu playability review

**Hold the long multiplayer game.** The highest-value next build is one short, winnable 1v2 crisis. Keep the hidden economy, omens, preparation choices and site-based assault. Make it possible for the defenders to discover a threat, coordinate a response, see the effect and end the crisis by defeating Cthulhu.

Reviewed [23cdbc1](https://github.com/dsledge1/civ6-the-old-ones/commit/23cdbc1d53ff31d0280efc4ecadfb4838c7530b7) on `holiday-sprint/v03-playable-slice`. The subsequent b3a7551 adds only the review guide. All line numbers refer to the reviewed code. Gameplay and Panel below mean [OldOnes_Gameplay.lua](../../prototype/OldOnes/Scripts/OldOnes_Gameplay.lua) and [OldOnes_PrepPanel.lua](../../prototype/OldOnes/UI/OldOnes_PrepPanel.lua).

I ran the offline checks, inspected the SQL, data, scripts, UI, manifest and guides, and added diagnostic cases in a temporary copy of the mock. No Civ VI client or Steam peers ran here. A victory *request* means a Lua call to the mock, which accepts any team. Whether Gathering Storm honors it requires a live check.

## Fix before a long game

| Priority | Evidence and consequence | Change and acceptance test |
|---|---|---|
| P0 · Defeating the boss | Gameplay 303–316, 1170–1179, 1632–1719. The audit logs life status and the turn handler continues regardless. In a Standard game with two human rivals and no moves, The Dreaming requested victory on T227. Killing all boss units, removing the city and marking the boss dead after T201 produced the **same T227 request**. | Persist a banished state. Check eligibility before any respawn, operation, tick or win. Stop collapse, rewards and pending waves. After banishment and reload, play 30 turns and verify ordinary victory remains possible. Guard the cityless opening separately. |
| P0 · Awakening can partially fail | Gameplay 1020–1092, 1143–1167. The flag, banner and Cabal forfeiture precede terrain conversion, city creation and war. Injecting one city creation error left zero cities, awakened=1 and wave=3 on T211. War and peace-lock errors disappear into separate `pcall` calls. | Save the origin first. Validate the plot, choose a deterministic legal fallback and verify the city exists. Persist completed steps for safe retries. Check actual war per eligible team before announcing it. A retry must never duplicate forces or disasters. Log the player, tile, attempt and error. |
| P0 · Wrong winner | Gameplay 1277–1312. In a four-major fixture with one boss, P1 held eliminated P3's original capital. P2 retained its own. The mod recorded **P1 conquest** because the denominator counts living rivals and the numerator counts captured capitals regardless of owner eligibility. The mock lacks vanilla victory rows, so this case only proves the wrong decision. | Keep R12 off for initial testing. Compare a fixed set of eligible founding major owners with distinct owners held, handle teams and disabled victories, and test eliminated, liberated and minor capitals. Prefer native adjudication unless a live defect is reproduced. |
| P0 · Test coverage | The shipped fuzz harness submitted 1,167 human preparation requests. **Zero spent a Whisper.** No human Cthulhu run gets to Awakening. See below. | Require actual action counts, pre/post-reload equality of world state and a real two-client test before relying on the green result. |
| P1 · Packaging | [OldOnes.modinfo](../../prototype/OldOnes/OldOnes.modinfo) 88–116, 136–144 lists promotions twice, repeats five other SQL files, puts an artdef in UpdateDatabase and repeats two Lua imports. Replaying every listed SQL entry once in sequence generated six uniqueness failures. Civ VI may deduplicate, so a live load failure remains unconfirmed. | Deduplicate per action, route art correctly, bump the displayed v0.6/version 6 metadata for the next build. Parse actual action order and criteria in validation. The set in validate.py 77–94 hides duplicates, the SQL list is hand-maintained, and run_lua_tests.py omits promotions. |

## Does it deliver the promised reveal?

**It can skip the reveal.** Gameplay 1696–1704 checks Cabal, Ritual, Sunken Age and Dreaming before Awakening. [The design](../DESIGN.md) explicitly allows stealth wins. That is a legitimate alternate ruleset. For a guaranteed family crisis, make a separate preset. With one extra Cultist positioned next to each of two human rivals, normal Whisper income, no defensive actions and nine alternating Dream-Weaves from T16, the mock requested Dreaming on **T50**. This isolates pacing once in position. It does not simulate crossing closed borders. The [balance report](../BALANCE_SIM_REPORT.md) also lists a Standard 3-player Dreaming median of T45. Its Python model rolls for capital gains and has no competing human victory model (balance_sim.py 216–246). Its win percentages cannot estimate family odds.

**Doing nothing can be enough.** [Endgame](../../prototype/OldOnes/Scripts/OldOnes_Endgame.lua) 44–114 seeds at least one corrupted wonder even at zero rifts. Collapse adds global Madness every turn, reaching +9 per city at stage four against only −1 natural decay. The coalition bonus affects an automated roll, with player 1 hardcoded as cleanser. The same script runs in a human-only game. Gameplay 670–678 can also auto-seal rifts without an AI rival. Tie pressure to surviving cults, sites or rifts so destroying them actively changes the outcome. Reserve automated interventions for eligible AI players.

**The family gets too much information early and too little later.** Panel 220–264 renders the Old Ones header, portrait and pack badge from the start, then returns before showing stage, reaction log or progress to rivals. The lobby can also reveal the leader. A fair surprise is *where and how the crisis breaks*. Use a neutral rumor panel and reveal only earned clues. The design promises a public ritual site, yet Gameplay 1202–1232 only saves start and plot on the boss. Expose the target, remaining turns, interrupt rule and result to every defender. A vacant site can currently charge until a friendly unit arrives at the end.

**Counterplay is hard to use.** Panel 60–66 and 131–150 read a selected unit or city, never a bare selected hex. There is no rift marker or discoverable list. Gameplay 952–1010 allows a remote seal by coordinates alone. Investigating and purging a clean city lowered gold from 1,000 to 820 with no report. A failed debit can still grant an effect. Show scaled costs, selection requirements, city symptoms and outcomes. If investigation is a paid search, report a clean result. Reject pointless purges. Validate coordinates, actor, presence, affordability and phase in gameplay. Only commit effects after a successful charge.

**The most important decision is unreachable.** [Crises](../../prototype/OldOnes/Scripts/OldOnes_Crises.lua) 86–135 returns the current unresolved crisis before evaluating the next. No panel button sends `OldOnes_ResolveCrisis`. AIBoss receives the callback but never invokes it. The T50 run still held Hidden Choir. Add Suppress/Escalate with valid choices, costs, timeout and reload recovery. Gameplay 1470/1477 writes bonus Sway on Game while 466 reads the boss player. The +15 reward yielded **0 computed Sway**. Use one capped player-property setter and refresh the summary. Infiltrate skips rank XP and the rank's Sway bonus is unused.

**Three stages need consequences.** Stage is unset on T200, calculated the next turn and can fall as rifts close. Recrossing a threshold re-awards Dread because only the log is deduplicated (Gameplay 1380–1417). Stage II text announces counter-rituals with no matching player action. The separate four-stage collapse drives the stronger effects. Initialize the first stage immediately, reward a transition once and present a single public clock. Let the pressure bar fall when defenders succeed.

**Wave placement and force size need limits.** With no sites, wave one borrows the lair. Successful city creation removes that unit. Waves two and three find no target, yet report completion. I counted five total units at both T200 and T210. Persist the fallback plot, count actual placements and retry blocked spawns in stable plot order. The mock permits unlimited stacking, including land units on water. At one Whisper every four turns, up to 49 purchases before T200 can each turn into a 65-strength Spawn, in addition to waves and Dread bonuses. Cap conversions or use escalating costs. Replacement also loses earned Deep One promotions. Test post-Awakening usefulness of Cultists. In 1v2, 50% of two opposing capitals means a single capture wins.

## Recommended family preset

1. **Before the reveal**, convert fulfilled hidden paths into limited invasion advantages. For example, a completed Cabal hides one landing until the final warning. Allow no Old Ones victory before the scheduled turn. Decide separately whether ordinary victories should stay available.
2. **At the warning**, reveal endangered coastlines. Give defenders a real choice between protecting a port, investigating a city and sending a fleet. A successful investigation should narrow a landing location or weaken a wave.
3. **At Awakening**, expose R'lyeh and the active ritual sites. Make one public win condition primary. Try a visible eight-turn ritual interruptible by occupation, with a minimum response window after the reveal. Show exactly how breaking it changes the clock. Suppress passive Dreaming finishes in this preset.
4. **At banishment**, stop all scripted pressure. Choose a shared defender win or a return to ordinary Civ and say which before launch. Measure whether each player can explain their next decision without host coaching.

## What the multiplayer result proves

The shipped validator passed, including 469 used text tags, 46 DDS and 12 WAV files. The Lua runner passed 110 assertions in 19 suites. [run_mp_fuzz_tests.py](../../tools/run_mp_fuzz_tests.py) completed 160 campaigns, 7,040 compared turn summaries and 160 mock reloads. I instrumented player 0's Whisper balance immediately around each human prep on VM A and repeated the run.

| Harness | Human requests | Whisper debits | Crisis dispatches | Summary mismatches |
|---|---:|---:|---:|---:|
| Shipped inputs | 1,167 | 0 | 0 | 0 |
| Temporary diagnostic correction | 1,175 | 727 | 71 | 0 |

Only two input changes were made in the second run. I changed the event field `PrepOptionType` to `OptionType` (Panel 124–128 and Gameplay 946–949) and replaced the nonexistent `PREP_CTHULHU_DARK_RITUAL` with `PREP_CTHULHU_DREAMS`. Extra crisis choices consume random draws, changing the request sequence. The crisis counter counts dispatches, not observed outcomes. These changes are diagnostic only.

- Lines 206–240 couple pack, human status, speed and awakening to the same loop counter. Cthulhu always gets human/Standard/T200 and the loop ends at T45. Only Yog gets the short deadline. All rivals are AI. Cross these dimensions independently. Run human Cthulhu against human rivals through the last wave and a confirmed win or banishment. Assert minimum coverage for each successful action, rejection, phase and crisis resolution.
- Lines 145–168 omit boss cities, changed terrain, diplomacy and rival state. Recreating units increments the restored next ID. Gameplay 1589–1628 omits unit IDs and positions, cities, wars, RNG state, per-city values, channel state and winning team. A lost capital can pass. Compare canonical sorted snapshots including world effects on both sides immediately after loading and on subsequent actions. Inject a deliberate one-sided difference to prove detection.
- No executable unordered `pairs()` or local random calls were apparent in the six gameplay scripts. Numeric player loops, engine RNG and serialized plot lists are good foundations. Sort city candidates by owner/ID and weighted omen pools by type before RNG selection (Omens 104–114, 228–245). Use a stable tie-break for purges and inquisition. Test reversed mock enumeration.
- Gameplay 535–551 and 770–777 may put localized leader and city names into synchronized properties. Store IDs, message keys and numeric arguments. Format locally in the HUD. Check mixed-language peers. On reload, Panel 31–34 and 162–201 can replay an old Awakening banner and stale omen because local counters reset. Compare event turns with the current turn. Hide the separate vignette on dismissal and expiry.
- Prevent duplicate turn processing and repeated terminal writes. Gameplay 1170–1179 records the winner before checking the victory row and engine operation. Multiple paths can overwrite it. Resolve ties once, log missing rows and reconcile the result with the engine. Test the empty TEST_ALL set in OldOnes_R12_VictoryFix.sql for accidental automatic victory.

## Stock API, SQL and concealment audit

The [GameCore reference](https://cru121.github.io/civ6-gamecore-reference/) is community documentation. The [stock data mirror](https://github.com/mrobaczyk/civ6/tree/main/Base/Assets/Gameplay/Data) supplies usage examples. Installed Gathering Storm data and observed results on the target PCs should settle any differences.

| Area | Review and next check |
|---|---|
| City-states | [PlayerInfluence](https://cru121.github.io/civ6-gamecore-reference/lua/PlayerInfluence.html) lists GetTokensToGive, ChangeTokensToGive and GetTokensReceived. I found neither ChangeTokensReceived nor RemoveTokens on the stock surface. Suite 19 supplies the former itself. Log capability and before/after counts during first meet, including which rival loses the first-meet reward. Pool cleanup cannot undo that reward. |
| Diplomacy | [TeamDiplomacy](https://cru121.github.io/civ6-gamecore-reference/lua/TeamDiplomacy.html) lists MakePeaceWith(recipient, overrideChecks), not the MakePeace method probed at Gameplay 357. That offers no guarantee of peace with barbarians. SetHasMet, DeclareWarOn and NeverMakePeaceWith are listed. Check actual war and peace eligibility after reload. [Stock diplomacy UI](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/UI/DiplomacyActionView.lua) uses CloseSession(kVariants.SessionID) after checking local participation. Panel 205–210 lacks this filter and a greeting-only filter. Closing a session leaves contact intact. |
| Infiltration | Gameplay 437–451 requires distance ≤1. The units get movement and terrain access but no explicit permission for closed borders. Test a capital fully surrounded by owned tiles after Early Empire. [Stock UnitAbilities](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/Gameplay/Data/UnitAbilities.xml) uses MODIFIER_PLAYER_UNIT_ADJUST_ENTER_FOREIGN_LANDS with Enter=true. Trial it on the Cultist alone. Alternatively target from a border and avoid forcing adjacency. StealthRules deletes reveal tags from every land unit. Check cross-mod impact. Treat sightings as clues. Damage repair does not guarantee survival of capture or lethal hits. |
| Climate and disasters | [GameClimate](https://cru121.github.io/civ6-gamecore-reference/lua/GameClimate.html) and [Plot](https://cru121.github.io/civ6-gamecore-reference/lua/Plot.html) do not document the AddCO2 and IsFlooded calls used here. Gameplay 625–652 takes the greater of engine and simulated values. Label this **tide pressure** unless physical flooding is verified. [An ApplyEvent example](https://github.com/Hemmelfort/Civ6ModdingNotes/blob/master/文明6_Lua手册.md) uses Location and named features. Verify the X/Y tables in Gameplay 1134 and Omens 173/187 for each event type. Observe actual target tiles. Check the resulting map changes even when pcall succeeds. |
| Loading screen | [LoadScreen.lua](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/UI/FrontEnd/LoadScreen.lua) uses the supplied background, otherwise the leader type plus _BACKGROUND, with Roosevelt as missing-texture fallback. [HotSeatBackground.lua](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/UI/Menus/HotSeatBackground.lua) explicitly references LEADER_HOJO_BACKGROUND. LEADER_HARDRADA_BACKGROUND follows the convention. Asset availability, resolution and clipping remain unverified. validate.py 294 checks string presence only. |
| Configuration | Gameplay 90–94 rejects booleans for SQL bool options. Supplying Lua false for collapse and Dreaming left both enabled in the mock. Log actual types on both clients and normalize booleans and numbers. OLDONES_MODE gates only part of the manifest. Scripts/UI still load with it off, while custom victories may be absent. With the option on and no boss, global stealth edits still apply. Check mode/civ combinations, one boss only, matching pack/leader, and disabled victory toggles. |

### Modifier arguments

I checked the ten distinct modifier types across [Units](../../prototype/OldOnes/Data/OldOnes_Units.sql) and [Promotions](../../prototype/OldOnes/Data/OldOnes_Promotions.sql) against [Modifiers.xml](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/Gameplay/Data/Modifiers.xml), [UnitPromotions.xml](https://github.com/mrobaczyk/civ6/blob/main/Base/Assets/Gameplay/Data/UnitPromotions.xml), [Sinbad's terrain ability](https://github.com/mrobaczyk/civ6/blob/main/DLC/Babylon/Data/Babylon_Heroes_MODE.xml) and the [effect catalog](https://cru121.github.io/civ6-gamecore-reference/effects/UNITS.html). All ten names exist. Repeated rows are grouped below.

| Modifier suffix | Arguments in the mod | Assessment |
|---|---|---|
| HIDDEN_VISIBILITY | Hidden=true | Matches stock. Test adjacency separately. |
| VALID_TERRAIN | TerrainType=coast, ocean and five mountain terrain IDs, Valid=true | Matches the argument shape. Prove each terrain and embarked movement live. |
| IGNORE_TERRAIN_COST, IGNORE_SHORES, IGNORE_ZOC | Ignore=true, additionally Type=ALL for terrain cost | Stock examples match. |
| SIGHT, MOVEMENT, NUM_ATTACKS | Amount=1 on each instance | Stock examples match. Test a usable second attack with movement remaining. |
| COMBAT_STRENGTH | Amount=5, 7, 10 | Valid shape. No requirement limits Rift Caller to defending or emerging as described. |
| HEAL_PER_TURN | Amount=15, Type=ALL | Amount and Type fit. Stock promotion examples use NEUTRAL and ENEMY. ALL remains unverified. The full-heal script masks this benefit and replacement loses it. Isolate the promotion in a test fixture. |

## UI contract and maintenance

- Primary network, meter, action, omen and hold keys match their writers. The Game fallback `OO_DREAMING_HOLD` at Panel 274 differs from the correct player key `OO_DREAM_HOLD`. The action turn is written but never used to expire the toast. The banner texture is hardcoded despite `OO_AWAKEN_BANNER_DDS`. Dread progress assumes 1,800 instead of the scaled SQL target.
- Panel 220–346 and 364 reset instances, localize, bind callbacks, apply textures and recalculate layout on each publish, including while collapsed. Measure actual event frequency. Cache by local player and pack, build controls once, update changed fields, and keep notifications independent of visibility. Gameplay repeatedly scans the entire map for flood percentage. Cache the physical count per turn and recompute the inexpensive pressure component when changed.
- With no selection, target-dependent prep normally rejects without spending. Summons and Dreams can work without a target. Rival buttons silently return. Gameplay checks only for an owned unit on a plot. Enforce intended unit types and bounds, reject stale operations and honor disabled paths consistently. Validate crisis choices and available Whispers. Make the paid operation and its result one transaction.
- The guide also promises governor, Arcana, traitor, voting and cleansing controls. These operations have no panel dispatch. SecretCultist counts repeated votes and RecordVictory has no caller. Keep these options out of the playtest. Reconcile text with Cthulhu SQL. A rift costs 3 vs displayed tooltip 2, Cabal needs 75 vs 70 Sway, Sunken Age needs 50% and 3 rifts vs 40% and 2, Dreaming needs 70 vs 75 Madness.
- Separate capability checks, per-turn resolution, Awakening steps, victory arbitration and UI snapshots. Share validated effect functions between AI and human targeting. Keep optional presentation failures isolated. Log required operation failures with their postconditions. AuditAlive currently reports a replacement even when SpawnUnit returns nil.

## Short Steam acceptance run

1. Use matching clean builds, Gathering Storm, Standard speed, a small coastal map and a T20 deadline. Disable optional modules. Check Database.log, Modding.log and Lua.log on both machines. Verify actual configuration, one lair and no ordinary starting units. Test with the boss as guest too.
2. Exercise a closed border, a city-state first meet, barbarian contact, an invalid target, a valid infiltration, a clean investigation, a discovered rift and a seal. Record what the defender sees and the balance change on both peers.
3. Save on T19. Run through T20, T25 and T30 once uninterrupted and again from the save. Reload after the rise too. Compare capital coordinates, unit IDs and positions, actual wars, stage, crisis choices, city values and victory status. Repeat with zero sites and a crowded site.
4. Test a successful ritual interruption, elimination of the boss and a legitimate victory screen. Check a run with disabled custom paths and a normal game without the boss. Then repeat on the intended speed and play through the full T200 scenario before calling it ready.

<details>
<summary>Reproduce the main findings with the existing mock</summary>

Run the three documented checks first. This review used fengari 0.1.5 and luaparse 0.3.1 under `.cache/luatools`. Run the Python block from the repository root. It prints observations using a temporary fixture. The SQL replay assumes all options enabled and deliberately continues after errors to list every duplicate.

```python
# Run from the repository root after the standard test setup.
from pathlib import Path
import sqlite3
import sys
import tempfile
import xml.etree.ElementTree as ET

sys.path.insert(0, "tools")
import run_lua_tests as runner

mod = Path(runner.MOD)
db = sqlite3.connect(":memory:")
db.executescript((Path(runner.CACHE) / "01_GameplaySchema.sql").read_text(encoding="utf-8"))
db.executescript("""CREATE TRIGGER oo_hash AFTER INSERT ON Types
WHEN NEW.Hash IS NULL OR NEW.Hash = 0 BEGIN
UPDATE Types SET Hash = -NEW.rowid WHERE rowid = NEW.rowid; END;""")
for entry in ET.parse(mod / "OldOnes.modinfo").findall("./InGameActions/UpdateDatabase/File"):
    if not entry.text.endswith(".sql"):
        print("Inspect non-SQL input", entry.text)
        continue
    try:
        db.executescript((mod / entry.text).read_text(encoding="utf-8"))
    except sqlite3.Error as exc:
        print(entry.text, exc)

probes = """
local function setup()
    local env = BuildMockEnv({numOtherMajors=2, awakenTurn=200})
    Players[2]._human = true
    return env, Players[0]
end
local function untilWin(env, first, last)
    for t=first,last do
        env.stepTurn(t)
        if #env.winningCalls > 0 then
            print("Victory request", t, Game.GetProperty("OO_WINNER_PATH"), "alive", Players[0]:IsAlive())
            return
        end
    end
end

for _, eliminate in ipairs({false,true}) do
    local env, p = setup()
    for t=2,201 do
        env.stepTurn(t)
        if t==200 or t==201 then print("Stage and units", t, Game.GetProperty("OO_CRISIS_STAGE"), #p._units) end
    end
    if eliminate then
        while #p._units>0 do UnitManager.Kill(p._units[1]) end
        p._cities[1]=nil
        p._alive=false
    end
    for t=202,210 do env.stepTurn(t) end
    print("T210 wave and units", Game.GetProperty("OO_AWAKEN_WAVE_DONE"), #p._units)
    untilWin(env,211,260)
end

local env,p=setup()
local original=p.GetCities
p.GetCities=function()
    local cities=original()
    cities.Create=function() error("injected placement failure") end
    return cities
end
env.stepTurn(200)
p.GetCities=original
for t=201,211 do env.stepTurn(t) end
print("T211 cities, awakened, wave",p:GetCities():GetCount(), Game.GetProperty("OO_AWAKENED"),
      Game.GetProperty("OO_AWAKEN_WAVE_DONE"))

env,p=setup()
for _,y in ipairs({2,4}) do UnitManager.InitUnit(0,"UNIT_OLDONES_CULTIST",5,y) end
for t=2,100 do
    env.stepTurn(t)
    if #env.winningCalls>0 then
        print("Early win", t, Game.GetProperty("OO_WINNER_PATH"),
              p:GetProperty("OO_USES_PREP_CTHULHU_DREAM_WEAVE"),Game.GetProperty("OO_ACTIVE_CRISIS"))
        break
    end
    if t>=16 and t%4==0 then
        env.fire("OldOnes_DoPrep",0,{OptionType="PREP_CTHULHU_DREAM_WEAVE",X=5,Y=2+2*((t/4)%2)})
    end
end

env,p=setup()
Game.SetProperty("OO_ACTIVE_CRISIS","CRISIS_HIDDEN_CHOIR_SCHISM")
env.fire("OldOnes_ResolveCrisis",0,{CrisisType="CRISIS_HIDDEN_CHOIR_SCHISM",Choice="ESCALATE"})
print("Game bonus, computed Sway",Game.GetProperty("OO_LEADERSWAY_1"),OldOnes_Gameplay.ComputeSway(1))
env.fire("OldOnes_Investigate",1,{X=6,Y=2})
env.fire("OldOnes_SanityPurge",1,{X=6,Y=2})
print("Clean city, gold remaining",Players[1]:GetTreasury():GetGoldBalance())
Game.SetProperty("OO_RIFTS","1")
env.fire("OldOnes_SealRift",1,{X=1,Y=0})
print("Rift removed from empty tile",Game.GetProperty("OO_RIFTS")=="")

env=BuildMockEnv({numOtherMajors=3})
Players[3]._alive=false
Players[1]._cities[3]=table.remove(Players[3]._cities,1)
env.stepTurn(2)
print("R12 team and path, P2 still has capital",Game.GetProperty("OO_WINNER_TEAM"),
      Game.GetProperty("OO_WINNER_PATH"),Players[2]._cities[1]:IsOriginalCapital())

env,p=setup()
env.cfg.OLDONES_PATH_DREAMING=false
env.cfg.OLDONES_ENDGAME_COLLAPSE=false
env.stepTurn(200)
untilWin(env,201,260)
"""
fixture = Path("tests/test_gameplay.lua").read_text(encoding="utf-8")
prefix, marker, _ = fixture.partition("-- TEST 1:")
assert marker, "Expected the v0.7.0 mock fixture"
with tempfile.TemporaryDirectory() as tmp:
    dest = Path(tmp) / "tests" / "test_gameplay.lua"
    dest.parent.mkdir()
    dest.write_text(prefix + probes, encoding="utf-8")
    runner.REPO = tmp
    sys.exit(runner.main())

```

</details>
