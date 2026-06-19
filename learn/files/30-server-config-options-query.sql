-- ==========================================================================
--  30-server-config-options-query.sql
--  Inspecting & sanity-checking realm configuration from the database side.
--  Mixed targets -- each query notes which DB to run it against.
-- ==========================================================================

-- ---- AUTH DB (acore_auth / auth) ----------------------------------------
-- What realm(s) do clients see, and where are they pointed?
SELECT id, name, address, localAddress, port, icon, flag, timezone
FROM   realmlist;

-- Account security levels (who has GM power on this auth server)
--   AzerothCore stores GM level in account_access.gmlevel
SELECT a.id, a.username, aa.gmlevel, aa.RealmID
FROM   account a
LEFT JOIN account_access aa ON aa.AccountID = a.id   -- AC: account_access; TC: account_access too
ORDER BY aa.gmlevel DESC;

-- Current login bans from WrongPass / manual bans
SELECT * FROM account_banned WHERE active = 1;
SELECT * FROM ip_banned;

-- ---- CHARACTERS DB (acore_characters / characters) ----------------------
-- How many characters per realm / overall (quick health check)
SELECT COUNT(*) AS total_characters FROM characters;
SELECT race, class, COUNT(*) AS n FROM characters GROUP BY race, class ORDER BY n DESC;

-- ---- WORLD DB (acore_world / world) -------------------------------------
-- Some cores expose runtime-tunable knobs in a config table. On AzerothCore
-- look for tables prefixed config or game_tele etc. Verify the GameTele list
-- your GMs use:
SELECT id, name, position_x, position_y, position_z, map FROM game_tele LIMIT 20;

-- Confirm the DB updater applied everything (AzerothCore version tracking)
--   run against EACH DB; an empty 'pending' set means you're current.
SELECT name, state FROM updates ORDER BY timestamp DESC LIMIT 15;   -- AC: `updates` table

-- --------------------------------------------------------------------------
--  TIP: keep these queries in a saved tab in HeidiSQL/Workbench. A 30-second
--  pre-launch sweep (realmlist correct? bans sane? updates applied?) catches
--  most "why can't anyone connect" tickets before they happen.
-- --------------------------------------------------------------------------
