-- ==================================================================
--  EXAMPLE - A rideable siege vehicle (driver + gunner seats)
--  Run against the WORLD database.  REUSES existing Vehicle.dbc /
--  VehicleSeat.dbc rows so NO DBC editing is required.
--
--  A "vehicle" is a creature whose creature_template.VehicleId points
--  at a row in Vehicle.dbc. That Vehicle row lists up to 8 SeatIDs;
--  each SeatID is a row in VehicleSeat.dbc describing the seat
--  (driver vs passenger, can it attack, what flags it has). A player
--  BOARDS by gaining SPELL_AURA_CONTROL_VEHICLE (aura 236) - usually
--  cast automatically when you right-click the vehicle creature.
--
--  STRATEGY: clone a known-good Blizzard vehicle. We reuse the
--  Wintergrasp "Siege Engine" vehicle id (VehicleId 117) which already
--  has a driver seat + gunner seats + ram/cannon abilities defined in
--  the stock DBCs. We just put it on a new creature.
--
--  CORE NOTE: AzerothCore + TrinityCore 3.3.5 share these columns.
--  TrinityCore names a couple columns slightly differently across
--  forks (e.g. `npcflag`/`unit_flags` vs `flags_extra`); the ones
--  used here are common to both.
-- ==================================================================

-- 1) The vehicle creature -----------------------------------------
--    Key fields:
--      VehicleId            -> Vehicle.dbc row (117 = WG Siege Engine)
--      npcflag 16777216     -> UNIT_NPC_FLAG_SPELLCLICK (right-click
--                              boards it). Some setups use a gossip
--                              or a "mount" spell instead.
--      unit_flags / flags_extra: make it not attackable on its own.
DELETE FROM `creature_template` WHERE `entry` = 990170;
INSERT INTO `creature_template`
  (`entry`,`name`,`subname`,`modelid1`,`minlevel`,`maxlevel`,
   `faction`,`npcflag`,`unit_class`,`unit_flags`,`VehicleId`,
   `speed_walk`,`speed_run`,`scale`,`InhabitType`,`HealthModifier`)
VALUES
  (990170, 'Cheeky Siege Engine', 'War Machine', 28312, 80, 80,
   35,            -- faction 35 = friendly to everyone (test value)
   16777216,      -- npcflag: SPELLCLICK (right-click to board)
   1, 0,
   117,           -- VehicleId: reuse WG Siege Engine's seats/abilities
   1.0, 1.14286, 1.0, 1, 50.0);

-- 2) The "mount me" spell click ------------------------------------
--    npc_spellclick_spells ties the SPELLCLICK flag to a control-
--    vehicle spell. Spell 46598 = the generic "Ride Vehicle Hardcoded"
--    control aura the core uses to seat the clicker as the driver.
DELETE FROM `npc_spellclick_spells` WHERE `npc_entry` = 990170;
INSERT INTO `npc_spellclick_spells`
  (`npc_entry`,`spell_id`,`cast_flags`,`user_type`)
VALUES
  (990170, 46598, 1, 0);   -- 46598 = Ride Vehicle (Hardcoded)

-- 3) (OPTIONAL) Attached passengers/turrets ------------------------
--    vehicle_template_accessory auto-spawns a creature INTO a seat
--    when the vehicle spawns (e.g. a fixed turret gunner, a mounted
--    cannon, or a decorative passenger). Here: put creature 990171
--    (make it separately) into seat index 7 as a turret.
--      accessory_entry = the creature to seat
--      seat_id         = which Vehicle.dbc seat slot (0-7)
--      summontype 6 / 8 = how it's summoned (despawn-with-vehicle)
DELETE FROM `vehicle_template_accessory` WHERE `entry` = 990170;
INSERT INTO `vehicle_template_accessory`
  (`entry`,`accessory_entry`,`seat_id`,`mindifficulty`,`maxdifficulty`,
   `summontype`,`summontimer`,`description`)
VALUES
  (990170, 990171, 7, 0, 0, 6, 30000, 'Cheeky Siege turret gunner');
--  ^ omit this INSERT if you don't want an auto-spawned turret.

-- 4) Spawn one to test ---------------------------------------------
--    Easiest: in-game `.npc add 990170` while standing where you want
--    it. Or add a `creature` row manually.

-- APPLY:
--   source this file
--   .reload creature_template
--   .reload npc_spellclick_spells
--   .npc add 990170
--   right-click the war machine -> you become the DRIVER with the
--   siege engine's ability bar. /tar it and ".npc info" shows VehicleId.
--
-- WANT CUSTOM SEATS/ABILITIES?  Then you must edit Vehicle.dbc (add a
-- row listing your own SeatIDs) and VehicleSeat.dbc (define each seat:
-- m_flags, m_attachmentID, m_ID, ability columns). Ship BOTH DBCs to
-- client Data\dbc AND server data/dbc and restart. Reusing 117 avoids
-- all of that.
