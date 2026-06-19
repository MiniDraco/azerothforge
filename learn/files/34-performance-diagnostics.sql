-- ============================================================================
--  34-performance-diagnostics.sql
--  Read-only health + sizing queries for a 3.3.5a realm (AzerothCore default
--  DB names: acore_auth / acore_characters / acore_world).
--  TrinityCore default names: auth / characters / world  -- adjust as needed.
--
--  Run these in HeidiSQL / MySQL Workbench / the mysql CLI while logged in to
--  the DB. None of them MODIFY data -- safe to run on a live server.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) HOW BIG IS EACH DATABASE ON DISK?
--    Use this to size innodb_buffer_pool_size: if the pool >= the total here,
--    the whole DB can live in RAM.
-- ----------------------------------------------------------------------------
SELECT table_schema AS db,
       ROUND(SUM(data_length + index_length) / 1024 / 1024, 1) AS size_mb
FROM information_schema.tables
WHERE table_schema IN ('acore_auth','acore_characters','acore_world')
GROUP BY table_schema
ORDER BY size_mb DESC;

-- ----------------------------------------------------------------------------
-- 2) THE 20 BIGGEST TABLES (where your save/query time actually goes).
--    Bloated 'character_*' tables (especially logs) slow saves -- archive them.
-- ----------------------------------------------------------------------------
SELECT table_schema AS db, table_name,
       ROUND((data_length + index_length) / 1024 / 1024, 1) AS size_mb,
       table_rows
FROM information_schema.tables
WHERE table_schema IN ('acore_characters','acore_world')
ORDER BY (data_length + index_length) DESC
LIMIT 20;

-- ----------------------------------------------------------------------------
-- 3) IS THE INNODB BUFFER POOL DOING ITS JOB?
--    read_requests = pages found in RAM. reads = pages fetched from DISK.
--    Hit ratio should be > 99%. If 'reads' is large, the pool is too small.
-- ----------------------------------------------------------------------------
SELECT
  VARIABLE_NAME, VARIABLE_VALUE
FROM performance_schema.global_status
WHERE VARIABLE_NAME IN (
  'Innodb_buffer_pool_read_requests',
  'Innodb_buffer_pool_reads',
  'Innodb_buffer_pool_pages_total',
  'Innodb_buffer_pool_pages_free'
);
-- Hit ratio % = 100 * (1 - reads / read_requests). Aim for 99.9+.

-- ----------------------------------------------------------------------------
-- 4) WHAT IS THE DB DOING RIGHT NOW? (find a stuck/slow query live)
--    Look for rows with a high 'Time' and Command='Query' -- that's your culprit.
-- ----------------------------------------------------------------------------
SELECT id, user, host, db, command, time, state, LEFT(info, 120) AS query
FROM information_schema.processlist
WHERE command <> 'Sleep'
ORDER BY time DESC;

-- ----------------------------------------------------------------------------
-- 5) DOES A CUSTOM TABLE HAVE THE INDEX IT NEEDS?
--    Replace the table name with YOUR custom table that a script queries often.
--    If your Eluna/C++ script filters by a column, that column wants an index.
-- ----------------------------------------------------------------------------
-- SHOW INDEX FROM acore_characters.my_custom_table;
-- EXPLAIN SELECT * FROM acore_characters.my_custom_table WHERE owner_guid = 1;
--   -> if 'type' = ALL and 'key' = NULL, it's doing a full table scan: add an index:
-- ALTER TABLE acore_characters.my_custom_table ADD INDEX idx_owner (owner_guid);

-- ----------------------------------------------------------------------------
-- 6) ROW COUNTS OF SAVE-HEAVY CHARACTER TABLES (watch these grow over time).
-- ----------------------------------------------------------------------------
SELECT 'characters'        AS tbl, COUNT(*) AS rows FROM acore_characters.characters
UNION ALL SELECT 'character_inventory', COUNT(*) FROM acore_characters.character_inventory
UNION ALL SELECT 'item_instance',       COUNT(*) FROM acore_characters.item_instance
UNION ALL SELECT 'mail',                COUNT(*) FROM acore_characters.mail
UNION ALL SELECT 'auctionhouse',        COUNT(*) FROM acore_characters.auctionhouse;
