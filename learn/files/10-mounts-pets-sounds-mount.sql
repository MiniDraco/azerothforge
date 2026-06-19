-- ==================================================================
--  EXAMPLE - A custom flying-capable mount, built by hand
--  "Reins of the Cheeky Charger" (item 90050, spell 800600)
--  Run against the WORLD database.
--
--  THE CHAIN:
--    item_template.spellid_1  --teaches-->  Spell (SummonMount + speed aura)
--                                              --DisplayID-->  CreatureDisplayInfo (model)
--
--  IMPORTANT - the Spell.dbc part:
--    A "mount spell" is a DBC edit, NOT a SQL row.  This file does the SQL
--    half (the item + a server-side spell_dbc row IF your core reads it).
--    The CLIENT must have a matching Spell.dbc row with the SAME id (800600)
--    or /use will do nothing.  See the lesson for the DBC field list.
--
--  On AzerothCore the `spell_dbc` world-DB table is read at startup and can
--  define the spell server-side (still needs the client Spell.dbc row to show
--  the icon/tooltip and to fire client-side).  TrinityCore has no spell_dbc
--  table by default - edit Spell.dbc only, place it in data/dbc/ AND the MPQ.
-- ==================================================================

-- ---- 1) the ITEM that teaches the mount on use ----------------------------
--  class 15 = Miscellaneous, subclass 5 = "Mount"  (so it sorts as a mount)
--  spelltrigger_1 = 0  -> "On Use"  (6 = "Learn Spell" also works; 0 is the
--                                     classic mount-item trigger)
--  spellcooldown_1 = -1 (or 0) -> no item cooldown; the GCD/cast handles it
DELETE FROM item_template WHERE entry = 90050;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1,
   bonding, Material, sheath, BuyPrice, SellPrice, description)
VALUES
  (90050, 15, 5, 'Reins of the Cheeky Charger', 18238, 4, 0,
   800600, 0, 0, -1,
   1, 0, 0, 0, 0, 'Teaches you how to summon the Cheeky Charger.');
--  bonding 1 = Binds on Pickup.  displayid 18238 is a stand-in item icon model.

-- ---- 2) (AzerothCore only) define the spell server-side ---------------------
--  This makes the server know spell 800600 even before the client connects.
--  The CLIENT still needs the matching Spell.dbc row (see lesson).
--  Copy a known 280%-fly / 100%-ground mount spell's fields, then change:
--    Effect[0]   = 78  (SPELL_EFFECT_SUMMON_MOUNT)  -- summons & applies mount
--    EffectMiscValue[0] = <CreatureDisplayInfo or mount creature id per core>
--    + a speed aura effect (see speed-aura table in the lesson)
--  Below is a MINIMAL illustrative shape; real spell_dbc has ~230 columns, so
--  in practice you DUPLICATE an existing mount row and edit a few fields.
--
--  DELETE FROM spell_dbc WHERE ID = 800600;
--  INSERT INTO spell_dbc (ID, SpellName, ... ) VALUES (800600, 'Cheeky Charger', ...);
--  ^ left commented - generate it by cloning a real mount row in your editor.

-- ==================================================================
-- APPLY:
--   1) Edit Spell.dbc in the CLIENT: duplicate an existing mount spell row,
--      set its id to 800600, name it "Cheeky Charger", point its mount
--      effect at your CreatureDisplayInfo id, keep its speed auras.
--      Repack into your patch MPQ (and copy to server data/dbc/ if used).
--   2) Run this SQL against the world DB.
--   3) In-game:  .reload item_template
--                .additem 90050
--                /use the item to learn it, then cast it from the spellbook.
--   4) VERIFY: you mount up at the expected speed and the right model appears.
-- ==================================================================
