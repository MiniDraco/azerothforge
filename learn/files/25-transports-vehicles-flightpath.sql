-- =====================================================================
-- 25-transports-vehicles-flightpath.sql
-- Complete worked example: a brand-new round-trip flight path between
-- two CUSTOM towns ("Cheekyport" and "Pearl Harbor"), AzerothCore.
--
-- This is the SERVER half. It assumes you have ALREADY edited and shipped
-- (to BOTH client Data\dbc and server data/dbc) these DBC rows:
--
--   TaxiNodes.dbc
--     ID=600  Map=0  X=-9000 Y=300  Z=60  Name="Cheekyport"   Flags=3  MountA=541  MountH=2224
--     ID=601  Map=0  X=-8400 Y=1500 Z=10  Name="Pearl Harbor" Flags=3  MountA=541  MountH=2224
--
--   TaxiPath.dbc
--     ID=9100  From=600 To=601  Cost=1000   (10 silver)
--     ID=9101  From=601 To=600  Cost=1000   (the RETURN leg -- never forget it)
--
--   TaxiPathNode.dbc   (waypoints, NodeIndex ascends in travel order)
--     -- path 9100  Cheekyport -> Pearl Harbor
--     ID=70000 Path=9100 Node=0 Map=0 X=-9000 Y=300  Z=60 Flags=0 Delay=0
--     ID=70001 Path=9100 Node=1 Map=0 X=-8700 Y=900  Z=80 Flags=0 Delay=0
--     ID=70002 Path=9100 Node=2 Map=0 X=-8400 Y=1500 Z=12 Flags=0 Delay=0
--     -- path 9101  Pearl Harbor -> Cheekyport (reverse)
--     ID=70010 Path=9101 Node=0 Map=0 X=-8400 Y=1500 Z=12 Flags=0 Delay=0
--     ID=70011 Path=9101 Node=1 Map=0 X=-8700 Y=900  Z=80 Flags=0 Delay=0
--     ID=70012 Path=9101 Node=2 Map=0 X=-9000 Y=300  Z=60 Flags=0 Delay=0
--
-- NodeIndex 0 of each path MUST sit on the flightmaster's TaxiNode coords,
-- or the gryphon spawns away from the player and the ride looks broken.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) The two flightmaster creatures (npcflag 8192 = FLIGHTMASTER).
--    Custom id range 990xxx to stay clear of Blizzard ids.
-- ---------------------------------------------------------------------
DELETE FROM `creature_template` WHERE `entry` IN (990600, 990601);
INSERT INTO `creature_template`
  (`entry`,`modelid1`,`name`,`subname`,`minlevel`,`maxlevel`,`faction`,
   `npcflag`,`unit_class`,`type`,`AIName`)
VALUES
  (990600, 4499, 'Wing Commander Cheeky', 'Flight Master', 80, 80, 35,
   8192, 1, 7, ''),
  (990601, 4499, 'Skipper Pearl',          'Flight Master', 80, 80, 35,
   8192, 1, 7, '');

-- ---------------------------------------------------------------------
-- 2) Tell AzerothCore which TaxiNode each flightmaster represents.
--    (TrinityCore: skip this table; it uses nearest-node proximity.)
-- ---------------------------------------------------------------------
DELETE FROM `npc_taxi_nodes` WHERE `node_id` IN (600, 601);
INSERT INTO `npc_taxi_nodes` (`node_id`,`path`,`name`) VALUES
  (600, 0, 'Cheekyport flightmaster'),
  (601, 0, 'Pearl Harbor flightmaster');
-- NOTE: column names vary by AC revision. Older revs use
-- (`entry`,`node`); newer use a creature->node link in `creature_template`
-- via a separate mechanism. Confirm with: DESC npc_taxi_nodes;

-- ---------------------------------------------------------------------
-- 3) Spawn the two flightmasters exactly on their TaxiNode coordinates.
-- ---------------------------------------------------------------------
DELETE FROM `creature` WHERE `id1` IN (990600, 990601) OR `id` IN (990600,990601);
INSERT INTO `creature`
  (`id1`,`map`,`position_x`,`position_y`,`position_z`,`orientation`,
   `spawntimesecs`,`MovementType`)
VALUES
  (990600, 0, -9000, 300,  60, 0, 300, 0),
  (990601, 0, -8400, 1500, 10, 0, 300, 0);
-- On older AC/TC the column is `id` not `id1` -- adjust to your schema.

-- ---------------------------------------------------------------------
-- 4) (Optional) auto-grant both nodes to a test character so you can
--    fly immediately without walking to discover them. Run on the AUTH
--    or CHARACTERS db as appropriate, or just .tele to each flightmaster.
-- ---------------------------------------------------------------------
-- The clean way is in-game:  .npc add 990600 / .npc add 990601, walk up.
