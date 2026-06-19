-- ============================================================================
-- 29-currencies-economy-audit.sql
-- Queries to MEASURE your economy so you can balance faucets vs sinks.
-- Run against the CHARACTERS database (acore_characters / characters).
-- An economy you can't measure is one you can't fix.
-- ============================================================================

-- 1) Total gold in the realm (the money supply). Watch this trend weekly.
SELECT SUM(money)/10000 AS total_gold,
       AVG(money)/10000  AS avg_gold_per_char,
       MAX(money)/10000  AS richest_char_gold
FROM `characters`;

-- 2) Gold distribution buckets (is wealth concentrated in a few accounts?)
SELECT
  CASE
    WHEN money <        100*10000 THEN 'a) < 100g'
    WHEN money <       1000*10000 THEN 'b) 100-1k g'
    WHEN money <      10000*10000 THEN 'c) 1k-10k g'
    WHEN money <     100000*10000 THEN 'd) 10k-100k g'
    ELSE                               'e) 100k+ g'
  END AS bracket,
  COUNT(*) AS chars
FROM `characters`
GROUP BY bracket ORDER BY bracket;

-- 3) How many of your TOKEN (item 91000) are in circulation?
--    item_instance holds every stack that exists in bags/banks/mail.
SELECT COUNT(*) AS stacks, SUM(count) AS total_tokens_in_world
FROM `item_instance`
WHERE `itemEntry` = 91000;

-- 4) Top token holders (who is hoarding the currency?)
SELECT c.name, c.guid, SUM(ii.count) AS tokens
FROM `item_instance` ii
JOIN `character_inventory` ci ON ci.item = ii.guid
JOIN `characters` c           ON c.guid = ci.guid
WHERE ii.itemEntry = 91000
GROUP BY c.guid
ORDER BY tokens DESC
LIMIT 25;

-- 5) True-currency balances (PATH B). character_currency stores them.
--    currencyId 400 = the example Cheeky Currency from the true-currency walkthrough.
SELECT cc.guid, c.name, cc.totalCount AS balance
FROM `character_currency` cc
JOIN `characters` c ON c.guid = cc.guid
WHERE cc.currency = 400          -- AC may name the column `currency`; some forks `Currency`
ORDER BY cc.totalCount DESC
LIMIT 25;

-- 6) Auction House activity (a healthy market = active sink via the AH cut).
SELECT COUNT(*) AS active_auctions, SUM(buyoutprice)/10000 AS total_buyout_gold
FROM `auctionhouse`;

-- ----------------------------------------------------------------------------
-- EMERGENCY SINK: a flat token "tax" / wipe if you over-minted during testing.
-- Deletes ALL stacks of the token from existence. IRREVERSIBLE - back up first!
-- Uncomment to use.
-- ----------------------------------------------------------------------------
-- DELETE ii FROM `item_instance` ii WHERE ii.itemEntry = 91000;
-- (Players must relog for client bags to refresh after a raw delete.)
