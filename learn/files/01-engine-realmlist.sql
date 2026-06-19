-- ============================================================================
-- 01-engine-realmlist.sql
-- Point your realm at the right IP/port so the client can actually reach it.
-- Run against the AUTH database (acore_auth on AzerothCore, auth on TrinityCore).
--
-- The realmlist row is what the authserver hands back to the client AFTER login.
-- If 'address' is wrong, players log in but can never enter the world.
-- ============================================================================

USE acore_auth;

-- Look at what's there (a fresh install ships one realm with id = 1):
SELECT id, name, address, localAddress, port, icon, flag, timezone
FROM realmlist;

-- ----------------------------------------------------------------------------
-- LOCAL DEV (you + the client on the SAME machine):
-- ----------------------------------------------------------------------------
UPDATE realmlist
SET name         = 'DevRealm',
    address      = '127.0.0.1',   -- what REMOTE clients are told to connect to
    localAddress = '127.0.0.1',   -- what SAME-LAN clients are told to connect to
    port         = 8085           -- worldserver port (NOT the auth port 3724)
WHERE id = 1;

-- ----------------------------------------------------------------------------
-- LAN dev (client on another PC in your house): use your server's LAN IP,
-- e.g. 192.168.1.50. Find it with `ipconfig` (Windows) or `ip a` (Linux).
-- ----------------------------------------------------------------------------
-- UPDATE realmlist SET address = '192.168.1.50', localAddress = '192.168.1.50'
-- WHERE id = 1;

-- ----------------------------------------------------------------------------
-- PUBLIC server: 'address' = your public IP or domain. Forward TCP 3724 + 8085.
-- (Security hardening for a public realm lives in Lesson 33 — Security.)
-- ----------------------------------------------------------------------------
-- UPDATE realmlist SET address = 'play.myrealm.net', localAddress = '192.168.1.50'
-- WHERE id = 1;

-- ----------------------------------------------------------------------------
-- realmlist column reference (every field, what it does):
--   id            realm number; must match Realm.Id in worldserver.conf
--   name          shown on the realm-select screen
--   address       IP/host given to clients connecting from OUTSIDE the LAN
--   localAddress  IP given to clients on the SAME LAN as the server
--   localSubnetMask  LAN subnet (default 255.255.255.0)
--   port          worldserver port (default 8085)
--   icon          realm type: 0 Normal, 1 PvP, 6 RP, 8 RP-PvP
--   flag          2 = Recommended, 4 = New, 1 = Offline (shows red), 0 = none
--   timezone      region grouping on the realm list (e.g. 1 = Development)
--   allowedSecurityLevel  min GM level needed to log in (0 = everyone; raise
--                         it to lock the realm to staff during maintenance)
--   population     float load hint shown to players (1.0 = full-ish)
--   gamebuild      client build allowed (12340 = 3.3.5a). 0 = any build.
-- ----------------------------------------------------------------------------

-- Lock the realm to staff only during maintenance (raise; restore to 0 after):
-- UPDATE realmlist SET allowedSecurityLevel = 2 WHERE id = 1;

SELECT id, name, address, localAddress, port, gamebuild, allowedSecurityLevel
FROM realmlist;
