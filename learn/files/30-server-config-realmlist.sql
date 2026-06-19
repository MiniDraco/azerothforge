-- ==========================================================================
--  30-server-config-realmlist.sql
--  Configure the realm your players see and connect to.
--  RUN AGAINST THE AUTH DATABASE  (acore_auth on AzerothCore, auth on TrinityCore)
-- --------------------------------------------------------------------------
--  The `realmlist` table is the single source of truth for:
--    * the realm NAME shown in the client's realm-selection screen
--    * the ADDRESS/PORT the client is told to connect to for the world server
--    * realm flags, type, timezone, and population indicator
-- ==========================================================================

-- 1) See what you have now -------------------------------------------------
SELECT id, name, address, localAddress, port, icon, flag, timezone, allowedSecurityLevel
FROM   realmlist;

-- 2) Update the default realm (id = 1) ------------------------------------
--    address       = the IP/host EXTERNAL players use  (your public IP or domain)
--    localAddress  = the IP players on YOUR LAN/same box use (usually 127.0.0.1)
--    port          = the WORLD server port (default 8085) -- NOT the auth port
UPDATE realmlist
SET    name         = 'Cheeky Bugger',
       address      = 'your.public.ip.or.domain',   -- e.g. play.cheekybugger.net
       localAddress = '127.0.0.1',
       port         = 8085,
       icon         = 0,        -- 0 = Normal (PvE), 1 = PvP, 4 = RP, 6 = RP-PvP
       flag         = 0,        -- 0 = none, 1 = invalid/locked, 2 = offline, 4 = new player flag, etc.
       timezone     = 1,        -- 1 = Development, 2 = US, 3 = Oceanic, 8 = EU English ...
       allowedSecurityLevel = 0 -- 0 = everyone, 1 = GM-only (use for a private staging realm)
WHERE  id = 1;

-- 3) (Optional) Add a SECOND realm on the same auth server -----------------
--    Useful for a "Beta" or "Hardcore" realm sharing one login.
--    Each realm needs its own worldserver on a unique port + its own world/char DBs.
INSERT INTO realmlist (id, name, address, localAddress, port, icon, flag, timezone, allowedSecurityLevel)
VALUES (2, 'Cheeky Bugger (Beta)', 'your.public.ip.or.domain', '127.0.0.1', 8086, 0, 0, 1, 0);

-- 4) Lock a realm to staff only while you work on it -----------------------
-- UPDATE realmlist SET allowedSecurityLevel = 1 WHERE id = 2;  -- GMs only
-- UPDATE realmlist SET flag = 2 WHERE id = 2;                  -- show as OFFLINE

-- --------------------------------------------------------------------------
--  COMMON MISTAKE: setting address to 127.0.0.1 -- then ONLY the local box
--  can connect and remote players get stuck on "connecting". Use your public
--  IP/domain for `address` and 127.0.0.1 for `localAddress`.
--
--  This is the SERVER side. The CLIENT side is realmlist.wtf in the WoW
--  folder:  set realmlist "your.public.ip.or.domain"  (auth port assumed 3724).
-- --------------------------------------------------------------------------
