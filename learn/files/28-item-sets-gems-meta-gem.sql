-- ============================================================================
-- 28-item-sets-gems-meta-gem.sql
-- A META gem item. Meta gems are special: they only fit a META socket (color
-- value 1), and their bonus only ACTIVATES when the rest of the item's gems
-- satisfy a color requirement (e.g. "requires more red than blue gems").
-- That requirement lives in SpellItemEnchantmentCondition.dbc, referenced by
-- the SpellItemEnchantment.Condition_Id of the meta gem's enchant.
-- WoW 3.3.5a (WotLK) - AzerothCore / TrinityCore.
--
-- THE FULL META CHAIN
--   item_template (class=3, subclass=6 META, GemProperties=<g>)
--     -> GemProperties.dbc <g> (Type=1 META, Enchant_Id=<e>)
--          -> SpellItemEnchantment.dbc <e> (Effect, Condition_Id=<c>)
--               -> SpellItemEnchantmentCondition.dbc <c> (the color rule)
--
-- HOW TO APPLY
--   1. SpellItemEnchantmentCondition.dbc: row 90 -> "requires >= 1 red AND
--      >= 1 blue" (see field map in 28-item-sets-gems-dbc-fields.txt).
--   2. SpellItemEnchantment.dbc: row 4200 -> Effect[0]=5 stat,
--      EffectArg[0]=19 (crit), EffectPointsMin[0]=21, Condition_Id=90.
--   3. GemProperties.dbc: row 3200 -> Enchant_Id=4200, Type=1 (META).
--   4. Run this SQL (GemProperties=3200), ship DBCs, .reload item_template.
-- ============================================================================

SET @META := 700030;
SET @GEMPROPS := 3200;

DELETE FROM `item_template` WHERE `entry` = @META;

INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`Flags`,
   `BuyPrice`,`SellPrice`,`InventoryType`,`AllowableClass`,`AllowableRace`,
   `ItemLevel`,`RequiredLevel`,`bonding`,`Material`,
   `GemProperties`,
   `stackable`,`maxcount`)
VALUES
  (@META, 3, 6, 'Cheeky Chaotic Bugskull', 41285, 4, 0,
   200000, 40000, 0, -1, -1,
   80, 0, 0, 1,
   @GEMPROPS,
   10, 0);

-- Verify ----------------------------------------------------------------------
-- The meta gem only fits a socketColor=1 (META) hole. Its crit bonus is grey/
-- inactive in the tooltip until the item's other gems meet the condition
-- (>=1 red AND >=1 blue), then it turns active. Test with item 700010 which
-- has META + RED + BLUE sockets - socket a red + blue gem to activate it.
