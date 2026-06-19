-- ==================================================================
--  EXAMPLE - Events & Triggers via Eluna (Lua)
--  Engine: Eluna (AzerothCore mod-eluna / TrinityCore Eluna)
--
--  COVERS
--    1) Reacting to an AREA TRIGGER (walk-in) without any SmartAI.
--    2) Reacting to a GAME EVENT starting / stopping (boost rates, announce).
--    3) Querying whether a game_event is active right now.
--    4) A purely Lua "timed event" (no DB row) for quick recurring content.
--
--  APPLY
--    - drop in  lua_scripts/  (ModKit: 20-source/lua/ -> build.ps1)
--    - in-game / console:  .reload eluna
-- ==================================================================

-- ------------------------------------------------------------------
-- 1) AREA TRIGGER hook
--    RegisterPlayerEvent(PLAYER_EVENT_ON_UPDATE_AREA = 27) gives zone
--    changes; for the precise AreaTrigger.dbc volumes use the trigger
--    event below. Eluna event id 53 = PLAYER_EVENT_ON_AREATRIGGER on
--    most builds (verify in your Eluna's PlayerEvents enum).
--    The handler receives the AreaTrigger id the player crossed.
-- ------------------------------------------------------------------
local THRESHOLD_TRIGGER = 6200   -- the AreaTrigger.dbc id we care about

local function OnAreaTrigger(event, player, triggerId)
    if triggerId == THRESHOLD_TRIGGER then
        -- ALWAYS re-check server-side conditions before granting anything
        -- (the client reported the trigger; trust nothing else it says).
        if player:IsAlive() and player:GetLevel() >= 10 then
            player:SendBroadcastMessage("|cffffb454You feel the Cheeky wind...|r")
            player:CastSpell(player, 48162, true)   -- Fortitude buff
            -- give explore credit for a quest objective:
            -- player:KillGOCredit(190099)  -- or AreaExplored via quest
        else
            player:SendBroadcastMessage("You are not ready to pass.")
        end
    end
end
-- 53 = PLAYER_EVENT_ON_AREATRIGGER (confirm against your core's enum)
RegisterPlayerEvent(53, OnAreaTrigger)

-- ------------------------------------------------------------------
-- 2) GAME EVENT start / stop hooks
--    These fire when game_event windows open/close (scheduled OR via
--    .event start/stop). Use them to apply rates, announce, spawn extra.
--    GameEvents enum (verify in your Eluna):
--      1 = GAME_EVENT_ON_START
--      2 = GAME_EVENT_ON_STOP
-- ------------------------------------------------------------------
local DOUBLE_XP_EVENT = 91   -- matches game_event row in 27-...-game-event.sql

local function OnGameEventStart(event, eventId)
    if eventId == DOUBLE_XP_EVENT then
        SendWorldMessage("|cff00ff00[Cheeky]|r Double XP Weekend is LIVE!")
        -- NOTE: Eluna cannot change global XP rate directly; the common
        -- pattern is to grant a bonus-XP aura on login while the event is
        -- active (see OnLogin below), or flip a config via SOAP/restart.
    end
end
RegisterServerEvent(17, OnGameEventStart)   -- 17 = world event start on many builds; see note

local function OnGameEventStop(event, eventId)
    if eventId == DOUBLE_XP_EVENT then
        SendWorldMessage("|cffff7a7e[Cheeky]|r Double XP Weekend has ended.")
    end
end
RegisterServerEvent(18, OnGameEventStop)

-- ------------------------------------------------------------------
-- 3) Is a game_event active RIGHT NOW?  (query helper)
--    Eluna has no direct "IsEventActive" on every build, so query the DB.
--    game_event_status / runtime is core-specific; the portable way is to
--    track active ids yourself from the start/stop hooks above:
-- ------------------------------------------------------------------
local activeEvents = {}
RegisterServerEvent(17, function(e, id) activeEvents[id] = true  end)
RegisterServerEvent(18, function(e, id) activeEvents[id] = nil   end)

local function IsEventActive(id) return activeEvents[id] == true end

-- give a bonus-XP aura on login while Double XP is active:
local function OnLogin(event, player)
    if IsEventActive(DOUBLE_XP_EVENT) then
        player:SendBroadcastMessage("|cff00ff00Double XP is active - go grind!|r")
        -- player:AddAura(<your custom xp-bonus aura id>, player)
    end
end
RegisterPlayerEvent(3, OnLogin)   -- 3 = PLAYER_EVENT_ON_LOGIN

-- ------------------------------------------------------------------
-- 4) Pure-Lua recurring "event" (no DB row) - great for prototyping.
--    CreateLuaEvent(func, delay_ms, repeats)  repeats=0 -> forever.
-- ------------------------------------------------------------------
CreateLuaEvent(function()
    SendWorldMessage("|cfff43438[Cheeky]|r The bonfire flares to life across the realm!")
end, 30 * 60 * 1000, 0)   -- every 30 minutes, forever
