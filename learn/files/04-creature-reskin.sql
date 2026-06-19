-- ==================================================================
--  EXAMPLE - Custom reskinned creature: "Cheeky Dire Wolf"
--  Reuses the wolf MODEL, swaps only the TEXTURE (one DBC row).
--  Run against the WORLD database (AzerothCore: acore_world).
--
--  PREREQ: in CreatureDisplayInfo.dbc you duplicated a wolf row,
--          gave it ID 99001, set TextureVariation[0] = CheekyDireWolf,
--          CreatureModelScale = 1.5, and put that DBC in BOTH the
--          client patch MPQ and the server's data/dbc/, then RESTARTED
--          the worldserver (DBCs load only at boot).
--  Replace 99001 below if you used a different DisplayID.
-- ==================================================================

-- 1) the creature itself --------------------------------------------
DELETE FROM creature_template WHERE entry = 900100;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, rank,
   HealthModifier, ScaleModifier, AIName)
VALUES
  (900100, 'Cheeky Dire Wolf', 'Apex Predator',
   80, 80,          -- fixed level 80
   14,              -- faction 14 = hostile to everyone (a real boss)
   0,               -- npcflag 0 = no gossip/vendor/quest interactions
   1,               -- unit_class 1 = Warrior stat curve
   3,               -- rank 3 = Boss (skull nameplate)
   8.0,             -- 8x the auto health curve
   1.0,             -- template scale x display scale (1.5) = final size
   'SmartAI');      -- data-driven AI (see lesson 08)

-- 2a) link the display id  --  AZEROTHCORE --------------------------
--     display ids live in their OWN table; an NPC can have several.
DELETE FROM creature_template_model WHERE CreatureID = 900100;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES
  (900100, 0, 99001, 1, 1);

-- 2b) link the display id  --  TRINITYCORE  (use INSTEAD of 2a) -----
--     display ids are COLUMNS on creature_template.
-- UPDATE creature_template SET modelid1 = 99001 WHERE entry = 900100;

-- ------------------------------------------------------------------
-- APPLY:
--   run this file, then in the worldserver console / in-game as GM:
--     .reload creature_template
--     .npc add 900100        (spawns + saves it where you stand)
--     .npc info              (verify entry + displayid are correct)
-- ==================================================================
