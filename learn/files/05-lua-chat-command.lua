-- ==================================================================
--  EXAMPLE - Custom chat command  (PLAYER_EVENT_ON_COMMAND = 42)
--  Engine: Eluna
--
--  APPLY:
--    1) drop in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) console / in-game GM:   .reload eluna
--    3) in game type:   .cheeky        (commands come in WITHOUT the dot)
--
--  Return value matters:
--    return false  -> you HANDLED it; the core won't print "unknown command".
--    return true / nil -> the core continues processing the command.
-- ==================================================================

local function OnCommand(event, player, command)
    -- 'command' is the text the player typed after the dot, e.g. "cheeky"
    if command == "cheeky" then
        player:SendBroadcastMessage("|cffff8800Cheeky Bugger says hi!|r")
        return false   -- swallow it
    end

    if command == "stuck" then
        -- a handy unstuck command, gated server-side
        if player:IsInCombat() then
            player:SendBroadcastMessage("|cffff0000Not while in combat.|r")
        else
            player:CastSpell(player, 8690, true)   -- Hearthstone effect (example)
        end
        return false
    end

    -- not ours: let the core handle it
end

RegisterPlayerEvent(42, OnCommand)   -- 42 = PLAYER_EVENT_ON_COMMAND
