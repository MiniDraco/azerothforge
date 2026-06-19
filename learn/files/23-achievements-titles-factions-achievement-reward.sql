-- ============================================================================
-- 23 - Achievements, Titles & Factions - achievement_reward (no-Eluna grant)
-- ----------------------------------------------------------------------------
-- The BLIZZLIKE, no-scripting way to auto-grant a title + item the moment an
-- achievement completes. Both AzerothCore and TrinityCore read a world-DB table
-- named `achievement_reward`. Prefer THIS over an Eluna ON_ACHIEVEMENT handler
-- for simple "earn achievement -> get title / get item" rewards.
--
-- The achievement + criteria themselves are DBC rows (client+server) - see the
-- lesson body. This file only attaches the SERVER-SIDE reward to that id.
--
-- HOW TO APPLY:
--   1) Create the Achievement.dbc / Achievement_Criteria.dbc rows first.
--   2) Replace ids below with yours.
--   3) Import into the WORLD db, then RESTART worldserver (the reward table is
--      cached at startup; .reload does not cover it on all builds).
--
-- !!! COLUMN DRIFT: AzerothCore uses `Sender`. Some TrinityCore builds use
--     `SenderCreature` and add `MailTemplateID`. If the import errors with
--     "Unknown column", run:  SHOW COLUMNS FROM achievement_reward;
--     and match your live schema. Both variants are shown below.
-- ============================================================================

SET @ACHIEVEMENT_ID := 9000;   -- Achievement.dbc id
SET @TITLE_MASK     := 200;    -- CharTitles.dbc Mask_ID (NOT the row ID)
SET @REWARD_ITEM    := 90060;  -- item_template mailed to the player (0 = none)
SET @MAIL_SENDER    := 90050;  -- creature_template entry shown as the mail "from"

-- ----------------------------------------------------------------------------
-- AZEROTHCORE variant (column `Sender`):
-- ----------------------------------------------------------------------------
DELETE FROM achievement_reward WHERE ID = @ACHIEVEMENT_ID;
INSERT INTO achievement_reward
  (ID,               TitleA,      TitleH,      ItemID,        Sender,        Subject,                  Text)
VALUES
  (@ACHIEVEMENT_ID,  @TITLE_MASK, @TITLE_MASK, @REWARD_ITEM,  @MAIL_SENDER,  'Cheeky Vanguard Reward', 'You have earned our highest honour. Wear the title with pride.');
-- TitleA = Alliance title mask, TitleH = Horde title mask. Use the same value
-- for a faction-neutral title. Set ItemID = 0 if you only want the title.

-- ----------------------------------------------------------------------------
-- TRINITYCORE variant (column `SenderCreature` + optional MailTemplateID).
-- Comment out the AC block above and use this if your schema needs it:
-- ----------------------------------------------------------------------------
-- DELETE FROM achievement_reward WHERE ID = @ACHIEVEMENT_ID;
-- INSERT INTO achievement_reward
--   (ID,               title_A,     title_H,     item,          sender,        subject,                  text,                              MailTemplateID)
-- VALUES
--   (@ACHIEVEMENT_ID,  @TITLE_MASK, @TITLE_MASK, @REWARD_ITEM,  @MAIL_SENDER,  'Cheeky Vanguard Reward', 'You have earned our highest honour.', 0);
-- (Older TC also used lowercase `title_A`/`title_H`/`item`/`sender` - check your schema.)

-- ============================================================================
-- OPTIONAL: scripted criteria via achievement_criteria_data.
-- Adds an EXTRA server-side rule to an existing criteria row (Achievement_-
-- Criteria.dbc ID). Most custom achievements never need this - skip unless you
-- want "while wearing X", "in 25-man", "only on map Z" style gating.
--   type:  1=T_CREATURE  5=T_PLAYER_DEAD  13=T_MAP_DIFFICULTY_VALUE  21=T_INSTANCE_SCRIPT
-- Example: only count criterion 50000 when the kill happens in 25-man Heroic
-- (difficulty value 3).
-- ============================================================================
-- DELETE FROM achievement_criteria_data WHERE criteria_id = 50000;
-- INSERT INTO achievement_criteria_data (criteria_id, type, value1, value2, ScriptName)
-- VALUES (50000, 13, 3, 0, '');
-- AzerothCore & TrinityCore use the same table/columns here for 3.3.5.

-- ============================================================================
-- VERIFY (in-game, GM) - REQUIRES A WORLDSERVER RESTART FIRST:
--   .achievement add 9000      -- force-complete to trigger the reward
--   check your mailbox         -- the reward item should arrive by mail
--   open character sheet       -> Titles dropdown -> the new title is KNOWN
--   .titles current 200        -- make it the active (displayed) title
--   .reset achievements        -- wipe and re-earn organically to test for real
-- ============================================================================
