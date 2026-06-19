-- ============================================================================
-- 23 - Achievements, Titles & Factions - worked example
-- ----------------------------------------------------------------------------
-- A complete "Cheeky Vanguard" reputation loop:
--   * a quest that grants reputation with a CUSTOM faction
--   * a vendor whose item is gated behind that reputation (two ways)
--   * a title and an item handed out by an achievement reward
--
-- WHAT THIS FILE DOES NOT DO: it cannot create the DBC rows for you. The
-- Achievement / Achievement_Criteria / CharTitles / Faction / FactionTemplate
-- entries live in *client+server* .dbc files, which you edit with a DBC editor
-- (WDBX Editor) - see the lesson body. This SQL is the *server-side* glue that
-- references those DBC ids once they exist.
--
-- HOW TO APPLY:
--   1) First create the DBC rows (lesson body) and note the ids you used.
--   2) Replace the @PLACEHOLDER ids below with YOUR ids.
--   3) Import into your WORLD database (acore_world / TrinityCore world DB):
--        mysql -u acore -p acore_world < 23-achievements-titles-factions-example.sql
--      or paste into HeidiSQL / MySQL Workbench against the world DB.
--   4) `.reload` the affected tables in-game, or restart worldserver.
--
-- CORE NOTES: column names below are AzerothCore. TrinityCore is ~identical for
-- these tables; differences are called out in comments.
-- ============================================================================

SET @FACTION_ID      := 2100;   -- Faction.dbc id  ("Cheeky Vanguard")
SET @QUEST_ID        := 90010;  -- quest_template id that grants the rep
SET @TITLE_MASK      := 200;    -- CharTitles.dbc Mask_ID for the reward title
SET @VENDOR_ENTRY    := 90050;  -- creature_template entry of the rep vendor
SET @GATED_ITEM      := 90060;  -- item_template entry sold only at Exalted

-- ----------------------------------------------------------------------------
-- 1) A quest that awards reputation with the custom faction.
--    RewardFactionValue is in RAW reputation points (NOT a 0-8 standing index)
--    on both cores for 3.3.5: e.g. 350 points moves you ~part-way through Neutral.
--    Set RewardFactionId<n> = the *index 1-5* slot; the actual faction is keyed
--    by RewardFactionId<n> pointing at Faction.dbc id (AzerothCore stores the
--    faction id directly here in 3.3.5).
-- ----------------------------------------------------------------------------
UPDATE quest_template
SET RewardFactionId1    = @FACTION_ID,
    RewardFactionValue1 = 250            -- raw rep points on turn-in
WHERE ID = @QUEST_ID;
-- TrinityCore 3.3.5: same column names (RewardFactionId1 / RewardFactionValue1).

-- Optionally also reward the title on the SAME quest turn-in:
UPDATE quest_template
SET RewardTitleId = @TITLE_MASK          -- CharTitles.dbc Mask_ID, NOT the row id
WHERE ID = @QUEST_ID;

-- ----------------------------------------------------------------------------
-- 2) Reputation from KILLS - give a creature a rep reward on death.
--    creature_onkill_reputation keys by creature_template.entry.
--    RewOnKillRepValue1 is raw points; CurrencyId1 is the Faction.dbc id.
-- ----------------------------------------------------------------------------
DELETE FROM creature_onkill_reputation WHERE creature_id = 90040;
INSERT INTO creature_onkill_reputation
  (creature_id, RewOnKillRepFaction1, RewOnKillRepValue1, IsTeamAward1, RewOnKillRepFaction2, RewOnKillRepValue2, IsTeamAward2, TeamDependent)
VALUES
  (90040,       @FACTION_ID,          15,                 0,            0,                    0,                  0,            0);
-- 15 rep per kill of creature 90040. TrinityCore: same table & columns.

-- ----------------------------------------------------------------------------
-- 3a) Rep-gated vendor item via the CONDITIONS table (recommended - flexible).
--     SourceTypeOrReferenceId 15 = CONDITION_SOURCE_TYPE_NPC_VENDOR.
--     ConditionTypeOrReference 5 = CONDITION_REPUTATION_RANK.
--       ConditionValue1 = Faction.dbc id
--       ConditionValue2 = bitmask of allowed standings:
--         1=Hated 2=Hostile 4=Unfriendly 8=Neutral 16=Friendly 32=Honored 64=Revered 128=Exalted
--       (128 = Exalted only;  192 = Revered OR Exalted)
-- ----------------------------------------------------------------------------
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = @VENDOR_ENTRY AND SourceEntry = @GATED_ITEM;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup, ConditionTypeOrReference, ConditionValue1, ConditionValue2, ConditionValue3, NegativeCondition, Comment)
VALUES
  (15,                      @VENDOR_ENTRY, @GATED_ITEM, 0,        5,                        @FACTION_ID,     128,             0,               0,                 'Cheeky Vanguard reward: Exalted only');
-- The item still must exist in npc_vendor for this vendor (see 3c).

-- ----------------------------------------------------------------------------
-- 3b) Rep-gated vendor item via ItemExtendedCost (the BLIZZLIKE way - the item
--     shows greyed-out until you hit the required rank, like real faction
--     quartermasters). ItemExtendedCost.dbc is a *client+server DBC* - create a
--     row with RequiredFactionId + RequiredFactionStanding, note its id, then
--     reference it from npc_vendor.ExtendedCost. (DBC edit done in the lesson;
--     this is just the SQL link.)
-- ----------------------------------------------------------------------------
-- (handled in 3c via the ExtendedCost column)

-- ----------------------------------------------------------------------------
-- 3c) Put the item on the vendor. ExtendedCost = your ItemExtendedCost.dbc id
--     (0 = plain gold price). maxcount 0 = unlimited stock.
-- ----------------------------------------------------------------------------
DELETE FROM npc_vendor WHERE entry = @VENDOR_ENTRY AND item = @GATED_ITEM;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (@VENDOR_ENTRY, 0, @GATED_ITEM, 0, 0, 2500);   -- 2500 = your ItemExtendedCost.dbc id
-- AzerothCore uses `ExtendedCost`; TrinityCore 3.3.5 also `ExtendedCost`.
-- If you used the conditions route (3a) instead, set ExtendedCost = 0 here.

-- ----------------------------------------------------------------------------
-- 4) Make the vendor creature FRIENDLY so players can shop. Point its faction
--    at a FactionTemplate.dbc id that is friendly to players.
--    35 = "Friendly to all" template that ships with the client (handy default).
-- ----------------------------------------------------------------------------
UPDATE creature_template SET faction = 35 WHERE entry = @VENDOR_ENTRY;

-- ============================================================================
-- VERIFY (in-game, GM):
--   .reload conditions
--   .reload npc_vendor
--   .modify reputation @FACTION_ID 42000     -- jump yourself to Exalted to test
--   .lookup faction Cheeky                    -- confirm the faction id/name
--   .titles add @TITLE_MASK                   -- confirm the title text/%s render
--   open the vendor: gated item should be buyable only at the required rank.
-- ============================================================================
