-- ==================================================================
--  EXAMPLE - A patrolling guard with combat behavior: "Cheeky Watchman"
--  Entry 900210.  Run against the WORLD database.
--
--  Demonstrates:
--    * ACTION 53 (START_WAYPOINT) driving a waypoints path
--    * waypoints table (the path the NPC walks)
--    * combat events that interrupt the walk and resume after
--    * event 58 (WAYPOINT_REACHED) to talk at a specific point
-- ==================================================================

UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900210;

-- ---- 1) define the path the guard walks (x,y,z per point) --------------------
--  point_id 1..N, in walk order. Fill in real coords from .gps in-game.
DELETE FROM waypoints WHERE entry = 900210;
INSERT INTO waypoints (entry, pointid, position_x, position_y, position_z, point_comment) VALUES
  (900210, 1, -8920.0, -130.0, 80.0, 'gate'),
  (900210, 2, -8905.0, -110.0, 80.0, 'corner'),
  (900210, 3, -8905.0,  -80.0, 80.0, 'far post'),
  (900210, 4, -8920.0, -100.0, 80.0, 'return');

-- ---- 2) the script ----------------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900210 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2,
   action_type, action_param1, action_param2, action_param3,
   target_type, comment) VALUES

-- Out of combat, just spawned/reset: begin walking the path.
-- event 1 = UPDATE_OOC (first tick OOC), action 53 = START_WAYPOINT (path id, run=0, repeat=1)
(900210, 0, 0, 0, 1, 0, 100, 0, 0, 0,  53, 0, 0, 1,  1, 'Watchman - OOC - start patrol (loop)'),

-- At waypoint 3, salute. event 58 = WAYPOINT_REACHED (param1 = point id, param2 = path id)
(900210, 0, 1, 0, 58, 0, 100, 0, 3, 0,  5, 66, 0, 0,  1, 'Watchman - at point 3 - salute emote'),  -- 5=PLAY_EMOTE 66=SALUTE

-- On aggro: yell and the patrol auto-pauses while in combat.
(900210, 0, 2, 0, 4, 0, 100, 0, 0, 0,  1, 0, 0, 0,  1, 'Watchman - aggro - yell'),

-- In combat every 4-6s: a melee Strike on the victim.
(900210, 0, 3, 0, 0, 0, 100, 0, 4000, 6000, 11, 78, 0, 0,  2, 'Watchman - IC - cast Strike'),

-- On evade (lost the target): the path resumes automatically; say a line. 7 = EVADE
(900210, 0, 4, 0, 7, 0, 100, 0, 0, 0,  1, 1, 0, 0,  1, 'Watchman - evade - resume patrol line');

-- ---- 3) lines ---------------------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900210;
INSERT INTO creature_text (CreatureID, GroupID, ID, Text, Type, Language, Probability, comment) VALUES
  (900210, 0, 0, 'Halt! Intruder!',         12, 0, 100, 'aggro say'),
  (900210, 1, 0, 'Back to my rounds.',       12, 0, 100, 'evade say');

-- ==================================================================
-- APPLY:
--   run this file, then:
--     .reload smart_scripts
--     .reload waypoints
--     .reload creature_text
--     .npc add 900210
--   Tip: stand on each patrol point and type  .gps  to read real x/y/z.
-- ==================================================================
