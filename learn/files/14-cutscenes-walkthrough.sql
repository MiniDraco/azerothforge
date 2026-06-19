-- ============================================================================
-- Lesson 14 — Cutscenes & Cinematics
-- SQL companion to 14-cutscenes-walkthrough.lua
-- "The Betrayal at Goldshire" — the DB rows the director scene depends on.
-- ----------------------------------------------------------------------------
-- Apply to the WORLD database (acore_world on AzerothCore, world/TDB on
-- TrinityCore). After applying: restart worldserver OR `.reload creature_template`
-- + `.reload creature_text` + `.reload quest_template`, then `.reload eluna`.
--
-- COLUMN-NAME NOTE (AzerothCore vs TrinityCore):
--   * creature_template: AC and TC differ. TC (3.3.5/TDB) uses modelid1..4 on
--     creature_template. AzerothCore moved models OUT to creature_template_model.
--     Both blocks are provided below — run the one matching your core.
--   * creature_text: same table name on both; AC does not require BroadcastTextId.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1) THE VILLAIN — creature_template entry 900400
-- ---------------------------------------------------------------------------

-- ===== TrinityCore (3.3.5 / TDB) variant: model lives ON creature_template =====
-- DELETE FROM creature_template WHERE entry = 900400;
-- INSERT INTO creature_template
--   (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_flags,
--    modelid1, scale, AIName, ScriptName)
-- VALUES
--   (900400, 'Hooded Betrayer', 'The Shadow', 80, 80, 14, 0, 0,
--    24978, 1.0, '', '');

-- ===== AzerothCore variant: model lives in creature_template_model =====
DELETE FROM creature_template WHERE entry = 900400;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_flags,
   scale, AIName, ScriptName)
VALUES
  (900400, 'Hooded Betrayer', 'The Shadow', 80, 80, 14, 0, 0,
   1.0, '', '');

DELETE FROM creature_template_model WHERE CreatureID = 900400;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability, VerifiedBuild)
VALUES
  (900400, 0, 24978, 1.0, 1.0, 12340);   -- 24978 = a hooded humanoid display id

-- ---------------------------------------------------------------------------
-- 2) THE LOCALIZED YELL — creature_text group 0 for entry 900400
--    (Played by villain:SendCreatureText(0, player) in the Lua.)
--    Type 1 = YELL (red, wide radius). Language 0 = universal.
-- ---------------------------------------------------------------------------
DELETE FROM creature_text WHERE CreatureID = 900400 AND GroupID = 0;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, Duration,
   Sound, BroadcastTextId, comment)
VALUES
  (900400, 0, 0, 'So... you came alone. How predictable.', 14, 0, 100, 0, 0,
   0, 0, 'Betrayal scene - villain greeting yell');
-- Type values: 12=SAY, 13=YELL... actually in creature_text: 0=SAY,1=YELL,2=TEXT_EMOTE,
-- 3=BOSS_EMOTE,4=WHISPER,5=BOSS_WHISPER. We use Type=14? -> SEE NOTE:
-- creature_text.Type is 0..5 (NOT chat-msg ids). Use 1 for YELL. Corrected:
UPDATE creature_text SET Type = 1 WHERE CreatureID = 900400 AND GroupID = 0;

-- ---------------------------------------------------------------------------
-- 3) (Optional) localize the yell into another client locale.
--    locale_creature_text on TC; on AC the locale columns are inline / use
--    creature_text with locale-specific tooling — see lesson 35 (Localization).
-- ---------------------------------------------------------------------------
-- INSERT INTO locale_creature_text (... ) VALUES ( ... );  -- see lesson 35

-- ---------------------------------------------------------------------------
-- VERIFY:
--   .npc add 900400        (temporarily, to confirm the model loads)
--   .npc say / .reload creature_text
--   Then complete quest 800050 to see the full scene.
-- ---------------------------------------------------------------------------
