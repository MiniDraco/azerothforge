-- ==================================================================
--  WORKED EXAMPLE B - A PLAYER-CASTABLE custom DoT, server side.
--
--  "Cheeky Burn" (ID 800600): a Shadow damage-over-time the player
--  casts from their spellbook. It ticks ~600 every 3s for 15s.
--
--  IMPORTANT - read this before you run it:
--  --------------------------------------------------------------
--  A player-castable spell that shows a real NAME, TOOLTIP, ICON
--  and CAST ANIMATION for everyone MUST also exist in the CLIENT
--  Spell.dbc (shipped in an MPQ). This SQL is the SERVER half only.
--  Run it AND ship the matching client Spell.dbc row, or players
--  will get "Unknown spell" / an empty tooltip. See the lesson's
--  "Method B" + the dbc-sync gotcha.
--
--  For a spell ONLY an NPC casts, you do NOT need the client row -
--  see 09-spells-clone.sql instead.
--  --------------------------------------------------------------
--  WHERE TO RUN:  AzerothCore world DB (acore_world).
--      mysql -u acore -p acore_world < 09-spells-dot-player.sql
--      then in the worldserver console:  .reload spell_dbc
-- ==================================================================

-- ---- 0) clean re-run -------------------------------------------------
DELETE FROM spell_dbc WHERE ID = 800600;

-- ---- 1) clone a spell that ALREADY behaves like a DoT ----------------
--  Corruption (172) is a Shadow DoT - cloning it means DurationIndex,
--  RangeIndex, CastingTimeIndex, target columns and the aura plumbing
--  are already valid. Building a DoT from a damage-nuke clone is harder.
INSERT INTO spell_dbc
  (ID, Effect1, Effect2, Effect3,
   EffectApplyAuraName1, EffectBasePoints1, EffectAmplitude1,
   EffectImplicitTargetA1, EffectDieSides1,
   School, PowerType, ManaCost,
   RangeIndex, CastingTimeIndex, DurationIndex,
   SpellVisual1, SpellIconID, SpellFamilyName, SpellFamilyFlags,
   SpellName_Lang_enUS, Description_Lang_enUS, AuraDescription_Lang_enUS)
SELECT
   800600, Effect1, Effect2, Effect3,
   EffectApplyAuraName1, EffectBasePoints1, EffectAmplitude1,
   EffectImplicitTargetA1, EffectDieSides1,
   School, PowerType, ManaCost,
   RangeIndex, CastingTimeIndex, DurationIndex,
   SpellVisual1, SpellIconID, SpellFamilyName, SpellFamilyFlags,
   SpellName_Lang_enUS, Description_Lang_enUS, AuraDescription_Lang_enUS
FROM spell_dbc WHERE ID = 172;

-- ---- 2) make it OUR DoT ----------------------------------------------
UPDATE spell_dbc SET
   Effect1                  = 6,     -- 6 = ApplyAura
   EffectApplyAuraName1     = 3,     -- 3 = PeriodicDamage (a DoT)
   EffectBasePoints1        = 599,   -- per TICK; stored as (amount-1) => ~600
   EffectDieSides1          = 1,     -- 1 = no random spread (flat tick)
   EffectAmplitude1         = 3000,  -- tick every 3000 ms (3s)
   EffectImplicitTargetA1   = 6,     -- 6 = single enemy
   School                   = 16,    -- 16 = Shadow (bitmask)
   PowerType                = 0,     -- 0 = Mana
   ManaCost                 = 300,
   DurationIndex            = 27,    -- a SpellDuration.dbc row ~= 15s (verify on YOUR dbc!)
   CastingTimeIndex         = 1,     -- 1 = instant cast
   RangeIndex               = 4,     -- a SpellRange.dbc row ~= 30 yd (verify!)
   -- Important: a player-cast clone of Corruption keeps Corruption's
   -- SpellFamilyFlags, which can make talents/sets wrongly modify it.
   -- Zero the family so it is treated as a standalone custom spell:
   SpellFamilyName          = 0,
   SpellFamilyFlags         = 0,
   SpellIconID              = 207,   -- a shadowy icon (reuse) - or your custom row
   SpellName_Lang_enUS      = 'Cheeky Burn',
   Description_Lang_enUS    = 'Burns the target for $o1 Shadow damage over $d.',
   AuraDescription_Lang_enUS= 'Suffering $w1 Shadow damage every $t1 sec.'
WHERE ID = 800600;

-- ---- VERIFY ----------------------------------------------------------
--  worldserver console:  .reload spell_dbc
--  as a GM:              .learn 800600   then cast it from your bar
--                        (or  .cast 800600  at a target dummy)
--  watch the combat log: a ~600 Shadow tick every 3s for 15s.
--
--  Tooltip tokens used above:
--    $o1 = total over-time amount of effect 1 (base x ticks)
--    $w1 = per-tick (base points) of effect 1
--    $t1 = EffectAmplitude1 in seconds (the tick interval)
--    $d  = total duration (from DurationIndex)
