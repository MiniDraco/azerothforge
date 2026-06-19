-- ==================================================================
--  EXAMPLE - A custom MINING node: "Cheekium Vein"
--
--  A gathering node is a GameObject of type 3 (CHEST) whose Data0 is a
--  Lock.dbc id that requires a GATHERING SKILL instead of a key. When a
--  player with enough skill mines it, they get its loot AND a skill-up.
--  See lesson 11 (GameObjects) for the full type/Data reference.
--
--  Entries used (custom 90000+ range):
--    900260 = the gameobject_template (the vein)
--    900261 = the gameobject_loot_template id (what it drops)
--    7777   = an EXAMPLE Lock.dbc id (you create this in Lock.dbc - DBC!)
--
--  CORE NOTE: gameobject_template / gameobject_loot_template / gameobject
--  columns are identical on AzerothCore and TrinityCore 3.3.5.
-- ==================================================================

-- ---- 1) the node blueprint (a CHEST that needs a mining lock) ---------------
DELETE FROM gameobject_template WHERE entry = 900260;
INSERT INTO gameobject_template
  (entry, type, displayId, name, IconName, castBarCaption, size,
   Data0, Data1, Data2, Data3, Data4, Data5, Data6, Data7,
   Data8, Data9, Data10, Data11)
VALUES
  (900260, 3, 8517, 'Cheekium Vein', 'Mining', 'Mining', 1.0,
   --  type 3 CHEST Data map for a GATHERING node:
   --  Data0 = lockId           = 7777  (a Lock.dbc row requiring Mining skill)
   --  Data1 = lootId           = 900261
   --  Data2 = chestRestockTime = 0     (one-time per spawn)
   --  Data3 = consumable       = 1     (despawn after mined, like a real vein)
   --  Data4 = minSuccessOpens  Data5 = maxSuccessOpens (mining "pulses"; 0/0 = single)
   7777, 900261, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0);

-- ---- 2) what the vein yields -----------------------------------------------
DELETE FROM gameobject_loot_template WHERE entry = 900261;
INSERT INTO gameobject_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount, Comment)
VALUES
  (900261, 36909, 0, 100, 0, 1, 0, 2, 4, 'always: Cobalt Ore x2-4 (stand-in)'),
  (900261, 36912, 0, 15,  0, 1, 0, 1, 1, '15%: Saronite Ore'),
  (900261, 36917, 0, 4,   0, 1, 0, 1, 1, '4%: Bloodstone (gem)');

-- ---- 3) place one in the world (easiest: in-game .gobject add) --------------
DELETE FROM gameobject WHERE id = 900260;
INSERT INTO gameobject
  (guid, id, map, zoneId, areaId, spawnMask, phaseMask,
   position_x, position_y, position_z, orientation,
   rotation0, rotation1, rotation2, rotation3,
   spawntimesecs, animprogress, state)
VALUES
  (NULL, 900260, 571, 0, 0, 1, 1,           -- map 571 = Northrend
   3700.0, 5900.0, 100.0, 0.0,
   0, 0, 0, 0,
   180, 0, 1);                              -- 180s respawn after mined

-- ==================================================================
-- DBC ROW TO ADD BY HAND (client + server dbc/) -- NOT SQL
-- ==================================================================
--  Lock.dbc  - row ID 7777 (the mining lock)
--    Type[0]      = 2     (LOCK_KEY_SKILL  - opened by a SKILL, not a key)
--    Index[0]     = 2     (the skill id used by locks for MINING)
--                          (1 = Herbalism, 2 = Mining, 3 = "Disarm Trap",
--                           4 = Lockpicking ... see SkillLine / LockType.dbc)
--    Skill[0]     = 175   (REQUIRED skill amount to mine it)
--  All other Type[1..7] / Skill[1..7] = 0.
--
--  Ship the edited Lock.dbc to the client patch AND server data/dbc/.
-- ==================================================================

-- ==================================================================
-- APPLY:
--   run this file, ship the Lock.dbc edit, restart the worldserver, then:
--     .reload gameobject_template
--     .reload gameobject_loot_template
--   (the spawn row needs the restart, or use .gobject add 900260 in-game.)
--
-- VERIFY in-game:
--   1) learn/raise Mining to >= 175.
--   2) walk to the vein, click it -> "Mining" cast bar -> loot window.
--   3) with skill BELOW 175 the node refuses (lock message) - proves the
--      gathering-skill lock works.
-- ==================================================================
