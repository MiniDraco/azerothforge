-- =============================================================================
-- 35-localization-db-locales.sql
-- Translating your CUSTOM server-side content (the *_locale tables).
-- Works on AzerothCore and TrinityCore 3.3.5a (locale tables are near-identical;
-- a few column names differ -- noted inline).
--
-- HOW IT WORKS
--   * The BASE table (e.g. creature_template) always holds your ENGLISH text.
--   * Each *_locale table holds ONE ROW PER LANGUAGE, keyed by (entry, locale).
--   * On login the client sends a locale code; the server sends the matching
--     row, or falls back to the English base row if no translation exists.
--   * No core restart needed -- ".reload" the affected table after applying.
--
-- LOCALE CODES (the 'locale' / 'LocaleConstant' string used in these tables):
--   koKR frFR deDE zhCN zhTW esES esMX ruRU  (enUS/enGB live in the base table)
-- =============================================================================

-- Assume our custom mob is entry 900100 ("Cheeky Wolf" / "Apex Predator").

-- -----------------------------------------------------------------------------
-- 1) creature_template_locale  -- NPC name + subtitle (the <Title> under names)
-- -----------------------------------------------------------------------------
DELETE FROM `creature_template_locale` WHERE `entry`=900100 AND `locale` IN ('frFR','deDE','ruRU');
INSERT INTO `creature_template_locale` (`entry`,`locale`,`Name`,`Title`,`VerifiedBuild`) VALUES
 (900100,'frFR','Loup Effronte','Predateur Supreme',12340),
 (900100,'deDE','Frecher Wolf' ,'Apex-Raubtier'    ,12340),
 (900100,'ruRU','Derzkiy Volk' ,'Vysshiy Hischnik' ,12340);
-- NOTE: TrinityCore also has NameAlt/TitleAlt columns; AzerothCore uses Name/Title.

-- -----------------------------------------------------------------------------
-- 2) item_template_locale  -- item name + description (the yellow flavour text)
-- -----------------------------------------------------------------------------
DELETE FROM `item_template_locale` WHERE `ID`=900200 AND `locale` IN ('frFR','deDE');
INSERT INTO `item_template_locale` (`ID`,`locale`,`Name`,`Description`,`VerifiedBuild`) VALUES
 (900200,'frFR','Croc du Loup Effronte','Encore tiede.'        ,12340),
 (900200,'deDE','Zahn des Frechen Wolfs','Noch warm.'          ,12340);
-- NOTE: on some core builds the key column is `entry` not `ID`. Check your schema.

-- -----------------------------------------------------------------------------
-- 3) quest_template_locale  -- the bulk of player-facing text lives here
-- -----------------------------------------------------------------------------
DELETE FROM `quest_template_locale` WHERE `ID`=900300 AND `locale`='frFR';
INSERT INTO `quest_template_locale`
 (`ID`,`locale`,`Title`,`Details`,`Objectives`,`EndText`,`CompletedText`,
  `ObjectiveText1`,`ObjectiveText2`,`ObjectiveText3`,`ObjectiveText4`,`VerifiedBuild`)
VALUES
 (900300,'frFR',
  'Chasse au Loup Effronte',                       -- Title
  'Ce loup terrorise le hameau. Abats-le.',        -- Details (quest log body)
  'Tue le Loup Effronte.',                         -- Objectives (the tracked line)
  'Beau travail, $N.',                             -- EndText
  'Le loup est mort ?',                            -- CompletedText (turn-in gossip)
  '', '', '', '',                                  -- ObjectiveText1..4 (per-objective)
  12340);
-- NOTE: TrinityCore splits some of these into quest_request_items_locale and
--       quest_offer_reward_locale (RequestItemsText / RewardText). AzerothCore
--       keeps them on quest_template_locale. See the matching tables below.

-- TrinityCore-style companions (harmless to skip on AzerothCore if absent):
-- INSERT INTO `quest_offer_reward_locale` (`ID`,`locale`,`RewardText`,`VerifiedBuild`)
--   VALUES (900300,'frFR','Prends ceci pour ta peine.',12340);
-- INSERT INTO `quest_request_items_locale` (`ID`,`locale`,`CompletionText`,`VerifiedBuild`)
--   VALUES (900300,'frFR','Tu as la fourrure ?',12340);

-- -----------------------------------------------------------------------------
-- 4) gossip_menu_option_locale  -- the clickable lines in an NPC's chat window
-- -----------------------------------------------------------------------------
-- Keyed by (MenuID, OptionID) -- find these in gossip_menu_option for your NPC.
DELETE FROM `gossip_menu_option_locale` WHERE `MenuID`=60001 AND `locale`='frFR';
INSERT INTO `gossip_menu_option_locale`
 (`MenuID`,`OptionID`,`locale`,`OptionText`,`BoxText`,`VerifiedBuild`) VALUES
 (60001,0,'frFR','Je veux acheter.',''                 ,12340),
 (60001,1,'frFR','Teleporte-moi en ville.','Cela coute 1 po. Continuer ?',12340);

-- -----------------------------------------------------------------------------
-- 5) npc_text_locale  -- the NPC's spoken/greeting body text (the gossip header)
-- -----------------------------------------------------------------------------
-- npc_text has up to 8 text columns (Text0_0..Text7_1); locale mirrors them.
DELETE FROM `npc_text_locale` WHERE `ID`=70001 AND `locale`='frFR';
INSERT INTO `npc_text_locale` (`ID`,`locale`,`Text0_0`,`Text0_1`,`VerifiedBuild`) VALUES
 (70001,'frFR','Bienvenue, voyageur. Que puis-je pour toi ?','',12340);

-- -----------------------------------------------------------------------------
-- 6) page_text_locale  -- multi-page readable book/letter content
-- -----------------------------------------------------------------------------
DELETE FROM `page_text_locale` WHERE `ID`=80001 AND `locale`='frFR';
INSERT INTO `page_text_locale` (`ID`,`locale`,`Text`,`VerifiedBuild`) VALUES
 (80001,'frFR','Page une du journal du chasseur...',12340);

-- -----------------------------------------------------------------------------
-- 7) points_of_interest_locale  -- map POI tooltip names (quest helper blips)
-- -----------------------------------------------------------------------------
DELETE FROM `points_of_interest_locale` WHERE `ID`=90001 AND `locale`='frFR';
INSERT INTO `points_of_interest_locale` (`ID`,`locale`,`Name`,`VerifiedBuild`) VALUES
 (90001,'frFR','Taniere du loup',12340);

-- -----------------------------------------------------------------------------
-- 8) Other *_locale tables you may need (same (key, locale, text..) shape):
--    creature_text_locale          -- mob yells/says/emotes (SmartAI/scripted)
--    achievement_reward_locale     -- mail subject/body for achievement rewards
--    broadcast_text_locale (TC)    -- shared text pool used by emotes/gossip
--    game_event_locale / mail_*    -- depends on core/version
-- -----------------------------------------------------------------------------

-- =============================================================================
-- APPLY, then in-game as a GM run the matching reloads (no restart needed):
--   .reload creature_template
--   .reload item_template
--   .reload quest_template
--   .reload gossip_menu_option   (and .reload npc_text / page_text as needed)
-- Then log in on a frFR client to verify. The English base rows are untouched,
-- so enUS players see no change.
-- =============================================================================
