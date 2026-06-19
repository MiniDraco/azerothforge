-- ============================================================================
-- 28-item-sets-gems-socketed-item.sql
-- An armor piece with three sockets + a socket bonus.
-- WoW 3.3.5a (WotLK) - AzerothCore / TrinityCore.
--
-- SOCKET COLOR VALUES (item_template.socketColor_1..3)
--   0 = no socket
--   1 = META   (only meta gems fit; one per item, helm/etc.)
--   2 = RED
--   4 = YELLOW
--   8 = BLUE
--   (red gems also fit any color; orange = red+yellow, etc. - matching rules
--    are handled by GemProperties.Type, see lesson.)
--
-- socketBonus = a SpellItemEnchantment.dbc id, granted ONLY if every socket is
--   filled with a gem whose color matches that socket's color.
--
-- HOW TO APPLY
--   1. Run on the WORLD database.
--   2. Make sure socketBonus (here 4000) is a real SpellItemEnchantment.dbc row.
--   3. .reload item_template (or restart). .additem 700010 and inspect sockets.
-- ============================================================================

SET @ITEM := 700010;
SET @SOCKET_BONUS_ENCHANT := 4000;   -- a SpellItemEnchantment.dbc id

DELETE FROM `item_template` WHERE `entry` = @ITEM;

INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`Flags`,
   `BuyPrice`,`SellPrice`,`InventoryType`,`AllowableClass`,`AllowableRace`,
   `ItemLevel`,`RequiredLevel`,`bonding`,
   `socketColor_1`,`socketContent_1`,
   `socketColor_2`,`socketContent_2`,
   `socketColor_3`,`socketContent_3`,
   `socketBonus`,                    -- <<< enchant id applied if all match
   `stat_type1`,`stat_value1`,
   `armor`,`material`,`sheath`)
VALUES
  (@ITEM, 4, 4, 'Prismatic Bugplate Helm', 48232, 4, 0,
   120000, 24000, 1, -1, -1,
   80, 70, 1,
   1, 1,        -- socket 1 = META
   2, 1,        -- socket 2 = RED
   8, 1,        -- socket 3 = BLUE
   @SOCKET_BONUS_ENCHANT,
   3, 50,       -- +50 Agility base
   2400, 5, 0);

-- Verify ----------------------------------------------------------------------
-- SELECT entry,name,socketColor_1,socketColor_2,socketColor_3,socketBonus
--   FROM item_template WHERE entry = 700010;
--
-- In-game:
--   .additem 700010
--   Hover -> tooltip shows 3 socket squares + "Socket Bonus: <enchant>".
--   Socket matching-color gems in all three -> the socket bonus lights up.
