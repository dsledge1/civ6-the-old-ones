-- Optional rule (setup option "Disable Religious victory", default ON). UNTESTED.
-- Victories.EnabledByDefault is a real column in the base schema. TO VERIFY in game: that the setup screen
-- shows Religious unchecked. If it does not, players must untick it by hand (see README "Recommended setup").
UPDATE Victories SET EnabledByDefault = 0 WHERE VictoryType = 'VICTORY_RELIGIOUS';
