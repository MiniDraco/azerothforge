-- ==================================================================
--  EXAMPLE - A custom companion (non-combat vanity) pet, built by hand
--  "Cheeky Cub" : critter creature 900310, summon spell 800610, item 90060
--  Run against the WORLD database.
--
--  THE CHAIN (identical shape to a mount, smaller):
--    item_template.spellid_1 --teaches--> Spell (effect 42 SummonCritter)
--                                          --summons--> creature_template (the buddy)
--
--  A companion differs from a mount in TWO ways:
--    * the spell effect is 42 (Summon Critter) not 78 (Summon Mount)
--    * the summoned thing is a CREATURE (creature_template), not a display id
-- ==================================================================

-- ---- 1) the CRITTER creature ----------------------------------------------
--  npcflag 0      = not clickable / no gossip / no vendor
--  unit_flags     = passive; type 8 (Critter) so it never fights
--  scale          = small;  ModelId1 = the model you want it to wear
--  faction 35     = "Friendly to all" (the standard companion faction)
DELETE FROM creature_template WHERE entry = 900310;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, scale,
   unit_class, type, family, RegenHealth, MovementType, ModelId1)
VALUES
  (900310, 'Cheeky Cub', 'Companion', 1, 1, 35, 0, 0.5,
   1, 8, 0, 1, 0, 257);
--  type 8 = CREATURE_TYPE_CRITTER.  family 0 = none (true vanity pet).
--  ModelId1 257 is a placeholder - swap for the display you want.

-- ---- 2) (AzerothCore only) define the summon spell server-side --------------
--  Clone a known vanity-pet spell (e.g. a "Summon <pet>" spell) and change:
--    Effect[0]          = 42  (SPELL_EFFECT_SUMMON_PET / critter on 3.3.5)
--    EffectMiscValue[0] = 900310  (your creature_template.entry)
--  The CLIENT still needs the matching Spell.dbc row for icon/tooltip.
--
--  DELETE FROM spell_dbc WHERE ID = 800610;
--  INSERT INTO spell_dbc (ID, SpellName, ...) VALUES (800610, 'Summon Cheeky Cub', ...);
--  ^ commented - clone a real companion spell row in your DBC/spell editor.

-- ---- 3) the ITEM that teaches it on use ------------------------------------
DELETE FROM item_template WHERE entry = 90060;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1,
   bonding, description)
VALUES
  (90060, 15, 2, 'Cheeky Cub', 6649, 1, 0,
   800610, 0, 0, -1,
   1, 'Teaches you how to summon the Cheeky Cub.');
--  class 15 subclass 2 = "Companion Pets" (sorts under Miscellaneous > Pet).

-- ==================================================================
-- APPLY:
--   1) Create/clone the client Spell.dbc row for 800610 (effect 42 -> 900310).
--   2) Run this SQL.
--   3) In-game:  .reload creature_template
--                .reload item_template
--                .additem 90060   ->  /use to learn  ->  cast from spellbook.
--   4) VERIFY: a small Cheeky Cub follows you and never enters combat.
-- ==================================================================
