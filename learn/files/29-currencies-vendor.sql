-- ============================================================================
-- 29-currencies-vendor.sql
-- Attach goods to the Cheeky Quartermaster (900401) priced in Cheeky Coins.
-- Requires: 29-currencies-token-item.sql applied, AND an ItemExtendedCost.dbc
-- row 5000 = "50x item 91000" present on BOTH client and server
-- (see 29-currencies-extendedcost.txt).
--
-- Apply to the WORLD database. Then in-game: .npc reload 900401  (or restart).
-- ============================================================================

-- npc_vendor columns:
--   entry        creature_template.entry of the vendor (900401)
--   slot         display order (0,1,2... ; 0 = let server order)
--   item         item_template.entry being SOLD
--   maxcount     stock limit (0 = unlimited)
--   incrtime     seconds to restock 1 unit when maxcount>0 (0 = no restock timer)
--   ExtendedCost ItemExtendedCost.dbc row id -> the non-gold price (0 = gold only)
--   VerifiedBuild keep at 0 for custom rows

DELETE FROM `npc_vendor` WHERE `entry` = 900401;
INSERT INTO `npc_vendor` (`entry`, `slot`, `item`, `maxcount`, `incrtime`, `ExtendedCost`, `VerifiedBuild`) VALUES
(900401, 0, 49623, 0, 0, 5000, 0),   -- Shadowmourne (item 49623) for 50 Cheeky Coins (row 5000)
(900401, 1, 50818, 0, 0, 5000, 0),   -- another reward item, same 50-coin price
(900401, 2, 32458, 1, 0, 5000, 0);   -- Ashes of Al'ar mount: stock 1, no restock, 50 coins

-- TIP: a single ExtendedCost row can be reused by many items (all "50 coins").
-- For different prices, make more DBC rows (5001 = 100 coins, etc.) and point
-- the relevant npc_vendor.ExtendedCost at them.

-- TIP: to ALSO charge gold on top of the token, set BuyPrice on item_template.
-- ExtendedCost (tokens/honor) and BuyPrice (gold) stack on the same purchase.
