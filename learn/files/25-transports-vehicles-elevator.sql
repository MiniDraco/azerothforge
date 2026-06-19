-- ==================================================================
--  EXAMPLE - Reuse an existing elevator GameObject (type 15)
--  Spawns a working, animated lift with NO DBC editing required.
--  Run against the WORLD database.
--
--  Why type 15 (MO_TRANSPORT / "elevator" in 3.3.5 GO templates):
--    An elevator is a GameObject whose movement is baked into its
--    .m2/.mdx animation + a tiny TransportAnimation path that ships
--    in the client. You do NOT author waypoints for it - you just
--    spawn an existing one and it rises/falls on its own.
--
--  This reuses Ulduar's working lift model (display already in the
--  client on every 3.3.5a install), so it animates with zero patch.
--
--  CORE NOTE: identical on AzerothCore and TrinityCore for 3.3.5.
--  On TrinityCore the spawn table is `gameobject` (same columns).
-- ==================================================================

-- 1) The template -------------------------------------------------
--    type 15 = elevator. Data0 = the "pause/path" timing handle
--    (taxiPathId for some lifts; 0 = use the model's own anim loop).
DELETE FROM `gameobject_template` WHERE `entry` = 990150;
INSERT INTO `gameobject_template`
  (`entry`,`type`,`displayId`,`name`,`IconName`,`castBarCaption`,`unk1`,`size`,
   `Data0`,`Data1`,`Data2`,`Data3`,`Data4`,`Data5`,`Data6`,`Data7`,`flags`)
VALUES
  (990150, 15, 7079, 'Cheeky Cargo Lift', '', '', '', 1,
   0,    -- Data0: taxiPathId for scripted lifts; 0 = self-animating
   0, 3, 0, 0, 0, 0, 0,
   0);   -- flags

-- 2) The spawn ----------------------------------------------------
--    Place it at a shaft you built. position_z is the lift's home
--    (lowest) point; the model animates up/down from there.
DELETE FROM `gameobject` WHERE `id` = 990150;
INSERT INTO `gameobject`
  (`guid`,`id`,`map`,`zoneId`,`areaId`,`spawnMask`,`phaseMask`,
   `position_x`,`position_y`,`position_z`,`orientation`,
   `rotation0`,`rotation1`,`rotation2`,`rotation3`,
   `spawntimesecs`,`animprogress`,`state`)
VALUES
  (NULL, 990150, 0, 0, 0, 1, 1,
   -8830.0, 620.0, 93.0, 0.0,
   0, 0, 0, 1,
   0, 0, 1);

-- APPLY:  source this file, then in-game:
--   .reload gameobject_template
--   .go xyz -8830 620 95 0      (stand near it)
-- The lift should rise and fall on its own. To ride, stand on the
-- platform - the GameObject's "transport" collision carries you.
--
-- DON'T see it move?  Pick a different displayId of a known-good
-- lift (e.g. 195 Undercity, 7004 Ulduar) - some display ids have no
-- baked animation. Browse displays with a GO display list / WMV.
