-- ==================================================================
--  EXAMPLE - A two-phase SmartAI boss: "Cheeky Flamelord" (entry 900200)
--  Run against the WORLD database (AzerothCore: acore_world / TrinityCore: world).
--
--  Demonstrates:
--    * AIName='SmartAI'
--    * event_phase_mask to split a fight into phases
--    * ACTION 22 (SET_EVENT_PHASE) to switch phases at 50% HP
--    * ACTION 11 (CAST), 1 (TALK), 12 (SUMMON_CREATURE)
--    * creature_text lines (yell + emote)
--
--  Spell / add ids below are placeholders - swap for real ones on your core.
-- ==================================================================

-- ---- 0) make the boss use SmartAI -------------------------------------------
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900200;

-- ---- 1) the script rows -----------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900200 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, event_param3, event_param4,
   action_type, action_param1, action_param2, action_param3,
   target_type, target_param1, target_param2, comment) VALUES

-- On aggro (any phase): yell, then start in phase 1. event 4=AGGRO, action 1=TALK, target 1=SELF
(900200, 0, 0, 1, 4, 0, 100, 0, 0, 0, 0, 0,  1, 0, 0, 0,  1, 0, 0, 'Flamelord - aggro - yell'),
(900200, 0, 1, 0, 61,0, 100, 0, 0, 0, 0, 0, 22, 1, 0, 0,  1, 0, 0, 'Flamelord - aggro - set phase 1'),   -- 61=LINK, 22=SET_EVENT_PHASE

-- PHASE 1 only (phase mask 1): every 6-9s cast Fireball at victim. 0=UPDATE_IC, 11=CAST, target 2=VICTIM
(900200, 0, 2, 0, 0, 1, 100, 0, 6000, 9000, 6000, 9000, 11, 30000, 0, 0,  2, 0, 0, 'Flamelord P1 - cast Fireball'),

-- At 50% HP (any phase, but fires once): switch to phase 2 + emote. 2=HEALTH_PCT, action 22=SET_EVENT_PHASE
(900200, 0, 3, 4, 2, 0, 100, 0, 0, 50, 0, 0,  22, 2, 0, 0,  1, 0, 0, 'Flamelord - 50% - go to phase 2'),
(900200, 0, 4, 0, 61,0, 100, 0, 0, 0, 0, 0,    1, 1, 0, 0,  1, 0, 0, 'Flamelord - 50% - yell (linked)'),

-- PHASE 2 only (phase mask 2): summon 2 adds once on entering, then AoE every 5s
(900200, 0, 5, 0, 0, 2, 100, 0, 1000, 1000, 0, 0, 12, 900201, 1, 30000,  1, 0, 0, 'Flamelord P2 - summon add (TempSummon 30s)'),  -- 12=SUMMON_CREATURE
(900200, 0, 6, 0, 0, 2, 100, 0, 5000, 8000, 5000, 8000, 11, 30002, 0, 0,  1, 0, 0, 'Flamelord P2 - AoE Flame Nova'),

-- On death (any phase): yell. 6=DEATH
(900200, 0, 7, 0, 6, 0, 100, 0, 0, 0, 0, 0,  1, 2, 0, 0,  1, 0, 0, 'Flamelord - death - yell'),

-- On reset/evade: back to phase 1 so a wipe restarts clean. 25=RESET
(900200, 0, 8, 0, 25,0, 100, 0, 0, 0, 0, 0, 22, 1, 0, 0,  1, 0, 0, 'Flamelord - reset - phase 1');

-- ---- 2) the spoken lines ----------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900200;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, Duration, Sound, comment) VALUES
  (900200, 0, 0, 'You dare enter MY hall?!',          14, 0, 100, 0, 0, 0, 'aggro yell'),
  (900200, 1, 0, '%s erupts into white-hot flame!',    16, 0, 100, 0, 0, 0, 'phase-2 boss emote'),   -- Type 16 = BOSS_EMOTE, %s = name
  (900200, 2, 0, 'The... embers... fade...',           14, 0, 100, 0, 0, 0, 'death yell');

-- ==================================================================
-- APPLY:
--   1) run this file against the world DB
--   2) in the worldserver console / in-game GM:
--        .reload smart_scripts
--        .reload creature_text
--        .npc add 900200      (spawns it where you stand)
--   3) pull it, fight to 50%, watch it flip to phase 2 and summon adds.
-- ==================================================================
