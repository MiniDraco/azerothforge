-- ===========================================================================
-- 41-growth-vote-reward.sql
-- Website-side bookkeeping for the voting loop. Lives in YOUR site database
-- (e.g. `site`), NOT in acore_auth/acore_characters/acore_world. The core DBs
-- should never be polluted with website tables, and the website should connect
-- with a least-privilege user (see Lesson 33 - Security).
--
-- Apply:  mysql -u root -p site < 41-growth-vote-reward.sql
-- Pairs with: files/41-growth-vote-reward.php
-- ===========================================================================

CREATE DATABASE IF NOT EXISTS `site`
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE `site`;

-- ---------------------------------------------------------------------------
-- vote_site : the server lists you are listed on. One row per list.
-- Lets you support several lists, each with its own reward + callback secret.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `vote_site` (
  `id`             VARCHAR(32)  NOT NULL,            -- short key, e.g. 'mmotop'
  `display_name`   VARCHAR(64)  NOT NULL,            -- shown on the website
  `vote_url`       VARCHAR(255) NOT NULL,            -- where the player goes to vote
  `callback_secret` VARCHAR(128) NOT NULL,           -- HMAC secret you set on the list
  `cooldown_hours` TINYINT UNSIGNED NOT NULL DEFAULT 12,
  `reward_item_id` INT UNSIGNED NOT NULL DEFAULT 0,  -- item mailed per vote (0 = none)
  `reward_item_qty` INT UNSIGNED NOT NULL DEFAULT 1,
  `reward_copper`  INT UNSIGNED NOT NULL DEFAULT 0,  -- gold mailed per vote (0 = none)
  `enabled`        TINYINT(1)   NOT NULL DEFAULT 1,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------------
-- votes : one row per confirmed vote. The UNIQUE key is what stops a replayed
-- callback from paying out twice (idempotency). `rewarded` lets a cron re-send
-- rewards whose SOAP delivery failed.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `votes` (
  `id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `site_id`    VARCHAR(32)     NOT NULL,             -- -> vote_site.id
  `account_id` INT UNSIGNED    NOT NULL,             -- -> acore_auth.account.id
  `char_name`  VARCHAR(24)     NOT NULL,             -- character the reward was mailed to
  `vote_time`  INT UNSIGNED    NOT NULL,             -- unix time from the callback
  `rewarded`   TINYINT(1)      NOT NULL DEFAULT 0,   -- 1 once SOAP delivery succeeded
  `created_at` TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_callback` (`site_id`, `account_id`, `vote_time`),
  KEY `idx_account` (`account_id`),
  KEY `idx_pending` (`rewarded`)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------------
-- vote_points (OPTIONAL): a persistent "vote currency" your site can spend in a
-- web store, instead of (or as well as) mailing an item per vote. Lets you offer
-- "10 votes = a mount" without minting an in-game item every time.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `vote_points` (
  `account_id` INT UNSIGNED NOT NULL,
  `points`     INT          NOT NULL DEFAULT 0,
  `lifetime`   INT          NOT NULL DEFAULT 0,      -- total ever earned (for badges/ranks)
  PRIMARY KEY (`account_id`)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------------
-- Seed your lists (edit before applying!). The secret must match what you paste
-- into each list's "postback / callback" settings page.
-- ---------------------------------------------------------------------------
INSERT INTO `vote_site`
  (`id`, `display_name`, `vote_url`, `callback_secret`, `cooldown_hours`,
   `reward_item_id`, `reward_item_qty`, `reward_copper`, `enabled`)
VALUES
  ('mmotop', 'MMOTOP',  'https://example-list-a.example/vote/yourserver',
   'CHANGE-ME-secret-a', 12, 37711, 1, 0, 1),
  ('xtremetop', 'XtremeTop100', 'https://example-list-b.example/vote/yourserver',
   'CHANGE-ME-secret-b', 24, 37711, 1, 0, 1)
ON DUPLICATE KEY UPDATE `display_name` = VALUES(`display_name`);

-- ---------------------------------------------------------------------------
-- Handy admin queries (run by hand):
--   Top voters this month (drives a leaderboard / "Voter of the Month"):
--   SELECT account_id, COUNT(*) AS votes
--     FROM votes
--    WHERE vote_time > UNIX_TIMESTAMP(DATE_FORMAT(NOW(),'%Y-%m-01'))
--    GROUP BY account_id ORDER BY votes DESC LIMIT 25;
--
--   Pending (undelivered) rewards a cron should retry:
--   SELECT * FROM votes WHERE rewarded = 0 ORDER BY id ASC;
-- ---------------------------------------------------------------------------
