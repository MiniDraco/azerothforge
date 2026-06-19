-- ==================================================================
--  EXAMPLE - Re-theme an existing race slot (ROUTE A) by editing the
--            server-side character-creation tables. NO core recompile.
--
--  Scenario: We are re-theming the HUMAN slot (race id 1) into a custom
--  "Sunforged" race. We keep race id 1 in ChrRaces.dbc (renamed there),
--  but change EVERYTHING the server does when a player rolls one:
--    - they start in a custom spot (here: Northshire, map 0) at level 5
--    - they get a custom starting weapon + a hearthstone + bread/water
--    - they know one bonus racial spell from level 1
--    - their action bar has that spell pre-slotted
--
--  WHERE TO RUN:  the WORLD database.
--      AzerothCore : acore_world      TrinityCore : world
--  HOW TO APPLY:
--      mysql -u acore -p acore_world < 21-races-playercreateinfo.sql
--      (or paste into HeidiSQL / MySQL Workbench), then RESTART
--      worldserver (these tables are read at character creation /
--      server start, NOT hot-reloadable). Roll a NEW character to test;
--      existing characters are unaffected.
--
--  IDS USED HERE (change to taste):
--      race  = 1   (Human slot - re-theming it)
--      class = 1   (Warrior). Repeat the rows per class you allow.
--      A row with class = 0 in playercreateinfo_item/_spell/_action means
--      "ALL classes of this race" (AzerothCore convention - handy).
--
--  CORE DIFFERENCE - the spell table name is NOT the same:
--      AzerothCore : playercreateinfo_spell_custom
--      TrinityCore : playercreateinfo_spell
--  Both have the same (racemask/classmask, Spell, Note) shape on 3.3.5
--  AC variants; the AC custom table is additive on top of the cast.
--  Pick the line that matches YOUR core (the other is commented out).
-- ==================================================================

-- ---- 0) clean re-run (only touches the race/class we manage) --------
DELETE FROM playercreateinfo               WHERE race = 1 AND class = 1;
DELETE FROM playercreateinfo_item          WHERE race = 1 AND class IN (0,1);
DELETE FROM playercreateinfo_action        WHERE race = 1 AND class = 1;
-- AzerothCore:
DELETE FROM playercreateinfo_spell_custom  WHERE racemask = 1 AND classmask IN (0,1);
-- TrinityCore (uncomment if on TC):
-- DELETE FROM playercreateinfo_spell       WHERE racemask = 1 AND classmask IN (0,1);

-- ---- 1) START LOCATION + LEVEL --------------------------------------
--  playercreateinfo columns:
--    race, class, map, zone, position_x, position_y, position_z, orientation
--  map 0 = Eastern Kingdoms. The coords below are Northshire Abbey.
--  Set level via worldserver.conf StartPlayerLevel, OR (per-row override
--  on some forks) - the safe portable way is the .conf for the level and
--  this table for the SPAWN POINT.
INSERT INTO playercreateinfo
   (race, class, map, zone, position_x, position_y, position_z, orientation)
VALUES
   (1, 1, 0, 9, -8949.95, -132.493, 83.5312, 0.0);
   -- map 0, zone 9 (Northshire), facing east.

-- ---- 2) STARTING ITEMS ---------------------------------------------
--  playercreateinfo_item columns: race, class, itemid, amount
--  amount < 0 on some forks means "equip into the matching slot"; the
--  portable approach is positive amounts (lands in bags) - the client
--  CharStartOutfit.dbc handles the *equipped* look on the create screen.
--  Here: a custom sword (replace 50000 with YOUR item), 5 bread, 5 water,
--  and a Hearthstone (6948).
INSERT INTO playercreateinfo_item (race, class, itemid, amount) VALUES
   (1, 1, 50000, 1),    -- custom Sunforged Blade (your item from Lesson 03)
   (1, 0, 6948,  1),    -- Hearthstone (class 0 = give to ALL classes of race 1)
   (1, 0, 4540,  5),    -- Tough Hunk of Bread x5
   (1, 0, 159,   5);    -- Refreshing Spring Water x5

-- ---- 3) STARTING SPELLS --------------------------------------------
--  Columns (AC custom table): racemask, classmask, Spell, Note
--    racemask  = 1 << (raceId  - 1)  -> race 1 = 1
--    classmask = 1 << (classId - 1)  -> class 1 = 1 ; 0 = all classes
--  Give every Sunforged a custom racial (replace 800600 with your spell
--  from Lesson 09).
-- AzerothCore:
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
   (1, 0, 800600, 'Sunforged racial - Solar Ward (all classes)');
-- TrinityCore (uncomment if on TC):
-- INSERT INTO playercreateinfo_spell (racemask, classmask, Spell, Note) VALUES
--    (1, 0, 800600, 'Sunforged racial - Solar Ward (all classes)');

-- ---- 4) DEFAULT ACTION BAR -----------------------------------------
--  playercreateinfo_action columns: race, class, button, action, type
--    button = slot index 0..119 (0 is the first slot of action bar 1)
--    type   = 0 spell, 128 item, 64 macro
--  Pre-slot the racial spell into button 11 (the rightmost of bar 1).
INSERT INTO playercreateinfo_action (race, class, button, action, type) VALUES
   (1, 1, 11, 800600, 0);   -- slot the racial; type 0 = spell

-- ---- VERIFY ----------------------------------------------------------
--  1) Restart worldserver (these are read on character creation).
--  2) Create a NEW Human (re-themed Sunforged) Warrior.
--  3) Confirm: you spawn at Northshire, you have the custom blade +
--     hearthstone + bread/water in bags, you know Solar Ward, and it
--     is on the action bar.
--  4) As a GM you can also inspect:  .pinfo  /  .lookup spell Solar
-- ==================================================================
