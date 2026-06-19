-- ============================================================================
--  EXAMPLE - A complete custom 5-man dungeon end-to-end
--  "The Ashen Crypt" re-populating an existing low-pop dungeon map.
--
--  Run against the WORLD database (AzerothCore: acore_world / TrinityCore: world).
--
--  This single file wires up EVERYTHING a small dungeon needs:
--    * instance_template      - register the map as instanceable + a difficulty parent
--    * access_requirement     - level / item / quest gate at the door
--    * areatrigger_teleport   - the entrance portal that puts players inside
--    * creature spawns        - trash + a 3-phase boss, on the dungeon map id
--    * a full 3-phase SmartAI boss (phases, adds, enrage, health-pct transitions)
--    * creature_text          - the boss's yells / emotes
--    * instance_encounters    - the raid/dungeon "boss frame" + lockout binding
--
--  CHOOSE A MAP:
--    We reuse map 36 (Deadmines) as a worked example because it already has
--    maps/vmaps/mmaps extracted in every client. Swap 36 for any dungeon map id
--    you want to re-skin. The areatrigger id (4524) is Deadmines' real entrance
--    trigger - reuse the dungeon's own trigger so you don't need new DBC area data.
--
--  Entry-number convention used here (custom, >= 900000 to avoid collisions):
--    900400 = boss, 900401 = phase-2 add, 900402 = trash
--    Spell ids (30000/30002/8599/16827) are placeholders - swap for real ones.
-- ============================================================================

SET @MAP        := 36;        -- Deadmines (re-populated). Change to your dungeon map id.
SET @BOSS       := 900400;
SET @ADD        := 900401;
SET @TRASH      := 900402;
SET @AT_ENTER   := 4524;      -- areatrigger id at the dungeon door (Deadmines).
SET @ENCOUNTER  := 2000;      -- a free DungeonEncounter.dbc id for the boss frame.

-- ---------------------------------------------------------------------------
-- 1) INSTANCE TEMPLATE - make the map behave as a private, instanceable copy
--    AzerothCore columns shown. (script = name of an optional C++ InstanceScript;
--    leave '' to run a pure-DB dungeon driven by SmartAI only.)
-- ---------------------------------------------------------------------------
DELETE FROM instance_template WHERE map = @MAP;
INSERT INTO instance_template (map, parent, script, allowMount) VALUES
  (@MAP, 0, '', 0);
--   parent     = the map players are ejected to on reset (0 = let the core decide / world)
--   script     = '' for DB-only; or a registered InstanceScript class name (see lesson 20)
--   allowMount = 0 no mounts inside, 1 allow (classic dungeons = 0)

-- ---------------------------------------------------------------------------
-- 2) ACCESS REQUIREMENT - the gate checked when a player tries to zone in.
--    Keyed by (mapId, difficulty). difficulty 0 = 5-man normal, 1 = 5-man heroic.
-- ---------------------------------------------------------------------------
DELETE FROM access_requirement WHERE mapId = @MAP AND difficulty IN (0,1);
INSERT INTO access_requirement
  (mapId, difficulty, level_min, level_max, item, item2, quest_done_A, quest_done_H,
   completed_achievement, quest_failed_text, comment) VALUES
  -- NORMAL: level 15-60, no key required
  (@MAP, 0, 15, 60, 0, 0, 0, 0, 0, '', 'Ashen Crypt - normal entry'),
  -- HEROIC: level 80, requires the heroic key item 40000 + a completed quiest 40010
  (@MAP, 1, 80,  0, 40000, 0, 40010, 40010, 0,
   'You need the Ashen Sigil to enter Heroic.', 'Ashen Crypt - heroic entry');
--   level_min/level_max  = bracket allowed in (max 0 = no cap)
--   item / item2         = "must hold this item" (heroic keys); 0 = none
--   quest_done_A/_H      = Alliance/Horde quest that must be completed
--   completed_achievement= require an achievement id (0 = none)
--   quest_failed_text    = the red message shown when the gate refuses entry

-- ---------------------------------------------------------------------------
-- 3) ENTRANCE - reuse the dungeon's own areatrigger to teleport players inside.
--    (Alternative: a portal GameObject with a SmartAI teleport - see the lesson.)
--    Coords below are Deadmines' real interior entrance.
-- ---------------------------------------------------------------------------
DELETE FROM areatrigger_teleport WHERE ID = @AT_ENTER;
INSERT INTO areatrigger_teleport
  (ID, Name, target_map, target_position_x, target_position_y, target_position_z, target_orientation) VALUES
  (@AT_ENTER, 'Ashen Crypt - entrance', @MAP, -16.4, -384.1, 61.8, 1.07);
