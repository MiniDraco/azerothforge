-- =====================================================================
-- 38-loose-ends-waypoints.sql
-- Three ways to make creatures move: simple patrol, SmartAI walk, formation.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A) SIMPLE PATROL via waypoint_data (tied to a single spawn's GUID)
--    Step 1: set the spawn to waypoint movement.
--      MovementType: 0 = idle, 1 = random within wander_distance, 2 = waypoint.
--    Step 2: list ordered points keyed by that spawn's GUID.
-- ---------------------------------------------------------------------
-- Suppose our guard spawn has guid 500100:
UPDATE creature SET MovementType = 2, wander_distance = 0 WHERE guid = 500100;

DELETE FROM waypoint_data WHERE id = 500100;
INSERT INTO waypoint_data
  (id, point, position_x, position_y, position_z, orientation, delay,
   move_type, action, action_chance, wpguid) VALUES
  (500100, 1, -8900.0, 545.0, 95.0, 0, 0, 0, 0, 100, 0),
  (500100, 2, -8880.0, 560.0, 95.0, 0, 3000, 0, 0, 100, 0), -- pause 3s here
  (500100, 3, -8895.0, 580.0, 96.0, 0, 0, 0, 0, 100, 0),
  (500100, 4, -8915.0, 560.0, 95.0, 0, 0, 0, 0, 100, 0);
-- move_type: 0 walk, 1 run, 2 land (fly->land), 3 takeoff. delay = ms pause.
-- The path LOOPS automatically. Record paths in-game with .wp add / .wp load
-- instead of typing coords by hand (see Tools table in the lesson).

-- ---------------------------------------------------------------------
-- B) SmartAI WALK — preferred for scripted/cutscene movement.
--    The creature uses SmartAI; on spawn it starts a waypoint path stored
--    in `waypoints` (AzerothCore/Trinity) keyed by the creature ENTRY.
-- ---------------------------------------------------------------------
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900110;

DELETE FROM waypoints WHERE entry = 900110;
INSERT INTO waypoints (entry, pointid, position_x, position_y, position_z, point_comment) VALUES
  (900110, 1, -8900.0, 545.0, 95.0, 'villain enters'),
  (900110, 2, -8885.0, 560.0, 95.0, 'pauses dramatically'),
  (900110, 3, -8870.0, 575.0, 95.0, 'reaches the throne');

-- SMART_ACTION_WP_START (action 53): begin the path above.
-- event 11 = on just-spawned. action_param1 = run(1)/walk(0), param2 = path id.
DELETE FROM smart_scripts WHERE entryorguid = 900110 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, event_type, action_type,
   action_param1, action_param2, target_type, comment) VALUES
  (900110, 0, 0, 11, 53, 0, 900110, 1, 'On spawn - start walking the path');
-- Related actions worth knowing:
--   54 SMART_ACTION_WP_PAUSE   55 SMART_ACTION_WP_STOP   56 SMART_ACTION_WP_RESUME
-- React to reaching a point with event 40 SMART_EVENT_WAYPOINT_REACHED.

-- ---------------------------------------------------------------------
-- C) FORMATIONS — followers keep a fixed offset around a leader.
--    creature_formation keys on the LEADER's guid; each member (incl. the
--    leader pointing at itself) gets an angle + distance from the leader.
-- ---------------------------------------------------------------------
-- leaderGUID 500100, two escorts (member guids 500101, 500102):
DELETE FROM creature_formation WHERE leaderGUID = 500100;
INSERT INTO creature_formation
  (leaderGUID, memberGUID, dist, angle, groupAI, point_1, point_2) VALUES
  (500100, 500100, 0,   0,   2, 0, 0),  -- leader (dist/angle 0)
  (500100, 500101, 3, 120,   2, 0, 0),  -- 3yd at 120deg
  (500100, 500102, 3, 240,   2, 0, 0);  -- 3yd at 240deg
-- groupAI bitmask: 1 = members assist leader, 2 = leader assists members,
-- 4 = members idle when leader idles. The pack moves as a unit on patrol.
