-- =====================================================================
-- 27-events-triggers-walkthrough.sql
-- COMPLETE WORKED EXAMPLE: "The Summer Bonfire Festival"
-- A recurring weekend event that, while active, spawns a festival
-- herald NPC and a bonfire, and a walk-in area trigger near the
-- bonfire buffs anyone who steps in.
--
-- Tested on AzerothCore 3.3.5 (Wrath). TrinityCore notes inline.
-- Custom id range used: event 90, NPC entry 700000, GO entry 700001,
-- buff spell 700002 (reuse an existing aura if you have no custom DBC).
-- Reuses an EXISTING AreaTrigger.dbc id so NO client patch is needed.
-- =====================================================================

-- ---------------------------------------------------------------------
-- STEP 1 - The event window (recurring, every weekend, 2 days long)
--   occurence = 10080 min = 7 days (weekly cycle)
--   length    = 2880 min  = 2 days (Sat 00:00 -> Mon 00:00)
--   start_time is the anchor of the very first Saturday; past is fine.
-- ---------------------------------------------------------------------
DELETE FROM `game_event` WHERE `eventEntry` = 90;
INSERT INTO `game_event`
  (`eventEntry`,`start_time`,`end_time`,`occurence`,`length`,`holiday`,`description`,`world_event`,`announce`)
VALUES
  (90, '2026-06-06 00:00:00', '2035-01-01 00:00:00', 10080, 2880, 0, 'Summer Bonfire Festival', 0, 0);
-- TrinityCore: same columns. AzerothCore: `world_event`/`announce` exist on recent rev;
-- if your schema lacks them, drop those two columns from the INSERT.

-- ---------------------------------------------------------------------
-- STEP 2 - The festival herald NPC template (custom entry 700000)
--   Minimal creature_template. Adjust faction/model to taste.
-- ---------------------------------------------------------------------
DELETE FROM `creature_template` WHERE `entry` = 700000;
INSERT INTO `creature_template`
  (`entry`,`name`,`subname`,`minlevel`,`maxlevel`,`faction`,`npcflag`,`unit_class`,`unit_flags`,
   `gossip_menu_id`,`ScriptName`)
VALUES
  (700000,'Festival Herald','Summer Bonfire',80,80,35,1,1,0,0,'');
-- AzerothCore: model is set in `creature_template_model` (entry,idx,CreatureDisplayID,...).
INSERT INTO `creature_template_model` (`CreatureID`,`Idx`,`CreatureDisplayID`,`DisplayScale`,`Probability`,`VerifiedBuild`)
VALUES (700000,0,21484,1,1,12340)
ON DUPLICATE KEY UPDATE `CreatureDisplayID`=21484;
-- TrinityCore (older 3.3.5 rev): use creature_template.modelid1 = 21484 instead of the model table.

-- ---------------------------------------------------------------------
-- STEP 3 - Spawn the herald in the world (Stormwind here).
--   We INSERT the creature row directly so we control the GUID.
--   In-game you could instead do: .npc add 700000  then  .npc info
-- ---------------------------------------------------------------------
DELETE FROM `creature` WHERE `guid` = 7000000;
INSERT INTO `creature`
  (`guid`,`id1`,`map`,`zoneId`,`areaId`,`spawnMask`,`phaseMask`,`position_x`,`position_y`,`position_z`,`orientation`)
VALUES
  (7000000, 700000, 0, 1519, 0, 1, 1, -8841.0, 624.0, 94.0, 3.5);
-- AzerothCore column is `id1`. TrinityCore (3.3.5) uses `id` instead of `id1` -> change accordingly.

-- ---------------------------------------------------------------------
-- STEP 4 - The bonfire gameobject template + spawn (reuse an existing
--   campfire display so no GO DBC patch is needed; entry 700001).
-- ---------------------------------------------------------------------
DELETE FROM `gameobject_template` WHERE `entry` = 700001;
INSERT INTO `gameobject_template` (`entry`,`type`,`displayId`,`name`,`size`)
VALUES (700001, 5, 1339, 'Festival Bonfire', 1.5);  -- type 5 = CHEST/decoration-safe; 1339 = a campfire display

