-- ============================================================================
-- 08-smartai-complete-boss.sql
-- A COMPLETE, start-to-finish phased boss + add, ready to apply.
--
-- Scenario: "Ashmaw the Charred", a custom fire boss (entry 900300).
--   Phase 1 (>50% HP): aggro yell, Fireball every 6-9s at the tank.
--   At 50% HP (once): boss emote, switch to Phase 2.
--   Phase 2 (<=50% HP): summons two "Charred Whelp" adds (entry 900301)
--     once, then casts Flame Nova (AoE) every 5-8s on the whole threat list.
--   On death: death yell. On reset/evade: back to Phase 1.
--   The add (900301): on spawn, self-enrages and charges the nearest player.
--
-- Spell ids used are placeholders that EXIST in stock 3.3.5a DBC:
--   30000 Fireball, 30002 (swap for a real AoE on your core), 8599 Enrage.
-- Swap them for your own from Lesson 09 (Spells).
--
-- IDENTICAL on AzerothCore and TrinityCore EXCEPT the creature_text column
-- spelling: this file uses the AzerothCore casing (CreatureID, GroupID...).
-- TrinityCore uses the same names on 3.3.5 — see notes at the bottom for the
-- one realistic difference (broadcast_text requirement on some TC builds).
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 0) Pre-req: the two creatures must already exist in creature_template.
--    (See Lesson 04 - Creatures.) Minimal stubs shown so this file is runnable
--    on its own; delete these two blocks if your creatures already exist.
-- ---------------------------------------------------------------------------
-- (Stub creature_template rows omitted on purpose - create 900300 & 900301
--  via Lesson 04 first, OR via Keira3, then run the rest of this file.)

-- ---------------------------------------------------------------------------
-- 1) Turn SmartAI on for both creatures.
-- ---------------------------------------------------------------------------
UPDATE creature_template SET AIName='SmartAI' WHERE entry IN (900300, 900301);

-- ---------------------------------------------------------------------------
-- 2) The spoken lines (creature_text). GroupID is what ACTION 1 (TALK) selects.
-- ---------------------------------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900300;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, Duration, Sound, comment) VALUES
  (900300, 0, 0, 'You will all BURN!',            14, 0, 100, 0, 0, 0, 'aggro yell'),      -- 14=YELL
  (900300, 1, 0, '%s erupts in flame!',           16, 0, 100, 0, 0, 0, 'phase 2 emote'),   -- 16=BOSS_EMOTE
  (900300, 2, 0, 'Ash... to ash...',              14, 0, 100, 0, 0, 0, 'death yell');      -- 14=YELL

-- ---------------------------------------------------------------------------
-- 3) The boss script (source_type 0 = creature, entryorguid = entry).
--    Wipe-safe: row id 0 re-sets phase 1 on every RESET.
-- ---------------------------------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900300 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, action_type, action_param1, action_param2,
   action_param3, target_type, target_param1, target_param2, target_param3, comment) VALUES
  -- RESET: always start in phase 1 (this single row prevents the #1 boss bug)
  (900300, 0, 0, 0, 25, 0, 100, 0, 0, 0,        22, 1, 0, 0,   1, 0, 0, 0, 'reset -> phase 1'),       -- 25=RESET 22=SET_PHASE
  -- AGGRO (any phase): yell GroupID 0
  (900300, 0, 1, 0, 4,  0, 100, 0, 0, 0,         1, 0, 0, 0,   1, 0, 0, 0, 'aggro yell'),             -- 4=AGGRO 1=TALK
  -- PHASE 1 only: Fireball at the victim every 6-9s
  (900300, 0, 2, 0, 0,  1, 100, 0, 6000, 9000,  11, 30000, 0, 0, 2, 0, 0, 0, 'P1 - Fireball @victim'),-- 0=UPDATE_IC 11=CAST 2=VICTIM
  -- At 50% HP, ONCE (event_flags=1): switch to phase 2, link to the emote row
  (900300, 0, 3, 4, 2,  0, 100, 1, 0, 50,       22, 2, 0, 0,   1, 0, 0, 0, 'to phase 2 (once)'),       -- 2=HEALTH_PCT flags=1
  (900300, 0, 4, 0, 61, 0, 100, 0, 0, 0,         1, 1, 0, 0,   1, 0, 0, 0, '...phase 2 emote (linked)'),-- 61=LINK TALK group1
  -- PHASE 2 only: summon two adds ONCE (event_flags=1), 60s despawn
  (900300, 0, 5, 0, 0,  2, 100, 1, 1000, 1000,  12, 900301, 8, 60000, 1, 0, 0, 0, 'P2 - summon 2 adds'),-- 12=SUMMON_CREATURE
  (900300, 0, 6, 0, 0,  2, 100, 1, 1000, 1000,  12, 900301, 8, 60000, 1, 0, 0, 0, 'P2 - summon add 2'),
  -- PHASE 2 only: Flame Nova on the whole threat list every 5-8s
  (900300, 0, 7, 0, 0,  2, 100, 0, 5000, 8000,  11, 30002, 0, 0, 24, 0, 0, 0, 'P2 - Flame Nova AoE'),  -- 24=THREAT_LIST
  -- DEATH (any phase): yell GroupID 2
  (900300, 0, 8, 0, 6,  0, 100, 0, 0, 0,         1, 2, 0, 0,   1, 0, 0, 0, 'death yell');             -- 6=DEATH

-- ---------------------------------------------------------------------------
-- 4) The add script. Reacts to ITS OWN spawn via event 54 (JUST_SUMMONED).
-- ---------------------------------------------------------------------------
DELETE FROM smart_scripts WHERE entryorguid = 900301 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, action_type, action_param1, action_param2,
   action_param3, target_type, target_param1, target_param2, target_param3, comment) VALUES
  -- on being summoned: self-enrage
  (900301, 0, 0, 0, 54, 0, 100, 0, 0, 0,  11, 8599, 0, 0, 1, 0, 0, 0, 'add - summoned - self enrage'),-- 54=JUST_SUMMONED 1=SELF
  -- on being summoned: attack the nearest player
  (900301, 0, 1, 0, 54, 0, 100, 0, 0, 0,  49, 0,    0, 0, 21, 40, 0, 0, 'add - summoned - charge nearest'); -- 49=ATTACK_START 21=CLOSEST_PLAYER

-- ---------------------------------------------------------------------------
-- 5) Apply live (no restart needed):
--      .reload creature_template
--      .reload smart_scripts
--      .reload creature_text
--    Then spawn the boss:  .npc add 900300   and pull it.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- TrinityCore note: on a few TC 3.3.5 builds creature_text with no Sound but a
-- voiced encounter expects a BroadcastTextId. For a text-only custom boss this
-- is NOT required - the lines above display fine with BroadcastTextId left 0.
-- Column names (CreatureID/GroupID/ID/Text/Type) are identical on AC and TC.
-- ---------------------------------------------------------------------------
