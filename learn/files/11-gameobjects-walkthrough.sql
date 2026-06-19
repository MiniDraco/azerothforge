-- ==================================================================
--  COMPLETE WALKTHROUGH - "The Cheeky Reliquary"
--  A locked custom chest that requires lockpicking 150, contains a
--  guaranteed custom item plus random loot, advances a quest, and
--  restocks on a timer.  Run against the WORLD database.
--
--  ENTRIES USED (custom range 900xxx so nothing clashes with Blizzard):
--    gameobject_template.entry        900320  (the chest)
--    gameobject_loot_template.entry   900320  (its loot)
--    Lock.dbc id                      6100    (lockpicking 150 - DBC, client+server)
--    quest_template.ID                900320  (optional quest link)
--    custom item                      90000   (made in the Items lesson)
--
--  THIS FILE IS THE SQL HALF.  The Lock.dbc row (step 0) is a DBC edit
--  you make in WDBX and ship in BOTH the client patch MPQ and the
--  server's dbc/ folder.  Columns are documented at the bottom.
-- ==================================================================

-- ---- STEP 0 (DBC, do this first in WDBX, not SQL) --------------------------
--  Add ONE row to Lock.dbc:
--    ID            = 6100
--    Type[0]       = 2          (2 = LOCK_KEY_SKILL ; 1 = item key)
--    Index[0]      = 1          (1 = SKILL_LOCKPICKING ; see Lock-skill list in lesson)
--    Skill[0]      = 150        (required skill VALUE, not rank)
--    (leave all other Type[1..7]/Index/Skill at 0)
--  Ship Lock.dbc in patch-Z.MPQ (client) AND server/data/dbc/ (server),
--  then restart the worldserver and the client.  Without the server copy
--  the chest will not validate the skill; without the client copy the
--  cursor/tooltip is wrong.

-- ---- STEP 1) the blueprint (gameobject_template) ---------------------------
DELETE FROM gameobject_template WHERE entry = 900320;
INSERT INTO gameobject_template
  (entry, type, displayId, name, IconName, castBarCaption, faction, flags, size,
   Data0, Data1, Data2, Data3, Data4, AIName)
VALUES
  (900320, 3, 259, 'The Cheeky Reliquary', 'Pick Lock', 'Picking the Lock', 0, 0, 1.5,
   6100,     -- Data0 lockId        : Lock.dbc id 6100 = needs lockpicking 150
   900320,   -- Data1 lootId        : roll gameobject_loot_template entry 900320
   600,      -- Data2 restockTime   : 600s = refills 10 min after being emptied
   0,        -- Data3 consumable    : 0 = stays in world after looting
   0,        -- Data4 minRestock    : 0 = use default restock behaviour
   '');      -- AIName              : blank (no SmartAI needed for a plain chest)

-- ---- STEP 2) its loot (gameobject_loot_template) ---------------------------
--  Same columns/rules as creature_loot_template (see Vendors & Loot lesson).
DELETE FROM gameobject_loot_template WHERE entry = 900320;
INSERT INTO gameobject_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount, Comment)
VALUES
  (900320, 90000, 0, 100, 0, 1, 0, 1, 1, 'always: the custom Blade'),
  (900320,  4291, 0,  60, 0, 1, 0, 2, 4, '60%: silken thread x2-4'),
  (900320, 21841, 0,  25, 0, 1, 0, 1, 1, '25%: netherweave cloth'),
  (900320, 49908, 0,   2, 0, 1, 0, 1, 1, '2%: Primordial Saronite (jackpot)');

-- ---- STEP 3) (OPTIONAL) make looting it complete a quest objective ----------
--  In the quest, set a RequiredNpcOrGo slot to the NEGATIVE of the chest entry.
--  Negative = gameobject, positive = creature.  Here: "Loot 1 Reliquary".
UPDATE quest_template
   SET RequiredNpcOrGo1 = -900320,
       RequiredNpcOrGoCount1 = 1
 WHERE ID = 900320;   -- your quest must already exist (see Story & Quests lesson)

-- ---- STEP 4) spawn it (live, no restart needed) ----------------------------
--  PREFERRED: stand where you want it, face the right way, then in-game:
--     .gobject add 900320
--  That inserts the gameobject row (with correct rotation quaternion) AND
--  spawns it live - no restart.
--
--  Manual alternative (requires a worldserver restart to take effect):
-- DELETE FROM gameobject WHERE id = 900320;
-- INSERT INTO gameobject
--   (guid, id, map, zoneId, areaId, spawnMask, phaseMask,
--    position_x, position_y, position_z, orientation,
--    rotation0, rotation1, rotation2, rotation3,
--    spawntimesecs, animprogress, state)
-- VALUES
--   (NULL, 900320, 0, 0, 0, 1, 1,
--    -8915.0, 550.0, 93.8, 0.0,
--    0, 0, 0, 0,
--    600, 0, 1);   -- spawntimesecs 600 = respawn 10 min after looted

-- ==================================================================
-- APPLY (live, no restart for the template/loot):
--   .reload gameobject_template
--   .reload gameobject_loot_template
--   .reload quest_template          (only if you did step 3)
--   .gobject add 900320             (spawns it where you stand)
--
-- VERIFY in-game:
--   1. Hover the chest -> cursor shows the "Pick Lock" verb (lock works).
--   2. As a non-rogue / rogue under 150 lockpicking -> "Requires Lock
--      Picking (150)" - cannot open.  As a rogue >=150 -> a cast bar
--      reading "Picking the Lock" appears, then the loot window opens.
--   3. Loot it -> the custom Blade is always present; thread/cloth roll.
--   4. (step 3) the quest objective "Loot 1 Reliquary" ticks to 1/1.
--   5. Walk away ~10 min -> the chest's loot restocks (Data2 = 600).
--
-- LOCK.DBC COLUMN REFERENCE (3.3.5, 36 fields, 8 lock "slots"):
--   ID                 the lockId you put in chest Data0
--   Type[0..7]         0 none, 1 item key, 2 skill, 3 (unused)
--   Index[0..7]        when Type=1: the key item entry ; when Type=2: the
--                      lock SKILL id (1 lockpicking, 2 herbalism, 3 mining,
--                      4 disarm trap, 9 fishing, ...)
--   Skill[0..7]        required skill VALUE (e.g. 150) when Type=2
--   Action[0..7]       usually 0 on 3.3.5
--  All 8 slots are OR-ed: any satisfied slot opens the lock (e.g. slot0 =
--  a key item, slot1 = lockpicking 150 -> EITHER opens it).
-- ==================================================================
