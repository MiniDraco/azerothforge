--[[
    36-animations-fx-emotes.lua
    -------------------------------------------------------------------------
    Eluna demo: playing M2 animations / emotes on creatures and players.

    Drop into:  lua_scripts/   (AzerothCore mod-eluna or TrinityCore Eluna)
    Reload:     .reload eluna   (in-game GM command)

    KEY IDEA
    --------
    A creature's model (.m2) already contains animation SEQUENCES (stand,
    walk, attack, cast, special, etc). Emote ids in Emotes.dbc map a name to
    one of those sequences. You do NOT need to author a model to *play* an
    animation that the model already owns - you just trigger it by id.

    Two flavours of emote in WotLK:
      * EMOTE_STATE_*  - a LOOPING/held pose (kneel, sit, dead). Persists.
      * EMOTE_ONESHOT_* - plays once then returns to idle (wave, bow, roar).

    Common one-shot emote ids (Emotes.dbc):
       1  TALK        4  BOW        5  WAVE       6  CHEER
      10  ROAR       11  LAUGH     16  EXCLAMATION
      33  KISS       60  POINT     34  SHOUT     375 ATTACKUNARMED
    Common state emote ids (held):
       0  STAND      8  DEAD      12  KNEEL     17  USE STANDING (loop)
      69  READY1H   233 EAT
--]]

-- ---------------------------------------------------------------------------
-- 1) Make an NPC perform a one-shot emote when a player gets close.
--    Useful for: greeters, idle flavour, "this guard salutes you".
-- ---------------------------------------------------------------------------
local GREETER_ENTRY = 190001      -- <-- your custom creature entry
local EMOTE_ONESHOT_WAVE = 5

local function OnGreeterUpdate(event, creature, diff)
    -- pick the nearest player within 8 yards, wave once every ~12s
    local player = creature:GetNearestPlayer(8)
    if player then
        creature:PerformEmote(EMOTE_ONESHOT_WAVE)   -- one-shot, returns to idle
    end
end
-- 14 = CREATURE_EVENT_ON_AIUPDATE ; fire every 12000ms
RegisterCreatureEvent(GREETER_ENTRY, 14, function(event, creature, diff)
    -- throttle: only act roughly every 12s
    if not creature.__nextWave or creature.__nextWave <= 0 then
        OnGreeterUpdate(event, creature, diff)
        creature.__nextWave = 12000
    else
        creature.__nextWave = creature.__nextWave - diff
    end
end)

-- ---------------------------------------------------------------------------
-- 2) Hold a STATE emote (looping pose) - e.g. an NPC that kneels in prayer.
--    SetEmoteState keeps the pose until you clear it (state 0 = stand).
-- ---------------------------------------------------------------------------
local PRAYING_ENTRY = 190002
local EMOTE_STATE_KNEEL = 68      -- looping kneel pose
RegisterCreatureEvent(PRAYING_ENTRY, 5, function(event, creature)  -- 5 = ON_SPAWN
    creature:SetEmoteState(EMOTE_STATE_KNEEL)
end)

-- ---------------------------------------------------------------------------
-- 3) A player /emote-style trigger via a custom chat command.
--    Player types ".roar" -> their character roars (one-shot anim).
-- ---------------------------------------------------------------------------
local EMOTE_ONESHOT_ROAR = 11    -- (laugh on most races; swap for taste)
RegisterPlayerEvent(42, function(event, player, command)  -- 42 = ON_COMMAND
    if command == "roar" then
        player:Emote(EMOTE_ONESHOT_ROAR)   -- plays on the player's own model
        player:SendBroadcastMessage("You let out a mighty roar!")
        return false  -- swallow the command so the core doesn't error
    end
end)

-- ---------------------------------------------------------------------------
-- 4) Sheathe / draw weapons (a visual "ready" animation) for a boss intro.
--    SetSheath: 0 = unarmed, 1 = melee drawn, 2 = ranged drawn.
-- ---------------------------------------------------------------------------
local BOSS_ENTRY = 190003
RegisterCreatureEvent(BOSS_ENTRY, 4, function(event, creature, target)  -- 4 = ON_ENTER_COMBAT
    creature:SetSheath(1)                 -- draw melee weapon (model anim)
    creature:PerformEmote(EMOTE_ONESHOT_ROAR)
end)

print(">> [36-animations-fx] emote/animation demo loaded.")
