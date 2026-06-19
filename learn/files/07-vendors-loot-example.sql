-- ==================================================================
--  EXAMPLE - Vendors, Trainers & Loot
--  Course: WoW 3.3.5a ModKit - Lesson 07
--  Run against the WORLD database (AzerothCore: acore_world,
--  TrinityCore: world). Differences are noted inline.
--
--  This file is safe to re-run: every section DELETEs its own rows
--  first, so applying it twice will not create duplicates.
--
--  APPLY:
--    1) import this file into the world DB, OR drop it in your
--       module's data/sql/db-world/ and re-run the importer
--    2) in the worldserver console / in-game as GM:
--         .reload npc_vendor
--         .reload trainer            (AC) / .reload trainer_spell (TC)
--         .reload creature_loot_template
--         .reload reference_loot_template
--       (ExtendedCost / DBC changes need a CLIENT patch + restart)
--
--  Entry IDs used here (900xxx) assume earlier lessons:
--    900100 = Cheeky Dire Wolf (Lesson 04)
--    900200 = our vendor NPC,  900201 = our trainer NPC
--    90000  = custom Blade item (Lesson 03)
-- ==================================================================


-- ==================================================================
--  1) VENDOR  -  a shop NPC
-- ==================================================================
-- Make the creature a vendor (128) AND let it gossip (1) so right-click
-- opens a menu instead of insta-opening the shop. Flags ADD together:
--   1 (gossip) + 128 (vendor) = 129
UPDATE creature_template SET npcflag = 129 WHERE entry = 900200;

DELETE FROM npc_vendor WHERE entry = 900200;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900200, 0, 90000, 0,  0,    0),   -- our custom Blade, unlimited, plain gold
  (900200, 1, 6948,  0,  0,    0),   -- Hearthstone, unlimited
  (900200, 2, 4500,  5,  3600, 0),   -- limited: 5 in stock, +1 every 3600s (1h)
  (900200, 3, 90000, 0,  0,    367); -- same Blade, but bought with ExtendedCost 367 (see below)


-- ==================================================================
--  2) EXTENDED COST  -  pay with honor / arena / tokens, not gold
-- ==================================================================
-- ExtendedCost values point at ItemExtendedCost.dbc rows. The .dbc is
-- CLIENT-SIDE, so a custom cost must be added to the dbc inside your
-- MPQ patch (WDBX Editor) AND restarted. Stock 3.3.5 rows already exist
-- (e.g. PvP gear). Columns of an ItemExtendedCost.dbc row:
--   ID, HonorPoints, ArenaPoints, ArenaBracket,
--   RequiredItem[1..5], RequiredItemCount[1..5],
--   RequiredPersonalArenaRating, ItemPurchaseGroup
-- Example custom row 367: "costs 1000 honor + 5x Emblem of Frost (47241)"
--   ID=367  HonorPoints=1000  RequiredItem1=47241  RequiredItemCount1=5
-- The npc_vendor row above (slot 3) references it via ExtendedCost=367.


-- ==================================================================
--  3) TRAINER  -  teach spells / abilities
-- ==================================================================
-- npcflag: 16 (trainer) + 1 (gossip) = 17.  trainer_type:
--   0 = class, 1 = mounts, 2 = tradeskills, 3 = pets
UPDATE creature_template SET npcflag = 17, trainer_type = 0 WHERE entry = 900201;

-- ---- AzerothCore / modern TrinityCore (trainer + trainer_spell) ----
DELETE FROM trainer WHERE Id = 90021;
INSERT INTO trainer (Id, Type, Greeting) VALUES
  (90021, 0, 'What would you learn, $C?');

DELETE FROM trainer_spell WHERE TrainerId = 90021;
INSERT INTO trainer_spell (TrainerId, SpellId, MoneyCost, ReqSkillLine, ReqSkillRank, ReqLevel) VALUES
  (90021, 133,  100,    0,   0, 1),   -- Fireball (Rank 1)   1 silver, level 1
  (90021, 145,  500,    0,   0, 4),   -- Fireball (Rank 2)   5 silver, level 4
  (90021, 2018, 100,  164,  50, 5);   -- Blacksmithing: needs skill 164 (BS) >= 50

