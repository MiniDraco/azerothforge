-- ==================================================================
--  EXAMPLE - A custom Blacksmithing recipe: "Plans: Cheeky Cleaver"
--
--  Goal:  a vendor sells a recipe (pattern) ITEM; using it learns a
--         CRAFT SPELL; with reagents the player crafts the result
--         weapon at an anvil, gaining Blacksmithing skill.
--
--  THREE entry numbers are used (all in your custom 90000+ range):
--    900250  = the RESULT item       (the crafted weapon)
--    900251  = the RECIPE item       (the pattern/plans the player uses)
--    900252  = the CRAFT SPELL id    (also reused as the result item's
--                                     icon-less placeholder loot id, n/a here)
--
--  WHAT IS SQL vs WHAT IS DBC:
--    * item_template rows below = pure SQL (world DB) -> just run this file.
--    * Spell.dbc, SkillLineAbility.dbc = CLIENT+SERVER .dbc edits. They are
--      NOT in this file (you cannot INSERT into a .dbc with SQL on a stock
--      core). See the two "DBC" blocks at the bottom for the exact rows to
--      add with a DBC editor (WDBX / DBCUtil / Keira3 DBC tab), then ship
--      the .dbc to the client patch AND the server dbc/ folder.
--
--      EXCEPTION: AzerothCore can read spell overrides from the
--      `spell_dbc` WORLD table (DBClientSpell module / built-in on recent
--      builds). If you have it, the optional `spell_dbc` INSERT below adds
--      the craft spell server-side with NO client Spell.dbc edit - but the
--      CLIENT still needs the SkillLineAbility.dbc row to SHOW the recipe.
--
--  CORE NOTE: item_template columns are identical on AzerothCore and
--  TrinityCore 3.3.5. The `spell_dbc` table is AzerothCore-only.
-- ==================================================================

-- ---- 1) THE RESULT ITEM (what gets crafted) --------------------------------
DELETE FROM item_template WHERE entry = 900250;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags,
   InventoryType, ItemLevel, RequiredLevel,
   dmg_min1, dmg_max1, dmg_type1, delay, bonding,
   maxcount, stackable, Material, sheath)
VALUES
  (900250, 2, 0, 'Cheeky Cleaver', 38249, 3, 0,
   --  class 2 = WEAPON, subclass 0 = one-hand axe, InventoryType 13 = 1H
   13, 70, 60,
   95, 178, 0, 2600, 1,           -- dmg, weapon speed 2.6s, bind on pickup
   0, 1, 1, 1);

-- ---- 2) THE RECIPE ITEM (the pattern/plans the player USES to learn) --------
--  class 9 = RECIPE, subclass 4 = Blacksmithing plans.
--  spellid_1 + the "Teach" trigger = using the item LEARNS spell 900252.
--  RequiredSkill 164 / RequiredSkillRank = you must already have that much
--  Blacksmithing to learn the plans (matches the SkillLineAbility min skill).
DELETE FROM item_template WHERE entry = 900251;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags,
   InventoryType, bonding, maxcount, stackable, Material,
   RequiredSkill, RequiredSkillRank,
   spellid_1, spelltrigger_1, spellcharges_1)
VALUES
  (900251, 9, 4, 'Plans: Cheeky Cleaver', 1923, 2, 0,
   0, 1, 1, 1, 0,
   164, 300,                      -- need Blacksmithing (164) >= 300 to learn
   900252, 6, -1);                -- spelltrigger 6 = LEARN; charges -1 = consumed once

-- ---- 3) SELL THE PATTERN FROM A VENDOR (optional - see lesson 07) -----------
--  Attach to an existing blacksmithing-supply vendor; here NPC 28692 as a demo.
DELETE FROM npc_vendor WHERE entry = 28692 AND item = 900251;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (28692, 0, 900251, 0, 0, 0);   -- maxcount 0 = unlimited stock

