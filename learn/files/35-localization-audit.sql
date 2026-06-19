-- =============================================================================
-- 35-localization-audit.sql
-- Coverage / sanity queries for a localized realm. Run against the WORLD DB.
-- Replace 900000 with the low bound of YOUR reserved custom entry/ID range,
-- and 'frFR' with the locale you are auditing.
-- =============================================================================

-- 1) CUSTOM CREATURES missing a frFR translation ------------------------------
SELECT ct.entry, ct.name AS english_name
FROM creature_template ct
LEFT JOIN creature_template_locale cl
  ON cl.entry = ct.entry AND cl.locale = 'frFR'
WHERE ct.entry >= 900000 AND cl.entry IS NULL;

-- 2) CUSTOM ITEMS missing a frFR translation ----------------------------------
-- (swap `entry` -> `ID` if your item_template_locale uses ID)
SELECT it.entry, it.name AS english_name
FROM item_template it
LEFT JOIN item_template_locale il
  ON il.entry = it.entry AND il.locale = 'frFR'
WHERE it.entry >= 900000 AND il.entry IS NULL;

-- 3) CUSTOM QUESTS missing a frFR translation ---------------------------------
SELECT q.ID, q.LogTitle AS english_title
FROM quest_template q
LEFT JOIN quest_template_locale ql
  ON ql.ID = q.ID AND ql.locale = 'frFR'
WHERE q.ID >= 900000 AND ql.ID IS NULL;

-- 4) ORPHANED locale rows -- translation rows whose base row was deleted -------
-- These show in nothing and clutter exports. Clean them up.
SELECT cl.entry, cl.locale
FROM creature_template_locale cl
LEFT JOIN creature_template ct ON ct.entry = cl.entry
WHERE ct.entry IS NULL;

-- 5) DUPLICATE (key, locale) rows -- a sign an INSERT was used twice -----------
-- Should return ZERO. If not, your generator used INSERT instead of REPLACE.
SELECT entry, locale, COUNT(*) AS n
FROM creature_template_locale
GROUP BY entry, locale
HAVING n > 1;

-- 6) ROWS with a NULL/empty Name in a locale that claims to be translated ------
-- (a translator left a cell blank -- player will see English fallback, not a bug,
--  but you probably wanted text here)
SELECT entry, locale
FROM creature_template_locale
WHERE locale = 'frFR' AND (Name IS NULL OR Name = '');

-- 7) PER-LANGUAGE coverage % for custom creatures -----------------------------
SELECT cl.locale,
       COUNT(*) AS translated,
       (SELECT COUNT(*) FROM creature_template WHERE entry >= 900000) AS total
FROM creature_template_locale cl
JOIN creature_template ct ON ct.entry = cl.entry
WHERE ct.entry >= 900000
GROUP BY cl.locale;
