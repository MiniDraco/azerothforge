-- =============================================================================
-- 24-professions-troubleshooting.sql
-- Diagnostic + repair snippets for custom professions / recipes on 3.3.5a
-- (AzerothCore & TrinityCore). Run individual blocks as needed — read the
-- comment above each one first. Replace the example ids with yours.
--   result item   = 900250
--   pattern item  = 900251
--   craft spell   = 900252
--   profession    = 164 (Blacksmithing)  / custom learn spell = 900271
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. "Recipe shows but I can't craft / craft fails server-side"
--    Usually the SERVER Spell.dbc lacks the spell. On AzerothCore you can patch
--    the craft spell server-side WITHOUT touching Spell.dbc using spell_dbc.
--    (The CLIENT still needs the Spell.dbc row to DISPLAY the recipe.)
--    TrinityCore has NO spell_dbc — you must edit the server Spell.dbc.
-- -----------------------------------------------------------------------------
-- Verify the table exists on your core first:
--   SHOW TABLES LIKE 'spell_dbc';
DELETE FROM spell_dbc WHERE Id = 900252;
INSERT INTO spell_dbc
  (Id, Attributes, CastingTimeIndex, RangeIndex, ProcChance, DurationIndex,
   EquippedItemClass, Effect1, EffectDieSides1, EffectBasePoints1,
   EffectImplicitTargetA1, EffectItemType1,
   Reagent1, Reagent2, ReagentCount1, ReagentCount2,
   Totem1, SpellName, DmgClass)
VALUES
  (900252, 0, 1, 1, 0, 0,
   -1, 24, 1, 0,            -- Effect1=24 CREATE_ITEM, BasePoints 0 => 1 item
   1, 900250,               -- target caster, create item 900250
   12359, 12655, 8, 4,      -- 8 Thorium Bar + 4 Eternium Bar
   5956, 'Cheeky Cleaver', 0);
-- Then: .reload spell_dbc   (AzerothCore supports this reload command)


-- -----------------------------------------------------------------------------
-- 2. "Pattern item teaches nothing on right-click"
--    Confirm the teach wiring on the pattern item_template.
-- -----------------------------------------------------------------------------
SELECT entry, name, class, subclass,
       spellid_1, spelltrigger_1, spellcharges_1,
       RequiredSkill, RequiredSkillRank
FROM item_template WHERE entry = 900251;
-- EXPECT: class=9, spellid_1=900252, spelltrigger_1=6 (LEARN_SPELL_ID),
--         spellcharges_1=-1, RequiredSkill=164, RequiredSkillRank matches min.
-- Fix in one shot:
UPDATE item_template
SET class = 9, subclass = 4, spellid_1 = 900252, spelltrigger_1 = 6,
    spellcharges_1 = -1, RequiredSkill = 164, RequiredSkillRank = 300
WHERE entry = 900251;


-- -----------------------------------------------------------------------------
-- 3. "Recipe never gives a skill point (grey immediately)"
--    The SkillLineAbility trivial ranks are mis-spread. There is no SQL fix on
--    TrinityCore (it's a DBC). On AzerothCore, IF you maintain skills via the
--    Eluna/script path you still edit the DBC — but you can SANITY-CHECK what
--    the client thinks via the spell's required skill here:
-- -----------------------------------------------------------------------------
-- (informational) list every recipe the core knows under a skill line:
--   Requires the optional 'skill_line_ability_dbc' helper view if you built one.
-- Otherwise inspect SkillLineAbility.dbc directly. Correct values:
--   MinSkillLineRank=300  TrivialSkillLineRankLow=310  TrivialSkillLineRankHigh=320
--   (Min < Low < High, always)


-- -----------------------------------------------------------------------------
-- 4. "Trainer teaches nothing" — link audit (modern trainer schema)
-- -----------------------------------------------------------------------------
-- Does the creature point at a trainer id?
SELECT entry, name, trainer_id, npcflag FROM creature_template WHERE entry = 900270;
-- npcflag must include 16 (UNIT_NPC_FLAG_TRAINER). Set it + a trainer link:
UPDATE creature_template SET npcflag = npcflag | 16, trainer_id = 90001 WHERE entry = 900270;
-- The trainer header + its spells:
SELECT * FROM trainer WHERE Id = 90001;
SELECT * FROM trainer_spell WHERE TrainerId = 90001;
-- Minimal trainer that teaches the profession + one recipe:
DELETE FROM trainer WHERE Id = 90001;
INSERT INTO trainer (Id, Type, Requirement, Greeting) VALUES (90001, 0, 0, 'Hot work, friend.');
DELETE FROM trainer_spell WHERE TrainerId = 90001;
INSERT INTO trainer_spell (TrainerId, SpellId, MoneyCost, ReqSkillLine, ReqSkillRank, ReqAbility1, ReqAbility2, ReqAbility3, ReqLevel) VALUES
  (90001, 900271, 0,    0,   0, 0,0,0, 5),   -- learn the profession
  (90001, 900252, 5000, 164, 300, 0,0,0, 0); -- learn the recipe (needs skill 300)


-- -----------------------------------------------------------------------------
-- 5. "Gathering node won't open / opens with no skill required"
--    Inspect the GO -> lock wiring. Data0 must be a Lock.dbc id whose Type[0]=2.
-- -----------------------------------------------------------------------------
SELECT entry, name, type, Data0 AS lockId, Data1 AS lootId,
       Data3 AS consumable, Data4 AS minOpens, Data5 AS maxOpens
FROM gameobject_template WHERE entry = 900260;
-- type must be 3 (CHEST). lootId must exist:
SELECT * FROM gameobject_loot_template WHERE entry = (SELECT Data1 FROM gameobject_template WHERE entry = 900260);


-- -----------------------------------------------------------------------------
-- 6. "I want to grant/strip a skill on a test character fast"
--    Use GM commands in-game instead of editing character DB:
--      .learn 900271            -- learn the profession learn-spell
--      .setskill 164 300 450    -- set Blacksmithing to 300, max 450
--      .additem 900251          -- give yourself the pattern
--      .additem 12359 8         -- give reagents
--    To inspect a live character's skills in the CHARACTERS db:
-- -----------------------------------------------------------------------------
-- (characters database)
-- SELECT guid, skill, value, max FROM character_skills WHERE skill = 164;
