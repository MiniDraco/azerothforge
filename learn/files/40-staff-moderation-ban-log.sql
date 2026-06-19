-- =====================================================================
-- 40-staff-moderation-ban-log.sql
-- Reading, querying and auditing the moderation tables on a 3.3.5 core.
-- These tables already exist (AzerothCore + TrinityCore) -- this file is a
-- COOKBOOK of the queries you actually run as a moderator/owner, plus an
-- optional custom appeals table at the bottom.
--
-- AUTH database (acore_auth):       account_banned, ip_banned, account_access
-- CHARACTERS database (acore_characters): character_banned, character_punishment(*)
--   (*) mute storage differs by core/version -- see notes inline.
-- =====================================================================

-- ============================ ACCOUNT BANS ===========================
-- Schema: account_banned(id, bandate, unbandate, bannedby, banreason, active)
--   active = 1 currently in effect; unbandate = bandate means PERMANENT.

-- Who is banned right now, most recent first:
SELECT ab.id AS account_id, a.username, ab.bandate, ab.unbandate,
       ab.bannedby, ab.banreason,
       IF(ab.unbandate = ab.bandate, 'PERMANENT',
          FROM_UNIXTIME(ab.unbandate)) AS expires
FROM account_banned ab
JOIN account a ON a.id = ab.id
WHERE ab.active = 1
ORDER BY ab.bandate DESC;

-- Every action a single GM has taken (accountability / audit a staffer):
SELECT id AS account_id, FROM_UNIXTIME(bandate) AS when_banned, banreason
FROM account_banned
WHERE bannedby = 'StaffName'
ORDER BY bandate DESC;

-- ============================== IP BANS ==============================
-- Schema: ip_banned(ip, bandate, unbandate, bannedby, banreason)
SELECT ip, FROM_UNIXTIME(bandate) AS banned, FROM_UNIXTIME(unbandate) AS expires,
       bannedby, banreason
FROM ip_banned
ORDER BY bandate DESC;

-- Lift an IP ban directly (prefer .unban ip in-game; this is the SQL way):
-- DELETE FROM ip_banned WHERE ip = '203.0.113.45';

-- =========================== CHARACTER BANS ==========================
-- (acore_characters) character_banned(guid, bandate, unbandate, bannedby, banreason, active)
SELECT cb.guid, c.name, FROM_UNIXTIME(cb.bandate) AS banned,
       cb.bannedby, cb.banreason, cb.active
FROM character_banned cb
JOIN characters c ON c.guid = cb.guid
WHERE cb.active = 1
ORDER BY cb.bandate DESC;

-- ============================== MUTES ===============================
-- AzerothCore stores the active mute on the ACCOUNT row:
--   acore_auth.account.mutetime (unix seconds; 0 = not muted) and mutereason.
SELECT id, username, mutereason, FROM_UNIXTIME(mutetime) AS muted_until
FROM account
WHERE mutetime > UNIX_TIMESTAMP()
ORDER BY mutetime DESC;

-- Mute history (if your core/module logs it): table is often `mute` or
-- `account_muted`. Check what exists:
-- SHOW TABLES LIKE '%mute%';
-- SELECT * FROM mute ORDER BY mutedate DESC;   -- some cores/modules

-- =========================== ACCOUNT ACCESS =========================
-- account_access(id, gmlevel, RealmID) is the GM-LEVEL table.
--   RealmID = -1 means "all realms".
-- Audit: who holds elevated power right now?
SELECT aa.id AS account_id, a.username, aa.gmlevel, aa.RealmID
FROM account_access aa
JOIN account a ON a.id = aa.id
ORDER BY aa.gmlevel DESC, aa.id;

-- Promote / demote via SQL (prefer the in-game command; SQL shown for ops):
-- INSERT INTO account_access (id, gmlevel, RealmID) VALUES (42, 2, -1)
--   ON DUPLICATE KEY UPDATE gmlevel = 2;
-- DELETE FROM account_access WHERE id = 42;     -- fully demote to player

-- =====================================================================
-- OPTIONAL: a custom APPEALS + CASE table so every action has a paper
-- trail with evidence and a reviewer. Lightweight; lives in characters DB.
-- =====================================================================
CREATE TABLE IF NOT EXISTS `staff_case_log` (
  `case_id`     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `account_id`  INT UNSIGNED NOT NULL,
  `char_name`   VARCHAR(24) DEFAULT NULL,
  `action`      ENUM('warn','mute','kick','tempban','permban','unban','note') NOT NULL,
  `reason`      VARCHAR(500) NOT NULL,
  `evidence`    VARCHAR(500) DEFAULT NULL COMMENT 'log line, screenshot URL, ticket id',
  `issued_by`   VARCHAR(32)  NOT NULL,
  `issued_at`   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `appeal_state` ENUM('none','open','upheld','reduced','overturned') NOT NULL DEFAULT 'none',
  `appeal_notes` VARCHAR(500) DEFAULT NULL,
  `reviewed_by` VARCHAR(32)  DEFAULT NULL,
  PRIMARY KEY (`case_id`),
  KEY `idx_account` (`account_id`),
  KEY `idx_state`   (`appeal_state`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  COMMENT='Manual moderation paper-trail with appeals';

-- Log a tempban with evidence:
-- INSERT INTO staff_case_log (account_id,char_name,action,reason,evidence,issued_by)
--   VALUES (42,'Cheaterton','tempban','speedhack confirmed',
--           'anticheat log 2026-06-06 21:14; shot assets/shots/...png','Mod_Ana');

-- Open appeals queue (what a senior reviews):
SELECT case_id, account_id, char_name, action, reason, issued_by, issued_at
FROM staff_case_log
WHERE appeal_state = 'open'
ORDER BY issued_at ASC;
