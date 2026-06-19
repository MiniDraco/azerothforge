-- ===========================================================================
-- 07 Vendors, Trainers & Loot — COMPLETE WORKED EXAMPLE
-- "The Sentinel Quartermaster": one NPC that is a gossip + vendor + repair,
-- sells gold gear AND token gear, plus a custom mob that drops the token.
--
-- Scenario:
--   * Mob 900100 (Dire Wolf from lesson 04) drops a custom token item.
--   * NPC 900250 (the Quartermaster) sells the custom Blade (90000) for tokens.
--   * Player kills wolves -> collects tokens -> buys the Blade.
--
-- Cores: written for AzerothCore 3.3.5 / modern TrinityCore (3-table trainer
--        system, `npc_vendor`, `creature_loot_template`). TC column notes inline.
-- Re-runnable: every block is DELETE-then-INSERT so you can paste it twice.
-- Reload after running:  .reload creature_template
--                        .reload npc_vendor
--                        .reload creature_loot_template
-- (ExtendedCost is NOT used here on purpose so NO client patch is needed.)
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- STEP 1 — Create the token item (a normal item, used as currency).
-- We reuse a safe custom id range (90xxx). Make it BIND on pickup so it can't
-- be traded/AHed, soulbound = a true "earned" currency. BuyPrice/SellPrice 0
-- so nobody can buy/vendor it for gold.
-- ---------------------------------------------------------------------------
DELETE FROM item_template WHERE entry = 90050;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags, BuyCount,
   BuyPrice, SellPrice, InventoryType, stackable, MaxCount, bonding, Material,
   sheath, VerifiedBuild)
VALUES
  (90050, 12, 0, 'Sentinel War Token', 6149, 4, 0, 1,
   0, 0, 0, 1000, 0, 1, 0,
   0, 12340);
-- class 12 = Quest/Token category; Quality 4 = epic purple; stackable 1000.

-- ---------------------------------------------------------------------------
-- STEP 2 — Make the wolf (900100) drop 1 token, 100% of the time.
-- Convention: lootid = entry. Point the creature at its loot table, then fill.
-- ---------------------------------------------------------------------------
UPDATE creature_template SET lootid = 900100 WHERE entry = 900100;

DELETE FROM creature_loot_template WHERE entry = 900100 AND item = 90050;
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount)
VALUES
  (900100, 90050, 0, 100, 0, 1, 0, 1, 1);   -- always drops exactly 1 War Token

-- ---------------------------------------------------------------------------
-- STEP 3 — Set the Blade's price to ZERO gold so the token cost isn't doubled.
-- With ExtendedCost, a non-zero BuyPrice charges BOTH gold and tokens.
-- ---------------------------------------------------------------------------
UPDATE item_template SET BuyPrice = 0 WHERE entry = 90000;

-- ---------------------------------------------------------------------------
-- STEP 4 — Define the ExtendedCost (token price).
-- We need a DB-only path that needs no client patch IF we reuse a stock row.
-- But "5 of OUR custom token 90050" is not in stock ItemExtendedCost.dbc, so
-- we DO add a custom row. (If you only want stock emblems, skip this and use a
-- stock ID instead.) The .dbc edit happens in WDBX Editor + an MPQ patch:
--
--   ItemExtendedCost.dbc  ->  new row:
--     ID                   = 9001
--     HonorPoints          = 0
--     ArenaPoints          = 0
--     RequiredArenaSlot    = 0
--     RequiredItem1        = 90050   (our War Token)
--     RequiredItem2..5     = 0
--     RequiredPersonalArenaRating = 0
--     RequiredItemCount1   = 5       (costs 5 tokens)
--     RequiredItemCount2..5 = 0
--     ItemPurchaseGroup    = 0
--
-- Pack the edited .dbc into patch-MOD.MPQ, distribute, restart the client.
-- The SERVER also reads ItemExtendedCost via its dbc cache, so the server
-- needs the same .dbc in its data/dbc folder (or a DB override on TC builds
-- that load it from DB). See note at bottom.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- STEP 5 — Flag the Quartermaster and stock his shop.
-- npcflag = gossip(1) + vendor(128) + repair(4096) = 4225.
-- ---------------------------------------------------------------------------
UPDATE creature_template
  SET npcflag = 4225           -- 1 + 128 + 4096
  WHERE entry = 900250;

DELETE FROM npc_vendor WHERE entry = 900250;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900250, 0, 90000, 0, 0, 9001),   -- the Blade, costs 5 War Tokens (custom cost 9001)
  (900250, 1, 6948,  0, 0, 0),      -- Hearthstone, plain gold
  (900250, 2, 4500,  3, 7200, 0);   -- limited stock: 3, +1 every 2 hours, gold
-- TrinityCore note: same table, same columns. If your TC build has the
-- VerifiedBuild column on npc_vendor, it is optional and may be left out.

-- ---------------------------------------------------------------------------
-- RESULT IN GAME (after reloads + client restart for the .dbc):
--   1. Right-click the wolf's corpse -> loot a "Sentinel War Token".
--   2. Kill 5 wolves -> 5 tokens in your bag.
--   3. Right-click the Quartermaster -> gossip menu appears (because of flag 1).
--   4. Pick "Browse goods" -> buy window: the Blade shows a token icon (5).
--   5. Buy it -> 5 tokens consumed, no gold charged, Blade in your bag.
--   6. The repair button (anvil) is present because of flag 4096.
-- ===========================================================================

-- OPTIONAL — verify your work straight from SQL before logging in:
-- SELECT entry, npcflag, lootid FROM creature_template WHERE entry IN (900100,900250);
-- SELECT * FROM npc_vendor WHERE entry = 900250;
-- SELECT * FROM creature_loot_template WHERE entry = 900100;
