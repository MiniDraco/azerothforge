-- ==================================================================
--  EXAMPLE - Timed world event + login welcome
--  Engine: Eluna
--
--  APPLY:
--    1) drop in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) console / in-game GM:   .reload eluna
--    3) log a character in to see the welcome; wait for the timer to fire.
--
--  CreateLuaEvent(func, delay_ms, repeats)  -- repeats = 0 means forever.
--  GLOBAL timers like this run on the WORLD, not on any one object, so they
--  survive as long as the world is up (and reset on .reload eluna).
-- ==================================================================

-- ---- a repeating world announcement (every 60 minutes) ----
local function HourlyHype()
    SendWorldMessage("|cfff43438[Cheeky Bugger]|r The Dire Wolf stirs in the north...")
end
CreateLuaEvent(HourlyHype, 60 * 60 * 1000, 0)   -- ms; 0 = repeat forever

-- ---- a one-shot reminder 30 seconds after a reload (repeats = 1) ----
CreateLuaEvent(function()
    SendWorldMessage("|cff00ff00Server scripts reloaded. Have fun!|r")
end, 30 * 1000, 1)

-- ---- welcome each player on login ----
local function OnLogin(event, player)
    player:SendBroadcastMessage("Welcome back, " .. player:GetName()
        .. "! Type .cheeky for a surprise.")
    -- a gentle login buff is a classic friendly-server touch:
    -- player:CastSpell(player, 48162, true)   -- uncomment for a fort buff on login
end
RegisterPlayerEvent(3, OnLogin)   -- 3 = PLAYER_EVENT_ON_LOGIN
