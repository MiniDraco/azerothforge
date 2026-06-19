-- ==================================================================
--  EXAMPLE - "The Living Village of Cinderhollow"
--  A complete, story-driven phasing + conditions worked example.
--  Run against the WORLD database (AzerothCore: acore_world / TrinityCore: world).
--
--  THE STORY:
--    * Before the quest:  the village is BURNING (phase 1) - panicked
--      villagers, a fire elemental boss, smoke gameobjects.
--    * The player accepts quest 800012, fights the elemental, turns it in.
--    * After turn-in:     the village is REBUILT (phase 2) - calm villagers,
--      a grateful mayor who now offers a NEW gossip option (the next chapter)
--      and a special vendor item that only appears once you've earned reputation.
--
--  This file shows ALL THREE pillars working together:
--    1) STATIC PHASING  - two spawn sets at the same coordinates, different phaseMask
--    2) CONDITIONS      - gate a gossip option + a vendor item on player state
--    3) the hand-off     - Eluna flips the player's phase (see the .lua companion file)
--
--  All entries/guids/quest ids are placeholders in the 8xxxxx / 9xxxxx custom
--  range - swap for your own. The conditions ROWS are the reusable part.
-- ==================================================================

-- ------------------------------------------------------------------
-- PART 1 - STATIC PHASING (two versions of the same place)
-- ------------------------------------------------------------------
-- Assume you already spawned both sets with `.npc add` / `.gobject add`
-- standing on the SAME spot. Now you assign each set a phaseMask.
-- A player only sees a spawn whose phaseMask shares a bit with their own.
--
-- phaseMask is a BITMASK:  1=phase1  2=phase2  4=phase3  8  16 ...
-- The default everyone starts in is phaseMask 1.

-- The "before" scene (burning) -> phase 1 only.
-- Replace the guid list with YOUR actual creature.guid values.
UPDATE creature   SET phaseMask = 1 WHERE guid IN (700101, 700102, 700103);   -- panicked villagers + fire elemental
UPDATE gameobject SET phaseMask = 1 WHERE guid IN (700201, 700202);           -- smoke / fire gameobjects

-- The "after" scene (rebuilt) -> phase 2 only.
UPDATE creature   SET phaseMask = 2 WHERE guid IN (700111, 700112, 700113);   -- calm villagers + grateful mayor
UPDATE gameobject SET phaseMask = 2 WHERE guid IN (700211, 700212);           -- repaired buildings / banner

-- TIP: a spawn that should appear in BOTH scenes (e.g. a road sign) gets
--      phaseMask = 3  (that is 1 + 2, so it shares a bit with either player).

-- ------------------------------------------------------------------
-- PART 2 - CONDITIONS (gate things on player state, no code)
-- ------------------------------------------------------------------
-- The `conditions` table answers: "only apply X if Y is true."
-- Key columns:
--   SourceTypeOrReferenceId  - WHAT system is being gated (gossip, vendor, loot...)
--   SourceGroup / SourceEntry- WHICH specific one (menu id / item id / etc.)
--   ConditionTypeOrReference - the TEST (quest done? has item? level? aura?)
--   ConditionValue1..3       - the test's arguments
--   NegativeCondition        - 0 = normal, 1 = invert ("only if NOT ...")
--   ErrorTextId / ScriptName - optional UI error + hook
--
-- We DELETE first so the file is safe to re-run (idempotent).

-- ---- 2a) Hide a gossip option until the quest is REWARDED ---------
-- The grateful mayor (menu 60000) shows option index 1 ("Tell me what's next, hero")
-- ONLY after quest 800012 has been turned in.
--   SourceType 15 = CONDITION_SOURCE_TYPE_GOSSIP_MENU_OPTION
--   SourceGroup   = gossip_menu_id (60000)
--   SourceEntry   = gossip_menu_option index (1)
--   ConditionType 8 = CONDITION_QUESTREWARDED, Value1 = quest id
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 1;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId,
   ElseGroup, ConditionTypeOrReference, ConditionTarget,
   ConditionValue1, ConditionValue2, ConditionValue3,
   NegativeCondition, Comment) VALUES
  (15, 60000, 1, 0,  0, 8, 0,  800012, 0, 0,  0,
   'Cinderhollow: show "what is next" gossip only after quest 800012 rewarded');

-- ---- 2b) Restrict a VENDOR item by reputation --------------------
-- The mayor sells item 800050 ("Cinderhollow Signet") but ONLY to players
-- who are at least HONORED with faction 1099 (your custom rep).
--   SourceType 19 = CONDITION_SOURCE_TYPE_NPC_VENDOR
--   SourceGroup   = vendor creature_template.entry (NOT a guid) -> 800040
--   SourceEntry   = the item id being sold (800050)
--   ConditionType 5 = CONDITION_REPUTATION_RANK
--     Value1 = faction id (1099)
--     Value2 = rank bitmask:  HONORED is rank 5 -> bit value 1<<5 = 32.
--              (rank bits: Hated 1, Hostile 2, Unfriendly 4, Neutral 8,
--               Friendly 16, Honored 32, Revered 64, Exalted 128.
--               Use the SUM to mean "this rank OR higher", e.g. 32+64+128=224.)
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 19 AND SourceGroup = 800040 AND SourceEntry = 800050;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId,
   ElseGroup, ConditionTypeOrReference, ConditionTarget,
   ConditionValue1, ConditionValue2, ConditionValue3,
   NegativeCondition, Comment) VALUES
  (19, 800040, 800050, 0,  0, 5, 0,  1099, 224, 0,  0,
   'Cinderhollow: signet only sells at Honored+ with faction 1099 (32+64+128)');

-- ---- 2c) Make a quest only AVAILABLE before another is taken -----
-- (Optional belt-and-braces: this is normally done in quest_template's
--  PrevQuestID / chain columns, but conditions can gate the giver too.)
-- Show the burning-village quest 800012 giver's quest ONLY to players who
-- have NOT yet taken it and have NOT completed it.
--   SourceType 19? No - quest availability uses the quest's own chain columns.
--   For a GOSSIP that STARTS the quest you'd use SourceType 15 with
--   ConditionType 14 = CONDITION_QUEST_NONE (player has never had the quest).
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 0;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, SourceId,
   ElseGroup, ConditionTypeOrReference, ConditionTarget,
   ConditionValue1, ConditionValue2, ConditionValue3,
   NegativeCondition, Comment) VALUES
  (15, 60000, 0, 0,  0, 14, 0,  800012, 0, 0,  0,
   'Cinderhollow: show "help us!" intro gossip only if player never had quest 800012');

-- ------------------------------------------------------------------
-- APPLY:
--   1) Spawn both scene sets on the same spot, then run this file
--      against the world DB.
--   2) In the worldserver console / in-game as GM:
--        .reload conditions
--      (creature/gameobject phaseMask changes need a fresh spawn:
--        .respawn  or restart the worldserver, or re-`.npc add`.)
--   3) Apply 13-phasing-conditions-progression.lua via your Eluna lua_scripts
--      folder and `reload eluna` so turning in 800012 flips the player to phase 2.
--
-- VERIFY:
--   * A fresh character (phase 1) sees the burning scene + the "help us!" gossip.
--   * After turn-in, Eluna moves them to phase 2: they now see the rebuilt
--     scene and the mayor's "what is next" option appears.
--   * `.gossip` the mayor again - the next-chapter option is gated by 2a.
--   * Try to buy the signet below Honored - it is hidden by 2b.
-- ==================================================================
