-- =====================================================================
-- 38-loose-ends-item-random.sql
-- Item randomization: "Sword of the Bear", "...of the Whale", etc.
-- =====================================================================
--
-- Two systems, both driven by DBCs, both pointed at from item_template:
--
--   ItemRandomProperties.dbc -> PREFIX-style random properties (classic).
--     item_template.RandomProperty = a property-group id (positive).
--
--   ItemRandomSuffix.dbc -> SUFFIX-style ("...of the Bear") that SCALES
--     with item level. This is the WotLK-era one you usually want.
--     item_template.RandomSuffix = a suffix-group id (positive).
--
-- Each random property/suffix references up to 3-5 SpellItemEnchantment.dbc
-- rows (Lesson 28) that apply the actual +stats. The "...of the X" name is
-- appended automatically from the DBC.
--
-- IMPORTANT: set ONLY ONE of RandomProperty / RandomSuffix per item (a
-- positive value). Leave the other 0. Both > 0 = undefined behavior.

-- ---------------------------------------------------------------------
-- Example: a green sword that rolls a stat suffix on every drop.
-- Suffix group 24 is a real WotLK group (Strength/Stamina/etc. lines).
-- ---------------------------------------------------------------------
UPDATE item_template
   SET RandomProperty = 0,
       RandomSuffix   = 24      -- roll a "...of the <X>" suffix per drop
 WHERE entry = 90000;

-- Verify which suffix lines a group can roll BEFORE shipping (so you know
-- the stat ranges players will see) by inspecting ItemRandomSuffix.dbc with
-- a DBC editor / DBC2SQL. The group id you set above must exist there.

-- ---------------------------------------------------------------------
-- To author a CUSTOM suffix pool you edit the DBCs (no SQL table for it):
--   1. ItemRandomSuffix.dbc: add a row (id 9001), name "of the Cheek",
--      and reference enchant ids + allocation %.
--   2. SpellItemEnchantment.dbc: add the enchant(s) that grant the stats.
--   3. Point item_template.RandomSuffix = 9001.
--   4. Repack DBCs into your MPQ patch + place server-side (Lessons 02/28).
-- See 38-loose-ends-dbc-notes.txt for the field-by-field walkthrough.

-- ---------------------------------------------------------------------
-- Force a specific suffix on a HAND-PLACED loot row (no rolling) by using
-- the negative-id convention in some loot tools, OR just create a fixed
-- enchanted item. For random drops, the table above is all you need.
-- ---------------------------------------------------------------------
