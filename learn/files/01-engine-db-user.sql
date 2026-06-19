-- ============================================================================
-- 01-engine-db-user.sql
-- Create a least-privilege MySQL user for the core and confirm the three DBs.
-- Run as MySQL root ONCE when standing up a manual (non-Docker) install.
-- Docker creates a user for you, but knowing this is essential for repacks
-- and source builds -- and it's the #1 security baseline (see Lesson 33).
-- ============================================================================

-- ---- 1. The three databases the core needs ---------------------------------
-- AzerothCore default names: acore_auth / acore_characters / acore_world
-- (TrinityCore defaults:     auth / characters / world)
CREATE DATABASE IF NOT EXISTS acore_auth       DEFAULT CHARSET utf8mb4;
CREATE DATABASE IF NOT EXISTS acore_characters DEFAULT CHARSET utf8mb4;
CREATE DATABASE IF NOT EXISTS acore_world      DEFAULT CHARSET utf8mb4;

-- ---- 2. A dedicated user, NOT root -----------------------------------------
-- 'localhost' so it can only connect from the server box itself. Never expose
-- MySQL (port 3306) to the internet.
CREATE USER IF NOT EXISTS 'acore'@'localhost' IDENTIFIED BY 'change-this-password';

-- ---- 3. Grant rights ONLY on the three core DBs ----------------------------
GRANT ALL PRIVILEGES ON acore_auth.*       TO 'acore'@'localhost';
GRANT ALL PRIVILEGES ON acore_characters.* TO 'acore'@'localhost';
GRANT ALL PRIVILEGES ON acore_world.*      TO 'acore'@'localhost';
FLUSH PRIVILEGES;

-- ---- 4. (Optional) a SELECT-only user for your website/armory ---------------
-- A read-only account means a website bug can't corrupt or wipe the DB.
CREATE USER IF NOT EXISTS 'web_ro'@'localhost' IDENTIFIED BY 'another-password';
GRANT SELECT ON acore_characters.* TO 'web_ro'@'localhost';
GRANT SELECT ON acore_auth.*       TO 'web_ro'@'localhost';
FLUSH PRIVILEGES;

-- ---- 5. Verify -------------------------------------------------------------
SHOW DATABASES LIKE 'acore_%';
SELECT user, host FROM mysql.user WHERE user IN ('acore','web_ro');

-- After this, put the credentials into:
--   authserver.conf   -> LoginDatabaseInfo
--   worldserver.conf  -> LoginDatabaseInfo / WorldDatabaseInfo / CharacterDatabaseInfo
-- Format is:  127.0.0.1;3306;acore;change-this-password;acore_world
-- ============================================================================
