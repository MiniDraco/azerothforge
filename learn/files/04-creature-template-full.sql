-- ==================================================================
--  REFERENCE - a heavily-commented creature_template insert showing
--  the columns you will actually touch on WotLK 3.3.5 (AzerothCore /
--  TrinityCore share these unless noted). NOT every column exists in
--  every schema - comment out any your core rejects.
--
--  This builds a level-80 ELITE caster "Frostbound Warden" as a
--  worked example so you can see real values, not placeholders.
-- ==================================================================

DELETE FROM creature_template WHERE entry = 900110;
INSERT INTO creature_template (
  entry,                 -- 900110  : unique id (use 900000+ for custom)
  name,                  -- shown over the head
  subname,               -- the <title> line
  IconName,              -- cursor verb on hover (Speak/Buy/Trainer)
  minlevel, maxlevel,    -- level range (equal = fixed level)
  exp,                   -- 2 = WotLK stat curve (0 classic, 1 TBC)

  faction,               -- FactionTemplate.dbc id (NOT Faction.dbc)
  npcflag,               -- bitmask of interactions (additive)
  unit_flags,            -- per-unit toggles (selectable/immune/etc.)
  unit_flags2,           -- second flags field (rarely set)
  type,                  -- creature type (1 Beast,4 Humanoid,7 Demon..)
  type_flags,            -- type bitmask (tameable/skinnable/boss..)
  rank,                  -- 0 normal,1 Elite,2 RareElite,3 Boss,4 Rare

  unit_class,            -- stat curve + power type (1 War,2 Pal,8 Mage)
  HealthModifier,        -- x the auto HP curve
  ManaModifier,          -- x the auto mana curve
  ArmorModifier,         -- x armor
  DamageModifier,        -- x melee damage
  BaseAttackTime,        -- swing speed ms
  dmgschool,             -- 0 physical .. 4 frost (melee school)

  speed_walk, speed_run, -- movement multipliers
  MovementType,          -- 0 idle,1 random roam,2 waypoints
  InhabitType,           -- 1 ground,2 water,4 air (3 = amphibious)

  mechanic_immune_mask,  -- CC it ignores (stun/fear/charm bits)
  spell_school_immune_mask, -- school damage it ignores

  AIName,                -- 'SmartAI' / 'EventAI' / '' for C++/Eluna
  ScriptName,            -- named compiled C++ script (blank if none)
  lootid,                -- creature_loot_template id
  skinloot,              -- skinning loot id (needs skinnable flag)
  mingold, maxgold,      -- coin drop range
  flags_extra            -- engine bits (trigger/no-XP/civilian..)
) VALUES (
  900110, 'Frostbound Warden', 'Keeper of the Vault', 'Speak',
  80, 80, 2,

  14,            -- hostile to all
  1,             -- npcflag 1 = Gossip (talks before the fight)
  0,             -- no special unit flags
  0,
  7,             -- type 7 = Demon (drives CC/tracking rules)
  0,             -- no type flags
  1,             -- rank 1 = Elite (silver dragon nameplate)

  8,             -- unit_class 8 = Mage (uses mana, caster curve)
  6.0,           -- 6x HP
  3.0,           -- 3x mana
  1.0,           -- normal armor
  1.5,           -- hits 50% harder
  2000,          -- 2.0s swing
  4,             -- 4 = Frost melee school (flavor)

  1.0, 1.2,      -- walks normal, runs a touch faster
  1,             -- random roam
  1,             -- ground

  617299967,     -- immune to most CC (a common "boss" mask)
  16,            -- 16 = immune to Frost spell school (it's frost-themed)

  'SmartAI', '', 0, 0,
  500, 1200,
  0
);

-- ------------------------------------------------------------------
-- COMMON npcflag BITS (add them together):
--   1   Gossip          2    QuestGiver     16   Trainer
--   128 Vendor          256  VendorAmmo     512  VendorPoison
--   1024 VendorReagent  4096 Banker         8192 Petitioner
--   65536 Auctioneer    131072 StableMaster 1048576 GuildBanker
--   Example: vendor + quest giver = 128 + 2 = 130
--
-- COMMON flags_extra BITS:
--   1 InstanceBind  2 Civilian  64 NoXpAtKill  128 Trigger
--   256 NoTaunt     2048 GhostVisible
--
-- LINK THE DISPLAY (pick your core):
--   AzerothCore:
--     INSERT INTO creature_template_model
--       (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
--     VALUES (900110, 0, <YOUR_DISPLAYID>, 1, 1);
--   TrinityCore:
--     UPDATE creature_template SET modelid1 = <YOUR_DISPLAYID>
--       WHERE entry = 900110;
--
-- APPLY: .reload creature_template ; .npc add 900110
-- ==================================================================
