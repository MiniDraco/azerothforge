-- ===========================================================================
-- 15-world-editing-custom-zone.sql
-- Server-side glue for a CUSTOM ZONE / CUSTOM MAP you built in Noggit.
--
-- WHAT THIS DOES
--   The geometry of a new zone lives in DBC + ADT/WDT files (client + extractor
--   side). But to let players REACH it and to anchor content there, the server
--   needs a few rows: a graveyard so the dead respawn somewhere sane, a GM
--   teleport target, and (optionally) a "go to zone" command target.
--
--   Replace the placeholders before running:
--     @MAP_ID   = the new Map.dbc id you assigned (use a high number, e.g. 700)
--     @ZONE_ID  = the AreaTable.dbc id of your zone
--     X / Y / Z = a safe spawn coordinate INSIDE your zone (read it off Noggit)
--     O         = facing orientation in radians (0 = north)
--
-- HOW TO APPLY
--   AzerothCore: run against the WORLD db (acore_world) AND characters db where
--                noted. Easiest: import via the module data/sql/ folder, or paste
--                into HeidiSQL with the right database selected.
--   TrinityCore: same tables exist; `game_tele` and `graveyard` are identical.
--
--   These rows assume the Map.dbc/AreaTable.dbc/WDT already exist client-side
--   AND have been re-extracted into maps/vmaps/mmaps. SQL alone does nothing
--   if the map data is missing.
-- ===========================================================================

SET @MAP_ID  := 700;        -- <-- your new Map.dbc id
SET @ZONE_ID := 5000;       -- <-- your new AreaTable.dbc id
SET @X       := 100.0;      -- <-- safe spawn X inside the zone
SET @Y       := 100.0;      -- <-- safe spawn Y
SET @Z       := 80.0;       -- <-- ground Z (a hair above the terrain)
SET @O       := 0.0;        -- <-- facing, radians

-- ---------------------------------------------------------------------------
-- 1) A GM teleport target so you (and .tele) can jump to the zone.
--    WORLD db: acore_world.game_tele
-- ---------------------------------------------------------------------------
DELETE FROM `game_tele` WHERE `name` = 'mymapcenter';
INSERT INTO `game_tele` (`id`,`position_x`,`position_y`,`position_z`,`orientation`,`map`,`name`) VALUES
  ((SELECT IFNULL(MAX(t.`id`),0)+1 FROM `game_tele` t), @X, @Y, @Z, @O, @MAP_ID, 'mymapcenter');
-- In game:  .tele mymapcenter

-- ---------------------------------------------------------------------------
-- 2) A graveyard so players who die in the zone respawn there, not at 0,0,0.
--    Two parts: the graveyard location (worldsafelocs is a DBC, so we use the
--    server's graveyard link table) + linking it to the zone.
--    AzerothCore WORLD db: game_graveyard  +  graveyard_zone
-- ---------------------------------------------------------------------------
SET @GY_ID := 5000;         -- <-- pick a free game_graveyard id
DELETE FROM `game_graveyard` WHERE `ID` = @GY_ID;
INSERT INTO `game_graveyard` (`ID`,`Map`,`x`,`y`,`z`,`Comment`) VALUES
  (@GY_ID, @MAP_ID, @X, @Y, @Z, 'My custom zone graveyard');

DELETE FROM `graveyard_zone` WHERE `ID` = @GY_ID AND `GhostZone` = @ZONE_ID;
INSERT INTO `graveyard_zone` (`ID`,`GhostZone`,`Faction`) VALUES
  (@GY_ID, @ZONE_ID, 0);    -- Faction 0 = both; 67 Horde / 469 Alliance to split

-- ---------------------------------------------------------------------------
-- 3) (Optional) A test NPC anchored in the zone to prove pathing/collision.
--    Spawn an existing creature (entry 6 = Kobold Vermin works as a dummy).
--    WORLD db: acore_world.creature
-- ---------------------------------------------------------------------------
DELETE FROM `creature` WHERE `id1` = 6 AND `map` = @MAP_ID;   -- AC uses id1; TC uses `id`
INSERT INTO `creature`
  (`id1`,`map`,`zoneId`,`areaId`,`spawnMask`,`PhaseId`,`position_x`,`position_y`,`position_z`,`orientation`,`spawntimesecs`)
VALUES
  (6, @MAP_ID, @ZONE_ID, @ZONE_ID, 1, 0, @X+5, @Y+5, @Z, @O, 300);
-- After spawning: walk near it. If it can chase you, mmaps for the map are good.
-- If it stands frozen, your mmaps were not re-generated for @MAP_ID.

-- ===========================================================================
-- AFTER RUNNING: restart worldserver (or  .reload game_tele  /  .reload graveyard
-- where supported), then  .tele mymapcenter  in game.
-- ===========================================================================
