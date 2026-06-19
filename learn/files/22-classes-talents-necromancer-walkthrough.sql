-- =====================================================================
-- WORKED EXAMPLE: "Necromancer" re-theme on the Warlock chassis
-- AzerothCore 3.3.5a. Run in order. TrinityCore notes are inline.
-- ID band used throughout: 800800-800899 (custom safe band).
-- =====================================================================
-- This file is the SQL half of the end-to-end walkthrough in lesson 22.
-- The DBC half (Talent.dbc / TalentTab.dbc / GlyphProperties.dbc edits)
-- is done in WDBX Editor and described step-by-step in the lesson.
-- =====================================================================

-- ---------------------------------------------------------------------
-- STEP A. The effect spells (server side of the clone).
-- We clone Shadow Bolt (686) into a custom "Bone Spike" and Corruption
-- (172) into "Plague". On AzerothCore use spell_dbc (additive, hot-
-- reloadable). The CLIENT side of these spells must ALSO exist in
-- Spell.dbc inside your MPQ (see Lesson 09, Method B) or the tooltip
-- reads "Unknown spell" for players. spell_dbc alone is server-only.
-- ---------------------------------------------------------------------

-- Bone Spike (clone of Shadow Bolt 686) - bigger hit, Shadow school.
DELETE FROM spell_dbc WHERE ID = 800801;
INSERT INTO spell_dbc (ID, SpellName, Attributes, CastingTimeIndex, RecoveryTime,
                       School, SchoolMask, ManaCost, RangeIndex,
                       Effect1, EffectBasePoints1, EffectDieSides1, EffectImplicitTargetA1,
                       SpellIconID, ActiveIconID, SpellVisual1, DurationIndex, Description)
SELECT 800801, 'Bone Spike', Attributes, CastingTimeIndex, RecoveryTime,
       School, SchoolMask, ManaCost, RangeIndex,
       Effect1, 599 /* ~600 dmg, value-1 */, 1, EffectImplicitTargetA1,
       SpellIconID, ActiveIconID, SpellVisual1, DurationIndex, 'Hurls a bone spike for $s1 Shadow damage.'
FROM spell_dbc WHERE ID = 686;  -- if your spell_dbc lacks Shadow Bolt, copy the row from Spell.dbc first

-- ---------------------------------------------------------------------
-- STEP B. Path-1 delivery: every Warlock (classmask 256) starts with
-- the re-theme passive + Bone Spike. New characters only.
-- TrinityCore: table is playercreateinfo_spell, columns (raceMask, classMask, Spell, Note).
-- ---------------------------------------------------------------------
DELETE FROM playercreateinfo_spell_custom WHERE Spell IN (800800, 800801) AND classmask = 256;
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
  (0, 256, 800800, 'Necromancer Resolve - warlock re-theme passive'),
  (0, 256, 800801, 'Bone Spike - necromancer starting nuke');

-- ---------------------------------------------------------------------
-- STEP C. The glyph. Three parts: effect spell (Step A pattern),
-- the ApplyGlyph bridge spell (Effect 74), and the class-16 item.
-- GlyphProperties.dbc (DBC, done in WDBX): ID 800850, SpellID = 800801,
-- GlyphSlotFlags = 1 (Major).
-- ---------------------------------------------------------------------

-- C1. The ApplyGlyph bridge spell. Effect1 = 74 (ApplyGlyph),
--     EffectMiscValue1 = the GlyphProperties id (800850), NOT the effect spell.
DELETE FROM spell_dbc WHERE ID = 800851;
INSERT INTO spell_dbc (ID, SpellName, Effect1, EffectMiscValue1, EffectImplicitTargetA1, SpellIconID, Description)
VALUES (800851, 'Glyph of Bone Spike', 74, 800850, 1, 1, 'Permanently teaches you this glyph.');

-- C2. The physical glyph item (class 16, subclass 5 = Warlock glyph category).
DELETE FROM item_template WHERE entry = 800852;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, bonding, RequiredLevel,
   AllowableClass, spellid_1, spelltrigger_1, InventoryType, stackable)
VALUES
  (800852, 16, 5, 'Glyph of Bone Spike', 39000, 3, 1, 25,
   256,            -- AllowableClass 256 = Warlock
   800851, 0,      -- spellid_1 = ApplyGlyph spell, trigger 0 = ON USE
   0, 1);

-- ---------------------------------------------------------------------
-- STEP D. Rebalance an EXISTING warlock spell so the kit feels distinct.
-- Make Corruption (172) a touch stronger and faster to fit the theme.
-- ---------------------------------------------------------------------
UPDATE spell_dbc SET RecoveryTime = 0, ManaCost = 100 WHERE ID = 172;

-- =====================================================================
-- APPLY:
--   .reload spell_dbc        (AzerothCore hot-reload; TC: restart worldserver)
--   .reload item_template
--   New characters get Steps B; existing chars: .additem 800852 + glyph it.
-- VERIFY:
--   1. Roll a fresh Warlock -> spellbook shows Bone Spike + Necromancer Resolve.
--   2. .additem 800852 -> open glyph pane -> drag into a Major slot -> Bone Spike glyph active.
--   3. Cast Corruption -> instant, 100 mana.
-- =====================================================================
