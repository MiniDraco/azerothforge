--[[
============================================================================
  34-performance-monitor.lua  --  Eluna server-health logger (3.3.5a)

  WHAT IT DOES:
    Every minute it prints a one-line health snapshot to the worldserver
    console: online players, and (optionally) a reminder to check .server info.
    It ALSO demonstrates the RIGHT way to write performant Eluna:
      - one cheap timer, never per-tick work
      - cached lookups
      - cleans itself up (no runaway events)

  WHERE IT GOES:
    AzerothCore:  modules/mod-eluna/lua_scripts/   (or your configured Eluna dir)
    TrinityCore (Eluna build): lua_scripts/
    Restart worldserver, or reload with:  reload eluna   (in-game / console)

  PERFORMANCE LESSON BAKED IN:
    The world loop is single-threaded. Anything you do in a HIGH-FREQUENCY
    hook (PLAYER_EVENT_ON_UPDATE / per-tick) runs inside that loop and steals
    tick time from EVERYONE. The pattern below uses ONE 60-second timer instead.
============================================================================
]]

-- Tunable: how often to log, in milliseconds. 60000 = once a minute.
local INTERVAL_MS = 60000

-- Cache anything you'd otherwise recompute. (Example placeholder.)
local startTime = os.time()

-- The health tick. Keep this CHEAP. No DB queries here unless throttled.
local function HealthTick()
    -- GetPlayerCount-style: count online players cheaply.
    local players = GetPlayersInWorld()      -- returns a table of online players
    local count = 0
    if players then
        for _ in pairs(players) do count = count + 1 end
    end

    local uptimeMin = math.floor((os.time() - startTime) / 60)

    -- Print to the worldserver console/log. Pair this with `.server info`
    -- in-game to read the average tick DIFF (the number that means "lag").
    print(string.format(
        "[perf-monitor] online=%d  script-uptime=%dm  (run `.server info` for tick diff)",
        count, uptimeMin))
end

-- ---------------------------------------------------------------------------
-- GOOD: register ONE repeating timed event. (0 = repeat forever)
-- BAD (do NOT do this): register work on PLAYER_EVENT_ON_UPDATE for every
-- player every tick -- that multiplies by population and pins a core.
-- ---------------------------------------------------------------------------
CreateLuaEvent(HealthTick, INTERVAL_MS, 0)

print("[perf-monitor] loaded; logging server health every " ..
      (INTERVAL_MS / 1000) .. "s")

--[[
  HOW TO USE THE NUMBERS:
    - online count climbing + tick diff climbing  -> CPU bound (lower
      Visibility.Distance.Continents, raise MapUpdate.Threads, check mmaps).
    - tick diff spikes only at save intervals      -> DB bound (size up the
      InnoDB buffer pool, raise PlayerSaveInterval, index custom tables).
    - one map's "Update time diff" warning in the  -> bad mmaps or a script
      console but others are fine                     storm on that map.
]]
