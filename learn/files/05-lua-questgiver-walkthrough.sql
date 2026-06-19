-- =====================================================================
-- 05-lua-questgiver-walkthrough.sql
-- Companion SQL for 05-lua-questgiver-walkthrough.lua
--
-- Run statements 1+2 on the WORLD database (acore_world / world),
-- and statement 3 on the CHARACTERS database (acore_characters / characters).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) WORLD DB: the bounty-giver NPC. Custom entries should sit in a
--    high, reserved range (e.g. 900000+) so a core/db update never
--    overwrites them. npcflag = 1 makes it a gossip NPC.
--    (model 18681 = a generic human; swap for your own.)
-- ---------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900300;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class,
   ScriptName, modelid1)
VALUES
  (900300, 'Bounty Master Hargrove', 'Wolf Bounties', 80, 80, 35, 1, 1,
   '', 18681);
-- NOTE (AzerothCore): faction lives in `faction` (single column).
-- NOTE (TrinityCore):  modelid columns are `modelid1..4`; on some TC
--                      builds creature display is normalized into
--                      creature_template_model (modelid lives there).
--                      Check your schema if modelid1 is missing.

-- ---------------------------------------------------------------------
-- 2) WORLD DB: place one in the world. Get coordinates by standing where
--    you want it and typing `.gps` in-game, then use `.npc add 900300`
--    OR insert into `creature` directly. Quick way: just `.npc add 900300`.
-- ---------------------------------------------------------------------
-- (no SQL needed if you use `.npc add 900300` in-game)

-- ---------------------------------------------------------------------
-- 3) CHARACTERS DB: the once-per-day claim guard table.
--    `guid` is the character's low GUID; CURDATE() gives one row per day.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `char_wolf_bounty` (
  `guid`       INT UNSIGNED NOT NULL,
  `claim_date` DATE         NOT NULL,
  PRIMARY KEY (`guid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;
