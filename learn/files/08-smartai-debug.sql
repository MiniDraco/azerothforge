-- ============================================================================
-- 08-smartai-debug.sql
-- Diagnostics for "my SmartAI script isn't doing anything".
-- Run these SELECTs against the WORLD db (acore_world on AzerothCore, world on
-- TrinityCore). Replace 900300 with your creature entry.
-- ============================================================================

SET @entry := 900300;   -- <-- your creature_template.entry

-- 1) Is SmartAI actually turned on? AIName MUST equal 'SmartAI' exactly.
--    Anything else (NULL, '', 'EventAI', a C++ name) means your rows never run.
SELECT entry, name, AIName, ScriptName
FROM creature_template
WHERE entry = @entry;

-- 2) Do any smart_scripts rows exist for this entry, and on the right source_type?
--    source_type 0 = creature. If yours says 9 you built a "library" nothing calls.
SELECT id, source_type, event_type, action_type, target_type, event_flags,
       event_phase_mask, comment
FROM smart_scripts
WHERE entryorguid = @entry
ORDER BY source_type, id;

-- 2b) If you scripted ONE spawn by negative GUID, check that path instead:
--     (find the GUID with .npc info on the selected creature, then make it negative)
-- SELECT * FROM smart_scripts WHERE entryorguid = -<guid> AND source_type = 0;

-- 3) Do the TALK actions (action_type = 1) point at GroupIDs that EXIST in
--    creature_text? A TALK to a missing GroupID is silent - no error.
SELECT s.id, s.action_param1 AS wants_groupid,
       (SELECT COUNT(*) FROM creature_text c
          WHERE c.CreatureID = @entry AND c.GroupID = s.action_param1) AS group_exists
FROM smart_scripts s
WHERE s.entryorguid = @entry AND s.source_type = 0 AND s.action_type = 1;

-- 4) List the creature_text so you can eyeball Type (12 SAY / 14 YELL / 16 BOSS_EMOTE)
--    and Language (0 = Universal so everyone can read it).
SELECT GroupID, ID, LEFT(Text, 40) AS text, Type, Language, Probability, Sound
FROM creature_text
WHERE CreatureID = @entry
ORDER BY GroupID, ID;

-- 5) Phase sanity: is there a SET_EVENT_PHASE (action_type 22) on RESET (event 25)?
--    Missing this is the #1 phased-boss bug - the boss stays in phase 2 after a wipe.
SELECT id, event_type, action_type, action_param1 AS phase, comment
FROM smart_scripts
WHERE entryorguid = @entry AND source_type = 0
  AND (event_type = 25 OR action_type = 22);

-- 6) Once-only events that forgot event_flags = 1 (will re-fire every tick the
--    condition holds - e.g. an enrage that keeps re-casting near a HP threshold).
SELECT id, event_type, event_param1, event_param2, event_flags, comment
FROM smart_scripts
WHERE entryorguid = @entry AND source_type = 0
  AND event_type IN (2, 3) AND event_flags = 0;   -- HEALTH_PCT / MANA_PCT with no not-repeatable flag

-- ----------------------------------------------------------------------------
-- In-game live tracing (run as a GM, not SQL):
--   .reload smart_scripts          apply edits
--   .npc info                      (on selected NPC) shows entry, GUID, AIName
--   .debug send opcode / .gps      coords + state checks
-- Worldserver console: set Logger 'scripts.ai.sai' to Debug in your *.conf to
-- print each event/action as it fires. (Config key differs slightly by core -
-- AzerothCore: Logger.scripts.ai.sai ; TrinityCore: SmartScripts debug logger.)
-- ----------------------------------------------------------------------------
