-- ==================================================================
--  EXAMPLE - A custom creature yell that plays a custom sound file
--  Uses creature_text.Sound to point at a SoundEntries.dbc id (40050).
--  Run against the WORLD database.
--
--  TWO HALVES (one client, one server):
--    CLIENT (DBC/MPQ):  the .ogg file  +  a SoundEntries.dbc row (id 40050)
--    SERVER (SQL):      creature_text.Sound = 40050  so the yell triggers it
--
--  The SoundEntries.dbc row is what this SQL REFERENCES - you must add that
--  row in your DBC editor first (see the SoundEntries field table in lesson).
-- ==================================================================

-- ---- creature_text: a yell line that ALSO plays SoundEntry 40050 -----------
--  GroupID 0  = the creature's first text group (SmartAI ACTION 1 "TALK"
--               with action_param1 = 0 fires this group).
--  Type 1     = Yell  (0=Say, 1=Yell, 2=TextEmote, 3=Boss Emote, 4=Whisper).
--  Sound 40050 = your SoundEntries.dbc id  -> the client plays the .ogg.
DELETE FROM creature_text WHERE CreatureID = 900220 AND GroupID = 0;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Sound, comment)
VALUES
  (900220, 0, 0, 'You dare challenge the Cheeky one?!', 1, 0, 100, 40050,
   'Cheeky boss - aggro yell + custom roar (SoundEntry 40050)');

-- ---- (optional) fire that line from SmartAI on aggro -----------------------
--  event 4 = AGGRO ; action 1 = TALK (param1 = GroupID 0) ; target 1 = SELF
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900220;
DELETE FROM smart_scripts WHERE entryorguid = 900220 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_chance,
   action_type, action_param1, target_type, comment)
VALUES
  (900220, 0, 0, 0, 4, 100, 1, 0, 1, 'Cheeky boss - on aggro, TALK group 0 (plays roar)');

-- ==================================================================
-- APPLY:
--   1) Put cheeky_roar.ogg in the CLIENT patch under  Sound\Custom\ .
--   2) Add a SoundEntries.dbc row (CLIENT, and server data/dbc/ if any
--      server-side ref): ID 40050, Name 'CheekyRoar', SoundType 11 (NPC),
--      File[0] 'cheeky_roar.ogg', DirectoryBase 'Sound\Custom',
--      Volume 1.0, MinDistance 8, DistanceCutoff 100, Flags 0.
--   3) Repack the MPQ; copy the DBC to server data/dbc/ if referenced there.
--   4) Run this SQL, then:  .reload creature_text
--                           .reload smart_scripts
--   5) VERIFY: pull creature 900220 - it yells the line AND you hear the roar.
--      No sound? -> file path/case mismatch in DirectoryBase/File[0], or the
--      client MPQ wasn't rebuilt, or the SoundEntry id doesn't match Sound.
-- ==================================================================
