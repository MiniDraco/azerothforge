-- ==================================================================
--  WORKED EXAMPLE (start to finish) - "Fast PvP weekend realm"
--  Course: WoW 3.3.5a ModKit - Lesson 26 (PvP)
--
--  GOAL of this one scenario:
--    1) 3x honor on a fresh realm
--    2) an honor vendor that sells the entry PvP weapon for STOCK honor
--       (no client patch needed)
--    3) a Battlemaster that queues Warsong Gulch
--    4) a scripted event arena queue NPC (the .lua handles the rest)
--
--  Run this whole file once against your WORLD database, then do the
--  conf edit + .lua steps described in lesson 26. Custom-id range used
--  here is 900260-900262 (safe high range; adjust if it collides).
--
--  AzerothCore column names are used. TrinityCore differences are
--  noted inline with  -- TC:  comments.
-- ==================================================================

-- ------------------------------------------------------------------
-- STEP A - the honor vendor NPC (entry 900261)
--   npcflag 129 = GOSSIP (1) + VENDOR (128)
-- ------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900261;
INSERT INTO creature_template
  (entry, name, subname, gossip_menu_id, minlevel, maxlevel, faction, npcflag,
   speed_walk, speed_run, scale, unit_class, unit_flags, type, RegenHealth, MovementType)
VALUES
  (900261, 'Quartermaster Vex', 'Honor Rewards', 0, 80, 80, 35, 129,
   1, 1.14286, 1, 1, 0, 7, 1, 0);
-- TC: creature_template has NO 'speed_walk/speed_run/RegenHealth' in the same
--     layout on some revisions; the canonical TC vendor insert only needs
--     (entry,name,subname,minlevel,maxlevel,faction,npcflag,unit_class,...).
--     If this INSERT errors on TC, trim to the columns your schema has.

-- model + base stats live in a linked table on AzerothCore:
DELETE FROM creature_template_model WHERE CreatureID = 900261;
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900261, 0, 19127, 1, 1);   -- a human male model
-- TC: there is no creature_template_model; put the model in
--     creature_template.modelid1 = 19127 instead.

-- Sell ONE stock honor item using a STOCK ExtendedCost id (no DBC patch).
-- 40395 = Savage Glad. weapon-ish entry stands in here; ExtendedCost 1813 is a
-- real stock honor cost. BuyPrice MUST be 0 or it charges gold on top.
UPDATE item_template SET BuyPrice = 0 WHERE entry = 40395;

DELETE FROM npc_vendor WHERE entry = 900261;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900261, 0, 40395, 0, 0, 1813);
-- TC: column is 'ExtendedCost' too, but the table has an extra leading
--     'VerifiedBuild' on recent TC. Most builds accept the 6-col insert.

-- ------------------------------------------------------------------
-- STEP B - the Battlemaster NPC (entry 900262) that queues WSG (bg id 2)
--   npcflag 1048576 = BATTLEMASTER
-- ------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900262;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, type)
VALUES
  (900262, 'Warmaster Grok', 'Battlemaster', 80, 80, 35, 1048576, 1, 7);
DELETE FROM creature_template_model WHERE CreatureID = 900262;
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900262, 0, 19128, 1, 1);

DELETE FROM battlemaster_entry WHERE entry = 900262;
INSERT INTO battlemaster_entry (entry, bg_template) VALUES (900262, 2);  -- 2 = Warsong Gulch
-- TC: column is 'bgTypeId' not 'bg_template':
--     INSERT INTO battlemaster_entry (entry, bgTypeId) VALUES (900262, 2);

-- ------------------------------------------------------------------
-- STEP C - the scripted-arena queue NPC (entry 900260, gossip only)
--   The Lua (26-pvp-arena-event.lua) does everything else.
-- ------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900260;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, type)
VALUES
  (900260, 'Arena Herald', 'Event Brawl', 80, 80, 35, 1, 1, 7);  -- npcflag 1 = gossip
DELETE FROM creature_template_model WHERE CreatureID = 900260;
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900260, 0, 19129, 1, 1);

-- ==================================================================
--  AFTER running this:
--    .reload creature_template
--    .reload npc_vendor
--    .npc add 900261   (face where you want each NPC; repeat for 900262, 900260)
--    .npc add 900262
--    .npc add 900260
--    set  Rate.Honor = 3  in worldserver.conf, then RESTART worldserver
--    drop 26-pvp-arena-event.lua in lua_scripts/  ->  .reload eluna
--  EXPECTED:
--    * an honorable kill now grants ~3x the honor in the console/.honor
--    * Quartermaster Vex sells the weapon for honor only (no gold)
--    * Warmaster Grok opens the BG window and queues you for WSG
--    * Arena Herald collects 2 players, teleports them to fight, rewards
--      the survivor, sends both home
-- ==================================================================
