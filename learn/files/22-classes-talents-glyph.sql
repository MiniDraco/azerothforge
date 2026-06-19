-- ==================================================================
--  EXAMPLE - A custom GLYPH, end to end (the SQL half).
--
--  A glyph in 3.3.5 has TWO halves:
--   (A) CLIENT DBC half  - GlyphProperties.dbc + GlyphSlot.dbc define the
--       glyph effect and which slot it fits. Edited in WDBX Editor and
--       shipped in the client MPQ + server data/dbc/ (the "double-place
--       rule", Lesson 01). That part is NOT SQL - see the lesson text.
--   (B) THIS SQL half    - the physical GLYPH ITEM the inscriber makes and
--       the player right-clicks to inscribe the glyph into a slot.
--
--  Scenario: "Glyph of Cheeky Fireball" - a Major glyph that, when applied,
--  enables a passive effect spell (pretend ID 800820) for Mages. We assume:
--    * GlyphProperties.dbc row 950 exists: SpellID=800820, GlyphSlotFlags=0x1
--      (0x1 = MAJOR glyph; 0x2 = MINOR). (DBC edit - see lesson.)
--    * The "apply" spell 800821 exists (Effect = 74 ApplyGlyph, MiscValue =
--      950 = the GlyphProperties id). That spell is what the ITEM teaches.
--
--  WHERE TO RUN:  the WORLD database (acore_world / world).
--  HOW TO APPLY:  mysql -u acore -p acore_world < 22-classes-talents-glyph.sql
--                 then restart worldserver (item_template is cached at load;
--                 .reload item_template works on AzerothCore).
-- ==================================================================


-- ---- The glyph ITEM ------------------------------------------------
--  A glyph item is class 16 (Glyph). subclass = the glyph CATEGORY:
--     0 Warrior  1 Paladin  2 Hunter  3 Rogue  4 Priest  5 DeathKnight
--     6 Shaman   7 Mage     8 Warlock 9 Druid
--  (Note: glyph subclass uses its OWN ordering, not the class id list.)
--
--  Key columns:
--    class           = 16  (Glyph)
--    subclass        = 7   (Mage glyph)
--    spellid_1       = 800821  (the ApplyGlyph spell taught/cast on use)
--    spelltrigger_1  = 0   (ON USE) - right-click to inscribe
--    GlyphPropertiesId / Glyph fields are handled by the spell, not the item
--    bonding         = 1   (BoP) so it cannot be traded once used
--    RequiredLevel   = 25  (glyphs unlock at 25/50/70/80 in WotLK)
DELETE FROM item_template WHERE entry = 800822;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags, bonding,
   RequiredLevel, AllowableClass,
   spellid_1, spelltrigger_1, spellcooldown_1,
   Material, InventoryType, stackable, BuyPrice, SellPrice)
VALUES
  (800822, 16, 7, 'Glyph of Cheeky Fireball', 39000, 3, 0, 1,
   25, 128,                 -- AllowableClass 128 = Mage (1<<(8-1) = 128)
   800821, 0, 0,            -- spellid_1 = ApplyGlyph spell, trigger 0 = ON USE
   8, 0, 1, 50000, 12500);
--  Quality 3 = rare (blue), the normal glyph quality.
--  AllowableClass is a CLASS bitmask: bit = 1 << (classId-1). Mage class 8 -> 128.
--  Put 0 to allow all classes (you usually restrict to the matching class).


-- ---- (Optional) make it craftable by Inscription -------------------
--  Real glyphs are made from a spell in the Inscription profession. Tie the
--  recipe spell's reagents in the trainer/recipe tables (Lesson 24). For a
--  test, just vendor it or .additem it.
-- INSERT INTO npc_vendor (entry, item) VALUES (60002, 800822);


-- ==================================================================
--  VERIFY
--    1) Edit GlyphProperties.dbc (row 950 -> SpellID 800820) and GlyphSlot.dbc
--       in WDBX Editor; ship to client MPQ + server data/dbc/. (See lesson.)
--    2) Create/own the effect spell 800820 and the ApplyGlyph spell 800821
--       (Effect 74 ApplyGlyph, EffectMiscValue1 = 950). spell_dbc or DBC.
--    3) .reload item_template ; .additem 800822 on a Mage.
--    4) Open the glyph (talent) pane, drag the glyph into a MAJOR slot.
--    5) Confirm the effect spell 800820 is now active on the character.
--
--  COMMON MISTAKE: the item's spell must be the *ApplyGlyph* spell (Effect 74),
--  NOT the effect spell itself. The effect spell is referenced by the
--  GlyphProperties.dbc row, which the ApplyGlyph spell points to via MiscValue.
-- ==================================================================
