-- ============================================================================
-- 28-item-sets-gems-gem.sql
-- A custom cuttable gem item. The STATS the gem grants live in
-- GemProperties.dbc -> SpellItemEnchantment.dbc (edited in DBC, not SQL).
-- This SQL only creates the GEM ITEM that the player sockets.
-- WoW 3.3.5a (WotLK) - AzerothCore / TrinityCore.
--
-- THE CHAIN (see hero diagram in the lesson)
--   item_template (class=3 GEM, GemProperties=<id>)
--        -> GemProperties.dbc row <id> (Type=color, Enchant_Id=<ench>)
--             -> SpellItemEnchantment.dbc <ench> (the actual +stats)
--
-- item_template fields that matter for a gem:
--   class = 3 (Gem)
--   subclass: 0=Red 1=Blue 2=Yellow 3=Purple 4=Green 5=Orange
--             6=Meta 7=Simple 8=Prismatic
--   GemProperties = the GemProperties.dbc row id (the link to the enchant)
--
-- HOW TO APPLY
--   1. Edit SpellItemEnchantment.dbc: new row 4100 -> Effect[0]=5 (stat),
--      EffectArg[0]=3 (Agility), EffectPointsMin[0]=20  ("+20 Agility").
--   2. Edit GemProperties.dbc: new row 3100 -> Enchant_Id=4100, Type=2 (RED).
--   3. Ship both DBCs to client + server.
--   4. Run this SQL on the WORLD database, set GemProperties = 3100.
--   5. .reload item_template. .additem 700020 and socket it into a red socket.
-- ============================================================================

SET @GEM := 700020;
SET @GEMPROPS := 3100;     -- must match the GemProperties.dbc row id

DELETE FROM `item_template` WHERE `entry` = @GEM;

INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`Flags`,
   `BuyPrice`,`SellPrice`,`InventoryType`,`AllowableClass`,`AllowableRace`,
   `ItemLevel`,`RequiredLevel`,`bonding`,`Material`,
   `GemProperties`,            -- <<< the link into GemProperties.dbc
   `stackable`,`maxcount`)
VALUES
  (@GEM, 3, 0, 'Cheeky Bold Bugstone', 32856, 4, 0,
   50000, 10000, 0, -1, -1,
   80, 0, 0, 1,
   @GEMPROPS,
   10, 0);

-- Verify ----------------------------------------------------------------------
-- SELECT entry,name,class,subclass,GemProperties FROM item_template
--   WHERE entry = 700020;
-- In-game: .additem 700020 -> tooltip should read the enchant from the DBC
--   (e.g. "+20 Agility"). Socket it into the red socket of item 700010.
