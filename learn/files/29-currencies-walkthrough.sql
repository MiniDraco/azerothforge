-- ============================================================================
-- 29-currencies-walkthrough.sql
-- COMPLETE worked example: the "Cheeky Coin" token currency, start to finish.
-- WoW 3.3.5a (build 12340) — AzerothCore / TrinityCore.
-- ----------------------------------------------------------------------------
-- Scenario: a vote/event token called "Cheeky Coin" (item 91000) that drops
-- from a world boss, is sold-back-proof, and buys a cosmetic mount (50 coins)
-- and a transmog tabard (10 coins) from the "Cheeky Quartermaster" (NPC 900401).
--
-- Run the SQL blocks below IN ORDER on the WORLD database (acore_world / world).
-- The DBC step (3) and the conf step are NOT SQL — see the inline notes.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- STEP 1 — Mint the token item (SellPrice = 0 is the whole point).
-- ---------------------------------------------------------------------------
DELETE FROM `item_template` WHERE `entry` = 91000;
INSERT INTO `item_template`
( `entry`, `class`, `subclass`, `name`,        `displayid`, `Quality`, `Flags`, `BuyCount`, `BuyPrice`, `SellPrice`, `InventoryType`, `Material`, `stackable`, `MaxCount`, `bonding`, `Description` )
VALUES
( 91000,   0,       0,         'Cheeky Coin', 6639,        4,         0,       1,          0,          0,           0,               1,          1000,        0,          1,        'Spend it at the Cheeky Quartermaster.' );
-- bonding=1 (BoP) so it cannot be traded/AHed/duped between accounts.

-- ---------------------------------------------------------------------------
-- STEP 2 — The quartermaster NPC (npcflag 128 = VENDOR).
-- ---------------------------------------------------------------------------
DELETE FROM `creature_template` WHERE `entry` = 900401;
INSERT INTO `creature_template`
( `entry`, `modelid1`, `name`,                 `subname`,      `minlevel`, `maxlevel`, `faction`, `npcflag`, `unit_class`, `type`, `AIName` )
VALUES
( 900401,  2393,       'Cheeky Quartermaster', 'Token Vendor', 80,         80,         35,        128,       1,            7,      '' );
-- Spawn it in-game where you stand:   .npc add 900401

-- ---------------------------------------------------------------------------
-- STEP 3 — (NOT SQL) Add ItemExtendedCost.dbc rows on BOTH client patch + server dbc/:
--   Row 5000 = 50 x item 91000     (the mount price)
--   Row 5004 = 10 x item 91000     (the tabard price)
-- See 29-currencies-extendedcost.txt for the exact column values and editing steps.
-- After editing, RESTART worldserver (DBC is read once at startup, not on reload).
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- STEP 4 — Stock the vendor. ExtendedCost is the FK into ItemExtendedCost.dbc.
--   49284 = Reins of the Argent Hippogryph (example mount). Use your own item id.
--   38312 = Tabard of the Argent Crusade (example transmog tabard).
-- ---------------------------------------------------------------------------
DELETE FROM `npc_vendor` WHERE `entry` = 900401;
INSERT INTO `npc_vendor` (`entry`, `slot`, `item`, `maxcount`, `incrtime`, `ExtendedCost`) VALUES
( 900401, 0, 49284, 1, 0, 5000 ),   -- mount: 50 Cheeky Coins, stock 1 (unique feel)
( 900401, 1, 38312, 0, 0, 5004 );   -- tabard: 10 Cheeky Coins, unlimited

-- ---------------------------------------------------------------------------
-- STEP 5 — The faucet: drop 5 coins from a world boss (creature 900500 here).
--   reference=0, item-style row. Chance 100 = guaranteed; tune DOWN for rarity.
--   GroupId/MinCount/MaxCount give a fixed 5-coin drop.
-- ---------------------------------------------------------------------------
DELETE FROM `creature_loot_template` WHERE `Entry` = 900500 AND `Item` = 91000;
INSERT INTO `creature_loot_template`
(`Entry`, `Item`, `Reference`, `Chance`, `QuestRequired`, `LootMode`, `GroupId`, `MinCount`, `MaxCount`) VALUES
( 900500, 91000,  0,           100,      0,               1,          0,        5,          5 );

-- ---------------------------------------------------------------------------
-- EXPECTED IN-GAME RESULT
-- ---------------------------------------------------------------------------
--  - Kill creature 900500  -> loot 5 Cheeky Coins into your bag.
--  - .additem 91000 60     -> (GM) top up to 60 for testing.
--  - Open the Cheeky Quartermaster: mount shows "50 [coin icon]", tabard "10".
--  - Buy the mount -> 50 coins removed, mount learned. Buy tabard -> 10 removed.
--  - Try to vendor a coin to a normal merchant -> NO sell price (SellPrice=0). Good.
-- ============================================================================
