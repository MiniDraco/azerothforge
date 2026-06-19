-- ==================================================================
--  COMPLETE WORKED EXAMPLE - "The Cheeky Set", start to finish
--  One scenario that ships a MOUNT, a PET, and a boss ROAR together,
--  every piece in the order you actually apply it.
--
--  IDS USED (custom, safe high ranges - see lesson "custom-id ranges"):
--    item_template     90050 (mount reins) , 90060 (pet)
--    Spell.dbc         800600 (mount)      , 800610 (pet summon)
--    creature_template 900310 (pet critter), 900220 (boss that roars)
--    SoundEntries.dbc  40050 (the roar)
--    CreatureDisplayInfo  (existing model id you pick for the mount)
--
--  WHAT IS SQL vs WHAT IS DBC vs WHAT IS A FILE:
--    SQL (this file)  -> world DB: item_template, creature_template, creature_text
--    DBC (editor)     -> CLIENT MPQ + (TC) server data/dbc/: Spell.dbc, SoundEntries.dbc
--    FILE             -> CLIENT MPQ: Sound\Custom\cheeky_roar.ogg
--  Skipping the DBC/FILE half is the #1 reason "nothing happens".
-- ==================================================================


-- ##################################################################
-- PHASE A - THINGS THAT MUST EXIST BEFORE THE SPELLS (run SQL first)
-- ##################################################################

-- ---- A1) the companion critter the pet spell will summon -------------------
--  type 8 = Critter (never fights), faction 35 = Friendly, family 0 = not tameable
DELETE FROM creature_template WHERE entry = 900310;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, type, family,
   unit_class, scale, ModelId1, MovementType, RegenHealth)
VALUES
  (900310, 'Cheeky Cub', '', 1, 1, 35, 0, 8, 0,
   1, 0.5, 811, 0, 1);
--  ModelId1 811 = a small cub-ish stand-in; pick any harmless model.

-- ---- A2) the boss that will roar -------------------------------------------
DELETE FROM creature_template WHERE entry = 900220;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, type,
   unit_class, ModelId1, RegenHealth, AIName)
VALUES
  (900220, 'The Cheeky One', 'Roaring Menace', 80, 80, 14, 0, 0,
   1, 17688, 1, 'SmartAI');
--  faction 14 = hostile, AIName 'SmartAI' so smart_scripts can fire the roar.


-- ##################################################################
-- PHASE B - DBC WORK (do this in your DBC editor, NOT SQL)
--   Pause here, do the three DBC/file edits below, THEN run Phase C.
-- ##################################################################
--
-- B1) Spell.dbc - MOUNT spell 800600
--     * Duplicate an existing 100%-ground / 280%-fly mount spell row.
--     * Set ID = 800600, SpellName = 'Cheeky Charger', pick a SpellIconID.
--     * Effect[0] = 78 (SUMMON_MOUNT); EffectMiscValue[0] = your
--       CreatureDisplayInfo id (match the style of the row you cloned).
--     * Keep Effect[1]/Effect[2] speed auras from the clone (32 ground,
--       207 flight; BasePoints 99 and 279 = +100% / +280%).
--
-- B2) Spell.dbc - PET spell 800610
--     * Duplicate an existing "Summon <companion>" spell row.
--     * Set ID = 800610, SpellName = 'Cheeky Cub'.
--     * Effect[0] = 42 (SUMMON_PET/critter); EffectMiscValue[0] = 900310.
--
-- B3) SoundEntries.dbc - the roar, id 40050
--     * Place file:  <client patch>\Sound\Custom\cheeky_roar.ogg
--     * Add a row: ID 40050, Name 'CheekyRoar', SoundType 11 (NPC),
--       File[0] = cheeky_roar.ogg, DirectoryBase = Sound\Custom,
--       Volume 1.0, MinDistance 8, DistanceCutoff 100, Flags 0.
--
--  Put the patched Spell.dbc + SoundEntries.dbc in the CLIENT MPQ.
--  On TrinityCore ALSO copy them to the server's data/dbc/ and restart.
--  On AzerothCore you MAY instead define 800600/800610 in spell_dbc (below),
--  but the client STILL needs the matching Spell.dbc rows.


-- ##################################################################
-- PHASE C - THE ITEMS (run SQL after the DBC work)
-- ##################################################################

-- ---- C1) mount reins (class 15 Misc, subclass 5 Mount) ---------------------
DELETE FROM item_template WHERE entry = 90050;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1, bonding, description)
VALUES
  (90050, 15, 5, 'Reins of the Cheeky Charger', 18238, 4, 0,
   800600, 0, 0, -1, 1, 'Teaches you how to summon the Cheeky Charger.');

-- ---- C2) pet item (class 15 Misc, subclass 2 Companion) --------------------
DELETE FROM item_template WHERE entry = 90060;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1, bonding, description)
VALUES
  (90060, 15, 2, 'Cheeky Cub', 6649, 1, 0,
   800610, 0, 0, -1, 1, 'Teaches you how to summon the Cheeky Cub.');


-- ##################################################################
-- PHASE D - THE BOSS ROAR (creature_text + SmartAI)
-- ##################################################################

-- ---- D1) the line + the sound on it ---------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900220;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Sound, comment)
VALUES
  (900220, 0, 0, 'You dare challenge the Cheeky one?!', 1, 0, 100, 40050,
   'Cheeky boss - aggro yell + custom roar');

-- ---- D2) fire it on aggro via SmartAI -------------------------------------
--  event 4 = AGGRO, action 1 = TALK, target 1 = SELF, action_param1 = GroupID 0
DELETE FROM smart_scripts WHERE entryorguid = 900220 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   action_type, action_param1, target_type, comment)
VALUES
  (900220, 0, 0, 0, 4, 0, 100,
   1, 0, 1, 'The Cheeky One - on aggro: yell line 0 (plays roar 40050)');


-- ##################################################################
-- APPLY / VERIFY (in order)
-- ##################################################################
--   1) Run PHASE A + C + D of this file against the WORLD DB.
--   2) Do PHASE B in your DBC editor; repack the CLIENT MPQ.
--      (TC: copy DBCs to data/dbc/ and RESTART worldserver.
--       AC: optional spell_dbc rows, then .reload spell_dbc or restart.)
--   3) In-game (GM):
--        .reload item_template
--        .reload creature_template
--        .reload creature_text
--        .reload smart_scripts
--        .additem 90050           -> /use to learn -> cast: you mount up
--        .additem 90060           -> /use to learn -> cast: cub follows you
--        .go creature <spawn 900220> or .npc add 900220, then pull it:
--                                     it YELLS and the roar plays nearby
--   4) EXPECTED RESULT:
--        - mount: correct model, +100% ground / +280% fly speed
--        - pet:   small friendly cub follows, never enters combat
--        - boss:  yells on pull and you HEAR cheeky_roar.ogg (only if your
--                 client has the patched SoundEntries.dbc + the .ogg)
-- ==================================================================
