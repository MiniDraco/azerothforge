-- ==================================================================
--  EXAMPLE - Spawn a creature by SQL (version-controlled placement).
--
--  GM commands (.npc add) are great for prototyping, but for a RELEASE
--  you want the spawn baked into SQL so it recreates on any server.
--
--  Workflow:
--    1) .npc add 900100        place it in-game where you want it
--    2) .npc info              read back the exact coordinates
--    3) copy those numbers into the INSERT below
--    4) ship this file in your package (lesson 18)
-- ==================================================================

-- ---- AZEROTHCORE schema (column is id1) --------------------------
-- map 0 = Eastern Kingdoms. The coords below are near Stormwind.
DELETE FROM creature WHERE id1 = 900100;
INSERT INTO creature (
  id1,            -- creature_template.entry to spawn
  map,            -- map id (0 EK, 1 Kalimdor, 530 Outland, 571 Northrend)
  zoneId, areaId, -- 0 = let the core auto-resolve
  spawnMask,      -- 1 = normal difficulty
  phaseMask,      -- 1 = base phase (see lesson 13)
  position_x, position_y, position_z, orientation,
  spawntimesecs,  -- respawn delay after death (seconds)
  wander_distance,-- how far it roams if MovementType = 1
  MovementType    -- 0 idle, 1 random, 2 waypoints
) VALUES (
  900100, 0, 0, 0, 1, 1,
  -8913.2, 554.6, 93.8, 3.14,
  300,            -- respawns 5 min after death
  10,             -- roams up to 10 yards
  1               -- random roam
);

-- ---- TRINITYCORE schema (column is id, slightly different set) ----
-- DELETE FROM creature WHERE id = 900100;
-- INSERT INTO creature
--   (id, map, spawnMask, phaseMask, position_x, position_y, position_z,
--    orientation, spawntimesecs, wander_distance, MovementType)
-- VALUES
--   (900100, 0, 1, 1, -8913.2, 554.6, 93.8, 3.14, 300, 10, 1);

-- ------------------------------------------------------------------
-- APPLY: run this file, then in-game:
--   .reload creature_template   (if the template changed)
--   .respawn                    (force nearby respawn) -- or relog
-- To find your spawn later: .go creature <guid from .npc info>
-- ==================================================================
