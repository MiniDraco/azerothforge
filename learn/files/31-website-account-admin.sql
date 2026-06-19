-- 31-website-account-admin.sql
-- ---------------------------------------------------------------------------
-- Everyday account & moderation SQL against the AUTH database.
-- AzerothCore: acore_auth   |   TrinityCore: auth
-- Prefer in-game/SOAP .account commands when you can (they hash correctly and
-- keep caches in sync), but raw SQL is handy for bulk jobs and the website.
-- ---------------------------------------------------------------------------

USE acore_auth;   -- TrinityCore: USE auth;

-- Inspect an account (note: salt/verifier are binary; never expose them):
SELECT id, username, email, joindate, last_login, last_ip, expansion, locked, online
FROM account WHERE username = 'SOMEUSER';

-- Set an account's expansion so it can use WotLK content (2 = WotLK / 3.3.5a):
UPDATE account SET expansion = 2 WHERE username = 'SOMEUSER';

-- Grant / change GM level. account_access maps account -> security level per realm.
-- RealmID = -1 means "all realms". gmlevel: 0 player, 1 moderator, 2 GM, 3 admin.
DELETE FROM account_access WHERE id = (SELECT id FROM account WHERE username='SOMEUSER');
INSERT INTO account_access (id, gmlevel, RealmID)
VALUES ((SELECT id FROM account WHERE username='SOMEUSER'), 3, -1);
-- (TrinityCore stores the same idea in the `account_access` table as well.)

-- Lock an account to its last-used IP / country (anti-theft, see lesson 33):
UPDATE account SET locked = 1            WHERE username = 'SOMEUSER';  -- lock to last_ip
UPDATE account SET lock_country = 'US'   WHERE username = 'SOMEUSER';  -- lock to a country

-- Set / clear an account email (used for password-reset flows on the website):
UPDATE account SET email = 'player@example.com', reg_mail = 'player@example.com'
WHERE username = 'SOMEUSER';

-- BAN an account for 1 day with a reason (banned_by/bandate are bookkeeping):
INSERT INTO account_banned (id, bandate, unbandate, bannedby, banreason, active)
VALUES ((SELECT id FROM account WHERE username='SOMEUSER'),
        UNIX_TIMESTAMP(), UNIX_TIMESTAMP() + 86400, 'WebPanel', 'Exploiting', 1);

-- Permanent ban: set unbandate = bandate.
-- INSERT INTO account_banned (id, bandate, unbandate, bannedby, banreason, active)
-- VALUES ((SELECT id FROM account WHERE username='SOMEUSER'),
--         UNIX_TIMESTAMP(), UNIX_TIMESTAMP(), 'WebPanel', 'Cheating', 1);

-- Lift a ban (mark inactive — keeps the history):
UPDATE account_banned SET active = 0
WHERE id = (SELECT id FROM account WHERE username='SOMEUSER');

-- Ban an IP outright:
INSERT INTO ip_banned (ip, bandate, unbandate, bannedby, banreason)
VALUES ('203.0.113.99', UNIX_TIMESTAMP(), UNIX_TIMESTAMP() + 86400, 'WebPanel', 'Brute force');

-- READ-ONLY website user (run as MySQL root) for armory/status — see lesson 33.
-- This account can never write, so a website bug can't damage your data.
-- CREATE USER 'web_read'@'localhost' IDENTIFIED BY 'change-me';
-- GRANT SELECT ON acore_auth.realmlist        TO 'web_read'@'localhost';
-- GRANT SELECT ON acore_characters.characters  TO 'web_read'@'localhost';
-- FLUSH PRIVILEGES;
