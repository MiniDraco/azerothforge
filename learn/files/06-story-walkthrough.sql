-- ============================================================================
-- 06-story-walkthrough.sql  —  "The Cheeky Pack" END-TO-END runbook
-- ----------------------------------------------------------------------------
-- This is the SPINE chain PLUS everything that surrounds it so the questline is
-- actually completable: the fang loot drop, the level gate (conditions), and the
-- GM test commands (as comments) to verify without grinding.
--
-- Core: written for AzerothCore (acore_world). For TrinityCore see the inline
-- notes — the only real differences are a couple of column names.
--
-- Custom id ranges used (keep yours out of Blizzard space):
--   Quests   800010, 800011, 800012
--   Creatures 900100 (Dire Wolf), 900101 (Dire Alpha), 900200 (Scout Brakka)
--   Items     90010 (Bloodied Fang), 90011 (Alpha's Head), 90012 (tabard),
--             90000 / 90001 (weapon choices), 38 (a stock reward item)
--
-- PREREQUISITES (must exist first — see lessons 03/04/07):
--   * 900100, 900101, 900200 exist in creature_template AND are spawned (table `creature`)
--   * 900200 has npcflag including 2 (questgiver)
--   * 90010, 90011, 90012, 90000, 90001, 38 exist in item_template
-- ============================================================================

-- ----------------------------------------------------------------------------
-- QUEST 1 — Culling the Pack (KILL 8 wolves) -> unlocks Quest 2
-- ----------------------------------------------------------------------------
DELETE FROM quest_template WHERE ID = 800010;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredNpcOrGo1, RequiredNpcOrGoCount1, ObjectiveText1,
   RewardMoney, RewardXPDifficulty, NextQuestID, Flags)
VALUES
  (800010, 2, 80, 78, 0,
   'Culling the Pack',
   'Slay 8 Cheeky Dire Wolves in the northern wood, then return to Scout Brakka.',
   'The wolves have grown bold and many, $N. Thin their numbers before they overrun the camp.',
   'Return to Scout Brakka once the wolves are culled.',
   900100, 8, 'Cheeky Dire Wolves slain',
   5000, 1, 800011, 0);

-- ----------------------------------------------------------------------------
-- QUEST 2 — The Alpha's Trail (COLLECT 5 fangs), gated behind Quest 1
-- ----------------------------------------------------------------------------
DELETE FROM quest_template WHERE ID = 800011;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredItemId1, RequiredItemCount1, ObjectiveText1,
   RewardMoney, RewardXPDifficulty, RewardItem1, RewardAmount1,
   PrevQuestID, NextQuestID, Flags)
VALUES
  (800011, 2, 80, 78, 0,
   'The Alpha''s Trail',
   'Collect 5 Bloodied Fangs and bring them to Scout Brakka.',
   'The fallen wolves carry fangs marked by the alpha. Gather five and I can read the pack''s trail.',
   'Bring the fangs back to Scout Brakka.',
   90010, 5, 'Bloodied Fangs',
   8000, 2, 38, 1,
   800010, 800012, 0);

-- ----------------------------------------------------------------------------
-- QUEST 3 — Den of the Dire (KILL boss + COLLECT head), choice + guaranteed reward
-- ----------------------------------------------------------------------------
DELETE FROM quest_template WHERE ID = 800012;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredNpcOrGo1, RequiredNpcOrGoCount1, ObjectiveText1,
   RequiredItemId1, RequiredItemCount1,
   RewardMoney, RewardXPDifficulty,
   RewardChoiceItemID1, RewardChoiceItemQuantity1,
   RewardChoiceItemID2, RewardChoiceItemQuantity2,
   RewardItem1, RewardAmount1,
   PrevQuestID, Flags)
VALUES
  (800012, 2, 80, 78, 0,
   'Den of the Dire',
   'Slay the Dire Alpha and recover the Alpha''s Head.',
   'The trail ends at the den, $N. Kill the alpha, take its head, and the pack will scatter.',
   'Return the Alpha''s Head to Scout Brakka.',
   900101, 1, 'Dire Alpha slain',
   90011, 1,
   25000, 5,
   90000, 1,    -- choice A: Blade of the Cheeky Bugger
   90001, 1,    -- choice B: alternate weapon
   90012, 1,    -- guaranteed: a keepsake tabard
   800011, 0);

-- ----------------------------------------------------------------------------
-- LINKS — Scout Brakka (900200) gives AND ends all three
-- ----------------------------------------------------------------------------
DELETE FROM creature_queststarter WHERE id = 900200 AND quest IN (800010,800011,800012);
DELETE FROM creature_questender   WHERE id = 900200 AND quest IN (800010,800011,800012);
INSERT INTO creature_queststarter (id, quest) VALUES (900200,800010),(900200,800011),(900200,800012);
INSERT INTO creature_questender   (id, quest) VALUES (900200,800010),(900200,800011),(900200,800012);
UPDATE creature_template SET npcflag = 3 WHERE entry = 900200;  -- 1 gossip + 2 questgiver

-- ----------------------------------------------------------------------------
-- LOOT — Bloodied Fang (90010) drops from the wolf so Quest 2 is completable
--   QuestRequired = 1  -> only drops for players who are on the quest
-- ----------------------------------------------------------------------------
DELETE FROM creature_loot_template WHERE Entry = 900100 AND Item = 90010;
INSERT INTO creature_loot_template
  (Entry, Item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount, Comment)
VALUES
  (900100, 90010, 0, 35, 1, 1, 0, 1, 1, 'Bloodied Fang - quest 800011');
-- TrinityCore note: column is `QuestRequired` on both cores for 3.3.5.

-- ----------------------------------------------------------------------------
-- GATE — only offer the finale (800012) to level 80+ characters
--   SourceTypeOrReferenceId 19 = QUEST_AVAILABLE ; ConditionType 4 = LEVEL
--   ConditionValue1 = 80 (level) ; ConditionValue2 = 0 (>=)
-- ----------------------------------------------------------------------------
DELETE FROM conditions WHERE SourceTypeOrReferenceId = 19 AND SourceEntry = 800012;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceEntry, ConditionTypeOrReference, ConditionValue1, ConditionValue2, Comment)
VALUES
  (19, 800012, 4, 80, 0, 'Den of the Dire only at level 80+');

-- ============================================================================
-- APPLY (run in-game as GM — no server restart required):
--   .reload quest_template
--   .reload creature_queststarter
--   .reload creature_questender
--   .reload creature_loot_template
--   .reload conditions
--
-- FAST TEST (skip the grind on a GM test character):
--   .quest add 800010
--   .quest complete 800010      -- then turn in at Brakka; Quest 2 should auto-offer
--   .quest add 800012           -- jump to the finale to test the choice reward
--   .quest remove 800012        -- reset to test again
--
-- If the finale doesn't appear: your test char is under level 80 (the conditions
-- row above is working as intended). Use  .level 80  then re-open Brakka.
-- ============================================================================
