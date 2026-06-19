-- ==================================================================
--  EXAMPLE - A moving transport (boat) on a custom route
--  Run against the WORLD database.  REQUIRES one DBC edit (below).
--
--  A "moving transport" (boat/zeppelin) is a GameObject of
--  type 11 = MO_TRANSPORT that follows a TaxiPath. Three pieces:
--
--    gameobject_template (type 11)  the boat model + behaviour
--    transports (SQL)               registers it + points at a path
--    TaxiPath.dbc / TaxiPathNode.dbc the route (positions + timings)
--
--  EASIEST ROUTE: reuse an existing TaxiPath that already has nodes
--  in the client (so no DBC edit). The example below reuses the
--  Booty Bay <-> Ratchet ship path id (a real 3.3.5 transport path)
--  so you can see a custom-named boat run a real route immediately,
--  then swap to your own path later.
--
--  CORE NOTE: AzerothCore uses the `transports` table. TrinityCore
--  3.3.5 uses `transports` too (same key columns: entry, name,
--  spawnMask). Older TC forks used `period`; AC derives period from
--  the path. Column set shown is AzerothCore.
-- ==================================================================

-- 1) The transport GameObject template (type 11) ------------------
--    Data0 = the taxiPathId this boat follows.
--    displayId 3015 = the Booty Bay / Ratchet ship model.
DELETE FROM `gameobject_template` WHERE `entry` = 990111;
INSERT INTO `gameobject_template`
  (`entry`,`type`,`displayId`,`name`,`IconName`,`castBarCaption`,`unk1`,`size`,
   `Data0`,`Data1`,`Data2`,`Data3`,`Data4`,`Data5`,`Data6`,`Data7`,`flags`)
VALUES
  (990111, 11, 3015, 'The Cheeky Pearl', '', '', '', 1,
   2,    -- Data0: taxiPathId to follow (2 = an existing ship path)
   0, 0, 0, 0, 0, 0, 0,
   40);  -- flags: 40 = TRANSPORT-ish flag set used by ships

-- 2) Register it as a moving transport ----------------------------
DELETE FROM `transports` WHERE `entry` = 990111;
INSERT INTO `transports` (`entry`,`name`,`ScriptName`)
VALUES (990111, 'The Cheeky Pearl', '');

-- APPLY (reuse path):  source this file, then RESTART worldserver
--   (transports load at startup; .reload does NOT respawn them).
--   The named ship now runs the existing path on the relevant map.

-- ------------------------------------------------------------------
-- 3) A BRAND-NEW ROUTE (requires DBC editing - do this in dbc/) ----
-- ------------------------------------------------------------------
-- TaxiPath.dbc  : one new row = your path id.
--   Col 1 ID            e.g. 9000   (your path id; put it in Data0)
--   Col 2 FromTaxiNode  0   (transports can use 0/0)
--   Col 3 ToTaxiNode    0
--   Col 4 Cost          0
--
-- TaxiPathNode.dbc : one row PER waypoint, in travel order.
--   Col 1  ID           unique row id
--   Col 2  PathID       9000   (matches your TaxiPath row)
--   Col 3  NodeIndex    0,1,2,... order along the path
--   Col 4  MapID        the map the boat sails on (0 = Eastern Kingdoms)
--   Col 5  X            world X of this waypoint
--   Col 6  Y            world Y
--   Col 7  Z            world Z
--   Col 8  Flags        0 normal, 1 = ARRIVAL EVENT / stop here
--   Col 9  Delay        seconds to PAUSE at this node (docking time)
--   Col 10 ArrivalEvent / Col 11 DepartureEvent  (GameEvent ids; 0)
--
--   Example two-dock loop (dock A -> dock B -> back):
--     row  path  idx  map     X        Y        Z      flag delay
--     701  9000  0    0    -8400.0  1200.0   5.0      1    20   <- dock A, wait 20s
--     702  9000  1    0    -8600.0  1000.0   5.0      0    0
--     703  9000  2    0    -8900.0   700.0   5.0      0    0
--     704  9000  3    0    -9100.0   400.0   5.0      1    20   <- dock B, wait 20s
--     705  9000  4    0    -8900.0   700.0   5.0      0    0
--     706  9000  5    0    -8600.0  1000.0   5.0      0    0
--   (loop wraps from last index back to index 0 automatically.)
--
-- Then set gameobject_template.Data0 = 9000 for entry 990111,
-- ship BOTH edited .dbc files to client Data\dbc AND server data/dbc,
-- and RESTART worldserver. The client must have the same DBCs or
-- players will rubber-band / not see the boat move.