-- link the NPC to the trainer list
DELETE FROM creature_default_trainer WHERE CreatureId = 900201;
INSERT INTO creature_default_trainer (CreatureId, TrainerId) VALUES (900201, 90021);

-- ---- Older TrinityCore (npc_trainer) - use INSTEAD of the above ----
-- DELETE FROM npc_trainer WHERE entry = 900201;
-- INSERT INTO npc_trainer (entry, spell, money, reqskill, reqskillvalue, reqlevel) VALUES
--   (900201, 133, 100, 0, 0, 1);


-- ==================================================================
--  4) CREATURE LOOT  -  make a mob drop things
-- ==================================================================
UPDATE creature_template SET lootid = 900100 WHERE entry = 900100;

DELETE FROM creature_loot_template WHERE entry = 900100;
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  -- always-drop tradegood, 1-3 of them
  (900100, 33820, 0, 100, 0, 1, 0, 1, 3),
  -- 15% chance at our custom Blade
  (900100, 90000, 0, 15,  0, 1, 0, 1, 1),
  -- quest item: only players ON the quest see/roll it
  (900100, 44663, 0, 100, 1, 1, 0, 1, 1),
  -- ONE-OF-N group: items sharing GroupId 1 roll against each other.
  -- Chance 0 inside a group = "share the leftover chance equally".
  (900100, 40207, 0, 40, 0, 1, 1, 1, 1),  -- 40% -> this ring
  (900100, 40256, 0, 40, 0, 1, 1, 1, 1),  -- 40% -> this cloak
  (900100, 40346, 0, 0,  0, 1, 1, 1, 1),  -- remaining 20% -> this gem
  -- pull a whole shared table in (see section 5)
  (900100, 0, 34277, 100, 0, 1, 0, 1, 1);


-- ==================================================================
--  5) REFERENCE LOOT  -  one shared table reused by many NPCs
-- ==================================================================
-- A reference table has the SAME columns; you point at it from any
-- *_loot_template by putting its id in the Reference column and item=0.
DELETE FROM reference_loot_template WHERE entry = 34277;
INSERT INTO reference_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (34277, 21877, 0, 25, 0, 1, 0, 1, 2),   -- Netherweave Cloth
  (34277, 23572, 0, 5,  0, 1, 0, 1, 1);   -- Primal Nether


-- ==================================================================
--  6) PICKPOCKET & SKINNING LOOT (rogues / skinners)
-- ==================================================================
UPDATE creature_template
  SET pickpocketloot = 900100, skinloot = 900101, SkinningLootId = 900101
  WHERE entry = 900100;   -- AC uses skinloot; some TC builds: SkinLootId

DELETE FROM pickpocketing_loot_template WHERE entry = 900100;
INSERT INTO pickpocketing_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900100, 4304, 0, 80, 0, 1, 0, 1, 5),   -- Thick Leather (pickpocketed)
  (900100, 5976, 0, 20, 0, 1, 0, 1, 1);   -- a small money/junk item

DELETE FROM skinning_loot_template WHERE entry = 900101;
INSERT INTO skinning_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900101, 33568, 0, 90, 0, 1, 0, 1, 4),  -- Borean Leather (skinned)
  (900101, 38425, 0, 8,  0, 1, 0, 1, 1);  -- Heavy Borean Leather


-- ==================================================================
--  7) GAMEOBJECT LOOT (chests) & ITEM LOOT (lockboxes)
-- ==================================================================
-- A chest gameobject_template (type 3) carries its loot id in data1.
-- Here we just fill the loot table (entry must match that data1 value).
DELETE FROM gameobject_loot_template WHERE entry = 900300;
INSERT INTO gameobject_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900300, 90000, 0, 100, 0, 1, 0, 1, 1),  -- chest always contains our Blade
  (900300, 0,  34277, 100, 0, 1, 0, 1, 1); -- + the shared reference table

-- A lockbox item: item_template.lockid points to a Lock.dbc row; when
-- opened, the item's loot comes from item_loot_template keyed by the
-- ITEM entry. Here item 90000 yields gold + cloth when opened.
DELETE FROM item_loot_template WHERE entry = 90000;
INSERT INTO item_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (90000, 21877, 0, 100, 0, 1, 0, 2, 4);   -- opening it gives 2-4 Netherweave Cloth

-- ==================================================================
--  END
-- ==================================================================
