-- ==================================================================
--  COMPLETE WORKED EXAMPLE - "Cheeky Dire Wolf" boss, start to finish
--  This is the SQL half of the full walkthrough in lesson 04.
--  Run order matters. Target the WORLD database (AC: acore_world).
--
--  BEFORE you run any of this you must already have:
--    * CheekyDireWolf.blp packed into your client patch MPQ
--    * CreatureDisplayInfo.dbc (with new ID 99001) in BOTH the client
--      patch MPQ and the server's data/dbc/  -- then RESTART worldserver
--  SQL cannot make a display appear if the DBC half is not done.
-- ==================================================================

-- STEP 4a -- the creature template ---------------------------------
DELETE FROM creature_template WHERE entry = 900100;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class,
   rank, type, family, HealthModifier, DamageModifier, ScaleModifier,
   BaseAttackTime, lootid, mingold, maxgold, AIName)
VALUES
  (900100, 'Cheeky Dire Wolf', 'Apex Predator',
   80, 80,     -- fixed level 80
   14,         -- faction 14 = hostile to all (a real boss)
   0,          -- npcflag 0 = no gossip/vendor/quest
   1,          -- unit_class 1 = Warrior curve
   3,          -- rank 3 = Boss (skull nameplate)
   1,          -- type 1 = Beast
   1,          -- family 1 = Wolf (so a hunter could tame it)
   8.0,        -- 8x health
   2.0,        -- 2x melee damage
   1.0,        -- template scale (x display 1.5 = final size)
   2000,       -- 2.0s swing
   900100,     -- loot table id (creature_loot_template) - optional
   500, 1500,  -- drops 5-15 silver
   'SmartAI');

-- STEP 4b -- link the display id (PICK YOUR CORE) ------------------
-- AzerothCore:
DELETE FROM creature_template_model WHERE CreatureID = 900100;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900100, 0, 99001, 1, 1);

-- TrinityCore (use INSTEAD of the AC block above):
-- UPDATE creature_template SET modelid1 = 99001 WHERE entry = 900100;

-- STEP 4c -- (optional) give it permanent visuals via creature_addon
-- This row attaches to a TEMPLATE so every spawn inherits it.
-- 'auras' is a space-separated list of spell ids (frost armor glow here).
DELETE FROM creature_template_addon WHERE entry = 900100;
INSERT INTO creature_template_addon
  (entry, mount, bytes1, bytes2, emote, auras)
VALUES
  (900100, 0, 0, 1, 0, '12544');   -- 12544 = Frost Armor visual

-- STEP 6 -- bake the spawn for release (after .npc info gave coords)
DELETE FROM creature WHERE id1 = 900100;          -- AC: id1 ; TC: id
INSERT INTO creature
  (id1, map, zoneId, areaId, spawnMask, phaseMask,
   position_x, position_y, position_z, orientation,
   spawntimesecs, wander_distance, MovementType)
VALUES
  (900100, 0, 0, 0, 1, 1,
   -8913.2, 554.6, 93.8, 3.14,
   300, 10, 1);

-- ------------------------------------------------------------------
-- APPLY (in-game as GM / worldserver console):
--   .reload creature_template
--   .reload creature_template_addon
--   .respawn                  (or relog) to see the spawn row
-- VERIFY:
--   .npc info   -> Entry 900100, DisplayID 99001, Faction 14
-- EXPECTED RESULT:
--   A boss-skull dire wolf, ~1.5x normal wolf size, frost glow,
--   hostile, roaming up to 10 yards, respawns 5 min after death.
-- ==================================================================
