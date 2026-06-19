-- =====================================================================
-- 38-loose-ends-gossip.sql
-- DB-driven gossip menus (no Lua). Pure SQL talk menus.
-- =====================================================================
--
-- THREE TABLES:
--   npc_text            the actual spoken/greeting text rows
--   gossip_menu         binds a MenuID to a npc_text greeting
--   gossip_menu_option  the clickable lines + what each does
--
-- WIRING: creature_template.gossip_menu_id -> gossip_menu.MenuID
--                                          -> gossip_menu.TextID -> npc_text.ID
--
-- Use DB gossip for STATIC menus (vendors, lore, teleporters). Use Eluna
-- (Lesson 05) when options must change based on runtime logic.

-- ---------------------------------------------------------------------
-- 1) Greeting text. npc_text has up to 8 text "slots" (text0_0..text7_0)
--    each with a male/female variant + emote columns. We just use text0_0.
-- ---------------------------------------------------------------------
DELETE FROM npc_text WHERE ID = 90050;
INSERT INTO npc_text (ID, text0_0, text0_1, BroadcastTextID0, lang0, Probability0) VALUES
  (90050, 'Welcome, traveler. How may the Cheeky Concierge assist you?',
          'Welcome, traveler. How may the Cheeky Concierge assist you?', 0, 0, 1);

-- ---------------------------------------------------------------------
-- 2) Menu bound to that greeting.
-- ---------------------------------------------------------------------
DELETE FROM gossip_menu WHERE MenuID = 90050;
INSERT INTO gossip_menu (MenuID, TextID) VALUES (90050, 90050);

-- ---------------------------------------------------------------------
-- 3) The clickable options.
--    OptionIcon: 0 chat bubble, 1 vendor, 2 taxi, 3 trainer, 5 binder, ...
--    OptionType (action): 1 vendor, 3 trainer, 5 banker, 8 innkeeper,
--                         16 set hearth, 18 battlemaster, etc.
--    OptionNpcflag MUST match the creature's npcflag for the action (e.g.
--    a vendor option needs npcflag bit 128 on the creature).
-- ---------------------------------------------------------------------
DELETE FROM gossip_menu_option WHERE MenuID = 90050;
INSERT INTO gossip_menu_option
  (MenuID, OptionID, OptionIcon, OptionText, OptionType, OptionNpcflag) VALUES
  (90050, 0, 1, 'Show me your wares.',        3, 128),  -- open vendor (npcflag 128)
  (90050, 1, 0, 'Tell me about this place.',  1, 1),    -- sub-menu / talk (gossip)
  (90050, 2, 2, 'Fly me to the capital.',     1, 1);    -- (hook taxi/teleport via conditions)

-- ---------------------------------------------------------------------
-- 4) Wire the creature to the menu and give it the matching npcflags.
--    npcflag 1 = gossip, +128 = vendor (so the vendor option works).
-- ---------------------------------------------------------------------
UPDATE creature_template
   SET gossip_menu_id = 90050, npcflag = 1 | 128
 WHERE entry = 900120;

-- ---------------------------------------------------------------------
-- 5) GATE an option with conditions (Lesson 13). Example: only show the
--    "Fly me to the capital" line to players who completed quest 90010.
--    ConditionTypeOrReference 8 = QUESTREWARDED, ConditionValue1 = quest id.
-- ---------------------------------------------------------------------
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 90050 AND SourceEntry = 2;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup,
   ConditionTypeOrReference, ConditionValue1, Comment) VALUES
  (15, 90050, 2, 0, 8, 90010, 'Show taxi option only if quest 90010 rewarded');
-- SourceTypeOrReferenceId 15 = CONDITION_SOURCE_TYPE_GOSSIP_MENU_OPTION.
-- SourceGroup = MenuID, SourceEntry = OptionID.
