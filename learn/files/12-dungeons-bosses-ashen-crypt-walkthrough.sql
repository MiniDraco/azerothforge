-- ============================================================================
--  WALKTHROUGH (ordered run-book) - "Ashen Crypt" custom heroic 5-man
--  Companion to lesson 12 "Dungeons, Instances & Boss Encounters".
--
--  Run against the WORLD database (AzerothCore: acore_world / TrinityCore: world).
--
--  This is the STEP-BY-STEP version of the end-to-end example in the lesson.
--  Apply blocks IN ORDER; the lesson lists the expected in-game result for each.
--  For the fully-commented one-shot version (creature_text, loot, add script, all
--  options), see 12-dungeons-bosses-custom-dungeon.sql.
--
--  ID PLAN (high band so nothing collides with Blizzard content):
--    900400  normal boss          900410  heroic boss (difficulty_entry_1 swap)
--    900401  summoned add         900402  trash pack
--    40000   "Ashen Sigil" heroic key item     40010  heroic attunement quest
--    map 36  (Deadmines) re-skinned       areatrigger 4524 (Deadmines entrance)
--    encounter id 2000 (a reused DungeonEncounter.dbc id - no DBC edit)
--
--  CORE NOTE: spawn entry column is creature.id1 on AzerothCore, creature.id on
--  TrinityCore. This file uses id1; rename to id for TrinityCore.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- STEP 1 - boss creature templates (normal + heroic) + the difficulty swap
--   Expected: .npc add 900400 spawns a lvl-80 hostile dummy in the open world.
-- ---------------------------------------------------------------------------
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0, exp=2,
  minlevel=80, maxlevel=80, faction=14, unit_class=1 WHERE entry = 900400;
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0, exp=2,
  minlevel=80, maxlevel=80, faction=14, unit_class=1 WHERE entry = 900410;
UPDATE creature_template SET difficulty_entry_1 = 900410 WHERE entry = 900400;

-- ---------------------------------------------------------------------------
-- STEP 2 - the 3-phase SmartAI fight (apply, then .reload smart_scripts)
--   Expected: pull 900400 in the OPEN WORLD - it yells on aggro, flips abilities
--   at 66% and 33%, summons adds, hard-enrages in P3, yells on death.
-- ---------------------------------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900400 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, action_type, action_param1, action_param2,
   action_param3, target_type, comment) VALUES
(900400,0,0, 0, 25, 0, 100, 0, 0,  0,  22, 1, 0, 0,  1, 'reset - SET PHASE 1'),
(900400,0,1, 2, 4,  0, 100, 0, 0,  0,   1, 0, 0, 0,  1, 'aggro - yell'),
(900400,0,2, 0, 61, 0, 100, 0, 0,  0,  22, 1, 0, 0,  1, 'aggro - SET PHASE 1 (linked)'),
(900400,0,3, 0, 0,  1, 100, 0, 6000, 9000, 11, 16827, 0, 0,  2, 'P1 - Claw on victim'),
(900400,0,4, 0, 0,  1, 100, 0, 15000,15000, 12, 900401, 1, 30000, 1, 'P1 - summon add (30s)'),
(900400,0,5, 6, 2,  0, 100, 1, 0, 66, 22, 2, 0, 0,  1, '66% - SET PHASE 2'),
(900400,0,6, 0, 61, 0, 100, 0, 0,  0,  1, 1, 0, 0,  1, '66% - emote (linked)'),
(900400,0,7, 0, 0,  2, 100, 0, 3000, 5000, 11, 16827, 0, 0,  2, 'P2 - faster Claw'),
(900400,0,8, 0, 0,  2, 100, 0, 8000, 8000, 11, 30002, 0, 0,  1, 'P2 - AoE Flame Nova'),
(900400,0,9, 0, 0,  2, 100, 0, 20000,20000,12, 900401, 1, 30000, 1, 'P2 - summon add'),
(900400,0,10, 11, 2, 0, 100, 1, 0, 33, 22, 3, 0, 0,  1, '33% - SET PHASE 3'),
(900400,0,11, 12, 61,0, 100, 0, 0,  0,  1, 2, 0, 0,  1, '33% - ENRAGE emote (linked)'),
(900400,0,12, 0, 61, 0, 100, 0, 0,  0, 11, 8599, 0, 0,  1, '33% - cast Enrage (linked)'),
(900400,0,13, 0, 0,  4, 100, 0, 2000, 3000, 11, 16827, 0, 0,  2, 'P3 - enraged Claw'),
(900400,0,14, 0, 6,  0, 100, 0, 0,  0,  1, 3, 0, 0,  1, 'death - yell');

