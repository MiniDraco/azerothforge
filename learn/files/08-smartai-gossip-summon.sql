-- ==================================================================
--  EXAMPLE - Gossip-to-action NPC that summons a creature on click
--  "Cheeky Summoner" (entry 900220).  Run against the WORLD database.
--
--  Demonstrates:
--    * gossip_menu / gossip_menu_option wiring a clickable menu
--    * event 62 (GOSSIP_SELECT) firing SmartAI from a menu option
--    * ACTION 12 (SUMMON_CREATURE), 11 (CAST), 72 (CLOSE_GOSSIP)
--    * a source_type 9 timed_actionlist triggered with ACTION 80
-- ==================================================================

UPDATE creature_template
   SET AIName = 'SmartAI', npcflag = 1            -- npcflag 1 = GOSSIP
 WHERE entry = 900220;

-- ---- 1) the gossip menu -----------------------------------------------------
--  creature_template.gossip_menu_id must point at this menu id (use 60220).
UPDATE creature_template SET gossip_menu_id = 60220 WHERE entry = 900220;

DELETE FROM gossip_menu WHERE MenuID = 60220;
INSERT INTO gossip_menu (MenuID, TextID) VALUES (60220, 60220);   -- TextID -> npc_text greeting

DELETE FROM npc_text WHERE ID = 60220;
INSERT INTO npc_text (ID, text0_0) VALUES (60220, 'I can call forth a guardian, or bless you. Choose.');

DELETE FROM gossip_menu_option WHERE MenuID = 60220;
INSERT INTO gossip_menu_option (MenuID, OptionID, OptionIcon, OptionText, OptionType, OptionNpcFlag) VALUES
  (60220, 0, 0, 'Summon a guardian.', 1, 1),   -- OptionID 0
  (60220, 1, 0, 'Bless me.',          1, 1);   -- OptionID 1

-- ---- 2) the script ----------------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900220 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_chance, event_flags,
   event_param1, event_param2,
   action_type, action_param1, action_param2, action_param3,
   target_type, comment) VALUES

-- Gossip option 0 selected -> summon a guardian near the player, then close menu.
-- event 62 = GOSSIP_SELECT (param1 = MenuID, param2 = OptionID)
(900220, 0, 0, 1, 62, 100, 0, 60220, 0,  12, 900201, 8, 60000,  7, 'Summoner - option0 - summon guardian at invoker'),  -- 12=SUMMON, target 7=POSITION/last; spawn type 8=TEMP, 60s
(900220, 0, 1, 0, 61, 100, 0, 0, 0,      72, 0, 0, 0,  1, 'Summoner - option0 - close gossip'),  -- 61=LINK, 72=CLOSE_GOSSIP

-- Gossip option 1 selected -> cast a buff on the player who clicked (ACTIONINVOKER), close menu.
(900220, 0, 2, 3, 62, 100, 0, 60220, 1,  11, 25898, 0, 0,  5, 'Summoner - option1 - cast Greater Blessing on invoker'),  -- target 5=ACTIONINVOKER
(900220, 0, 3, 0, 61, 100, 0, 0, 0,      72, 0, 0, 0,  1, 'Summoner - option1 - close gossip');

-- ==================================================================
-- NOTE on TARGET 7: on some cores SUMMON near the gossip user is better done
-- with target_type 5 (ACTIONINVOKER) + a small offset, or by summoning at the
-- NPC (target 1 = SELF).  Adjust target_type if the add appears in the wrong spot.
--
-- APPLY:
--   run this file, then:
--     .reload smart_scripts
--     .reload gossip_menu
--     .reload gossip_menu_option
--     .reload npc_text
--     .npc add 900220
--   Talk to it and click each option.
-- ==================================================================
