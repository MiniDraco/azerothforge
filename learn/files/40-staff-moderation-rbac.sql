-- =====================================================================
-- 40-staff-moderation-rbac.sql
-- Tiered staff roles via AzerothCore RBAC (Role-Based Access Control).
-- RBAC lets you grant SPECIFIC commands to a security level instead of
-- handing out blanket god-mode. Run against the AUTH database (acore_auth).
--
-- Concept:
--   * Permissions live in rbac_permissions (id -> name).
--   * Security levels (0..n) are linked to permissions in
--     rbac_default_permissions (secId, permissionId, realmId).
--   * A player account's level is set with: .account set gmlevel <user> <lvl> -1
--
-- TrinityCore note: TrinityCore uses the same rbac_* schema. The numeric
-- permission IDs differ slightly between versions/cores -- ALWAYS confirm
-- the IDs you want with:  SELECT * FROM rbac_permissions WHERE name LIKE '%command%';
-- The IDs below are AzerothCore-style. Treat this as a TEMPLATE, not gospel.
-- =====================================================================

-- ---------------------------------------------------------------------
-- STEP 0: discover the permission IDs on YOUR core before editing.
-- ---------------------------------------------------------------------
-- SELECT id, name FROM rbac_permissions WHERE name LIKE 'command.%' ORDER BY id;
-- SELECT * FROM rbac_linked_permissions;          -- how perms nest into groups
-- SELECT * FROM rbac_default_permissions WHERE secId = 1;  -- what level 1 gets

-- ---------------------------------------------------------------------
-- TIER 1 = "HELPER / EVENT HOST"  (secId 1)
-- Goal: can help players and run events, but CANNOT ban or spawn items.
-- Grant: .tele, .revive, .appear, .summon, .gm visible, .announce.
-- (Replace the permissionId values with the real IDs from STEP 0.)
-- ---------------------------------------------------------------------
-- Example grants (illustrative IDs -- verify first!):
INSERT IGNORE INTO `rbac_default_permissions` (`secId`,`permissionId`,`realmId`) VALUES
  (1, 200, -1),   -- command.tele            (teleport self to a location)
  (1, 202, -1),   -- command.appear          (teleport to a player)
  (1, 203, -1),   -- command.summon          (bring a player to you)
  (1, 218, -1),   -- command.revive          (revive a player)
  (1, 195, -1),   -- command.gm.visible      (toggle GM visibility)
  (1, 224, -1);   -- command.announce        (server-wide message)

-- ---------------------------------------------------------------------
-- TIER 2 = "MODERATOR"  (secId 2)
-- Inherits the spirit of Tier 1 PLUS chat moderation: mute / kick / ban
-- (temporary), and read access to reports. Still NO item spawning.
-- ---------------------------------------------------------------------
INSERT IGNORE INTO `rbac_default_permissions` (`secId`,`permissionId`,`realmId`) VALUES
  (2, 200, -1),   -- command.tele
  (2, 202, -1),   -- command.appear
  (2, 203, -1),   -- command.summon
  (2, 218, -1),   -- command.revive
  (2, 195, -1),   -- command.gm.visible
  (2, 224, -1),   -- command.announce
  (2, 240, -1),   -- command.mute            (silence a player)
  (2, 241, -1),   -- command.unmute
  (2, 242, -1),   -- command.kick            (disconnect a player)
  (2, 243, -1);   -- command.ban.character   (character-level temp ban)

-- ---------------------------------------------------------------------
-- TIER 3 = "GAME MASTER / SENIOR"  (secId 3)
-- Full ban toolkit (account + IP), unban, plus diagnostic commands.
-- This is where real punishment power lives -- give it sparingly.
-- ---------------------------------------------------------------------
INSERT IGNORE INTO `rbac_default_permissions` (`secId`,`permissionId`,`realmId`) VALUES
  (3, 240, -1),(3, 241, -1),(3, 242, -1),(3, 243, -1),
  (3, 250, -1),   -- command.ban.account
  (3, 251, -1),   -- command.ban.ip
  (3, 252, -1),   -- command.unban.account
  (3, 253, -1),   -- command.unban.ip
  (3, 254, -1),   -- command.baninfo / .banlist
  (3, 270, -1);   -- command.pinfo           (player info / IP / last login)

-- secId 4+ = ADMIN/OWNER: usually left at the core default (everything).
-- Owner is the only account that should hold full power + .account set.

-- ---------------------------------------------------------------------
-- DENY a specific permission to a level (rbac_default_permissions has no
-- "deny" -- you DENY by simply NOT granting). To revoke from one ACCOUNT,
-- use the per-account table:
--   rbac_account_permissions (accountId, permissionId, granted, realmId)
--   granted = 0  -> explicitly DENIED for that account (overrides level)
--   granted = 1  -> explicitly GRANTED for that account (adds on top)
-- Example: deny .ban.account to a specific helper account #15 on realm 1:
-- INSERT INTO rbac_account_permissions (accountId, permissionId, granted, realmId)
--   VALUES (15, 250, 0, 1);
-- ---------------------------------------------------------------------

-- After editing RBAC, reload in-game with:  .reload rbac
-- Set an account's tier in-game with:        .account set gmlevel <user> 2 -1
--   (the trailing -1 = "all realms"; use a realm id to scope it)
