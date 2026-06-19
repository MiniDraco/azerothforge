-- ============================================================================
--  37-reference  WORKED EXAMPLE
--  "Quartermaster Brann" — a vendor + questgiver NPC, custom giant scale,
--  sells a custom tabard, greets players via Eluna.
--
--  Core: AzerothCore (acore_world). TrinityCore differences flagged inline.
--  Custom id range (above retail max ~60000):
--      creature entry  = 100050
--      item entry      = 100060
--      quest (assumed) = 100070   (create separately, see 06-story)
--
--  Apply: run this file against the WORLD db, then in-game:
--      .reload item_template
--      .reload creature_template
--      .reload npc_vendor
--      .reload creature_queststarter
--      .reload creature_questender
--      .reload eluna           (after dropping brann.lua in lua_scripts/)
--      .gps                    (get coords)
--      .npc add 100050         (spawn, auto-saved)
--  Verify: NPC at 2.0 scale with BOTH vendor (coin) and quest (!) icons,
--          greets you by name, sells the tabard for 5 gold.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) The item the vendor sells: a tabard (class 4 armor, subclass 0 misc,
--    InventoryType 19 tabard, Quality 4 epic). Prices are in COPPER.
--    BuyPrice 50000 = 5 gold, SellPrice 2500 = 25 silver.
--    displayid 41512 is a stock tabard look — works for all clients, no MPQ.
-- ----------------------------------------------------------------------------
DELETE FROM item_template WHERE entry = 100060;
INSERT INTO item_template
    (entry, class, subclass, name, displayid, Quality, InventoryType,
     ItemLevel, Material, SellPrice, BuyPrice, bonding)
VALUES
    (100060, 4, 0, 'Tabard of the Modkit', 41512, 4, 19, 80, 8, 2500, 50000, 2);
-- bonding 2 = Bind on Equip.  TC: identical table/columns.

-- ----------------------------------------------------------------------------
-- 2) The creature template.
--    npcflag 130 = vendor (128) + questgiver (2)   << bitmask: you ADD them
--    faction 35  = friendly to everyone
--    AIName ''   = no SmartAI (gossip handled by Eluna below)
-- ----------------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 100050;
INSERT INTO creature_template
    (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, AIName)
VALUES
    (100050, 'Quartermaster Brann', 'Modkit Supplies', 80, 80, 35, 130, 1, '');

-- ----------------------------------------------------------------------------
-- 3) Model + scale.
--    AzerothCore: model lives in the child table creature_template_model.
--    DisplayScale 2.0 = giant.  CreatureDisplayID 6373 is a stock human male.
-- ----------------------------------------------------------------------------
DELETE FROM creature_template_model WHERE CreatureID = 100050;
INSERT INTO creature_template_model
    (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES
    (100050, 0, 6373, 2.0, 1);

-- >>> TRINITYCORE INSTEAD: there is NO creature_template_model child table.
--     Remove the INSERT above and put the model + scale inline on the template:
--     UPDATE creature_template SET modelid1 = 6373, scale = 2.0 WHERE entry = 100050;

-- ----------------------------------------------------------------------------
-- 4) Stock the vendor.
--    maxcount 0   = unlimited stock
--    incrtime 0   = no restock timer
--    ExtendedCost 0 = pure gold (no honor/arena/token cost)
-- ----------------------------------------------------------------------------
DELETE FROM npc_vendor WHERE entry = 100050 AND item = 100060;
INSERT INTO npc_vendor
    (entry, item, maxcount, incrtime, ExtendedCost)
VALUES
    (100050, 100060, 0, 0, 0);
-- TC: same npc_vendor table and columns.

-- ----------------------------------------------------------------------------
-- 5) Quest giver/ender links (quest 100070 must already exist — see 06-story).
-- ----------------------------------------------------------------------------
DELETE FROM creature_queststarter WHERE id = 100050 AND quest = 100070;
DELETE FROM creature_questender   WHERE id = 100050 AND quest = 100070;
INSERT INTO creature_queststarter (id, quest) VALUES (100050, 100070);
INSERT INTO creature_questender   (id, quest) VALUES (100050, 100070);

-- ============================================================================
-- 6) Eluna hello line — save as lua_scripts/brann.lua, then .reload eluna
-- ----------------------------------------------------------------------------
-- local NPC = 100050
-- local function OnHello(event, player, creature)
--     creature:SendUnitSay("The Modkit armory is open, "..player:GetName().."!", 0)
--     player:GossipComplete()  -- close auto menu so vendor/quest icons keep working
-- end
-- RegisterCreatureGossipEvent(NPC, 1, OnHello)  -- 1 = ON_HELLO
-- ============================================================================

-- ----------------------------------------------------------------------------
-- TEARDOWN (undo everything this script created):
--   DELETE FROM creature_questender   WHERE id = 100050;
--   DELETE FROM creature_queststarter WHERE id = 100050;
--   DELETE FROM npc_vendor            WHERE entry = 100050;
--   DELETE FROM creature_template_model WHERE CreatureID = 100050;  -- AC only
--   DELETE FROM creature_template     WHERE entry = 100050;
--   DELETE FROM item_template         WHERE entry = 100060;
--   In-game: select the spawn and  .npc delete   (removes the creature row)
-- ----------------------------------------------------------------------------
