-- =====================================================================
-- 38-loose-ends-quests.sql
-- The full quest-type menu beyond kill/collect (Lesson 06).
-- AzerothCore note: SpecialFlags lives in quest_template_addon.
-- TrinityCore note: same split; older cores had it in quest_template.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) TIMED quest. LimitTime = seconds the player has once accepted.
--    The on-screen timer appears automatically. 0 = no timer.
-- ---------------------------------------------------------------------
UPDATE quest_template SET LimitTime = 600 WHERE ID = 90020;  -- 10 minutes
-- TIP: pair with a SpecialFlags TIMED bit so the quest auto-fails on expiry.

-- ---------------------------------------------------------------------
-- 2) REPEATABLE / DAILY / WEEKLY via SpecialFlags (quest_template_addon).
--    SpecialFlags bitmask:
--      1 = QUEST_SPECIAL_FLAGS_REPEATABLE
--      2 = QUEST_SPECIAL_FLAGS_EXPLORATION_OR_EVENT (completed by script)
--      4 = QUEST_SPECIAL_FLAGS_AUTO_PUSH_EVENT
--      8 = QUEST_SPECIAL_FLAGS_DF_QUEST  (dungeon finder)
--    DAILY/WEEKLY use the Flags column instead:
--      Flags 0x1000 (4096)  = QUEST_FLAGS_DAILY  -> resets at daily reset
--      Flags 0x8000 (32768) = QUEST_FLAGS_WEEKLY -> resets weekly
-- ---------------------------------------------------------------------
-- Make quest 90021 a repeatable daily:
UPDATE quest_template SET Flags = Flags | 4096 WHERE ID = 90021;          -- daily
INSERT INTO quest_template_addon (ID, SpecialFlags) VALUES (90021, 1)
  ON DUPLICATE KEY UPDATE SpecialFlags = SpecialFlags | 1;                -- repeatable

-- ---------------------------------------------------------------------
-- 3) ESCORT quest. The escorted NPC walks a path while you defend it.
--    Build it with SmartAI escort events on the NPC, started by quest accept.
-- ---------------------------------------------------------------------
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900130;

-- Path the escort NPC will walk (waypoints keyed by entry):
DELETE FROM waypoints WHERE entry = 900130;
INSERT INTO waypoints (entry, pointid, position_x, position_y, position_z, point_comment) VALUES
  (900130, 1, -8900, 545, 95, 'start'),
  (900130, 2, -8860, 560, 95, 'midway - ambush spawns here'),
  (900130, 3, -8820, 575, 95, 'safe - turn in');

-- SmartAI: on quest 90022 accepted -> begin escort path; on last point -> credit.
DELETE FROM smart_scripts WHERE entryorguid = 900130 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, event_type, event_param1, action_type,
   action_param1, action_param2, target_type, comment) VALUES
  (900130, 0, 0, 19, 90022, 53, 1, 900130, 1, 'On quest 90022 accepted - start escort (run)'),
  (900130, 0, 1, 40, 3,     33, 90022, 0, 7,   'On reach WP3 - give quest credit to escorter');
-- event 19 = SMART_EVENT_ACCEPTED_QUEST (param1 = quest id).
-- event 40 = SMART_EVENT_WAYPOINT_REACHED (param1 = point id).
-- action 53 = WP_START, action 33 = SMART_ACTION_QUEST_CREDIT.

-- ---------------------------------------------------------------------
-- 4) EXPLORATION / TALK-TO / PvP objectives use the RequiredNpcOrGo cols:
--    RequiredNpcOrGo1..4  (creature entry = talk-to/kill; GO = -entry)
--    RequiredNpcOrGoCount1..4
--    For pure exploration, set SpecialFlags bit 2 and complete via a
--    SmartAI/areatrigger script (Lesson 27).
-- ---------------------------------------------------------------------
-- UPDATE quest_template SET RequiredNpcOrGo1 = 900120, RequiredNpcOrGoCount1 = 1
--  WHERE ID = 90023;   -- "speak to the Concierge"
