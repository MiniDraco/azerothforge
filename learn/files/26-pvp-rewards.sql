-- ==================================================================
--  EXAMPLE - PvP reward vendor (honor / arena via ItemExtendedCost)
--  Course: WoW 3.3.5a ModKit - Lesson 26 (PvP)
--  Run against the WORLD database (AzerothCore: acore_world,
--  TrinityCore: world). Safe to re-run (DELETE before INSERT).
--
--  WHAT THIS DOES:
--    Turns NPC 900261 into an honor/arena vendor. The PRICE in honor,
--    arena points or PvP tokens is NOT stored on the vendor row - it
--    lives in ItemExtendedCost.dbc (a CLIENT file). The npc_vendor row
--    just references an ItemExtendedCost ID. See lesson 07-vendors-loot
--    for the full vendor/ExtendedCost reference.
--
--  APPLY:
--    1) import into the world DB (or drop in your module's
--       data/sql/db-world/).
--    2) GM:  .reload npc_vendor
--    3) ExtendedCost rows that ALREADY exist in stock 3.3.5 work with
--       no client patch. A CUSTOM ExtendedCost row needs WDBX Editor +
--       an MPQ patch + client restart (see lesson 02-texture / 07).
-- ==================================================================


-- ------------------------------------------------------------------
--  1) Make 900261 a gossip + vendor (1 + 128 = 129)
-- ------------------------------------------------------------------
UPDATE creature_template SET npcflag = 129 WHERE entry = 900261;


-- ------------------------------------------------------------------
--  2) Stock it with PvP gear priced in honor / arena / tokens.
--     The ExtendedCost column points at ItemExtendedCost.dbc.
--     IMPORTANT: set the ITEM's BuyPrice = 0 or it charges gold TOO.
-- ------------------------------------------------------------------
DELETE FROM npc_vendor WHERE entry = 900261;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  -- Wrathful Gladiator pieces use STOCK ExtendedCost ids (no client patch):
  (900261, 0, 51526, 0, 0, 2425),   -- example armor piece -> arena points + rating
  (900261, 1, 51527, 0, 0, 2425),
  -- A honor-only item using a stock honor ExtendedCost row:
  (900261, 2, 40395, 0, 0, 1813),   -- example honor weapon
  -- A CUSTOM cost (row 900 you add to the dbc, see section 3):
  (900261, 3, 90000, 0, 0, 900);    -- our custom Blade for 2000 honor + 5 tokens


-- ------------------------------------------------------------------
--  3) CUSTOM ExtendedCost - reference only (the dbc is CLIENT-SIDE).
--     ItemExtendedCost.dbc row columns:
--       ID, HonorPoints, ArenaPoints, RequiredArenaSlot,
--       RequiredItem[1..5], RequiredItemCount[1..5],
--       RequiredPersonalArenaRating, ItemPurchaseGroup
--     Example row 900: "2000 honor + 5x Marks of Honor (item 20560)"
--       ID=900  HonorPoints=2000  RequiredItem1=20560  RequiredItemCount1=5
--     Add it in WDBX Editor, pack into your patch MPQ, restart client.
--     For arena gating add RequiredPersonalArenaRating (e.g. 1850).
-- ------------------------------------------------------------------


-- ------------------------------------------------------------------
--  4) Make 900260 a BATTLEMASTER so players can queue real BGs from it
--     (npcflag bit 1048576). Link it to a bg via battlemaster_entry.
--     bgTypeId values: 1 AV, 2 WSG, 3 AB, 7 EotS, 9 SotA, 30 IoC, etc.
-- ------------------------------------------------------------------
UPDATE creature_template SET npcflag = 1048576 WHERE entry = 900262;
DELETE FROM battlemaster_entry WHERE entry = 900262;
INSERT INTO battlemaster_entry (entry, bg_template) VALUES
  (900262, 2);   -- queues Warsong Gulch from this NPC


-- ------------------------------------------------------------------
--  5) BG WEEKEND / holiday bonus (BattlegroundHoliday).
--     Holidays live in Holidays.dbc (client) + the game_event system.
--     A "Call to Arms" weekend grants bonus honor for a specific BG.
--     The mapping of holiday -> BG is in the BattlegroundTypeId logic;
--     the schedule is a game_event row (see lesson 27-events-triggers).
--     Example: enable game_event 51 (a WSG weekend) on a schedule.
-- ------------------------------------------------------------------
-- UPDATE game_event SET start_time = '...', length = 4320 WHERE eventEntry = 51;

-- ==================================================================
--  END.  Cross-link: 07-vendors-loot (ExtendedCost), 23 (titles for
--  PvP ranks), 27-events-triggers (scheduling BG weekends).
-- ==================================================================
