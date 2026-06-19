-- ==================================================================
--  EXAMPLE - A complete custom seasonal event: "Cheeky Festival"
--  Engine: AzerothCore / TrinityCore (3.3.5a)  -- WORLD database
--
--  WHAT THIS DOES
--    1) Defines a recurring game_event (the schedule).
--    2) Ties an event-only NPC, gameobject, and vendor item to it.
--    3) Adds an event-only quest relation.
--    All of this content appears ONLY while the event window is open,
--    and the core spawns/despawns it automatically.
--
--  APPLY
--    - Run against your world DB (acore_world / world).
--    - Then in-game / console:  .reload all   (or restart worldserver)
--    - Test live with:          .event start 90
--
--  KEY UNITS (read carefully - this trips everyone up):
--    occurence  = MINUTES between the START of one run and the next.
--    length     = MINUTES the event stays active each run.
--    start_time = the FIRST time it ever runs (anchor of the schedule).
--    end_time   = stop scheduling after this date (set far in the future).
-- ==================================================================

-- ---- 1) The event itself -----------------------------------------
-- eventEntry must be unique. Vanilla holidays use low ids; pick a high
-- custom id (e.g. 90+) to avoid collisions. Check the table first:
--   SELECT MAX(eventEntry) FROM game_event;
DELETE FROM `game_event` WHERE `eventEntry` = 90;
INSERT INTO `game_event`
  (`eventEntry`, `start_time`, `end_time`, `occurence`, `length`, `holiday`, `description`)
VALUES
  (90, '2026-10-25 00:00:00', '2035-01-01 00:00:00',
   10080,   -- occurence: every 10080 min = 7 days
   1440,    -- length:    active for 1440 min = 1 day each run
   0,       -- holiday: 0 = not tied to a DBC holiday (custom event)
   'Cheeky Festival - weekly 1-day celebration');

-- ---- 2) An NPC that ONLY exists during the event -----------------
-- First spawn the creature normally so it gets a GUID in `creature`,
-- e.g. in-game:  .npc add 190010   then  .npc info  to read its GUID.
-- Suppose the spawned festival herald has guid 500123.
-- Linking it here means the core will NOT spawn it outside the window.
DELETE FROM `game_event_creature` WHERE `eventEntry` = 90 AND `guid` = 500123;
INSERT INTO `game_event_creature` (`eventEntry`, `guid`) VALUES (90, 500123);

-- ---- 3) A gameobject (decoration) only during the event ----------
-- Same idea: spawn a GO (e.g. a festive bonfire) with .gobject add,
-- read its GUID, then bind it. Suppose GO guid 600045.
DELETE FROM `game_event_gameobject` WHERE `eventEntry` = 90 AND `guid` = 600045;
INSERT INTO `game_event_gameobject` (`eventEntry`, `guid`) VALUES (90, 600045);

-- ---- 4) A vendor item sold ONLY during the event -----------------
-- The herald (entry 190010) sells item 190050 (a festival hat) only now.
-- Note: this references the creature ENTRY (npc_vendor uses entry), and
-- the event id is stored NEGATIVE here in some cores - AzerothCore uses
-- a separate game_event_npc_vendor table keyed by guid+item.
DELETE FROM `game_event_npc_vendor` WHERE `eventEntry` = 90 AND `guid` = 500123 AND `item` = 190050;
INSERT INTO `game_event_npc_vendor`
  (`eventEntry`, `guid`, `slot`, `item`, `maxcount`, `incrtime`, `ExtendedCost`)
VALUES
  (90, 500123, 0, 190050, 0, 0, 0);

-- ---- 5) A quest available ONLY during the event ------------------
-- The quest (id 80050) is offered/turned-in only while the event runs.
DELETE FROM `game_event_seasonal_questrelation` WHERE `eventEntry` = 90 AND `questId` = 80050;
INSERT INTO `game_event_seasonal_questrelation` (`questId`, `eventEntry`)
VALUES (80050, 90);

-- ==================================================================
--  OPTIONAL: a one-off WEEKEND DOUBLE-XP window (no content, just a flag)
--  Many servers read an active event id in Eluna and apply a rate.
--  See files/27-events-triggers-eluna-hooks.lua for how to react to it.
-- ==================================================================
DELETE FROM `game_event` WHERE `eventEntry` = 91;
INSERT INTO `game_event`
  (`eventEntry`, `start_time`, `end_time`, `occurence`, `length`, `holiday`, `description`)
VALUES
  (91, '2026-10-30 00:00:00', '2035-01-01 00:00:00',
   10080,  -- weekly
   2880,   -- 2 days (a weekend) = 2880 min
   0,
   'Double XP Weekend (read by Eluna to boost rates)');
