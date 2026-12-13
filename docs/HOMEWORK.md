# Homework: brainstorm the omens list

**For the project owner.** Docs only. Nothing here is built, and development is on hold while you think about one or two more win conditions.

**The decision:** the other players **do** get hints and omens. They start subtle and get bolder, and they get stronger as time passes and as the Old Ones develop (Dread, Sway, prepared sites). The design is in [DESIGN.md, section 18](DESIGN.md#18-omens-decided-2026-12-13).

**Your task:** go through the list, cross out what you don't like, add your own ideas, and mark favourites. Rough notes are fine. Jot them anywhere and tell us, or edit this file on a branch.

**How to read the tags**
- **Tier** is how bold the omen is: 1 Whispers (easy to miss), 2 Unease, 3 Portents (clearly not natural), 4 The Rising (unmistakable, near the awakening).
- **Feasibility:** ✅ easy (plain notification or text) · ⚠️ plausible but unverified in game · ❓ unknown or no known way, so a text fallback is planned.
- **Kind:** *real* changes the game a little · *text* is a notification · *visual/audio* is local presentation only.

## 1. Your ideas
| Idea | Tier | Kind | Feasibility | Notes |
|---|---|---|---|---|
| Minor screen shakes | 1 | visual | ❓ | No documented mod API for camera shake found. Fallback: "The ground trembles" notification |
| An earthquake | 1-2 | text, small real damage optional | ❓ | Civ VI has no earthquake disaster (GS has floods, droughts, storms, fires, eruptions), so this is text unless we script small damage |
| A river runs backwards | 2 | text | ✅ as text | A real reversed river is not planned |
| A strange fog | 2-4 | visual, maybe real | ❓ | Real version could hide coast tiles; fairness risk. Text fallback |
| Later, all volcanoes erupt at the same time | 4 | real | ⚠️ | GS eruption events exist; triggering every volcano on one turn from script is unverified. Needs Gathering Storm |

## 2. Seeded ideas to react to
| Idea | Tier | Kind | Feasibility | Notes |
|---|---|---|---|---|
| Whispers or odd renamings in city names | 2 | real or text | ⚠️ | Renaming from script is unverified. Safer: text saying what the people now call the city |
| Dead fish washing ashore (tile yield dips) | 1-2 | real, small | ⚠️ | Temporary yield dip on coast tiles, unverified |
| Birds and animals fleeing the coasts | 1 | text | ✅ | Cheap and subtle |
| Stars shifting | 3 | text, maybe real | ⚠️ | GS has a meteor shower event; using it as an omen is unverified |
| Dream messages leaking into other players' notifications | 3 | text | ⚠️ | Ties to the Old Ones' "Send Dreams" action; custom notifications unverified |
| A blood-red sea before awakening | 4 | visual | ❓ | No known way to tint water. Text fallback: "The sea runs red along the coast" |
| Tides out of sync | 3 | text | ✅ | |
| Sudden fog banks hiding coast tiles | 2-3 | real or text | ❓ | Changing visibility by script is unverified |
| Strange music | 2-3 | audio | ❓ | Playing a chosen base track from a mod is unverified; custom audio is out of scope |
| Cultist graffiti | 2 | text | ✅ | Could hint at which city is influenced, so tune carefully |
| Sailors lost at sea | 3 | real or text | ⚠️ | A missing naval unit must be rare and small |

## 3. More ideas from us
| Idea | Tier | Kind | Feasibility | Notes |
|---|---|---|---|---|
| Dogs howl all night in one city | 1 | text | ✅ | |
| Wells taste of salt, far inland | 1 | text | ✅ | |
| A statue in a city is found facing the sea | 1-2 | text | ✅ | |
| Clocks and calendars in a city run wrong for a day | 1 | text | ✅ | |
| Fishermen bring up a net full of eyeless fish | 1-2 | text | ✅ | |
| Crops grow in strange spirals (farm yield dips) | 2 | real, small | ⚠️ | Same approach as dead fish |
| Whales beach themselves | 2 | text | ✅ | Could leave a one-time resource on a coast tile (⚠️) |
| Ships report lights moving under the water | 2 | text | ✅ | Must not reveal actual unit positions |
| A scholar publishes "notes on non-Euclidean geometry" and vanishes | 2 | text | ✅ | |
| Livestock refuse to go near the shore | 2 | text | ✅ | |
| Bells ring by themselves at midnight | 2 | text | ✅ | |
| An eclipse that no astronomer predicted | 3 | text, maybe visual | ❓ | Visual darkening unverified |
| Storms and floods out of season | 3 | real | ⚠️ | GS hurricane and flood events; script triggering unverified. Already planned for the awakening |
| A city's people sleepwalk to the harbour | 3 | text | ✅ | |
| Cult slogans appear in a leader's own diplomatic greeting | 3 | text | ❓ | Changing leader dialogue from a mod is unverified. Links to the Shadow Cabal |
| Trade ships refuse a route "for reasons the captain will not say" | 3 | text | ✅ | |
| Compasses spin near certain waters | 3 | text | ✅ | Keep it away from the lair |
| The moon looks too large, then too close | 3-4 | text, maybe visual | ❓ | |
| The sea pulls back from every coast at once | 4 | text, maybe real | ❓ | A real tide-out would need terrain changes |
| Every dog, horse and bird goes silent for a whole turn | 4 | text/audio | ✅ text | |
| A second sun, or the stars go out | 4 | text, maybe visual | ❓ | |
| All the world's rivers run dark | 4 | text | ✅ | |

## 4. Questions for you
1. Should omens ever have real effects (yield dips, lost units, eruptions), or stay flavour only?
2. Should the Old Ones player see the omens too, or get a private "the world stirs" line?
3. Do you want a setup option for omen intensity (Off / Subtle / Normal / Loud)?
4. Should there be false omens, so players can't simply count them?
5. Any omen that should be **specific to Cthulhu**, versus shared by every lore pack?
