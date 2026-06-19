-- =============================================================================
-- 35-localization-worked-example.sql
-- A COMPLETE, START-TO-FINISH localization of one custom NPC + its quest + an
-- item reward into French (frFR) and German (deDE).
--
-- Scenario: you previously created (in lessons 04 / 03 / 06) a custom NPC
-- "Cheeky Wolf" (entry 900100), the quest "A Cheeky Hunt" (id 900300) it gives,
-- and the reward item "Cheeky Fang" (entry 900200). All currently English only.
-- This script makes the whole chain bilingual.
--
-- ORDER OF OPERATIONS (do not skip a step):
--   1) Confirm your key columns (entry vs ID) BEFORE running -- see comments.
--   2) Run this file against your WORLD database.
--   3) In-game as GM: .reload creature_template / item_template / quest_template
--                     / gossip_menu_option / npc_text   (NO restart needed).
--   4) Set a test client to frFR (Config.wtf: SET locale "frFR"), log in, verify.
--
-- This script is AzerothCore-shaped. TrinityCore differences are flagged inline.
-- It uses REPLACE INTO so it is safe to re-run after a translator fixes a typo.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- STEP 0 (run these by hand first, read the output, THEN run the rest):
--   SHOW COLUMNS FROM creature_template_locale;   -- entry? ID? Name? Title?
--   SHOW COLUMNS FROM item_template_locale;       -- entry vs ID drifted here
--   SHOW COLUMNS FROM quest_template_locale;
-- Adjust the column names below to match YOUR live schema if they differ.
-- -----------------------------------------------------------------------------

-- 1) NPC name + title -----------------------------------------------------------
REPLACE INTO `creature_template_locale` (`entry`,`locale`,`Name`,`Title`) VALUES
  (900100,'frFR','Loup Effronte','Predateur Supreme'),
  (900100,'deDE','Frecher Wolf' ,'Apex-Raubtier');

-- 2) Reward item name + flavour description -------------------------------------
-- NOTE: newer schemas use `ID` here instead of `entry`. If STEP 0 showed `ID`,
-- replace `entry` with `ID` in the next statement.
REPLACE INTO `item_template_locale` (`entry`,`locale`,`Name`,`Description`) VALUES
  (900200,'frFR','Croc Effronte','Arrache de la gueule d''un loup trop fier.'),
  (900200,'deDE','Frecher Zahn' ,'Aus dem Maul eines allzu stolzen Wolfes gerissen.');

-- 3) The full quest text --------------------------------------------------------
-- AzerothCore: EndText/CompletedText live HERE on quest_template_locale.
-- TrinityCore: move RewardText to quest_offer_reward_locale and the
--   "do you have it yet" line to quest_request_items_locale (see STEP 5 below).
REPLACE INTO `quest_template_locale`
  (`ID`,`locale`,`Title`,`Details`,`Objectives`,`EndText`,`ObjectiveText1`) VALUES
  (900300,'frFR',
    'Une Chasse Effrontee',
    'Ce loup nargue mes gardes depuis des jours. Va lui apprendre les manieres, <name>.',
    'Tuer le Loup Effronte.',
    'Reviens me voir quand c''est fait.',
    'Loup Effronte tue'),
  (900300,'deDE',
    'Eine Freche Jagd',
    'Dieser Wolf verspottet meine Wachen seit Tagen. Bring ihm Manieren bei, <name>.',
    'Toete den Frechen Wolf.',
    'Kehre zu mir zurueck, wenn es erledigt ist.',
    'Frecher Wolf getoetet');

-- 4) The gossip greeting + a menu option ----------------------------------------
-- gossip_menu_option_locale is keyed by (MenuID, OptionID) -- NOT the NPC entry.
-- Find the menu first:
--   SELECT gossip_menu_id FROM creature_template WHERE entry = 900100;   -- say 60010
--   SELECT MenuID, OptionID, OptionText FROM gossip_menu_option WHERE MenuID = 60010;
REPLACE INTO `gossip_menu_option_locale`
  (`MenuID`,`OptionID`,`locale`,`OptionText`,`BoxText`) VALUES
  (60010,0,'frFR','Je suis pret pour la chasse.',''),
  (60010,0,'deDE','Ich bin bereit fuer die Jagd.','');

-- The greeting body text. Its ID comes from gossip_menu.text_id for MenuID 60010:
--   SELECT text_id FROM gossip_menu WHERE entry = 60010;   -- say 70010
REPLACE INTO `npc_text_locale` (`ID`,`locale`,`Text0_0`) VALUES
  (70010,'frFR','Ah, <name>. Ce maudit loup recommence. Tu veux bien t''en occuper ?'),
  (70010,'deDE','Ah, <name>. Dieser verfluchte Wolf schon wieder. Kuemmerst du dich darum?');

-- 5) TRINITYCORE ONLY -- split turn-in / request text ---------------------------
-- Skip this block on AzerothCore. On TC the EndText above belongs here instead.
-- REPLACE INTO `quest_offer_reward_locale` (`ID`,`locale`,`RewardText`) VALUES
--   (900300,'frFR','Bien joue ! Voici ta recompense.'),
--   (900300,'deDE','Gut gemacht! Hier ist deine Belohnung.');
-- REPLACE INTO `quest_request_items_locale` (`ID`,`locale`,`CompletionText`) VALUES
--   (900300,'frFR','Alors, ce loup est-il mort ?'),
--   (900300,'deDE','Nun, ist der Wolf tot?');

-- 6) VERIFY -- which of my custom rows are still missing frFR? -------------------
-- After reloading, this should return ZERO rows if the chain is fully French:
--   SELECT 'creature' src, ct.entry FROM creature_template ct
--     LEFT JOIN creature_template_locale cl
--       ON cl.entry=ct.entry AND cl.locale='frFR'
--     WHERE ct.entry=900100 AND cl.entry IS NULL
--   UNION ALL
--   SELECT 'quest', q.ID FROM quest_template q
--     LEFT JOIN quest_template_locale ql ON ql.ID=q.ID AND ql.locale='frFR'
--     WHERE q.ID=900300 AND ql.ID IS NULL;

-- EXPECTED RESULT after all steps + reload + frFR login:
--   * The wolf is named "Loup Effronte <Predateur Supreme>".
--   * The quest log shows "Une Chasse Effrontee" with French body + objective.
--   * Gossip greeting and option are French.
--   * "Croc Effronte" drops with a French tooltip + flavour line.
--   * Your enUS account still sees everything in English (per-field fallback).
