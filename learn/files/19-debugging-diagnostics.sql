-- =====================================================================
--  19-debugging-diagnostics.sql
--  Read-only diagnostic queries for a WoW 3.3.5a world/auth DB
--  (AzerothCore or TrinityCore). Run these in HeidiSQL / MySQL Workbench
--  when something "should be there but isn't" or "won't apply".
--
--  HOW TO APPLY: these are SELECTs (safe, read-only). Replace the example
--  ids/names, run against the matching database (world vs characters vs
--  auth) noted above each block. NOTHING here writes data.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) "My creature has no model" — verify the DisplayID link
--    (run against the WORLD db: acore_world / world)
-- ---------------------------------------------------------------------
-- AzerothCore stores the model in a SEPARATE table:
SELECT entry, name FROM creature_template WHERE entry = 70000;
SELECT * FROM creature_template_model WHERE CreatureID = 70000;   -- AC: must have a row
-- TrinityCore stores it inline as modelid1..modelid4:
-- SELECT entry, name, modelid1, modelid2 FROM creature_template WHERE entry = 70000;
-- If DisplayID is 0 / row missing -> tiny shadow / invisible NPC.

-- ---------------------------------------------------------------------
-- 2) "Item shows a red question mark" — check the icon DisplayInfo
--    (WORLD db). displayid points into ItemDisplayInfo.dbc (client-side).
-- ---------------------------------------------------------------------
SELECT entry, name, displayid, InventoryType, Quality
FROM   item_template WHERE entry = 90000;
-- If displayid is valid but icon is still a "?", the ICON .blp is missing
-- from the client MPQ under Interface\ICONS\ — that's a CLIENT fix, not SQL.

-- ---------------------------------------------------------------------
-- 3) "Is my row actually in the DB?" — duplicate / wrong-table sanity
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS hits FROM creature_template WHERE entry = 70000;  -- expect 1
SELECT COUNT(*) AS hits FROM item_template     WHERE entry = 90000;  -- expect 1
-- 0 hits  -> your INSERT went to the wrong DB or silently failed.
-- 2+ hits -> a duplicate slipped in (PK should prevent this; check core).

-- ---------------------------------------------------------------------
-- 4) "Where did it spawn / did it spawn at all?"
--    (WORLD db). creature/gameobject = the SPAWN table; *_template = the type.
-- ---------------------------------------------------------------------
SELECT guid, id1 AS entry, map, position_x, position_y, position_z, phaseMask
FROM   creature WHERE id1 = 70000;          -- AC newer schema (id1)
-- TC / older AC: SELECT guid, id AS entry, map, ... FROM creature WHERE id = 70000;
-- No rows -> the creature TYPE exists but is not placed in the world yet.

-- ---------------------------------------------------------------------
-- 5) "SmartAI does nothing" — confirm the script rows + that the creature
--    is flagged to use SmartAI. (WORLD db)
-- ---------------------------------------------------------------------
SELECT AIName, ScriptName FROM creature_template WHERE entry = 70000;
--   AIName must be 'SmartAI' for smart_scripts to run.
SELECT entryorguid, source_type, id, event_type, action_type
FROM   smart_scripts WHERE entryorguid = 70000 AND source_type = 0;

-- ---------------------------------------------------------------------
-- 6) "A condition is blocking my gossip/loot/spell" — list conditions
--    that target your object. (WORLD db)
-- ---------------------------------------------------------------------
SELECT * FROM conditions WHERE SourceEntry = 70000;  -- adjust SourceTypeOrReferenceId too

-- ---------------------------------------------------------------------
-- 7) AUTH db — "player can't log in / is banned"
--    (run against acore_auth / auth)
-- ---------------------------------------------------------------------
SELECT id, username, locked, last_ip, last_login FROM account WHERE username = 'TESTACC';
SELECT * FROM account_banned WHERE id = (SELECT id FROM account WHERE username='TESTACC');
SELECT * FROM ip_banned;                                  -- any blanket IP bans?
-- AzerothCore realmlist lives in acore_auth.realmlist; a wrong address/port
-- here = client connects to auth but can't reach the world:
SELECT id, name, address, localAddress, port FROM realmlist;

-- ---------------------------------------------------------------------
-- 8) Find what the core complained about last (if DBErrors logging -> DB)
--    Only present if LogDB / DBErrors is enabled; otherwise read the
--    worldserver console / Server.log file instead.
-- ---------------------------------------------------------------------
-- SHOW TABLES LIKE '%log%';   -- list available log tables on your core
