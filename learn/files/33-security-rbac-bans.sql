-- ============================================================================
-- 33-security-rbac-bans.sql
-- AzerothCore RBAC role-building + the ban/mute tables you actually touch.
-- Run against acore_auth (RBAC lives in auth; bans split across auth+chars).
-- TrinityCore differences noted inline — TC uses the same rbac_* schema.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) See what permission ids exist (the catalog of grantable powers)
-- ----------------------------------------------------------------------------
SELECT id, name FROM acore_auth.rbac_permissions ORDER BY id;
-- Useful ranges: 192+ are individual command perms; 195 = rbac_perm_command_tele,
-- 196 = .revive, 209 = .ban*, 211 = .additem (ids can shift per core version —
-- always read YOUR rbac_permissions, never hard-code from a guide).

-- ----------------------------------------------------------------------------
-- 2) Build a "Helper" role: can teleport + revive, but NOT ban or additem.
--    Security levels (gmlevel): 0 player, 1 moderator, 2 gamemaster, 3 admin.
--    rbac_linked_permissions cascades a parent perm into a security level.
-- ----------------------------------------------------------------------------
-- Grant ONLY tele + revive to security level 1 (moderator) accounts:
INSERT INTO acore_auth.rbac_linked_permissions (id, linkedId) VALUES
  (1, 195),   -- secLevel 1 gains .tele
  (1, 196);   -- secLevel 1 gains .revive
-- Make SURE level 1 does NOT inherit the heavy admin perms. If your core's
-- default level-1 role already includes .ban/.additem, REVOKE per-account:
-- INSERT INTO acore_auth.rbac_account_permissions (accountId, permissionId, granted)
--   VALUES (<acctId>, 211, 0);   -- granted=0 explicitly DENIES .additem

-- ----------------------------------------------------------------------------
-- 3) Set an account's security/GM level (the blunt instrument).
--    realmId -1 = ALL realms. In-game equivalent: .account set gmlevel <user> <lvl> -1
-- ----------------------------------------------------------------------------
INSERT INTO acore_auth.account_access (id, gmlevel, RealmID)
  VALUES (<accountId>, 1, -1)
  ON DUPLICATE KEY UPDATE gmlevel = 1, RealmID = -1;
-- NOTE: AzerothCore table is `account_access` (gmlevel column).
--       TrinityCore is also `account_access` (column SecurityLevel, NOT gmlevel).

-- ----------------------------------------------------------------------------
-- 4) Ban tables — what .ban writes, so you can audit/script them.
-- ----------------------------------------------------------------------------
-- Account ban (acore_auth):
SELECT * FROM acore_auth.account_banned WHERE active = 1;
-- IP ban (acore_auth):
SELECT * FROM acore_auth.ip_banned;
-- Character ban (acore_characters):
SELECT * FROM acore_characters.character_banned WHERE active = 1;

-- Manually ban an account for 7 days (bandate/unbandate are UNIX seconds;
-- unbandate == bandate means PERMANENT):
INSERT INTO acore_auth.account_banned (id, bandate, unbandate, bannedby, banreason, active)
VALUES (<accountId>, UNIX_TIMESTAMP(), UNIX_TIMESTAMP()+7*86400, 'admin', 'cheating', 1);

-- Audit recent bans (who banned what, newest first):
SELECT id, FROM_UNIXTIME(bandate) AS banned_at, bannedby, banreason
FROM acore_auth.account_banned ORDER BY bandate DESC LIMIT 25;

-- ----------------------------------------------------------------------------
-- 5) Mute (character chat) lives in acore_auth.mute (NOT a 'mutes' table):
-- ----------------------------------------------------------------------------
SELECT guid, mutedate, mutetime, mutedby, mutereason FROM acore_auth.mute;
