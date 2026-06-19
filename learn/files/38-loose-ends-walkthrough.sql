-- =====================================================================
-- 38-loose-ends-walkthrough.sql
-- COMPLETE WORKED EXAMPLE: a custom-zone graveyard, start to finish.
-- Scenario: you built "Cheekymoor" (zone id 9999 in your custom map),
-- players die there, and right now they release to a graveyard on the
-- wrong continent. We fix it end-to-end and add a greeting spirit healer.
--
-- Works on AzerothCore AND TrinityCore. The ONLY difference is the spawn
-- table column: AzerothCore = `id1`, TrinityCore = `id`. Both forms shown.
-- Run order matters; run top to bottom in HeidiSQL against the WORLD db.
-- =====================================================================

-- ---------------------------------------------------------------------
-- STEP 0 (in-game, not SQL): find your zone id and exact coords.
--   Stand where you want the graveyard, type:  .gps
--   It prints  Map: 0  Zone: 9999  Area: 9999  X: -8920 Y: 560 Z: 95
--   Copy Map, Zone, and X/Y/Z below. We use map 0 here for testability.
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- STEP 1: register the graveyard location.
--   ID 9001 MUST also exist as a WorldSafeLocs.dbc row (see
--   38-loose-ends-dbc-notes.txt). For map 0/1/571 you can reuse an
--   existing WorldSafeLocs id and skip the DBC edit entirely.
-- ---------------------------------------------------------------------
DELETE FROM game_graveyard WHERE ID = 9001;
INSERT INTO game_graveyard (ID, Map, x, y, z, Comment) VALUES
  (9001, 0, -8920.0, 560.0, 95.0, 'Cheekymoor graveyard');
-- EXPECTED: 1 row inserted.

-- ---------------------------------------------------------------------
-- STEP 2: link the zone to the graveyard.
--   GhostZone = 9999 (your zone). Faction 0 = both factions use it.
-- ---------------------------------------------------------------------
DELETE FROM graveyard_zone WHERE ID = 9001 AND GhostZone = 9999;
INSERT INTO graveyard_zone (ID, GhostZone, Faction) VALUES
  (9001, 9999, 0);
-- EXPECTED: 1 row inserted.

-- ---------------------------------------------------------------------
-- STEP 3: the spirit healer creature template.
--   npcflag 16385 = 16384 (SPIRITHEALER) + 1 (GOSSIP) so it greets.
--   faction 35 = friendly to all. unit_flags 33554432 = hidden from living.
-- ---------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900190;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_flags,
   type, RegenHealth, ScriptName)
VALUES
  (900190, 'Spirit Healer', 'Cheekymoor', 60, 60, 35, 16385,
   33554432, 1, 1, '');
-- EXPECTED: 1 row inserted.

-- Model 16542 = the classic translucent angel.
DELETE FROM creature_template_model WHERE CreatureID = 900190;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900190, 0, 16542, 1.0, 1.0);
-- TrinityCore note: older TC builds put the model in
-- creature_template.modelid1 instead. If creature_template_model errors,
-- add modelid1 = 16542 to the INSERT in step 3.

-- ---------------------------------------------------------------------
-- STEP 4: spawn the healer AT the graveyard coords (ghost arrives next to it).
--   AzerothCore form (id1):
-- ---------------------------------------------------------------------
DELETE FROM creature WHERE id1 = 900190;
INSERT INTO creature (id1, map, position_x, position_y, position_z, orientation, spawntimesecs)
VALUES (900190, 0, -8920.0, 560.0, 95.0, 0.0, 300);
-- TrinityCore form (replace the two lines above with):
--   DELETE FROM creature WHERE id = 900190;
--   INSERT INTO creature (id, map, position_x, position_y, position_z, orientation, spawntimesecs)
--   VALUES (900190, 0, -8920.0, 560.0, 95.0, 0.0, 300);
-- EXPECTED: 1 row inserted.

-- ---------------------------------------------------------------------
-- STEP 5 (in-game): apply without a full restart.
--   .reload graveyard_zone        -- AC supports this; on TC, .reload all or restart
--   .reload creature_template
--   Then near the spawn:  .respawn   (or  .reload creature  / relog)
--
-- VERIFY:
--   1) Walk into Cheekymoor (zone 9999), die (.die on yourself as GM,
--      or jump off something), and press Release Spirit.
--   2) You should reappear as a ghost AT -8920/560/95, standing in front
--      of the translucent Spirit Healer.
--   3) Click it -> resurrect with res sickness. Done.
--
--   If you release to the WRONG place: graveyard_zone GhostZone != your
--   real zone id (re-check .gps), or you didn't reload. See the lesson's
--   Troubleshooting table.
-- ---------------------------------------------------------------------
