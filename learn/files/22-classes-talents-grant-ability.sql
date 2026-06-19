-- ==================================================================
--  EXAMPLE - Grant a class a NEW ability three different ways, plus a
--            class-wide passive learned on creation.
--
--  Scenario: we want WARRIORS (class 1) to start with a custom passive
--  "Cheeky Resolve" (a server-side spell, here pretend ID 800800) and a
--  usable ability "Cheeky Charge" (pretend ID 800801). We show all three
--  delivery paths so you can pick the one that fits.
--
--  WHERE TO RUN:  the WORLD database.
--      AzerothCore : acore_world      TrinityCore : world
--  HOW TO APPLY:
--      mysql -u acore -p acore_world < 22-classes-talents-grant-ability.sql
--      then in the worldserver console:  .reload <table>  (where supported)
--      or restart the worldserver. NEW characters get create-info spells;
--      EXISTING characters must learn via trainer / .learn / re-roll.
--
--  CLASS IDS (3.3.5): 1 Warrior 2 Paladin 3 Hunter 4 Rogue 5 Priest
--                     6 DeathKnight 7 Shaman 8 Mage 9 Warlock 11 Druid
--  RACE IDS  (3.3.5): 1 Human 2 Orc 3 Dwarf 4 NightElf 5 Undead 6 Tauren
--                     7 Gnome 8 Troll 10 BloodElf 11 Draenei
--
--  NOTE: the spell IDs below assume you already created 800800 / 800801
--  (e.g. via the additive spell_dbc table - see Lesson 09). For a spell a
--  PLAYER casts and sees in their spellbook, the row must also exist in the
--  client Spell.dbc (Method B in Lesson 09), or the tooltip shows "Unknown".
-- ==================================================================


-- ==================================================================
--  PATH 1 - START WITH IT: playercreateinfo_spell_custom
--  Every NEWLY created character of this race+class is granted the spell
--  the instant they are created. Does NOTHING to existing characters.
--
--  Columns:  racemask, classmask, Spell, Note
--    racemask  = bitmask of races (0 = ALL races). bit = 1 << (raceId-1)
--    classmask = bitmask of classes (0 = ALL classes). bit = 1 << (classId-1)
--    Spell     = the spell id to grant on creation
--    Note      = free-text comment (AzerothCore). On TrinityCore the table
--                is `playercreateinfo_spell` with slightly different columns.
-- ==================================================================

-- Give the passive + the ability to ALL warriors (classmask for class 1 = 1<<0 = 1),
-- for ALL races (racemask 0):
DELETE FROM playercreateinfo_spell_custom WHERE Spell IN (800800, 800801) AND classmask = 1;
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
  (0, 1, 800800, 'Cheeky Resolve - warrior starting passive'),
  (0, 1, 800801, 'Cheeky Charge - warrior starting ability');

-- Example of restricting by RACE too: only ORC warriors (race 2 -> 1<<1 = 2):
-- INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
--   (2, 1, 800802, 'Orc-warrior-only racial-flavored ability');


-- ==================================================================
--  PATH 2 - PUT IT ON A TRAINER: npc_trainer
--  Existing players walk up and learn it for gold at the required level.
--  This is how Blizzard delivers most class spells (the class trainer).
--  Full trainer reference is in Lesson 07 (Vendors, Trainers & Loot).
--
--  Columns (AzerothCore npc_trainer):
--    ID        = trainer entry (negative = a shared template; positive = a
--                creature entry that IS this trainer). Here 60001 = our NPC.
--    SpellID   = the spell taught
--    MoneyCost = cost in COPPER (10000 = 1g)
--    ReqSkillLine / ReqSkillRank = profession skill gate (0 for class spells)
--    ReqLevel  = minimum character level to learn
-- ==================================================================

-- Make creature 60001 a class trainer that teaches our ability at level 10:
-- (creature_template.trainer_class must match the class - see Lesson 07.)
DELETE FROM npc_trainer WHERE ID = 60001 AND SpellID IN (800800, 800801);
INSERT INTO npc_trainer (ID, SpellID, MoneyCost, ReqSkillLine, ReqSkillRank, ReqLevel) VALUES
  (60001, 800800, 0,    0, 0, 1),    -- passive, free, level 1
  (60001, 800801, 5000, 0, 0, 10);   -- ability, 50 silver, level 10
-- On TrinityCore the relationship is via `trainer` + `trainer_spell` tables
-- (different schema) - see that core's docs.


-- ==================================================================
--  PATH 3 - PUT IT ON AN ITEM (a "tome" the player right-clicks to learn).
--  item_template with a spell trigger of LEARN. Great for quest/event
--  rewards. Full item reference is in Lesson 03.
--
--  Key columns:
--    spellid_1     = the spell cast on use
--    spelltrigger_1= 6 means "LEARN this spell permanently" (consumed)
--    class/subclass= 9 / 0 = a Book (the "tome" item type)
--    bonding       = 1 (Bind on Pickup) so it can't be traded after learning
-- ==================================================================

DELETE FROM item_template WHERE entry = 800810;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags, bonding,
   spellid_1, spelltrigger_1, spellcharges_1, Material, InventoryType, stackable)
VALUES
  (800810, 9, 0, 'Tome of Cheeky Charge', 33842, 4, 0, 1,
   800801, 6, -1, 8, 0, 1);
--  spelltrigger_1 = 6 (LEARN), spellcharges_1 = -1 (one use then consumed).
--  Quality 4 = epic (purple). displayid 33842 = a generic book icon model.


-- ==================================================================
--  VERIFY
--    1) .reload playercreateinfo_spell_custom   (or restart worldserver)
--    2) Create a NEW warrior  -> confirm both spells are in the spellbook.
--    3) .npc add 60001 near you, talk to it -> confirm the trainer list.
--    4) .additem 800810 -> right-click the tome -> confirm you learn it.
--    5) For existing chars: .learn 800801  to test the spell directly.
-- ==================================================================
