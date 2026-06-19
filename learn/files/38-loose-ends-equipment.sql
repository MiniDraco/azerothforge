-- =====================================================================
-- 38-loose-ends-equipment.sql
-- Make an NPC visibly WIELD weapons/shields/ranged.
-- =====================================================================
--
-- creature_equip_template stores up to three displayed items:
--   ItemID1 = main hand   ItemID2 = off hand   ItemID3 = ranged/relic
-- These are ITEM ENTRIES from item_template; the NPC shows their 3D model.
-- They are cosmetic only — they do NOT change the NPC's damage.
--
-- A creature picks its set by (CreatureID, ID). ID lets ONE creature have
-- several alternate sets (e.g. swap weapons mid-fight via SmartAI 78
-- SMART_ACTION_SET_EQUIPMENT, or randomly on spawn).

-- ---------------------------------------------------------------------
-- Set 1: sword + shield. Set 2: a two-hander (mainhand only).
-- ---------------------------------------------------------------------
DELETE FROM creature_equip_template WHERE CreatureID = 900100;
INSERT INTO creature_equip_template
  (CreatureID, ID, ItemID1, ItemID2, ItemID3, VerifiedBuild) VALUES
  (900100, 1, 90000,  2362, 0, 12340),   -- set 1: custom Blade + a basic shield
  (900100, 2, 47156,     0, 0, 12340);   -- set 2: a big 2H (Shadowmourne style)
-- 90000 = our custom item from Lesson 03. 2362 = "Worn Wooden Shield".

-- ---------------------------------------------------------------------
-- Tell the creature which set to use by default.
-- equipment_id = 1 -> uses (CreatureID, ID=1) above.
-- equipment_id = 0 -> unarmed. equipment_id = -1 -> RANDOM among its sets.
-- ---------------------------------------------------------------------
UPDATE creature_template SET equipment_id = 1 WHERE entry = 900100;

-- Per-SPAWN override: an individual creature row can force a set with the
-- `equipment_id` column in the `creature` table (handy for "this one guard
-- holds a banner"). 0 = use template default.
-- UPDATE creature SET equipment_id = 2 WHERE guid = 12345;

-- TIP: any item with a 3D model works. Quest items, food, fishing poles,
-- torches, even custom-art items (Lesson 03) all display. Use a torch
-- (entry 6478) for a night-watch guard, a fishing pole (6256) for a docks NPC.