--   target_map = the instance map id; the core spins up a private copy per party.

-- ---------------------------------------------------------------------------
-- 4) SPAWNS - place creatures ON the dungeon map. spawnMask 3 = appear in BOTH
--    normal(1) and heroic(2). Use 1 for normal-only, 2 for heroic-only adds.
--    (AzerothCore creature columns; TrinityCore is near-identical - see lesson.)
-- ---------------------------------------------------------------------------
DELETE FROM creature WHERE id1 IN (@BOSS, @TRASH) AND map = @MAP;
INSERT INTO creature
  (id1, map, zoneId, areaId, spawnMask, phaseMask, position_x, position_y, position_z, orientation,
   spawntimesecs, MovementType) VALUES
  -- the boss, at the back of the instance, both difficulties
  (@BOSS,  @MAP, 0, 0, 3, 1, -120.0, -800.0, 20.0, 3.10, 604800, 0),
  -- a couple of trash packs leading up to it
  (@TRASH, @MAP, 0, 0, 3, 1,  -40.0, -500.0, 50.0, 0.00, 300, 1),
  (@TRASH, @MAP, 0, 0, 3, 1,  -60.0, -650.0, 35.0, 1.50, 300, 1);
--   spawnMask  = difficulty bitmask (1 normal + 2 heroic = 3)
--   spawntimesecs = respawn delay (boss: a week, so it stays dead per lockout)
--   MovementType  = 0 idle, 1 random wander, 2 waypoint patrol

-- ---------------------------------------------------------------------------
-- 5) THE BOSS - a full THREE-phase SmartAI encounter.
--    Phase 1 (100-66%): single-target Claw + periodic adds.
--    Phase 2 (66-33%) : faster Claw, drops add summons, gains an AoE.
--    Phase 3 (<33%)   : ENRAGE - hard hitting, no adds, pure burn check.
--    RegenHealth=0 so it can't heal between pulls mid-fight.
-- ---------------------------------------------------------------------------
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0,
  ScriptName='' WHERE entry = @BOSS;

DELETE FROM smart_scripts WHERE entryorguid = @BOSS AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, event_param3, event_param4,
   action_type, action_param1, action_param2, action_param3,
   target_type, target_param1, target_param2, comment) VALUES

-- RESET / spawn: always start in phase 1 (prevents "stuck in phase 3 after a wipe")
(@BOSS, 0, 0,  0, 25, 0, 100, 0, 0,0,0,0,  22, 1, 0, 0,  1, 0, 0, 'Boss - reset - SET PHASE 1'),

-- AGGRO: yell (creature_text group 0), then ensure phase 1 (linked)
(@BOSS, 0, 1,  2, 4,  0, 100, 0, 0,0,0,0,   1, 0, 0, 0,  1, 0, 0, 'Boss - aggro - yell'),
(@BOSS, 0, 2,  0, 61, 0, 100, 0, 0,0,0,0,  22, 1, 0, 0,  1, 0, 0, 'Boss - aggro - SET PHASE 1 (linked)'),

-- PHASE 1 (mask 1): Claw every 6-9s on the victim; summon an add every 15s
(@BOSS, 0, 3,  0, 0,  1, 100, 0, 6000,9000,6000,9000,   11, 16827, 0, 0,  2, 0, 0, 'P1 - cast Claw on victim'),
(@BOSS, 0, 4,  0, 0,  1, 100, 0, 15000,15000,15000,15000, 12, 900401, 1, 30000, 1, 0, 0, 'P1 - summon 1 add (TempSummon 30s)'),

-- 66% HP (once): switch to phase 2 + boss emote
(@BOSS, 0, 5,  6, 2,  0, 100, 1, 0, 66, 0, 0,  22, 2, 0, 0,  1, 0, 0, 'Boss - 66% - SET PHASE 2'),
(@BOSS, 0, 6,  0, 61, 0, 100, 0, 0,0,0,0,       1, 1, 0, 0,  1, 0, 0, 'Boss - 66% - phase-2 emote (linked)'),

-- PHASE 2 (mask 2): faster Claw (3-5s) + a frontal AoE every 8s + 2 adds every 20s
(@BOSS, 0, 7,  0, 0,  2, 100, 0, 3000,5000,3000,5000,    11, 16827, 0, 0,  2, 0, 0, 'P2 - faster Claw'),
(@BOSS, 0, 8,  0, 0,  2, 100, 0, 8000,8000,8000,8000,    11, 30002, 0, 0,  1, 0, 0, 'P2 - AoE Flame Nova (self-centered)'),
(@BOSS, 0, 9,  0, 0,  2, 100, 0, 20000,20000,20000,20000,12, 900401, 1, 30000, 1, 0, 0, 'P2 - summon 1 add'),

