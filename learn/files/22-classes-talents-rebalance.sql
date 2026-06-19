-- ==================================================================
--  EXAMPLE - Rebalance EXISTING class spells with the additive spell_dbc
--            table (AzerothCore) - no client edit, no crash risk.
--
--  spell_dbc lets you OVERRIDE a Blizzard spell's stats by inserting a row
--  with the SAME id. At load the core merges your row over the base DBC in
--  memory. Because you are not changing the client's Spell.dbc, players see
--  the SAME tooltip text (unless you also edit the client), but the SERVER
--  applies your new numbers. Good for cooldown/cost/damage tuning of spells
--  NPCs cast OR that players cast where the tooltip-vs-reality gap is OK.
--
--  WHERE TO RUN:  the WORLD database (acore_world).
--  HOW TO APPLY:  mysql -u acore -p acore_world < 22-classes-talents-rebalance.sql
--                 then in the worldserver console:  .reload spell_dbc
--
--  ⚠️ AzerothCore ONLY. TrinityCore 3.3.5 has NO spell_dbc table - on TC you
--     must edit the client+server Spell.dbc directly (Lesson 09, Method B).
--
--  ⚠️ TOOLTIP CAVEAT: changing only spell_dbc changes BEHAVIOUR, not the
--     client tooltip. If you cut a cooldown server-side, the tooltip still
--     shows the old number. To match, also edit the client Spell.dbc OR use
--     a $-token description. For pure number tuning of NPC abilities, ignore.
-- ==================================================================


-- ---- Helper: clone the base row first, then tweak ------------------
--  spell_dbc ships pre-populated on modern AzerothCore, so the base rows
--  usually already exist. If a row is missing, seed it from the DBC with
--  the AzerothCore DBC tools, or copy from a row you know exists.

-- ------------------------------------------------------------------
--  EXAMPLE 1 - Frostbolt (Rank 1 = 116): cut the cast time index and the
--  cooldown to make a snappier mage. CastingTimeIndex/RecoveryTime tuning.
-- ------------------------------------------------------------------
UPDATE spell_dbc SET
   CastingTimeIndex = 3,      -- 3 = ~1.5s cast (a SpellCastTimes.dbc index)
   RecoveryTime     = 0,      -- no cooldown (ms)
   ManaCost         = 25      -- cheaper to cast
WHERE ID = 116;

-- ------------------------------------------------------------------
--  EXAMPLE 2 - Charge (Warrior, 100): change the cooldown only.
--  RecoveryTime is in MILLISECONDS. 15000 = 15s.
-- ------------------------------------------------------------------
UPDATE spell_dbc SET
   RecoveryTime = 8000        -- 8s cooldown instead of 15s
WHERE ID = 100;

-- ------------------------------------------------------------------
--  EXAMPLE 3 - Fireball (Rank 1 = 133): hit harder.
--  EffectBasePoints is stored as (amount - 1). 199 -> ~200 base damage.
-- ------------------------------------------------------------------
UPDATE spell_dbc SET
   EffectBasePoints1 = 399,   -- ~400 base damage (was lower)
   EffectDieSides1   = 1      -- 1 = no random spread (flat)
WHERE ID = 133;

-- ------------------------------------------------------------------
--  EXAMPLE 4 - Make a passive global tweak: reduce a power cost.
--  PowerType / ManaCostPercentage etc. exist as columns too; here a flat
--  cost cut on Shadow Bolt (686).
-- ------------------------------------------------------------------
UPDATE spell_dbc SET
   ManaCost = 100
WHERE ID = 686;


-- ==================================================================
--  COMMON REBALANCE COLUMNS (full reference in Lesson 09):
--    EffectBasePoints1..3  magnitude, stored as (value - 1)
--    EffectDieSides1..3    random spread (1 = flat)
--    School                damage school bitmask (2 Fire, 8 Frost, ...)
--    PowerType             0 Mana 1 Rage 3 Energy 6 RunicPower
--    ManaCost              flat resource cost
--    RecoveryTime          cooldown in MILLISECONDS
--    CategoryRecoveryTime  shared/category cooldown (ms)
--    RangeIndex            index into SpellRange.dbc (NOT yards)
--    CastingTimeIndex      index into SpellCastTimes.dbc (NOT ms)
--    DurationIndex         index into SpellDuration.dbc (aura length)
--    StackAmount           max aura stacks
--
--  VERIFY
--    1) .reload spell_dbc
--    2) .cast 116  (or pull a mob / use the spell) and watch the combat log,
--       cast bar, and cooldown to confirm the NEW numbers apply server-side.
--    3) Remember the tooltip may still show the OLD numbers (see caveat).
-- ==================================================================
