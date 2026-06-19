-- ==================================================================
--  COMPLETE WALKTHROUGH - "The Living Village of Cinderhollow"
--  Every SQL step, in order, to build the start-to-finish example
--  from the lesson. Pair this with 13-phasing-conditions-progression.lua
--  (the Eluna phase flip + login persistence) and the in-game spawn
--  commands listed in the lesson text.
--
--  Run against the WORLD database:
--    AzerothCore : acore_world
--    TrinityCore : world          (columns are identical for this example)
--
--  ID PLAN (custom 8xxxxx range to avoid clashing with Blizzard data):
--    Quest          800012  "Cinders of Cinderhollow"
--    Mayor NPC      800040  (entry) - the gossip+vendor giver, lives in BOTH phases
--    Fire elemental 800041  (entry) - burning-scene boss
--    Vendor item    800050  "Cinderhollow Signet"
--    Master key     800099  "Master Key" (the OR-branch item in example 3)
--    Faction        1099    custom reputation faction
--    Gossip menu    60000   the mayor's menu
-- ==================================================================

-- ------------------------------------------------------------------
-- STEP 1 - the mayor's creature_template (he must exist in both scenes)
-- ------------------------------------------------------------------
-- The mayor is a SHARED prop: he appears in the burning scene AND the
-- rebuilt scene, so his single spawn gets phaseMask = 3 (1+2) in step 4.
DELETE FROM creature_template WHERE entry = 800040;
INSERT INTO creature_template
  (entry, name, subname, gossip_menu_id, minlevel, maxlevel, faction, npcflag, unit_class, RegenHealth)
VALUES
  (800040, 'Mayor Emberwood', 'Cinderhollow', 60000, 80, 80, 35, 3, 1, 1);
--  npcflag 3 = GOSSIP (1) + QUESTGIVER (2). Add VENDOR (128) -> npcflag 131
--  once you attach the npc_vendor row in step 6.
UPDATE creature_template SET npcflag = 131 WHERE entry = 800040;

-- ------------------------------------------------------------------
-- STEP 2 - the gossip menu + options
-- ------------------------------------------------------------------
-- gossip_menu links the menu id to an npc_text id (the body text).
DELETE FROM gossip_menu WHERE MenuID = 60000;
INSERT INTO gossip_menu (MenuID, TextID) VALUES (60000, 60000);
-- npc_text holds the actual words (text0_0 = the spoken line).
DELETE FROM npc_text WHERE ID = 60000;
INSERT INTO npc_text (ID, text0_0) VALUES (60000, 'Cinderhollow needs you, $N.');

-- The clickable options. OptionID is the per-menu index that conditions key on.
--   index 0 = "Help us! (Accept the quest)"  -> gated to NEW players (QUEST_NONE)
--   index 1 = "Tell me what is next, hero."  -> gated to players who finished it
DELETE FROM gossip_menu_option WHERE MenuID = 60000;
INSERT INTO gossip_menu_option (MenuID, OptionID, OptionIcon, OptionText, OptionType, OptionNpcFlag) VALUES
  (60000, 0, 0, 'Help us! The village is burning!', 1, 1),
  (60000, 1, 0, 'Tell me what is next, hero.',      1, 1);
--  AzerothCore column names above are current (MenuID/OptionID/OptionText).
--  TrinityCore 3.3.5 uses the same table; older AC dumps used menu_id/id/option_text.

-- ------------------------------------------------------------------
-- STEP 3 - the vendor row (what the mayor sells)
-- ------------------------------------------------------------------
DELETE FROM npc_vendor WHERE entry = 800040 AND item = 800050;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (800040, 0, 800050, 0, 0, 0);
--  entry = the vendor creature ENTRY (not a guid). 'item' = the item_template id.

-- ------------------------------------------------------------------
-- STEP 4 - phaseMask on the spawns (run AFTER you place them in-game)
-- ------------------------------------------------------------------
-- In-game first (as GM), standing on the village spot:
--   .npc add 800041            -> the fire elemental  (note its guid)
--   .npc add 700102            -> a panicked villager (note its guid)
--   .npc add 800040            -> the mayor           (note his guid)
--   .gobject add <smoke GO>    -> smoke effect        (note its guid)
-- Then assign phases by guid (replace with YOUR guids from .npc add output):
UPDATE creature   SET phaseMask = 1 WHERE guid IN (700101, 700102);  -- burning: villagers
UPDATE creature   SET phaseMask = 1 WHERE guid = 700103;             -- burning: fire elemental
UPDATE creature   SET phaseMask = 2 WHERE guid IN (700111, 700112);  -- rebuilt: calm villagers
UPDATE gameobject SET phaseMask = 1 WHERE guid IN (700201, 700202);  -- burning: smoke
UPDATE gameobject SET phaseMask = 2 WHERE guid IN (700211, 700212);  -- rebuilt: banners
-- The mayor is in BOTH scenes -> sum the bits (1+2 = 3):
UPDATE creature   SET phaseMask = 3 WHERE guid = 700100;             -- mayor (shared prop)

-- ------------------------------------------------------------------
-- STEP 5 - conditions: intro gossip only for NEW players
-- ------------------------------------------------------------------
-- Option 0 ("Help us!") shows only to players who NEVER had quest 800012.
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 0;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId, ElseGroup,
   ConditionTypeOrReference, ConditionTarget, ConditionValue1, ConditionValue2,
   ConditionValue3, NegativeCondition, Comment) VALUES
  (15, 60000, 0, 0, 0, 14, 0, 800012, 0, 0, 0,
   'Cinderhollow: show "Help us!" intro only if player never had quest 800012');

-- ------------------------------------------------------------------
-- STEP 6 - conditions: "what is next" gossip only AFTER turn-in
-- ------------------------------------------------------------------
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 1;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId, ElseGroup,
   ConditionTypeOrReference, ConditionTarget, ConditionValue1, ConditionValue2,
   ConditionValue3, NegativeCondition, Comment) VALUES
  (15, 60000, 1, 0, 0, 8, 0, 800012, 0, 0, 0,
   'Cinderhollow: show "what is next" only after quest 800012 is REWARDED');

-- ------------------------------------------------------------------
-- STEP 7 - conditions: vendor item gated on Honored+ reputation
-- ------------------------------------------------------------------
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 19 AND SourceGroup = 800040 AND SourceEntry = 800050;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId, ElseGroup,
   ConditionTypeOrReference, ConditionTarget, ConditionValue1, ConditionValue2,
   ConditionValue3, NegativeCondition, Comment) VALUES
  (19, 800040, 800050, 0, 0, 5, 0, 1099, 224, 0, 0,
   'Cinderhollow: signet sells only at Honored+ with faction 1099 (32+64+128=224)');

-- ==================================================================
-- APPLY (console or in-game as GM):
--   .reload conditions          -- conditions are live, per-player, no restart
--   .reload gossip_menu_option  -- if you edited gossip after worldserver start
--   .respawn  (or restart)      -- phaseMask edits need a fresh spawn
--   reload eluna                 -- load the .lua phase-flip script
--
-- EXPECTED RESULT, step by step:
--   1. New char (phaseMask 1) sees the BURNING village + "Help us!" option.
--   2. Accept 800012, kill 800041, turn in to the mayor.
--   3. Eluna fires -> SetPhaseMask(2): scene swaps to REBUILT live.
--   4. Re-open gossip: "Help us!" is GONE, "what is next" now SHOWS.
--   5. Earn faction 1099 to Honored -> the signet (800050) appears for sale.
--   6. Relog: ON_LOGIN re-derives phase 2 -> village stays rebuilt.
-- ==================================================================