-- the add (900401): attacks the nearest player the moment it spawns
UPDATE creature_template SET AIName='SmartAI' WHERE entry = 900401;
DELETE FROM smart_scripts WHERE entryorguid = 900401 AND source_type = 0;
INSERT INTO smart_scripts (entryorguid,source_type,id,event_type,event_phase_mask,event_chance,
  action_type,action_param1,target_type,comment) VALUES
(900401,0,0, 54,0,100, 11, 8599, 1,  'add - on spawn - self enrage'),
(900401,0,1, 54,0,100, 49, 0,    21, 'add - on spawn - attack nearest player');

-- ---------------------------------------------------------------------------
-- STEP 3 - creature_text (yells) - groupids referenced by the TALK actions
--   Expected: yells show real text, not "<creature_text id N>". .reload creature_text
--   (Add a creature_loot_template too - see lesson 07 - so the kill pays out.)
-- ---------------------------------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900400;
INSERT INTO creature_text (CreatureID, groupid, id, text, type, comment) VALUES
(900400, 0, 0, 'The crypt claims you all!',            14, 'aggro'),
(900400, 1, 0, 'You only quicken your doom.',          14, '66% emote line'),
(900400, 2, 0, 'ENOUGH! Burn, then!',                  16, '33% enrage'),
(900400, 3, 0, 'The ash... settles...',                14, 'death');

-- ---------------------------------------------------------------------------
-- STEP 4 - register map 36 as an instanceable dungeon (then RESTART worldserver)
--   Expected: plumbing only; this table is cached at startup.
-- ---------------------------------------------------------------------------
DELETE FROM instance_template WHERE map = 36;
INSERT INTO instance_template (map, parent, script, allowMount) VALUES (36, 0, '', 0);

-- ---------------------------------------------------------------------------
-- STEP 5/6 - spawn boss + trash ON MAP 36 (coords pulled with .gps INSIDE map 36)
--   Expected: re-enter map 36 - boss + trash where you placed them, both
--   difficulties (spawnMask=3). TrinityCore: rename id1 -> id below.
-- ---------------------------------------------------------------------------
DELETE FROM creature WHERE id1 IN (900400, 900402) AND map = 36;
INSERT INTO creature (id1, map, spawnMask, phaseMask, position_x, position_y, position_z, orientation,
   spawntimesecs, MovementType) VALUES
  (900400, 36, 3, 1, -120.0, -800.0, 20.0, 3.10, 604800, 0),   -- the boss (both difficulties)
  (900402, 36, 3, 1,  -40.0, -500.0, 50.0, 0.00, 300, 1);      -- a trash pack

-- ---------------------------------------------------------------------------
-- STEP 7 - the entrance (reuse Deadmines' real trigger 4524 -> map 36 landing)
--   Expected (after restart): walking into the Deadmines portal drops you inside.
-- ---------------------------------------------------------------------------
DELETE FROM areatrigger_teleport WHERE ID = 4524;
INSERT INTO areatrigger_teleport
  (ID, Name, target_map, target_position_x, target_position_y, target_position_z, target_orientation)
  VALUES (4524, 'Ashen Crypt - entrance', 36, -16.4, -384.1, 61.8, 1.07);

-- ---------------------------------------------------------------------------
-- STEP 8 - the door gate (normal + heroic). Make item 40000 + quest 40010 first.
--   Expected (after restart): lvl<15 bounced from normal; lvl-80 without the sigil
--   bounced from heroic with the red text; sigil+quest holder zones into heroic.
-- ---------------------------------------------------------------------------
DELETE FROM access_requirement WHERE mapId = 36 AND difficulty IN (0,1);
INSERT INTO access_requirement
  (mapId, difficulty, level_min, level_max, item, quest_done_A, quest_failed_text, comment) VALUES
  (36, 0, 15, 60, 0,     0,     '',                          'normal entry'),
  (36, 1, 80,  0, 40000, 40010, 'You need the Ashen Sigil.', 'heroic entry');

-- ---------------------------------------------------------------------------
-- STEP 9 - boss frame + lockout (reuse encounter id 2000 -> no DBC edit)
--   Expected (after restart): encounter frame shows; killing 900400 marks it
--   defeated and writes a per-party bind.
-- ---------------------------------------------------------------------------
DELETE FROM instance_encounters WHERE creditEntry = 900400;
INSERT INTO instance_encounters (entry, creditType, creditEntry, lastEncounterDungeon, comment)
  VALUES (2000, 0, 900400, 0, 'Ashen Crypt - final boss');

-- ============================================================================
--  STEP 10 (in-game) verify lockout:
--    kill -> leave -> re-enter (DEAD) -> .instance unbind all -> re-enter (ALIVE)
--  STEP 11 (in-game) verify heroic: enter heroic, .npc info the boss -> entry 900410
-- ============================================================================
