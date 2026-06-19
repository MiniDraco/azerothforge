-- =====================================================================
-- 38-loose-ends-graveyard.sql
-- Graveyards & Spirit Healers for a custom zone.
-- Works on AzerothCore and TrinityCore (table/column names match 3.3.5).
-- =====================================================================
--
-- HOW RESURRECTION WORKS
--   1. A graveyard is a WorldSafeLocs.dbc entry (an ID + map + x/y/z).
--      Thousands already ship in the DBC. To add a brand-new location you
--      must add a row to WorldSafeLocs.dbc (see 38-loose-ends-dbc-notes.txt).
--   2. game_graveyard mirrors that DBC ID + coords so the core can read it
--      from SQL without parsing the DBC at runtime.
--   3. graveyard_zone says "ghosts in zone X release to graveyard ID Y".
--   4. A spirit healer creature (npcflag 16384) lets the ghost resurrect.
--
-- If a zone has NO graveyard_zone row, the player releases to the nearest
-- graveyard the core can find — often on the wrong continent. Always add one.

-- ---------------------------------------------------------------------
-- 1) Register the graveyard location (must match a WorldSafeLocs.dbc ID)
--    Map 0 = Eastern Kingdoms. Coords below are near Northshire as an example.
-- ---------------------------------------------------------------------
DELETE FROM game_graveyard WHERE ID = 9001;
INSERT INTO game_graveyard (ID, Map, x, y, z, Comment) VALUES
  (9001, 0, -8920.0, 560.0, 95.0, 'Cheeky custom-zone graveyard');

-- ---------------------------------------------------------------------
-- 2) Link zone(s) to this graveyard.
--    GhostZone = the zone ID (Area table / .gps in game shows it).
--    Faction:  0 = any, 1 = Horde-only, 2 = Alliance-only.
--    You can list the SAME GhostZone for two graveyards with different
--    factions to give each faction its own.
-- ---------------------------------------------------------------------
DELETE FROM graveyard_zone WHERE ID = 9001 AND GhostZone = 12;
INSERT INTO graveyard_zone (ID, GhostZone, Faction) VALUES
  (9001, 12, 0);   -- zone 12 = Elwynn Forest (swap for your custom zone ID)

-- ---------------------------------------------------------------------
-- 3) The spirit healer creature.
--    npcflag 16384 (0x4000) = UNIT_NPC_FLAG_SPIRITHEALER.
--    16385 here = 16384 (spirit healer) + 1 (gossip) so it greets too.
--    Use the Blizzard spirit-healer model 16542 for the classic ghost look.
-- ---------------------------------------------------------------------
DELETE FROM creature_template WHERE entry = 900190;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_flags,
   type_flags, type, RegenHealth, ScriptName)
VALUES
  (900190, 'Spirit Healer', 'Cheeky Custom Zone', 60, 60, 35, 16384,
   33554432, 0, 10, 1, '');
-- faction 35 = friendly to everyone. unit_flags 33554432 (0x2000000) hides
-- the unit from the living (only ghosts see spirit healers).

-- Model: spirit healers use display 16542 via creature_template_model.
DELETE FROM creature_template_model WHERE CreatureID = 900190;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES
  (900190, 0, 16542, 1.0, 1.0);

-- Spawn it AT the graveyard coords so ghosts arrive next to it.
DELETE FROM creature WHERE id1 = 900190;
INSERT INTO creature (id1, map, position_x, position_y, position_z, orientation, spawntimesecs)
VALUES (900190, 0, -8920.0, 560.0, 95.0, 0.0, 300);
-- NOTE: TrinityCore uses column `id` instead of `id1` in the `creature` table.
--       If this INSERT errors, replace id1 -> id.
