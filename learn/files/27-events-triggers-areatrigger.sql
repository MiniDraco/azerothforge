-- ==================================================================
--  EXAMPLE - Area triggers: teleport + scripted walk-in
--  Engine: AzerothCore / TrinityCore (3.3.5a)  -- WORLD database
--
--  WHAT AN AREA TRIGGER IS
--    An invisible 3D volume defined in AreaTrigger.dbc (id + position +
--    radius/box). The CLIENT tells the server "I entered trigger id N".
--    The server then decides what to do based on SQL/script tables.
--
--  THREE WAYS TO REACT TO A TRIGGER id:
--    A) areatrigger_teleport  -> instant teleport to a map/position
--    B) areatrigger_scripts   -> run a named SmartAI/C++ script
--    C) Eluna AREA_TRIGGER hook (see 27-events-triggers-eluna-hooks.lua)
--
--  FINDING TRIGGER IDS
--    - Reuse an existing AreaTrigger.dbc id (no client patch needed).
--    - In-game, walk over a spot and watch the worldserver console; with
--      debug on it prints the trigger id you crossed. Or read AreaTrigger.dbc
--      with a DBC editor (see Tools table in the lesson).
--    - A NEW volume requires a new AreaTrigger.dbc row shipped to BOTH
--      client (in an MPQ patch) and server (extracted DBC). See below.
--
--  APPLY
--    - Run against the world DB, then  .reload all  or restart.
-- ==================================================================

-- ---- A) TELEPORT TRIGGER -----------------------------------------
-- When a player crosses AreaTrigger id 6100, send them to Stormwind
-- (map 0). Target orientation is the facing they arrive with.
-- This is exactly how dungeon-portal entrances work.
DELETE FROM `areatrigger_teleport` WHERE `ID` = 6100;
INSERT INTO `areatrigger_teleport`
  (`ID`, `Name`, `target_map`, `target_position_x`, `target_position_y`,
   `target_position_z`, `target_orientation`)
VALUES
  (6100, 'Cheeky Dungeon Entrance', 0, -8913.23, 554.63, 93.79, 0.0);

--  GATED ENTRANCE (TrinityCore-style): require a level / item / quest
--  before the teleport works. AzerothCore uses areatrigger conditions or
--  the conditions table; TrinityCore exposes columns directly:
-- DELETE FROM `areatrigger_teleport` WHERE `ID` = 6101;
-- INSERT INTO `areatrigger_teleport`
--   (`ID`,`Name`,`target_map`,`target_position_x`,`target_position_y`,
--    `target_position_z`,`target_orientation`)
-- VALUES (6101,'Heroic Cheeky Portal',0,-8913,554,93,0);
--  ...then add a row in `conditions` (SourceTypeOrReferenceId tied to the
--  areatrigger) to require min level / quest complete. See Lesson 13.

-- ---- B) SCRIPTED TRIGGER (SmartAI / named script) ----------------
-- Bind AreaTrigger id 6200 to a script name. SmartAI source_type 2 =
-- AreaTrigger. The smart_scripts row then defines the action.
DELETE FROM `areatrigger_scripts` WHERE `entry` = 6200;
INSERT INTO `areatrigger_scripts` (`entry`, `ScriptName`)
VALUES (6200, 'SmartTrigger');   -- 'SmartTrigger' routes to SmartAI

-- SmartAI for that trigger: on enter, cast a buff + say a line.
DELETE FROM `smart_scripts` WHERE `entryorguid` = 6200 AND `source_type` = 2;
INSERT INTO `smart_scripts`
  (`entryorguid`,`source_type`,`id`,`link`,`event_type`,`event_phase_mask`,
   `event_chance`,`event_flags`,`event_param1`,`event_param2`,`event_param3`,`event_param4`,
   `action_type`,`action_param1`,`action_param2`,`action_param3`,`action_param4`,`action_param5`,`action_param6`,
   `target_type`,`target_param1`,`target_param2`,`target_param3`,`target_x`,`target_y`,`target_z`,`target_o`,
   `comment`)
VALUES
  -- event_type 46 = SMART_EVENT_AREATRIGGER_ONTRIGGER
  (6200, 2, 0, 0, 46, 0, 100, 0, 0, 0, 0, 0,
   11, 48162, 0, 0, 0, 0, 0,   -- action 11 = CAST; spell 48162 = Power Word: Fortitude
   7, 0, 0, 0, 0, 0, 0, 0,     -- target_type 7 = the player who triggered it
   'Cheeky Threshold: buff the player who crosses the line');

-- ==================================================================
--  C) NEW VOLUME (only if you cannot reuse an existing trigger id)
--  AreaTrigger.dbc columns (one row = one trigger volume):
--    ID, ContinentID(map), x, y, z, radius, box_length, box_width,
--    box_height, box_yaw
--  Use a sphere (set radius>0, box=0) or a box (radius=0, box_*>0).
--  After editing the DBC you must:
--    1) ship the patched AreaTrigger.dbc to clients (MPQ patch, Lesson 02/15)
--    2) put the same DBC where the server reads it, then restart.
--  Reusing an existing id avoids all of this - prefer it for prototyping.
-- ==================================================================