-- ---- 4) (AzerothCore ONLY, OPTIONAL) define the craft spell server-side -----
--  If your AzerothCore build has the `spell_dbc` table you can add the craft
--  spell here instead of editing Spell.dbc on the server. The CLIENT still
--  needs the matching Spell.dbc + SkillLineAbility.dbc to display it.
--  Effect 24 = SPELL_EFFECT_CREATE_ITEM ; EffectItemType_1 = result item.
--  Reagents go in Reagent_1..8 / ReagentCount_1..8. Totem_1 = required tool
--  category-item (e.g. Blacksmith Hammer 5956).  *Columns abbreviated.*
/*
DELETE FROM spell_dbc WHERE ID = 900252;
INSERT INTO spell_dbc
  (ID, Attributes, CastingTimeIndex, DurationIndex, RangeIndex,
   Effect_1, EffectItemType_1, EffectBasePoints_1, EffectImplicitTargetA_1,
   Reagent_1, ReagentCount_1, Reagent_2, ReagentCount_2,
   Totem_1, EquippedItemClass,
   SpellName_Lang_enUS, SpellIconID)
VALUES
  (900252, 0, 1, 0, 1,
   24, 900250, 0, 1,             -- create item 900250, x1 (BasePoints 0 -> 1)
   12359, 8, 12655, 4,           -- 8x Thorium Bar (12359) + 4x Eternium (12655)
   5956, 0,                      -- requires a Blacksmith Hammer (Totem_1)
   'Cheeky Cleaver', 1564);
*/

-- ==================================================================
-- DBC ROWS TO ADD BY HAND (client patch + server dbc/) -- NOT SQL
-- ==================================================================
--
--  A) Spell.dbc  - row ID 900252 "Cheeky Cleaver"
--       Effect[0]              = 24  (SPELL_EFFECT_CREATE_ITEM)
--       EffectItemType[0]      = 900250  (the result item)
--       EffectBasePoints[0]    = 0   (-> creates 1; use N-1 for N items)
--       EffectImplicitTargetA[0] = 1 (TARGET_UNIT_CASTER)
--       Reagent[0] = 12359  ReagentCount[0] = 8    (Thorium Bar x8)
--       Reagent[1] = 12655  ReagentCount[1] = 4    (Eternium Bar x4)
--       Totem[0]   = 5956   (Blacksmith Hammer - the tool the player must hold)
--       SpellName  = "Cheeky Cleaver"   SpellIconID = 1564
--       (DurationIndex 0, RangeIndex 1 = self/anvil, CastingTimeIndex 1)
--
--  B) SkillLineAbility.dbc  - a new row (any unused ID, e.g. 900252)
--       SkillLine    = 164   (Blacksmithing)
--       Spell        = 900252 (the craft spell above)
--       MinSkillLineRank = 300   (skill needed to USE/see the recipe)
--       TrivialSkillLineRankHigh = 320  (turns grey - no skill-up above this)
--       TrivialSkillLineRankLow  = 310  (green/orange boundary)
--       (these three control the orange/yellow/green/grey skill-up colours)
--
--  Ship BOTH edited .dbc files to:
--       client:  <WoW>/Data/patch-Z.MPQ  (DBFilesClient/Spell.dbc, ...)
--       server:  <core>/data/dbc/Spell.dbc, SkillLineAbility.dbc
-- ==================================================================

-- ==================================================================
-- APPLY (the SQL part):
--   run this file against the WORLD db, then in the worldserver console:
--     .reload item_template
--     .reload npc_vendor
--   restart the worldserver after shipping the new .dbc files (DBCs load
--   at startup; they do NOT hot-reload).
--
-- VERIFY in-game:
--   1) .additem 900251   (or buy the plans from NPC 28692)
--   2) right-click the plans -> "Cheeky Cleaver" appears in your
--      Blacksmithing window (needs skill >= 300).
--   3) .additem 12359 8 ; .additem 12655 4   (the reagents)
--   4) hold a Blacksmith Hammer, stand at an anvil, craft it -> you get
--      item 900250 and (if below grey) a Blacksmithing skill point.
--   5) .additem 900250 to confirm the result item looks right on its own.
-- ==================================================================
