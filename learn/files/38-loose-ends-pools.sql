-- =====================================================================
-- 38-loose-ends-pools.sql
-- Spawn pools: keep only N of M things up at once (rares, nodes, treasure).
-- =====================================================================
--
-- THREE TABLES:
--   pool_template    defines a pool + how many of its members are "up".
--   pool_creature    member creature spawns (by creature GUID) + chance.
--   pool_gameobject  member gameobject spawns (by go GUID) + chance.
--
-- Pools can NEST: a pool can be a member of a "mother" pool via
-- pool_template.mother_pool, letting you build "1 of these 3 herb clusters,
-- and within the chosen cluster, 1 of 4 nodes" structures.
--
-- max_limit = how many members are active simultaneously.
--   0  -> every member with chance>0 is rolled independently (weighted).
--   N  -> exactly N members are picked to be up (weighted by chance).
--
-- chance: 0 = equal weight with other 0-chance members; >0 = explicit %.

-- ---------------------------------------------------------------------
-- Example A: a "rare spawn" pool. We have 4 candidate rare creatures
-- pre-spawned (guids 600001..600004) but only ONE should ever be up.
-- ---------------------------------------------------------------------
DELETE FROM pool_template WHERE entry = 9100;
INSERT INTO pool_template (entry, max_limit, description) VALUES
  (9100, 1, 'Cheeky rare rotation - 1 of 4 up at a time');

DELETE FROM pool_creature WHERE pool_entry = 9100;
INSERT INTO pool_creature (guid, pool_entry, chance, description) VALUES
  (600001, 9100, 25, 'Rare A'),
  (600002, 9100, 25, 'Rare B'),
  (600003, 9100, 25, 'Rare C'),
  (600004, 9100, 25, 'Rare D');
-- On startup / respawn the core keeps exactly 1 of these alive. When the
-- live one dies and its respawn timer elapses, a new member is rolled.

-- ---------------------------------------------------------------------
-- Example B: a herb/ore node field. 6 node GUIDs, but only 3 up at once.
-- ---------------------------------------------------------------------
DELETE FROM pool_template WHERE entry = 9101;
INSERT INTO pool_template (entry, max_limit, description) VALUES
  (9101, 3, 'Cheeky ore field - 3 of 6 nodes up');

DELETE FROM pool_gameobject WHERE pool_entry = 9101;
INSERT INTO pool_gameobject (guid, pool_entry, chance, description) VALUES
  (700001, 9101, 0, 'Node 1'),
  (700002, 9101, 0, 'Node 2'),
  (700003, 9101, 0, 'Node 3'),
  (700004, 9101, 0, 'Node 4'),
  (700005, 9101, 0, 'Node 5'),
  (700006, 9101, 0, 'Node 6');
-- chance 0 on all = equal odds; the core keeps 3 up and rotates as they're
-- gathered. This prevents a zone from being carpeted in ore at all times.

-- ---------------------------------------------------------------------
-- Nested example: a mother pool picks ONE of two child clusters.
-- ---------------------------------------------------------------------
-- INSERT INTO pool_template (entry, max_limit, description) VALUES (9102, 1, 'Mother');
-- UPDATE pool_template SET mother_pool = 9102, pool_flags = 0 WHERE entry IN (9100, 9101);
-- (Each child needs a pool_pool row in some cores; check your core's schema.)

-- AFTER editing pools: restart worldserver (pools load at startup) or use
-- the reload path your core supports — most require a restart for pools.
