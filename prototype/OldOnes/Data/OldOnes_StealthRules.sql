-- Game-mode-only rules (loaded only when the "The Old Ones" game option is ticked). UNTESTED.
-- Civ VI has ONE stealth channel (Hidden / SeeHidden booleans); there is no data table for new visibility classes.
-- To make Old Ones units effectively undetectable early, strip the reveal-stealth class from all LAND units
-- (base game: UNIT_SCOUT has CLASS_REVEAL_STEALTH). Naval raiders and destroyers keep it: that is the late-game
-- counterplay. Adjacent units still reveal (engine rule) - treated as a "sighting" in the design.
DELETE FROM TypeTags
 WHERE Tag = 'CLASS_REVEAL_STEALTH'
   AND Type IN (SELECT UnitType FROM Units WHERE Domain = 'DOMAIN_LAND');
