-- ==================================================================
--  02-texture-displayid-variant.sql
--  Make ONLY a specific creature use your reskin (a "variant"),
--  instead of recoloring every creature that shares the texture.
--
--  HOW IT FITS TOGETHER (read top to bottom):
--    1. You reskinned a .blp and saved it under a NEW name
--       (e.g. MurlocSkinBlue.blp) inside your patch-<X>.MPQ.
--    2. In WDBX Editor you DUPLICATED a row in
--       CreatureDisplayInfo.dbc, pointed its TextureVariation0 column
--       at "MurlocSkinBlue", and got a NEW DisplayID. Put that .dbc in
--       your patch MPQ at DBFilesClient\CreatureDisplayInfo.dbc.
--    3. The SERVER also needs to know that DisplayID exists, via the
--       creature_template_model table (TrinityCore/AzerothCore 3.3.5).
--    4. This SQL points a creature at that new DisplayID so it spawns
--       wearing your blue skin -- and nothing else changes.
--
--  NOTE: DBC edits are CLIENT-side art; the SQL below is SERVER-side.
--        Both must agree on the DisplayID number.
-- ==================================================================

-- ----- variables you set ------------------------------------------
SET @ENTRY        := 190000;   -- your custom creature_template entry (pick a free, high id)
SET @NEW_DISPLAY  := 600000;   -- the NEW DisplayID you created in CreatureDisplayInfo.dbc
SET @SOURCE_ENTRY := 1234;     -- an existing murloc entry to clone stats from (example)

-- ----- 1) clone an existing creature so we don't hand-fill 80 columns
DELETE FROM `creature_template` WHERE `entry` = @ENTRY;
INSERT INTO `creature_template`
SELECT @ENTRY, `difficulty_entry_1`, `difficulty_entry_2`, `difficulty_entry_3`,
       `KillCredit1`, `KillCredit2`, `modelid1`, `modelid2`, `modelid3`, `modelid4`,
       `name`, `subname`, `IconName`, `gossip_menu_id`, `minlevel`, `maxlevel`,
       `exp`, `faction`, `npcflag`, `speed_walk`, `speed_run`, `scale`, `rank`,
       `dmgschool`, `BaseAttackTime`, `RangeAttackTime`, `BaseVariance`,
       `RangeVariance`, `unit_class`, `unit_flags`, `unit_flags2`, `dynamicflags`,
       `family`, `trainer_type`, `trainer_spell`, `trainer_class`, `trainer_race`,
       `type`, `type_flags`, `lootid`, `pickpocketloot`, `skinloot`, `resistance1`,
       `resistance2`, `resistance3`, `resistance4`, `resistance5`, `resistance6`,
       `spell1`, `spell2`, `spell3`, `spell4`, `spell5`, `spell6`, `spell7`, `spell8`,
       `PetSpellDataId`, `VehicleId`, `mingold`, `maxgold`, `AIName`, `MovementType`,
       `InhabitType`, `HoverHeight`, `HealthModifier`, `ManaModifier`, `ArmorModifier`,
       `DamageModifier`, `ExperienceModifier`, `RacialLeader`, `movementId`,
       `RegenHealth`, `mechanic_immune_mask`, `flags_extra`, `ScriptName`, `VerifiedBuild`
FROM `creature_template` WHERE `entry` = @SOURCE_ENTRY;

UPDATE `creature_template`
SET `name`    = 'Cerulean Murloc',
    `subname` = 'Reskin Demo'
WHERE `entry` = @ENTRY;

-- ----- 2) tell the server which DisplayID this creature wears -------
-- TrinityCore 3.3.5 + AzerothCore use creature_template_model (newer schema).
-- If your VERY old core still uses modelid1..4, see the fallback block below.
DELETE FROM `creature_template_model` WHERE `CreatureID` = @ENTRY;
INSERT INTO `creature_template_model`
    (`CreatureID`, `Idx`, `CreatureDisplayID`, `DisplayScale`, `Probability`, `VerifiedBuild`)
VALUES
    (@ENTRY, 0, @NEW_DISPLAY, 1, 1, 0);

-- ----- 2b) FALLBACK for ancient cores without creature_template_model
-- UPDATE `creature_template`
-- SET `modelid1` = @NEW_DISPLAY, `modelid2` = 0, `modelid3` = 0, `modelid4` = 0
-- WHERE `entry` = @ENTRY;

-- ----- 3) spawn one in the world to look at (optional) --------------
-- Stand where you want it, copy your .pos, or set map/x/y/z by hand.
-- Example: a spot in Elwynn Forest (map 0).
DELETE FROM `creature` WHERE `id1` = @ENTRY;
INSERT INTO `creature`
    (`id1`, `map`, `zoneId`, `areaId`, `spawnMask`, `phaseMask`,
     `position_x`, `position_y`, `position_z`, `orientation`,
     `spawntimesecs`, `MovementType`)
VALUES
    (@ENTRY, 0, 0, 0, 1, 1,
     -9450.0, 64.0, 56.0, 0.0,
     300, 0);

-- ----- apply -------------------------------------------------------
-- Run against your WORLD db, then in-game:
--    .reload creature_template
--    .reload creature_template_model
-- The client must already have your patch MPQ (new .blp + edited .dbc)
-- or the creature will show as the default skin / a question mark.
-- ==================================================================
