-- ==================================================================
--  EXAMPLE - A lootable treasure chest: "Cheeky Treasure Chest"
--  Entry 900300.  Run against the WORLD database.
--
--  Demonstrates:
--    * gameobject_template type 3 (CHEST) and its Data fields
--    * gameobject_loot_template (what the chest contains)
--    * a manual gameobject (spawn) row
--    * an OPTIONAL lock (Data0 = lockId, needs Lock.dbc) - left at 0
--
--  CORE NOTE: column names below are AzerothCore. TrinityCore is
--  identical for these tables on 3.3.5; only some Data* comments
--  differ in edge cases. Both reload the same way.
-- ==================================================================

-- ---- 1) the blueprint (template) -------------------------------------------
DELETE FROM gameobject_template WHERE entry = 900300;
INSERT INTO gameobject_template
  (entry, type, displayId, name, IconName, castBarCaption, size,
   Data0, Data1, Data2, Data3, Data4, Data5, Data6, Data7,
   Data8, Data9, Data10, Data11)
VALUES
  (900300, 3, 259, 'Cheeky Treasure Chest', 'Treasure', 'Opening', 1.5,
   --  type 3 CHEST Data map:
   --  Data0 = lockId          (0 = no lock; needs a key/skill if set)
   --  Data1 = lootId          (the gameobject_loot_template.entry to roll; 0 = use this entry's own loot)
   --  Data2 = chestRestockTime (seconds; 0 = one-time loot per player)
   --  Data3 = consumable      (1 = despawn after first loot)
   --  Data4 = minSuccessOpens / Data5 = maxSuccessOpens (mining-node style; 0 for a chest)
   --  Data6 = eventId  Data7 = linkedTrapId
   0, 900300, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);

-- ---- 2) what it contains (loot) --------------------------------------------
--  Data1 above = 900300, so the chest rolls THIS loot table.
DELETE FROM gameobject_loot_template WHERE entry = 900300;
INSERT INTO gameobject_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount, Comment)
VALUES
  (900300, 90000, 0, 100, 0, 1, 0, 1, 1, 'always: custom Blade'),
  (900300,  4291, 0,  35, 0, 1, 0, 2, 4, '35%: silken thread x2-4'),
  (900300, 21841, 0,  10, 0, 1, 0, 1, 1, '10%: netherweave cloth');
--  Chance 0 in a GroupId means "fills the rest of the group" (one guaranteed pick per group).

-- ---- 3) put one in the world (manual spawn) --------------------------------
--  Easiest is in-game:  stand where you want it, face the way, then  .gobject add 900300
--  Manual insert (Elwynn, near Northshire) shown for completeness:
DELETE FROM gameobject WHERE id = 900300;
INSERT INTO gameobject
  (guid, id, map, zoneId, areaId, spawnMask, phaseMask,
   position_x, position_y, position_z, orientation,
   rotation0, rotation1, rotation2, rotation3,
   spawntimesecs, animprogress, state)
VALUES
  (NULL, 900300, 0, 0, 0, 1, 1,
   -8913.0, 554.0, 93.8, 0.0,
   0, 0, 0, 0,
   300, 0, 1);                 -- spawntimesecs 300 = respawns 5 min after looted; state 1 = closed/ready

-- ==================================================================
-- APPLY:
--   run this file, then in the worldserver console (or as GM):
--     .reload gameobject_template
--     .reload gameobject_loot_template
--   then either  .gobject add 900300  where you stand,
--   or it is already spawned at the coords above after a worldserver restart
--   (new gameobject rows need a restart OR  .reload gameobject  is NOT a thing on
--    most cores - spawns load at startup; templates/loot hot-reload fine).
--
-- VERIFY:  walk to it, click it - cast bar "Opening" appears, loot window opens.
-- ==================================================================
