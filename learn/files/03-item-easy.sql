-- =============================================================================
-- 03-item-easy.sql  —  WoW-ModKit Lesson 03, Pass A ("the easy win")
-- =============================================================================
-- A fully custom, named, epic 1H sword that REUSES an existing item's art.
-- No client edits, no DBC, no MPQ, no restart — pure SQL.
--
-- How it works:
--   item_template carries the name + stats + a `displayid`.
--   We borrow displayid 31779 (an existing 1H sword model), so the item
--   shows up with that look automatically.
--
-- HOW TO APPLY:
--   1. Run this file against your WORLD database:
--        AzerothCore : acore_world
--        TrinityCore : world  (sometimes tc_world)
--      e.g.  mysql -u <user> -p acore_world < 03-item-easy.sql
--   2. Reload the table (server console or in-game GM):
--        .reload item_template
--   3. Add it to your bag:
--        .additem 90000
--
-- Key columns:
--   class/subclass 2/7 = weapon / 1H sword
--   Quality 4          = epic (purple)
--   displayid 31779    = the borrowed look
--   stat_type ids: 3=Agility, 4=Strength, 5=Intellect, 6=Spirit, 7=Stamina
--   (full list: https://www.azerothcore.org/wiki/item_template )
-- =============================================================================

DELETE FROM item_template WHERE entry = 90000;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType, ItemLevel,
   RequiredLevel, stackable, bonding, Material, sheath,
   dmg_min1, dmg_max1, dmg_type1, delay,
   stat_type1, stat_value1, stat_type2, stat_value2)
VALUES
  (90000, 2, 7, 'Blade of the Cheeky Bugger', 31779, 4, 21, 80,
   1, 1, 1, 1, 3,
   120, 220, 0, 1800,
   3, 40, 7, 60);     -- +40 Agility, +60 Stamina
