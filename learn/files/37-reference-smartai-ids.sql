-- =====================================================================
--  SmartAI ID REFERENCE + COPY-PASTE TEMPLATE  (AzerothCore / TrinityCore)
--  Table: smart_scripts
--  Row identity: entryorguid + source_type + id
--    source_type: 0 creature, 1 gameobject, 2 areatrigger, 9 timed_actionlist
--    entryorguid: positive = entry (all spawns); negative = a single GUID
-- =====================================================================

-- -------------------- COMMON EVENT TYPES (event_type) -----------------
--  0  UPDATE_IC            in-combat tick (use event_param1/2 = min/max ms)
--  1  UPDATE_OOC           out-of-combat tick
--  2  HEALTH_PCT           when HP drops into a % band (param1=min%,param2=max%)
--  3  MANA_PCT
--  4  AGGRO                entered combat
--  5  KILL                 killed a unit
--  6  DEATH                this creature died
--  7  EVADE                reset/leash
--  8  SPELLHIT             hit by a spell (param1=spellId)
--  9  RANGE                target within distance band
-- 10  OOC_LOS              sees a unit while out of combat (great for greetings)
-- 11  RESPAWN
-- 23  TARGET_CASTING       target is casting
-- 25  RESET                back to spawn state
-- 38  DATA_SET             reacts to SetData (boss-add coordination)
-- 40  WAYPOINT_REACHED     hit a waypoint (param1=point id)
-- 54  JUST_SUMMONED        when summoned
-- 60  UPDATE               always ticks (combat or not)
-- 64  GOSSIP_HELLO         gossip window opened
-- 62  GOSSIP_SELECT        gossip option chosen (param1=menu,param2=option)

-- -------------------- COMMON ACTION TYPES (action_type) ---------------
--  1  TALK                 say creature_text groupId=action_param1
--  2  SET_FACTION
--  3  MORPH_TO_ENTRY_OR_MODEL
-- 11  CAST                 action_param1 = spellId
-- 12  SUMMON_CREATURE      param1=entry, param2=summonType, param3=duration ms
-- 15  THREAT_SINGLE_PCT
-- 17  SET_EMOTE_STATE
-- 18  SET_UNIT_FLAG / 19 REMOVE_UNIT_FLAG
-- 22  SET_EVENT_PHASE      switch phase (drives event_phase_mask)
-- 23  INC_EVENT_PHASE
-- 28  REMOVE_AURA
-- 41  DESPAWN
-- 45  SET_DATA             coordinate with other creatures
-- 49  ATTACK_START
-- 53  WP_START / START_WAYPOINT   param1=run?, param2=waypoint path id
-- 59  SET_COUNTER
-- 69  MOVE_TO_POS          move to x/y/z in target fields
-- 75  ADD_AURA
-- 80  CALL_TIMED_ACTIONLIST  chain a 9/timed_actionlist script

-- -------------------- COMMON TARGET TYPES (target_type) ---------------
--  0  NONE
--  1  SELF
--  2  VICTIM               current aggro target
--  4  RANDOM (hostile)
--  5  RANDOM not top
--  7  ACTION_INVOKER       the unit that triggered the event (gossip/spellhit)
--  8  POSITION             use target_x/y/z
--  9  CLOSEST_CREATURE     param1=entry, param2=range
-- 12  CLOSEST_PLAYER

-- =====================================================================
--  EXAMPLE: a boss that yells on aggro, casts at 50% HP, summons adds
--  on death, and uses event phases.  Entry 90001 (custom).
-- =====================================================================
SET @ENTRY := 90001;

-- Make the creature use SmartAI
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = @ENTRY;

DELETE FROM smart_scripts WHERE entryorguid = @ENTRY AND source_type = 0;
INSERT INTO smart_scripts
 (entryorguid, source_type, id, link, event_type, event_phase_mask,
  event_chance, event_flags, event_param1, event_param2, event_param3, event_param4,
  action_type, action_param1, action_param2, action_param3,
  target_type, target_param1, target_param2, comment) VALUES
-- on aggro: yell (creature_text group 0)
(@ENTRY,0,0,0, 4,0, 100,0, 0,0,0,0,  1, 0,0,0,  1,0,0, 'Boss - on aggro - yell'),
-- at 50%-30% HP once: cast spell 12345 on victim
(@ENTRY,0,1,0, 2,0, 100,0, 30,50,0,0, 11, 12345,0,0, 2,0,0, 'Boss - 50% HP - cast'),
-- every 8-12s in combat: cast spell 23456 on a random hostile
(@ENTRY,0,2,0, 0,0, 100,0, 8000,12000,8000,12000, 11, 23456,0,0, 4,0,0, 'Boss - timer - aoe'),
-- on death: summon 2 adds (entry 90002) for 60s
(@ENTRY,0,3,0, 6,0, 100,0, 0,0,0,0, 12, 90002,3,60000, 1,0,0, 'Boss - death - summon adds');

-- Reload without restart:  .reload smart_scripts
