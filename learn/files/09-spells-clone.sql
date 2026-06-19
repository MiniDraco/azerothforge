-- ==================================================================
--  EXAMPLE - Clone a spell into a new high ID with the AzerothCore
--            additive `spell_dbc` table (NO client Spell.dbc edit).
--
--  Spell created: "Cheeky Fireball" (ID 800500) - a clone of Fireball
--  (133) that hits much harder and has a short cooldown. Intended as
--  an NPC / boss ability (server decides the mechanics; players who do
--  not own a client-side row will see the GENERIC visual + a red
--  "Unknown spell" tooltip if THEY try to cast it - that is fine for
--  NPC abilities).
--
--  WHERE TO RUN:  the WORLD database.
--      AzerothCore : acore_world      TrinityCore : world
--  HOW TO APPLY:
--      mysql -u acore -p acore_world < 09-spells-clone.sql
--      (or paste into HeidiSQL / MySQL Workbench), then in the
--      worldserver console:  .reload spell_dbc      (no full restart)
--
--  NOTE: `spell_dbc` is an AzerothCore feature. TrinityCore 3.3.5 has
--  no equivalent table - on TC you must edit the client+server
--  Spell.dbc directly (see the lesson's "full client-side way").
-- ==================================================================

-- ---- 0) clean re-run -------------------------------------------------
DELETE FROM spell_dbc WHERE ID = 800500;

-- ---- 1) clone every column of Fireball (133) into the new ID --------
--  `INSERT ... SELECT *` copies ALL columns; we then overwrite the few
--  we care about. We must replace ID 133 with 800500 in the copied row.
--  The simplest portable way: copy, then UPDATE the new row's fields.
INSERT INTO spell_dbc SELECT * FROM spell_dbc WHERE ID = 133;
--  If 133 is not yet present in spell_dbc on your install, seed it from
--  the DBC first with the AzerothCore tool, OR copy from another row you
--  know exists. spell_dbc ships pre-populated on modern AzerothCore.

-- The copied row still has ID = 133 twice now; fix the NEW one. Because
-- both rows share ID 133 momentarily, target by a column we are about to
-- change. Safest pattern: delete-and-reinsert with an explicit ID. So:
DELETE FROM spell_dbc WHERE ID = 800500;          -- undo the ambiguous copy
-- Re-do it the unambiguous way using a column list with a literal new ID:
INSERT INTO spell_dbc
  (ID, Effect1, Effect2, Effect3,
   EffectBasePoints1, EffectBasePoints2, EffectBasePoints3,
   EffectApplyAuraName1, EffectApplyAuraName2, EffectApplyAuraName3,
   EffectImplicitTargetA1,
   School, PowerType, ManaCost,
   RecoveryTime, CategoryRecoveryTime,
   RangeIndex, CastingTimeIndex, DurationIndex,
   SpellVisual1, SpellIconID, Attributes, AttributesEx,
   SpellName_Lang_enUS, Description_Lang_enUS)
SELECT
   800500, Effect1, Effect2, Effect3,
   EffectBasePoints1, EffectBasePoints2, EffectBasePoints3,
   EffectApplyAuraName1, EffectApplyAuraName2, EffectApplyAuraName3,
   EffectImplicitTargetA1,
   School, PowerType, ManaCost,
   RecoveryTime, CategoryRecoveryTime,
   RangeIndex, CastingTimeIndex, DurationIndex,
   SpellVisual1, SpellIconID, Attributes, AttributesEx,
   SpellName_Lang_enUS, Description_Lang_enUS
FROM spell_dbc WHERE ID = 133;

-- ---- 2) make it OUR spell, not a Fireball copy ----------------------
UPDATE spell_dbc SET
   Effect1              = 2,        -- 2 = SchoolDamage (direct damage)
   EffectBasePoints1    = 4999,     -- stored value is (amount - 1) => ~5000 dmg
   School               = 4,        -- 4 = Fire  (bitmask: 1 Holy 2 Fire 4 Nature...)
   PowerType            = 0,        -- 0 = Mana
   ManaCost             = 500,      -- flat mana cost
   RecoveryTime         = 1500,     -- 1500 ms = 1.5s cooldown
   RangeIndex           = 6,        -- 6 = 0-30 yd (a SpellRange.dbc index)
   CastingTimeIndex     = 4,        -- 4 = ~2.0s cast (a SpellCastTimes.dbc index)
   SpellVisual1         = 285,      -- reuse Fireball's visual id (looks like fire)
   SpellIconID          = 185,      -- reuse Fireball's icon
   SpellName_Lang_enUS  = 'Cheeky Fireball',
   Description_Lang_enUS= 'Hurls a roaring ball of cheeky fire for ~5000 Fire damage.'
WHERE ID = 800500;

-- ---- 3) (optional) give an NPC the ability via SmartAI --------------
--  Example: make creature 900200 cast it on its victim every 8s.
--  (See Lesson 08 for the full SmartAI column reference.)
-- UPDATE creature_template SET AIName='SmartAI' WHERE entry=900200;
-- DELETE FROM smart_scripts WHERE entryorguid=900200 AND source_type=0;
-- INSERT INTO smart_scripts
--   (entryorguid,source_type,id,event_type,event_chance,event_param1,
--    event_param2,event_param3,event_param4,action_type,action_param1,
--    target_type,comment) VALUES
--   (900200,0,0,0,100,8000,8000,8000,8000,11,800500,2,
--    'Cheeky Flamelord - cast Cheeky Fireball on victim every 8s');

-- ---- VERIFY ----------------------------------------------------------
--  1) worldserver console:  .reload spell_dbc
--  2) as a GM:              .cast 800500     (cast it at a target dummy)
--                  or       .additem ...  /  .npc add 900200  then pull it
--  3) confirm the ~5000 Fire damage + 1.5s cooldown in the combat log.