DELETE FROM `gameobject` WHERE `guid` = 7000001;
INSERT INTO `gameobject`
  (`guid`,`id`,`map`,`zoneId`,`areaId`,`spawnMask`,`phaseMask`,`position_x`,`position_y`,`position_z`,
   `orientation`,`rotation0`,`rotation1`,`rotation2`,`rotation3`,`spawntimesecs`,`animprogress`,`state`)
VALUES
  (7000001, 700001, 0, 1519, 0, 1, 1, -8838.0, 620.0, 94.0, 0,0,0,0,1, 300, 0, 1);

-- ---------------------------------------------------------------------
-- STEP 5 - Bind NPC + GO to the event so they ONLY exist while it runs.
--   These tables link by GUID (the specific spawn), not by entry.
-- ---------------------------------------------------------------------
DELETE FROM `game_event_creature` WHERE `guid` = 7000000;
INSERT INTO `game_event_creature` (`eventEntry`,`guid`) VALUES (90, 7000000);

DELETE FROM `game_event_gameobject` WHERE `guid` = 7000001;
INSERT INTO `game_event_gameobject` (`eventEntry`,`guid`) VALUES (90, 7000001);

-- ---------------------------------------------------------------------
-- STEP 6 - The walk-in buff via SmartAI on an AreaTrigger.
--   We REUSE an existing AreaTrigger.dbc id. 4079 is a real low id;
--   replace it with whatever .debug areatrigger prints near your bonfire.
--   source_type 2 = areatrigger. event_type 46 = OnTrigger (enter).
--   Here we cast spell 700002 (or any existing buff, e.g. 26035).
-- ---------------------------------------------------------------------
DELETE FROM `areatrigger_scripts` WHERE `entry` = 4079;
INSERT INTO `areatrigger_scripts` (`entry`,`ScriptName`) VALUES (4079, 'SmartTrigger');

DELETE FROM `smart_scripts` WHERE `entryorguid` = 4079 AND `source_type` = 2;
INSERT INTO `smart_scripts`
  (`entryorguid`,`source_type`,`id`,`link`,`event_type`,`event_phase_mask`,`event_chance`,`event_flags`,
   `event_param1`,`event_param2`,`event_param3`,`event_param4`,
   `action_type`,`action_param1`,`action_param2`,`action_param3`,`action_param4`,`action_param5`,`action_param6`,
   `target_type`,`target_param1`,`target_param2`,`target_param3`,`target_x`,`target_y`,`target_z`,`target_o`,`comment`)
VALUES
  (4079, 2, 0, 0, 46, 0, 100, 0,  0,0,0,0,  11, 700002,0,0,0,0,0,  7,0,0,0, 0,0,0,0, 'Bonfire trigger - cast festival buff on entering player');
-- action_type 11 = SMART_ACTION_CAST. target_type 7 = ACTION_INVOKER (the player who crossed).
-- Use spell 26035 (Hallow's End "Spirit of Sportsmanship"-style) if you have no custom 700002.

-- =====================================================================
-- APPLY & TEST (in the worldserver console / as a GM):
--   1. Run this whole file against the WORLD db.
--   2. .reload event
--   3. .reload smart_scripts
--   4. .reload areatrigger_scripts          (binds the script name)
--   5. .event start 90                       (force the window on now)
--   6. Fly to Stormwind: the Herald + Bonfire should be spawned.
--   7. Walk into AreaTrigger 4079 -> you gain spell 700002/26035.
--   8. .event stop 90 -> Herald + Bonfire despawn within seconds.
-- EXPECTED RESULT: content appears/vanishes with the event; stepping
-- on the trigger applies the buff every time you enter it.
-- =====================================================================
