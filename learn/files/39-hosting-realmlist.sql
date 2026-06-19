-- =====================================================================
-- 39-hosting-realmlist.sql
-- Point your realm at its PUBLIC address so internet players can connect.
-- Runs against the AUTH database (acore_auth / auth), table `realmlist`.
--
-- AzerothCore & TrinityCore share this table layout (TrinityCore calls the
-- DB `auth`; AzerothCore calls it `acore_auth`). Columns are identical.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) See what's there now. A fresh install ships one row, id=1,
--    pointing at 127.0.0.1 (localhost) - which ONLY works from the
--    same machine. That's the #1 "nobody can connect" mistake.
-- ---------------------------------------------------------------------
SELECT id, name, address, localAddress, port, flag, icon FROM realmlist;

-- ---------------------------------------------------------------------
-- 2) Set the PUBLIC address.
--    Best practice: use a DNS subdomain (e.g. logon.yourrealm.net) NOT a
--    raw IP, so you can move hosts later by editing one DNS record.
--    `address`      = what EXTERNAL players are told to connect to.
--    `localAddress` = what players on the SAME LAN/host use (keep 127.0.0.1
--                     or your private LAN IP so your own box loops back fast).
-- ---------------------------------------------------------------------
UPDATE realmlist
SET
    name         = 'YourRealm',          -- shown in the realm list
    address      = 'logon.yourrealm.net',-- PUBLIC: subdomain or public IP
    localAddress = '127.0.0.1',          -- same-machine / LAN clients
    localSubnetMask = '255.255.255.0',
    port         = 8085,                  -- WORLD port the client is handed
    flag         = 0,                     -- 0=normal, 1=invalid, 2=offline, 4=new players, 32=recommended
    icon         = 0,                     -- 0=Normal, 1=PvP, 6=RP, 8=RP-PvP
    timezone     = 1,                     -- realm category (cosmetic)
    allowedSecurityLevel = 0              -- 0=open to all; raise to lock realm to GMs during maintenance
WHERE id = 1;

-- ---------------------------------------------------------------------
-- 3) Lock the realm to staff during maintenance (then set back to 0):
--    1=Moderator, 2=GM, 3=Admin. Players below this level can't log in.
-- ---------------------------------------------------------------------
-- UPDATE realmlist SET allowedSecurityLevel = 3 WHERE id = 1;  -- staff only
-- UPDATE realmlist SET allowedSecurityLevel = 0 WHERE id = 1;  -- reopen

-- ---------------------------------------------------------------------
-- 4) Verify. `address` must be your public name/IP, NOT 127.0.0.1.
-- ---------------------------------------------------------------------
SELECT id, name, address, localAddress, port, flag, icon, allowedSecurityLevel FROM realmlist;

-- NOTE: the WORLDSERVER must also advertise itself correctly. In
-- worldserver.conf set:  RealmServerPort = 8085  and  BindIP = 0.0.0.0
-- The authserver hands the client the `address`+`port` from THIS table,
-- so the client connects straight to your world after logging in.