-- 33% HP (once): switch to phase 3 + enrage cast + emote
(@BOSS, 0, 10, 11, 2, 0, 100, 1, 0, 33, 0, 0,  22, 3, 0, 0,  1, 0, 0, 'Boss - 33% - SET PHASE 3'),
(@BOSS, 0, 11, 12, 61,0, 100, 0, 0,0,0,0,       1, 2, 0, 0,  1, 0, 0, 'Boss - 33% - ENRAGE emote (linked)'),
(@BOSS, 0, 12, 0, 61, 0, 100, 0, 0,0,0,0,      11, 8599, 0, 0,  1, 0, 0, 'Boss - 33% - cast Enrage on self (linked)'),

-- PHASE 3 (mask 4): no adds, just relentless Claw every 2-3s - a burn/healer check
(@BOSS, 0, 13, 0, 0,  4, 100, 0, 2000,3000,2000,3000,    11, 16827, 0, 0,  2, 0, 0, 'P3 - enraged Claw'),

-- DEATH (any phase): yell
(@BOSS, 0, 14, 0, 6,  0, 100, 0, 0,0,0,0,        1, 3, 0, 0,  1, 0, 0, 'Boss - death - yell');

-- The phase-2 add: on spawn, charge the nearest player and enrage itself.
UPDATE creature_template SET AIName='SmartAI' WHERE entry = @ADD;
DELETE FROM smart_scripts WHERE entryorguid = @ADD AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, event_param3, event_param4,
   action_type, action_param1, action_param2, action_param3,
   target_type, target_param1, target_param2, comment) VALUES
(@ADD, 0, 0, 0, 54, 0, 100, 0, 0,0,0,0,  11, 8599, 0, 0,  1, 0, 0, 'Add - just summoned - self enrage'),  -- 54=JUST_SUMMONED
(@ADD, 0, 1, 0, 54, 0, 100, 0, 0,0,0,0,  49, 0,    0, 0, 21, 0, 0, 'Add - just summoned - attack nearest player'); -- 49=ATTACK_START, 21=CLOSEST_PLAYER

-- ---------------------------------------------------------------------------
-- 6) creature_text - the boss's spoken lines (groups referenced by TALK above)
-- ---------------------------------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = @BOSS;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, Duration, Sound, comment) VALUES
  (@BOSS, 0, 0, 'Intruders! You will join the ash!',      14, 0, 100, 0, 0, 0, 'aggro yell'),
  (@BOSS, 1, 0, '%s calls forth the embered dead!',        16, 0, 100, 0, 0, 0, 'phase-2 boss emote'),
  (@BOSS, 2, 0, '%s is ENRAGED!',                           16, 0, 100, 0, 0, 0, 'phase-3 enrage emote'),
  (@BOSS, 3, 0, 'The ashes... reclaim... me...',            14, 0, 100, 0, 0, 0, 'death yell');

-- ---------------------------------------------------------------------------
-- 7) ENCOUNTER FRAME + LOCKOUT BINDING
--    instance_encounters links a boss death to a DungeonEncounter.dbc row so the
--    UI shows the boss frame and the kill is saved to the party's lockout.
--    creditType 0 = "killed creature", creditEntry = the boss entry.
--    NOTE: dungeonEncounterId must exist in DungeonEncounter.dbc (client + server
--    side). For a brand-new id you must add it to the DBC (see lesson + lesson 20);
--    reusing an existing dungeon's encounter id avoids editing the DBC.
-- ---------------------------------------------------------------------------
DELETE FROM instance_encounters WHERE creditEntry = @BOSS;
INSERT INTO instance_encounters
  (entry, creditType, creditEntry, lastEncounterDungeon, comment) VALUES
  (@ENCOUNTER, 0, @BOSS, 0, 'Ashen Crypt - final boss');

-- ============================================================================
-- APPLY:
--   1) Make sure the map's maps/vmaps/mmaps are extracted on the server
--      (true for any retail dungeon map id like 36).
--   2) Run this file against the WORLD database.
--   3) Restart the worldserver (instance_template / access_requirement /
--      areatrigger_teleport are cached at startup), OR reload what supports it:
--        .reload smart_scripts
--        .reload creature_text
--        .reload creature_template
--      (instance_template + access_requirement need a restart on most cores.)
--   4) Walk into the dungeon entrance (or .tele to the map) and fight the boss.
--      Watch it flip phases at 66% and 33% and enrage in phase 3.
--   5) Verify the lockout: kill the boss, leave, re-enter - it should stay dead
--      until the instance resets (.instance unbind all to clear during testing).
-- ============================================================================
