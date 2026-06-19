--[[ =====================================================================
  19-debugging-eluna-logger.lua
  A tiny, reusable debug-logging helper for Eluna scripts (3.3.5a,
  AzerothCore or TrinityCore). Drop it in your lua_scripts/ folder.

  WHY: silent Lua = the hardest thing to debug. A registered event that
  never fires looks identical to a script that crashed on load. This
  gives you (1) a load banner so you KNOW the file loaded, (2) a DBG()
  print that you can leave in and switch off with one flag, and (3) a
  safe-call wrapper so one error doesn't kill the rest of your script.

  HOW TO APPLY:
    1. Save to your server's lua_scripts/ (Eluna) folder.
    2. Watch the worldserver console on startup for the load banner.
    3. Use DBG(...) anywhere; flip DEBUG=false to silence in production.
    4. Wrap event bodies in SAFE(function() ... end) so an error prints
       a clean message + traceback instead of vanishing.
===================================================================== ]]

local DEBUG = true                 -- flip to false for production
local TAG   = "[MyMod]"            -- prefix so you can grep the console

-- (1) LOAD BANNER -- proves the file was parsed & loaded
print(("%s loaded OK (Eluna %s)"):format(TAG, GetLuaEngine and GetLuaEngine() or "?"))

-- (2) DBG -- prints only when DEBUG is on; goes to the worldserver console
function DBG(...)
    if not DEBUG then return end
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    print(TAG, table.concat(parts, "  "))
end

-- (3) SAFE -- run a function, but if it errors, print the message + traceback
-- instead of letting Eluna swallow it silently.
function SAFE(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        print(("%s ERROR: %s"):format(TAG, tostring(err)))
        if debug and debug.traceback then print(debug.traceback()) end
    end
    return ok
end

-- ---------------------------------------------------------------------
-- DEMO: a creature script that announces every event it receives, so you
-- can SEE which hooks fire (or don't). Replace 70000 with your entry.
-- ---------------------------------------------------------------------
local NPC_ENTRY = 70000

local function OnSpawn(event, creature)
    DBG("OnSpawn fired for", creature:GetName(), "GUID", creature:GetGUIDLow())
end

local function OnEnterCombat(event, creature, target)
    SAFE(function()
        DBG("OnEnterCombat: target =", target:GetName(),
            "| my HP =", creature:GetHealthPct() .. "%")
        -- ... your real combat logic here, also wrapped by SAFE ...
    end)
end

-- If these never print, the registration itself is wrong (bad entry,
-- wrong event id, file not in lua_scripts/) — not your logic.
RegisterCreatureEvent(NPC_ENTRY, 5, OnSpawn)        -- 5 = on spawn
RegisterCreatureEvent(NPC_ENTRY, 1, OnEnterCombat)  -- 1 = on enter combat

DBG("registered events for entry", NPC_ENTRY,
    "-- if you don't see this line, the file didn't reach the end (syntax error above)")
