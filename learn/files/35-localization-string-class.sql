-- =============================================================================
-- 35-localization-string-class.sql
-- Localizing strings your SCRIPTS print: trinity_string (TC) / acore_string (AC).
--
-- When C++ or some core systems print a message (command output, system notices)
-- they look it up in a string table by numeric ID, then pick the column for the
-- player's locale. You can add your own custom string IDs here and reference
-- them from C++ (sObjectMgr->GetTrinityString / GetAcoreString) so a single
-- broadcast comes out translated per recipient.
--
-- Table name by core:
--   AzerothCore  -> acore_string
--   TrinityCore  -> trinity_string
-- Columns: entry, content_default (English), plus locale_koKR ... locale_esMX.
-- Custom IDs: use a high range (e.g. 200000+) so core updates never collide.
-- =============================================================================

-- ---- AzerothCore ----
DELETE FROM `acore_string` WHERE `entry`=200001;
INSERT INTO `acore_string`
 (`entry`,`content_default`,`locale_frFR`,`locale_deDE`,`locale_ruRU`) VALUES
 (200001,
  'The Cheeky Event begins in 5 minutes!',          -- content_default (English)
  'L''Evenement Effronte commence dans 5 minutes !',
  'Das freche Event beginnt in 5 Minuten!',
  'Derzkoe sobytie nachnetsya cherez 5 minut!');

-- ---- TrinityCore (uncomment if on TC) ----
-- DELETE FROM `trinity_string` WHERE `entry`=200001;
-- INSERT INTO `trinity_string`
--  (`entry`,`content_default`,`locale_frFR`,`locale_deDE`,`locale_ruRU`) VALUES
--  (200001,
--   'The Cheeky Event begins in 5 minutes!',
--   'L''Evenement Effronte commence dans 5 minutes !',
--   'Das freche Event beginnt in 5 Minuten!',
--   'Derzkoe sobytie nachnetsya cherez 5 minut!');

-- In C++ you would then do (per-player, so each sees their own language):
--   ChatHandler(player->GetSession()).PSendSysMessage(200001);   // AC
--   // sObjectMgr->GetAcoreStringForDBCLocale(200001) for a raw string
-- Restart worldserver (string tables are loaded at startup, not hot-reloadable).
