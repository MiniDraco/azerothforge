--[[ ==================================================================
  Eluna OnLogin script — per-race first-login bonus for a re-themed race.

  Scenario: race 1 (the re-themed "Sunforged" Human slot) should, the very
  first time a character of that race logs in, get:
     - bumped to level 5 (without changing the global StartPlayerLevel)
     - a one-time bag of starter gold
     - a welcome whisper
  We tag the character so it only fires ONCE (we use a hidden flag spell /
  or a saved char-data key) — here we use the simplest portable trick:
  fire only when the player is at exactly level 1 and has 0 played time.

  WHERE IT GOES (AzerothCore): lua_scripts/  (with the Eluna module built in)
  WHERE IT GOES (TrinityCore): lua_scripts/  (Eluna/TrinityCore fork)
  RELOAD: `reload eluna` (Lua IS hot-reloadable — unlike the SQL tables).
  See Lesson 05 (Eluna) for the engine setup.
================================================================== --]]

local SUNFORGED_RACE   = 1      -- the race id you re-themed
local TARGET_LEVEL     = 5
local WELCOME_GOLD     = 5000   -- copper (5000 = 50 silver)

local function OnLogin(event, player)
    if player:GetRace() ~= SUNFORGED_RACE then
        return
    end

    -- Fire only for a brand-new character (level 1, never played).
    -- GetTotalPlayedTime returns seconds; a freshly created char is ~0-2s.
    if player:GetLevel() == 1 and player:GetTotalPlayedTime() < 5 then
        player:SetLevel(TARGET_LEVEL)
        player:ModifyMoney(WELCOME_GOLD)
        player:SendBroadcastMessage("|cffffcc00The Sun blesses you, Sunforged.|r")
        -- Optional: grant a title, teleport to a hidden start, etc.
        -- player:SetKnownTitle(176)         -- a custom title id (Lesson 23)
        -- player:Teleport(0, -8949.95, -132.493, 83.5312, 0.0)
    end
end

RegisterPlayerEvent(3, OnLogin)   -- event 3 = PLAYER_EVENT_ON_LOGIN
