-- ==================================================================
--  REFERENCE - wiring a BRAND-NEW model (.m2) into the game.
--  This is the SQL side; the .m2/.skin authoring is done in Blender +
--  M2Mod (see the lesson). A new model needs TWO new DBC rows that you
--  add in WDBX Editor, then this SQL points a creature at the result.
--
--  Worked example: a custom "Cheeky Golem" boss from a new .m2.
-- ==================================================================

-- =================  THE DBC SIDE (do this in WDBX Editor) =========
--
--  (A) CreatureModelData.dbc  - one NEW row:
--        ID         = 8001                       (a free model id)
--        ModelName  = Creature\CheekyGolem\CheekyGolem.m2
--                     ^ backslashes, MUST match the path inside the MPQ
--        ModelScale = 1.0                         (tune so it isn't tiny)
--        BoundingBox / CollisionBox = sensible volume
--                     (wrong values = un-clickable or walk-through NPC)
--
--  (B) CreatureDisplayInfo.dbc - one NEW row:
--        ID                 = 99010   <- this is your DISPLAYID
--        ModelID            = 8001    <- the CreatureModelData row above
--        TextureVariation[0]= CheekyGolemSkin   (no .blp, no folder)
--        CreatureModelScale = 1.0
--
--  Build both DBCs into the client patch MPQ AND copy them to the
--  server's data/dbc/, then RESTART the worldserver (DBCs load at boot).
-- =================================================================


-- =================  THE SQL SIDE  ================================
DELETE FROM creature_template WHERE entry = 900120;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, rank,
   HealthModifier, ScaleModifier, AIName)
VALUES
  (900120, 'Cheeky Golem', 'Vault Guardian', 80, 80, 14, 0, 1, 3,
   12.0, 1.0, 'SmartAI');

-- link the new DisplayID (99010) -- AZEROTHCORE:
DELETE FROM creature_template_model WHERE CreatureID = 900120;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900120, 0, 99010, 1, 1);

-- link the new DisplayID (99010) -- TRINITYCORE (use INSTEAD):
-- UPDATE creature_template SET modelid1 = 99010 WHERE entry = 900120;

-- ------------------------------------------------------------------
-- APPLY: .reload creature_template ; .npc add 900120
-- If you see error #132 near the model, it is the WRONG VERSION -
-- re-convert the .m2 with the WotLK fork of M2Mod (retail .m2 won't load).
-- ==================================================================
