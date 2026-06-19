-- =====================================================================
-- 42-legal-data-privacy.sql
-- Player-data privacy & safety helpers for an AzerothCore / TrinityCore
-- 3.3.5a realm. Run against your AUTH database (acore_auth / auth).
--
-- Goal: collect the MINIMUM data, verify passwords are SRP6-hashed (never
-- plaintext), find data you can prune, and give yourself a clean
-- "delete this player's data" path for access/erasure requests.
--
-- This is INFORMATION, NOT LEGAL ADVICE. Test on a backup first.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. SANITY CHECK: confirm no plaintext passwords are stored anywhere.
--    Modern AzerothCore/TrinityCore store an SRP6 verifier + salt in the
--    `account` table (columns `salt` and `verifier`), NOT a password.
--    Older schemas used `sha_pass_hash`. There should be NO column that
--    contains a readable password. This lists your account columns so you
--    can verify.
-- ---------------------------------------------------------------------
SELECT COLUMN_NAME, DATA_TYPE
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME   = 'account'
ORDER BY ORDINAL_POSITION;
-- Expected: salt (binary/blob), verifier (binary/blob). If you see a
-- plaintext 'password' column, STOP and migrate to SRP6.

-- ---------------------------------------------------------------------
-- 2. MINIMIZE: see which accounts have an email on file (optional data).
--    You only NEED a username + verifier to run the game; email is for
--    recovery/2FA. Know what personal data you actually hold.
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                                            AS total_accounts,
    SUM(email IS NOT NULL AND email <> '')              AS with_email,
    SUM(reg_mail IS NOT NULL AND reg_mail <> '')        AS with_reg_mail,
    SUM(last_ip IS NOT NULL AND last_ip <> '')          AS with_last_ip
FROM account;

-- ---------------------------------------------------------------------
-- 3. PRUNE STALE IPs: last_ip is transient anti-cheat/ban data. Blank it
--    for accounts that have not logged in for a long time (e.g. 365 days)
--    to reduce the personal data you retain. Adjust the interval to your
--    retention policy. (Comment out if you rely on last_ip for bans.)
-- ---------------------------------------------------------------------
-- UPDATE account
-- SET last_ip = '0.0.0.0'
-- WHERE last_login < (NOW() - INTERVAL 365 DAY)
--   AND last_ip <> '0.0.0.0';

-- ---------------------------------------------------------------------
-- 4. PRUNE OLD LOGIN HISTORY (if your core keeps `account_access` /
--    `logs` / `logs_ip_actions`). These can hold IPs indefinitely.
--    Inspect first, then delete rows older than your retention window.
-- ---------------------------------------------------------------------
-- DELETE FROM logs_ip_actions WHERE time < (UNIX_TIMESTAMP() - 60*60*24*90);

-- ---------------------------------------------------------------------
-- 5. DATA ACCESS REQUEST: export everything you hold on one account.
--    Replace :username. Run against AUTH db; repeat the character query
--    against your CHARACTERS db (acore_characters / characters).
-- ---------------------------------------------------------------------
SET @uname := 'PLAYERNAME';

SELECT id, username, email, reg_mail, joindate, last_login, last_ip,
       failed_logins, locked, lock_country
FROM account
WHERE username = @uname;

-- ---------------------------------------------------------------------
-- 6. ERASURE / "delete my account" request.
--    SAFEST path: use the in-game/console command `.account delete <name>`
--    which cleans up characters + dependent rows correctly per-core.
--    If you must do it in SQL, delete by account id AFTER backing up.
--    (Run against AUTH; character data lives in the CHARACTERS db and is
--    best removed via the command so foreign data is handled.)
-- ---------------------------------------------------------------------
-- SET @acct_id := (SELECT id FROM account WHERE username = @uname);
-- DELETE FROM account_access WHERE AccountID = @acct_id;   -- GM roles
-- DELETE FROM account_banned  WHERE id        = @acct_id;  -- keep if needed for ban
-- DELETE FROM account         WHERE id        = @acct_id;
-- Preferred instead of the above 3 lines:  .account delete PLAYERNAME

-- ---------------------------------------------------------------------
-- 7. CREATE A READ-ONLY WEBSITE USER (least privilege for your site/armory)
--    so a website bug cannot dump or alter player credentials.
--    Run as a MySQL admin. Replace the password.
-- ---------------------------------------------------------------------
-- CREATE USER 'web_ro'@'localhost' IDENTIFIED BY 'CHANGE-ME-strong';
-- GRANT SELECT ON acore_characters.* TO 'web_ro'@'localhost';
-- -- Do NOT grant the site access to salt/verifier:
-- REVOKE ALL ON acore_auth.* FROM 'web_ro'@'localhost';
-- FLUSH PRIVILEGES;

-- =====================================================================
-- End. See lesson 33 (Security) for full DB/host hardening.
-- =====================================================================
