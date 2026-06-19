-- 31-website-realmlist.sql
-- ---------------------------------------------------------------------------
-- The realmlist table lives in the AUTH database (acore_auth on AzerothCore,
-- auth on TrinityCore). The authserver reads it to tell a logging-in client
-- WHERE the worldserver is and what to display in the realm list.
--
-- This is the single most common "I can create accounts but can't get past
-- the realm list / 'unable to connect'" fix: the `address` here must be an
-- IP/host the PLAYER's machine can actually reach.
--   * Everyone on the same PC ............. 127.0.0.1
--   * Other PCs on your home LAN .......... your LAN IP (e.g. 192.168.1.50)
--   * Players over the internet ........... your PUBLIC IP or domain
--     (and you must port-forward 3724 + 8085 on your router)
-- localAddress / localSubnetMask let LAN players connect locally while
-- internet players use the public address (split-horizon).
-- ---------------------------------------------------------------------------

USE acore_auth;   -- TrinityCore: USE auth;

-- Inspect the current realm row(s):
SELECT id, name, address, localAddress, localSubnetMask, port, flag, timezone, population
FROM realmlist;

-- Point the realm at a public IP / domain so outside players can connect.
-- Replace 203.0.113.10 with YOUR public IP, or a domain like play.myrealm.com.
UPDATE realmlist
SET address         = '203.0.113.10',
    localAddress    = '192.168.1.50',     -- LAN clients connect via this
    localSubnetMask = '255.255.255.0',
    port            = 8085                  -- worldserver port (NOT the auth 3724)
WHERE id = 1;

-- Common columns you can toggle on the realm row:
--   name        : the realm name shown in the client's realm list
--   icon/flag   : 0 normal, 1 PvP, 6 RP, 8 RP-PvP (display only); flag 0x04 = OFFLINE,
--                 0x20 = "Recommended", 0x40 = "New"
--   timezone    : groups realms by category in the list (1 = Development is common for tests)
--   allowedSecurityLevel : minimum account gmlevel allowed to log in
--                 (set to 3 to lock the realm to staff during maintenance, 0 = everyone)
--   population   : a float shown as Low/Medium/High (0.0 = Low)

-- Lock the realm to GMs only (maintenance), then reopen:
-- UPDATE realmlist SET allowedSecurityLevel = 3 WHERE id = 1;  -- staff only
-- UPDATE realmlist SET allowedSecurityLevel = 0 WHERE id = 1;  -- everyone

-- Add a SECOND realm (e.g. a PvP realm) pointing at another worldserver port:
-- INSERT INTO realmlist (name, address, localAddress, localSubnetMask, port, icon, flag, timezone, allowedSecurityLevel, population, gamebuild)
-- VALUES ('My PvP Realm', '203.0.113.10', '192.168.1.50', '255.255.255.0', 8086, 1, 0, 1, 0, 0, 12340);
-- (12340 = the 3.3.5a client build.)
