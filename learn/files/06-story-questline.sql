-- =============================================================================
-- 06-story-questline.sql  —  WoW-ModKit Lesson 06 (Quests & Story)
-- =============================================================================
-- A complete, ready-to-apply 3-quest questline: "The Cheeky Pack".
--
--   800010  Culling the Pack   (KILL  : 8 Cheeky Dire Wolves)        -> unlocks
--   800011  The Alpha's Trail  (COLLECT: 5 Bloodied Fangs)           -> unlocks
--   800012  Den of the Dire    (KILL  : the boss + COLLECT a head)   -> finale
--
-- All three are given AND turned in by the same questgiver NPC, entry 900200
-- (the gossip NPC from Lesson 05). The kill targets reuse creature 900100
-- (the Cheeky Dire Wolf from Lesson 04). The reward item 90000 is the Blade of
-- the Cheeky Bugger from Lesson 03. Change these IDs to match your own content.
--
-- HOW TO APPLY (AzerothCore example):
--   1. Import into the WORLD database:
--        mysql -u acore -p acore_world < 06-story-questline.sql
--      (or paste into HeidiSQL / Keira3 against the world DB).
--   2. In-game as GM, hot-reload without a restart:
--        .reload quest_template
--        .reload creature_queststarter
--        .reload creature_questender
--        .reload conditions
--   3. Make sure NPC 900200 is a questgiver: creature_template.npcflag = 3
--      (1 gossip + 2 questgiver). See the UPDATE at the bottom.
--
-- TrinityCore note: column names are identical on 3.3.5 TrinityCore. The only
-- difference you may hit is creature reward-on-talk vs gameobject objectives;
-- both cores use NEGATIVE entries in RequiredNpcOrGoX to mean a GameObject.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- QUEST 1 — Culling the Pack  (a KILL quest)
-- -----------------------------------------------------------------------------
DELETE FROM quest_template WHERE ID = 800010;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredNpcOrGo1, RequiredNpcOrGoCount1, ObjectiveText1,
   RewardMoney, RewardXPDifficulty,
   NextQuestID, Flags)
VALUES
  (800010, 2, 80, 78, 0,
   'Culling the Pack',
   'Slay 8 Cheeky Dire Wolves in the northern wood, then return to Scout Brakka.',
   'The wolves have grown bold and many, $N. Thin their numbers before they overrun the camp. Eight should send a message to the pack.',
   'Return to Scout Brakka once the wolves are culled.',
   900100, 8, 'Cheeky Dire Wolves slain',
   5000, 1,
   800011, 0);

-- -----------------------------------------------------------------------------
-- QUEST 2 — The Alpha's Trail  (a COLLECT quest, gated behind Quest 1)
-- -----------------------------------------------------------------------------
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
   'Collect 5 Bloodied Fangs from the wolves and bring them to Scout Brakka.',
   'The fallen wolves carry fangs marked by the alpha. Gather five and I can read the pack''s trail — it will lead us to the den.',
   'Bring the fangs back to Scout Brakka.',
   90010, 5, 'Bloodied Fangs',
   8000, 2, 38, 1,             -- 80s + a few healthstones (item 38) as a consolation reward
   800010, 800012, 0);

-- -----------------------------------------------------------------------------
-- QUEST 3 — Den of the Dire  (the finale: KILL boss + COLLECT proof)
--   - RewardChoiceItemID gives the player a PICK between two rewards.
--   - RewardFactionID/Value grants reputation.
--   - RewardTitle grants a player title (TitleId from CharTitles.dbc).
-- -----------------------------------------------------------------------------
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
   PrevQuestID, ExclusiveGroup, Flags, SpecialFlags)
VALUES
  (800012, 2, 80, 78, 0,
   'Den of the Dire',
   'Slay the Dire Alpha in its den and recover the Alpha''s Head as proof.',
   'The trail ends at the den, $N. The alpha is no ordinary wolf — kill it, take its head, and the pack will scatter. Choose your reward when the deed is done.',
   'Return the Alpha''s Head to Scout Brakka.',
   900101, 1, 'Dire Alpha slain',          -- 900101 = the boss wolf (a separate creature entry)
   90011, 1,                                -- and loot 1 Alpha''s Head
   25000, 5,
   90000, 1,                                -- choice A: Blade of the Cheeky Bugger (Lesson 03)
   90001, 1,                                -- choice B: an alternate weapon
   90012, 1,                                -- guaranteed reward: a tabard/keepsake
   800011, 0, 0, 0);

-- -----------------------------------------------------------------------------
-- QUESTGIVER LINKS — Scout Brakka (NPC 900200) starts AND ends all three.
-- -----------------------------------------------------------------------------
DELETE FROM creature_queststarter WHERE id = 900200 AND quest IN (800010,800011,800012);
DELETE FROM creature_questender   WHERE id = 900200 AND quest IN (800010,800011,800012);

INSERT INTO creature_queststarter (id, quest) VALUES
  (900200, 800010),
  (900200, 800011),
  (900200, 800012);

INSERT INTO creature_questender (id, quest) VALUES
  (900200, 800010),
  (900200, 800011),
  (900200, 800012);

-- Make sure the questgiver actually flags as gossip + questgiver (1 + 2 = 3).
UPDATE creature_template SET npcflag = 3 WHERE entry = 900200;

-- -----------------------------------------------------------------------------
-- OPTIONAL: CONDITIONS — only show Quest 3 to players who are level 80+.
--   SourceTypeOrReferenceId 19 = CONDITION_SOURCE_TYPE_QUEST_AVAILABLE
--   ConditionTypeOrReference 28 = CONDITION_QUESTTAKEN ... here we use 4 = LEVEL.
-- conditions are a powerful gate; see Lesson 13 for the full type list.
-- -----------------------------------------------------------------------------
DELETE FROM conditions WHERE SourceTypeOrReferenceId = 19 AND SourceEntry = 800012;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceEntry, ConditionTypeOrReference, ConditionValue1, ConditionValue2, Comment)
VALUES
  (19, 800012, 4, 80, 0, 'Den of the Dire only offered at level 80+');
-- =============================================================================
-- END. Reload the four tables above and talk to Scout Brakka to play the chain.
-- =============================================================================
