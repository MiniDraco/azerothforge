-- ==================================================================
--  EXAMPLE - A whole CUSTOM profession: "Runeforging"
--
--  A profession is a SkillLine.dbc row. Players don't "INSERT a skill"
--  in SQL - they LEARN it via a spell (Effect = SKILL or LEARN_SPELL)
--  taught by a trainer. So a custom profession = mostly DBC + a trainer.
--
--  This file covers the SQL parts (trainer NPC, npc_trainer rows). The
--  DBC parts (SkillLine, Spell, SkillLineAbility) are documented at the
--  bottom - add them with a DBC editor and ship them client + server.
--
--  Entries / ids used:
--    900270 = trainer creature_template
--    900271 = the "Learn Runeforging" spell (DBC) - grants the skill
--    900272 = SkillLine.dbc id for "Runeforging" (the profession itself)
--    900273 = a first recipe craft spell (DBC)
--    900274 = the recipe's result item (SQL item_template)
--
--  CORE NOTE: npc_trainer differs between cores!
--    * TrinityCore / AzerothCore (modern): a `npc_trainer` table keyed by
--      a TRAINER ID, linked to the creature via creature_template.trainer_id
--      OR a `trainer` + `trainer_spell` table pair (very recent AC).
--    * OLDER cores used npc_trainer keyed directly by creature entry.
--  Check YOUR schema (DESC npc_trainer;). The modern AzerothCore layout
--  (trainer + trainer_spell) is shown; a fallback note follows.
-- ==================================================================

-- ---- 1) the trainer NPC ----------------------------------------------------
DELETE FROM creature_template WHERE entry = 900270;
INSERT INTO creature_template
  (entry, modelid1, name, subname, minlevel, maxlevel,
   faction, npcflag, unit_class, RegenHealth, ScriptName)
VALUES
  (900270, 28213, 'Rune-Master Cheek', 'Runeforging Trainer', 70, 70,
   35, 16, 1, 1, '');             -- faction 35 = friendly; npcflag 16 = TRAINER

-- ---- 2a) MODERN AzerothCore: a trainer + its spell list ---------------------
DELETE FROM trainer WHERE Id = 900270;
INSERT INTO trainer (Id, Type, Requirement, Greeting)
VALUES (900270, 2, 0, 'Ah, a student of the runes. What shall I teach you?');
--  Type 2 = TRAINER_TYPE_TRADESKILLS (a profession trainer).

DELETE FROM trainer_spell WHERE TrainerId = 900270;
INSERT INTO trainer_spell
  (TrainerId, SpellId, MoneyCost, ReqSkillLine, ReqSkillRank, ReqLevel)
VALUES
  (900270, 900271, 100,   0,      0,   65),   -- learn the profession (1 silver)
  (900270, 900273, 5000,  900272, 1,   65);   -- learn first recipe (5s, needs skill 1)

-- link the creature to its trainer record
UPDATE creature_template SET trainer_id = 900270 WHERE entry = 900270;

-- ---- 2b) FALLBACK (older cores) - npc_trainer keyed by creature entry -------
/*
DELETE FROM npc_trainer WHERE entry = 900270;
INSERT INTO npc_trainer (entry, spell, money, reqskill, reqskillvalue, reqlevel)
VALUES
  (900270, 900271, 100,  0,      0, 65),
  (900270, 900273, 5000, 900272, 1, 65);
*/

-- ---- 3) spawn the trainer (or in-game: .npc add 900270) --------------------
DELETE FROM creature WHERE id1 = 900270;
INSERT INTO creature
  (guid, id1, map, zoneId, areaId, spawnMask, phaseMask,
   position_x, position_y, position_z, orientation, spawntimesecs)
VALUES
  (NULL, 900270, 0, 0, 0, 1, 1, -8920.0, 560.0, 93.8, 0.0, 300);
--  NOTE: older cores use column `id` instead of `id1` in `creature`.

-- ---- 4) the first recipe's RESULT item (SQL) -------------------------------
DELETE FROM item_template WHERE entry = 900274;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, bonding, maxcount, stackable, Material)
VALUES
  (900274, 0, 0, 'Glowing Rune', 6646, 2, 0, 0, 20, 1);  -- class 0 = consumable/misc

-- ==================================================================
-- DBC ROWS TO ADD BY HAND (client + server dbc/) -- NOT SQL
-- ==================================================================
--  A) SkillLine.dbc  - the profession itself, ID 900272 "Runeforging"
--       CategoryID = 11   (SKILL_CATEGORY_PROFESSION - shows under "Professions")
--                          (7 = secondary skill like Cooking/First Aid/Fishing)
--       DisplayName_Lang_enUS = "Runeforging"
--       SkillCostsID = 0, CanLink = 1
--
--  B) Spell.dbc  - ID 900271 "Learn Runeforging" (the profession learn spell)
--       Effect[0]          = 30  (SPELL_EFFECT_SKILL - grants the skill line)
--       EffectMiscValue[0] = 900272  (the SkillLine to grant)
--       EffectBasePoints[0]= 0   (-> grants skill 1; the value below sets max)
--       SpellName = "Learn Runeforging"
--     ALSO add a SkillLineAbility.dbc row so the skill is recognised:
--       SkillLine = 900272, Spell = 900271, MinSkillLineRank = 0
--
--  C) Spell.dbc  - ID 900273 "Forge Glowing Rune" (the first recipe)
--       Effect[0]          = 24  (CREATE_ITEM)
--       EffectItemType[0]  = 900274  (Glowing Rune)
--       Reagent[0]=...    ReagentCount[0]=...   (your reagents)
--     and SkillLineAbility.dbc:  SkillLine = 900272, Spell = 900273,
--       MinSkillLineRank = 1, TrivialSkillLineRankHigh = 25, ...Low = 15
--
--  D) (max skill) The profession's MAX skill comes from SkillRaceClassInfo.dbc
--     / SkillLineAbility tiers + the server's skill cap config. For a simple
--     custom profession, the learn spell grants 1 and players skill up to the
--     cap your recipes' trivial ranks allow (raise caps in worldserver.conf,
--     see the lesson's config table).
--
--  Ship SkillLine.dbc, Spell.dbc, SkillLineAbility.dbc to client patch + server.
-- ==================================================================

-- ==================================================================
-- APPLY (SQL part): run this file, ship the DBCs, restart worldserver, then
--   .reload creature_template ; .reload trainer ; .reload trainer_spell ;
--   .reload item_template
--
-- VERIFY:
--   1) .go xyz to the trainer (or .npc add 900270).
--   2) talk to him -> "Learn Runeforging" is offered -> learn it.
--   3) open the spellbook -> a Runeforging profession tab appears with the
--      first recipe; craft it to confirm skill-ups work.
-- ==================================================================
