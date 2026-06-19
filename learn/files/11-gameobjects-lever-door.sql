-- ==================================================================
--  EXAMPLE - A lever (BUTTON) that opens a DOOR via SmartAI
--  Lever entry 900301, Door entry 900302.  Run against the WORLD database.
--
--  Demonstrates:
--    * type 1 BUTTON and type 0 DOOR templates
--    * SmartAI on a GAMEOBJECT (source_type = 1)
--    * event 70 (GO_STATE_CHANGED / on used) -> action that opens the door
--    * targeting another gameobject by its spawn (GUID) or by closest entry
--
--  CORE NOTE: gameobject SmartAI works on both AzerothCore and
--  TrinityCore. The "open a door" action differs slightly:
--    AzerothCore/TrinityCore action 99 = GO_SET_GO_STATE? No -
--    use action 102 ACTIVATE_GOBJECT (param1 = GO_USE) on the door,
--    OR set the door's start state and let the trap/link handle it.
--  The reliable, portable way shown here: lever's ON_USE fires a
--  SmartAI action that activates the linked door GUID.
-- ==================================================================

-- ---- 1) the door (type 0 DOOR) ---------------------------------------------
DELETE FROM gameobject_template WHERE entry = 900302;
INSERT INTO gameobject_template (entry, type, displayId, name, IconName, size, Data0, Data1)
VALUES
  --  type 0 DOOR:  Data0 = startOpen (0 = starts closed), Data1 = lockId (0 = none)
  (900302, 0, 411, 'Cheeky Vault Door', '', 1.0, 0, 0);

-- ---- 2) the lever (type 1 BUTTON) ------------------------------------------
DELETE FROM gameobject_template WHERE entry = 900301;
INSERT INTO gameobject_template (entry, type, displayId, name, IconName, size, Data0, Data1, Data2)
VALUES
  --  type 1 BUTTON:  Data0 = startOpen, Data1 = lockId (0 = anyone can pull),
  --                  Data2 = autoCloseTime (ms; 0 = stays in pulled state)
  (900301, 1, 321, 'Cheeky Vault Lever', 'Use', 1.0, 0, 0, 0);

-- ---- 3) spawn both (set real coords; door GUID is captured below) ----------
--  Spawn in-game with  .gobject add 900301  and  .gobject add 900302  for real coords.
--  Manual example so the SmartAI link is concrete; note the door's fixed GUID 5000302.
DELETE FROM gameobject WHERE id IN (900301, 900302);
INSERT INTO gameobject
  (guid, id, map, spawnMask, phaseMask, position_x, position_y, position_z, orientation,
   rotation0, rotation1, rotation2, rotation3, spawntimesecs, animprogress, state)
VALUES
  (5000301, 900301, 0, 1, 1, -8915.0, 550.0, 93.8, 0.0, 0,0,0,0, 0, 0, 1),  -- the lever
  (5000302, 900302, 0, 1, 1, -8918.0, 545.0, 93.8, 0.0, 0,0,0,0, 0, 0, 1);  -- the door (closed)

-- ---- 4) SmartAI on the LEVER (source_type 1 = gameobject) -------------------
--  We attach the script to the lever's spawn GUID so it is unique.
--  entryorguid = -GUID for a per-spawn script (negative = "this exact spawn").
DELETE FROM smart_scripts WHERE entryorguid = -5000301 AND source_type = 1;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2,
   action_type, action_param1, action_param2, action_param3,
   target_type, target_param1, target_param2, target_param3, target_x, target_y, target_z, target_o,
   comment)
VALUES
  -- event 70 = GAMEOBJECT_STATE_CHANGED (fires when the lever is used/pulled)
  -- action 11 in gobject context is not cast; use action 102 = ACTIVATE_GAMEOBJECT
  --   action_param1 = 0 (GO_USE) opens the targeted door.
  -- target_type 14 = GAMEOBJECT_DISTANCE (closest GO of given entry) with target_param1 = door entry,
  --   target_param2 = search range in yards.
  (-5000301, 1, 0, 0, 70, 0, 100, 0, 0, 0,
   102, 0, 0, 0,
   14, 900302, 30, 0, 0,0,0,0,
   'Lever - on used - open the nearby Vault Door');

-- ==================================================================
-- APPLY:
--   run this file, then in the worldserver console (or as GM):
--     .reload gameobject_template
--     .reload smart_scripts
--   New gameobject spawns load at worldserver startup - restart the
--   worldserver (or use .gobject add for live testing).
--
-- VERIFY:  pull the lever -> the nearby door opens.  If nothing happens,
--   confirm the door is within 30 yards and the entries/GUIDs match.
--   .gobject info  while targeting a GO prints its GUID and entry.
--
-- ALT (Eluna): instead of SmartAI, RegisterGameObjectEvent(900301, 14, fn)
--   and call door:SetGoState(0) on the looked-up door - see the lesson.
-- ==================================================================
