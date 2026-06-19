-- ============================================================================
-- 29-currencies-token-item.sql
-- A complete "token item" custom currency for WoW 3.3.5a (AzerothCore / TrinityCore)
-- ----------------------------------------------------------------------------
-- Path A from the lesson: the cleanest, no-core-change custom currency is just
-- an item_template that you treat as money. Players hold a stack of it in their
-- bags; vendors charge it via ItemExtendedCost.dbc (see 29-currencies-extendedcost.txt).
--
-- Apply to the WORLD database (acore_world / world).
-- entry 91000 is in the custom range (>= 90000). Pick a free id on YOUR server.
-- ============================================================================

DELETE FROM `item_template` WHERE `entry` = 91000;
INSERT INTO `item_template`
( `entry`, `class`, `subclass`, `name`,            `displayid`, `Quality`, `Flags`, `BuyCount`, `BuyPrice`, `SellPrice`, `InventoryType`, `Material`, `stackable`, `MaxCount`, `bonding`, `Description` )
VALUES
( 91000,   0,       0,         'Cheeky Coin',       6639,        4,         0,       1,          0,          0,           0,               1,          1000,        0,          0,        'A shiny token. Spend it at the Cheeky Quartermaster.' );

-- Field notes (the ones that MATTER for a currency token):
--   class=0, subclass=0  -> "Consumable / Trade Goods" generic; it just sits in bags.
--   Quality=4 (purple)   -> cosmetic; pick any 0-7 (0 grey ... 6 artifact).
--   displayid=6639       -> a coin-pile icon model. Browse displayids in DBC/wow.tools.
--   BuyPrice=0, SellPrice=0 -> CRITICAL: 0 sell so players cannot vendor it for gold.
--   stackable=1000       -> how many fit in one bag slot. Tune to your max balance.
--   MaxCount=0           -> 0 = unlimited total owned. Set e.g. 50000 to cap a wallet.
--   bonding=1            -> set to 1 (Bind on Pickup) if the token must NOT be tradable.
--   Flags=...            -> add 4096 (CONJURED) if you want it to vanish on logout (rare).

-- ----------------------------------------------------------------------------
-- OPTIONAL: a quartermaster NPC that EARNS you nothing but SHOWS the token off.
-- A real vendor that sells gear FOR this token lives in the ExtendedCost file.
-- ----------------------------------------------------------------------------
DELETE FROM `creature_template` WHERE `entry` = 900401;
INSERT INTO `creature_template`
( `entry`, `modelid1`, `name`,                  `subname`,        `minlevel`, `maxlevel`, `faction`, `npcflag`, `unit_class`, `unit_flags`, `type`, `AIName` )
VALUES
( 900401,  2393,       'Cheeky Quartermaster',  'Token Vendor',   80,         80,         35,        128,       1,            0,            7,      '' );
-- npcflag 128 = VENDOR. faction 35 = friendly to everyone. type 7 = humanoid.

-- Spawn it where you stand with:  .npc add 900401   (in-game GM command)
-- Then attach goods in 29-currencies-extendedcost.txt + 29-currencies-vendor.sql.
