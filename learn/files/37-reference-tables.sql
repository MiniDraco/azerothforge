-- =====================================================================
--  WoW 3.3.5a WORLD-DB QUICK-REFERENCE QUERIES
--  AzerothCore (acore_world) / TrinityCore (world).
--  Copy/paste any block into HeidiSQL / MySQL to inspect or template.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Look up a creature and its full display chain
-- ---------------------------------------------------------------------
SELECT entry, name, subname, minlevel, maxlevel, faction, npcflag, rank
FROM   creature_template
WHERE  name LIKE '%Hogger%';

-- AzerothCore stores models in a child table:
SELECT * FROM creature_template_model WHERE CreatureID = 448;   -- Hogger
-- TrinityCore stores them inline:  modelid1..modelid4 on creature_template

-- ---------------------------------------------------------------------
-- 2. Find every spawn of a creature (so you can move/delete them)
-- ---------------------------------------------------------------------
SELECT guid, id1 AS entry, map, position_x, position_y, position_z, spawntimesecs
FROM   creature
WHERE  id1 = 448;          -- AzerothCore uses id1; TrinityCore uses `id`

-- ---------------------------------------------------------------------
-- 3. Item template essentials (the columns you set most)
-- ---------------------------------------------------------------------
SELECT entry, name, class, subclass, displayid, Quality, ItemLevel,
       RequiredLevel, InventoryType, stat_type1, stat_value1,
       dmg_min1, dmg_max1, delay, bonding, SellPrice, BuyPrice
FROM   item_template
WHERE  entry = 49623;      -- Shadowmourne

-- ---------------------------------------------------------------------
-- 4. Vendor inventory (npc_vendor) for an NPC
-- ---------------------------------------------------------------------
SELECT entry AS npc_entry, item, maxcount, incrtime, ExtendedCost
FROM   npc_vendor
WHERE  entry = 6741;       -- example vendor

-- ---------------------------------------------------------------------
-- 5. Loot: link a creature to a loot table, then fill it
-- ---------------------------------------------------------------------
-- creature_template.lootid points at creature_loot_template.Entry
SELECT lootid FROM creature_template WHERE entry = 448;
SELECT Entry, Item, Reference, Chance, MinCount, MaxCount, GroupId
FROM   creature_loot_template
WHERE  Entry = 448;

-- ---------------------------------------------------------------------
-- 6. Quest skeleton (the must-have columns in quest_template)
-- ---------------------------------------------------------------------
SELECT ID, LogTitle, QuestDescription, QuestLevel, MinLevel,
       RewardMoney, RewardXPDifficulty,
       RequiredNpcOrGo1, RequiredNpcOrGoCount1,
       RequiredItemId1, RequiredItemCount1,
       RewardItem1, RewardAmount1
FROM   quest_template
WHERE  ID = 40;
-- Who starts/ends it:
SELECT * FROM creature_queststarter WHERE quest = 40;
SELECT * FROM creature_questender   WHERE quest = 40;

-- ---------------------------------------------------------------------
-- 7. SmartAI: read a creature's script rows
-- ---------------------------------------------------------------------
SELECT entryorguid, event_type, event_param1, action_type,
       action_param1, target_type, comment
FROM   smart_scripts
WHERE  entryorguid = 448 AND source_type = 0   -- 0 = creature
ORDER  BY id;

-- ---------------------------------------------------------------------
-- 8. NPC text / yells (creature_text), driven by SmartAI action TALK
-- ---------------------------------------------------------------------
SELECT CreatureID, GroupID, ID, Text, Type, Language, Probability
FROM   creature_text
WHERE  CreatureID = 448;

-- ---------------------------------------------------------------------
-- 9. Conditions (gate gossip/loot/spells by phase, quest, level...)
-- ---------------------------------------------------------------------
SELECT SourceTypeOrReferenceId, SourceEntry, ElseGroup,
       ConditionTypeOrReference, ConditionValue1, ConditionValue2
FROM   conditions
WHERE  SourceEntry = 448;

-- ---------------------------------------------------------------------
-- 10. Game events (seasonal/recurring spawns)
-- ---------------------------------------------------------------------
SELECT eventEntry, start_time, end_time, occurence, length, description
FROM   game_event;
-- creatures/objects tied to an event:
SELECT * FROM game_event_creature   WHERE eventEntry = 1;
SELECT * FROM game_event_gameobject WHERE eventEntry = 1;

-- ---------------------------------------------------------------------
-- 11. Localization: *_locale tables (e.g. creature_template_locale)
-- ---------------------------------------------------------------------
SELECT entry, locale, name, subname
FROM   creature_template_locale
WHERE  entry = 448;

-- ---------------------------------------------------------------------
-- 12. AUTH DB (acore_auth / auth): accounts + realms
-- ---------------------------------------------------------------------
-- SELECT id, username, gmlevel, last_ip, locked FROM account;
-- SELECT id, name, address, port FROM realmlist;
