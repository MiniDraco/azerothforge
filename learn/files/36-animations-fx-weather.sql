-- ============================================================================
-- 36-animations-fx-weather.sql
-- World DB:  acore_world (AzerothCore)  /  world (TrinityCore)
--
-- Controls per-zone WEATHER chances (rain / snow / sandstorm). This is the
-- ONE piece of "atmosphere" that is SERVER-side and DB-driven - lighting,
-- skybox and water colour all live in client DBCs (see the lesson tables).
--
-- The server rolls these chances periodically and broadcasts the weather
-- state to every client in the zone, which then renders it using the zone's
-- Light.dbc fog/precipitation settings.
--
-- TABLE: game_weather
--   zone        - zone id (AreaTable.dbc).  e.g. 1519 = Stormwind City
--   spring_*    - chance(0-100) + type for SPRING (rain/snow/storm)
--   summer_*    - chances for SUMMER
--   fall_*      - chances for FALL
--   winter_*    - chances for WINTER
--   ScriptName  - optional C++ weather script hook
--
-- Weather TYPE values:  1 = Rain   2 = Snow   3 = Storm/Sandstorm
-- A "chance" of 0 disables that precipitation that season.
-- ============================================================================

-- Make Elwynn Forest (zone 12) permanently stormy/rainy in every season.
DELETE FROM `game_weather` WHERE `zone` = 12;
INSERT INTO `game_weather`
    (`zone`,
     `spring_rain_chance`, `spring_snow_chance`, `spring_storm_chance`,
     `summer_rain_chance`, `summer_snow_chance`, `summer_storm_chance`,
     `fall_rain_chance`,   `fall_snow_chance`,   `fall_storm_chance`,
     `winter_rain_chance`, `winter_snow_chance`, `winter_storm_chance`,
     `ScriptName`)
VALUES
    (12,
     30, 0, 60,    -- spring: lots of rain & storms
     30, 0, 60,    -- summer
     30, 0, 60,    -- fall
     10, 30, 50,   -- winter: some snow + storms
     '');

-- Make Dun Morogh (zone 1) a perpetual blizzard (snow-heavy all year).
DELETE FROM `game_weather` WHERE `zone` = 1;
INSERT INTO `game_weather`
    (`zone`,
     `spring_rain_chance`, `spring_snow_chance`, `spring_storm_chance`,
     `summer_rain_chance`, `summer_snow_chance`, `summer_storm_chance`,
     `fall_rain_chance`,   `fall_snow_chance`,   `fall_storm_chance`,
     `winter_rain_chance`, `winter_snow_chance`, `winter_storm_chance`,
     `ScriptName`)
VALUES
    (1,
     0, 80, 0,
     0, 80, 0,
     0, 80, 0,
     0, 95, 0,
     '');

-- ----------------------------------------------------------------------------
-- After import:  no SQL reload command exists for game_weather, so either
-- restart worldserver, or use the in-game GM command to test instantly:
--     .wchange 1 1.0      (type 1 = rain, intensity 1.0 = max)
--     .wchange 2 0.5      (type 2 = snow, half intensity)
--     .wchange 0 0        (clear weather)
-- ----------------------------------------------------------------------------
