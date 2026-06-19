-- ============================================================================
-- 28-item-sets-gems-itemset.sql
-- A complete 2-piece item set with a spell-based set bonus.
-- WoW 3.3.5a (WotLK) - AzerothCore / TrinityCore.
--
-- WHAT THIS DOES
--   * Defines two armor pieces in item_template (a chest + legs).
--   * Points both at a shared ItemSet id (column: itemset).
--   * The actual ItemSet.dbc row (set name + which pieces + which bonus spells
--     at which thresholds) is edited in the DBC, NOT in SQL. See the lesson for
--     the DBC field map. The SQL side only needs item_template.itemset set.
--
-- HOW TO APPLY
--   1. Pick free entry ids (here 700001 / 700002) and a free ItemSet id (1500).
--   2. Edit ItemSet.dbc row 1500: Name, ItemID[0]=700001, ItemID[1]=700002,
--      SetSpellID[0]=<your bonus spell>, SetThreshold[0]=2.
--   3. Ship ItemSet.dbc to BOTH client (Data/patch-?.MPQ) and server (dbc dir).
--   4. Run this SQL on your WORLD database (acore_world / world).
--   5. Restart worldserver (or .reload item_template).
-- ============================================================================

SET @SET_ID    := 1500;     -- must match the ItemSet.dbc row id you edit
SET @CHEST     := 700001;
SET @LEGS      := 700002;

DELETE FROM `item_template` WHERE `entry` IN (@CHEST, @LEGS);

-- Chest piece -----------------------------------------------------------------
INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`Flags`,
   `BuyPrice`,`SellPrice`,`InventoryType`,`AllowableClass`,`AllowableRace`,
   `ItemLevel`,`RequiredLevel`,`bonding`,`Material`,`sheath`,
   `itemset`,                       -- <<< links this item to the set
   `stat_type1`,`stat_value1`,`stat_type2`,`stat_value2`,
   `armor`,`material`)
VALUES
  (@CHEST, 4, 1, 'Cheeky Cuirass of the Bug', 48230, 4, 0,
   90000, 18000, 5, -1, -1,
   80, 70, 1, 1, 0,
   @SET_ID,
   3, 45,    -- stat_type1=3 (Agility) +45   (see stat_type table in lesson)
   7, 60,    -- stat_type2=7 (Stamina)  +60
   1800, 5);

-- Legs piece ------------------------------------------------------------------
INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`Flags`,
   `BuyPrice`,`SellPrice`,`InventoryType`,`AllowableClass`,`AllowableRace`,
   `ItemLevel`,`RequiredLevel`,`bonding`,`Material`,`sheath`,
   `itemset`,
   `stat_type1`,`stat_value1`,`stat_type2`,`stat_value2`,
   `armor`,`material`)
VALUES
  (@LEGS, 4, 1, 'Cheeky Legguards of the Bug', 48231, 4, 0,
   80000, 16000, 7, -1, -1,
   80, 70, 1, 1, 0,
   @SET_ID,
   3, 40,
   7, 55,
   1600, 5);

-- Verify ----------------------------------------------------------------------
-- SELECT entry, name, itemset FROM item_template WHERE itemset = @SET_ID;
--
-- In-game test:
--   .additem 700001
--   .additem 700002
--   Equip both -> tooltip shows "(2) Set: <your bonus>" and the bonus spell
--   aura appears once 2 pieces are worn. Unequip one -> bonus drops.
