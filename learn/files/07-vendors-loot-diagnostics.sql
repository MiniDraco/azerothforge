-- ===========================================================================
-- 07 Vendors, Trainers & Loot — DIAGNOSTIC QUERIES
-- Paste any of these into HeidiSQL/Workbench against the WORLD database to
-- find out WHY a vendor/trainer/loot table isn't behaving. Replace the ids.
-- ===========================================================================

-- === VENDOR ================================================================
-- Is the NPC actually flagged as a vendor (bit 128 set)?
SELECT entry, name, npcflag, (npcflag & 128) AS has_vendor_bit
FROM creature_template WHERE entry = 900250;
-- has_vendor_bit must be 128. If 0, the flag was overwritten.

-- Do all the items the vendor sells actually exist?
SELECT v.slot, v.item, v.ExtendedCost, it.name
FROM npc_vendor v
LEFT JOIN item_template it ON it.entry = v.item
WHERE v.entry = 900250;
-- Any row where name IS NULL = the item_template entry does not exist.

-- Will the player be double-charged? (ExtendedCost set AND BuyPrice > 0)
SELECT v.item, it.name, v.ExtendedCost, it.BuyPrice
FROM npc_vendor v JOIN item_template it ON it.entry = v.item
WHERE v.entry = 900250 AND v.ExtendedCost > 0 AND it.BuyPrice > 0;
-- Any rows returned = those items charge gold AND tokens. Set BuyPrice = 0.

-- === TRAINER ===============================================================
-- Is the NPC flagged trainer (bit 16) and linked to a trainer list? (AC/modern TC)
SELECT ct.entry, ct.npcflag, (ct.npcflag & 16) AS has_trainer_bit,
       ct.trainer_type, cdt.TrainerId
FROM creature_template ct
LEFT JOIN creature_default_trainer cdt ON cdt.CreatureId = ct.entry
WHERE ct.entry = 900201;
-- has_trainer_bit must be 16; TrainerId must NOT be NULL.

-- Do the spells this trainer teaches exist and what do they cost?
SELECT ts.SpellId, ts.MoneyCost, ts.ReqLevel, ts.ReqSkillLine, ts.ReqSkillRank
FROM trainer_spell ts WHERE ts.TrainerId = 90021;
-- Remember MoneyCost is in COPPER (100 = 1 silver, 10000 = 1 gold).

-- Legacy TrinityCore single-table trainer (use only if `trainer` doesn't exist):
-- SELECT * FROM npc_trainer WHERE entry = 900201;

-- === LOOT ==================================================================
-- Does the creature's lootid point at a table that actually has rows?
SELECT ct.entry, ct.lootid, COUNT(clt.item) AS loot_rows
FROM creature_template ct
LEFT JOIN creature_loot_template clt ON clt.entry = ct.lootid
WHERE ct.entry = 900100
GROUP BY ct.entry, ct.lootid;
-- loot_rows = 0 means the table is empty or lootid points nowhere.

-- Are any loot rows pointing at items that don't exist?
SELECT clt.entry, clt.item, it.name
FROM creature_loot_template clt
LEFT JOIN item_template it ON it.entry = clt.item
WHERE clt.entry = 900100 AND clt.item <> 0 AND it.name IS NULL;
-- Any rows = broken item references (will silently drop nothing).

-- Check a one-of-N group's effective chances (do they sum sanely?)
SELECT GroupId, item, Chance,
       SUM(Chance) OVER (PARTITION BY GroupId) AS group_total
FROM creature_loot_template
WHERE entry = 900100 AND GroupId > 0;
-- If group_total < 100, the group can roll NOTHING.
-- Chance = 0 rows split the (100 - group_total) leftover equally.

-- Are quest items gated correctly?
SELECT item, QuestRequired FROM creature_loot_template
WHERE entry = 900100 AND QuestRequired = 1;
-- These only drop for players ON the matching quest.

-- === REFERENCE LOOT ========================================================
-- Trace a reference: which creatures pull in reference table 34277?
SELECT entry FROM creature_loot_template WHERE Reference = 34277;
SELECT * FROM reference_loot_template WHERE entry = 34277;
