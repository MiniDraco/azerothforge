--[[ =========================================================================
  15-world-editing-verify.lua   (Eluna — AzerothCore or TrinityCore)

  WHAT THIS DOES
    A self-test you run AFTER editing terrain and re-extracting collision.
    It adds a chat command  .worldcheck  that, for the player who types it:
      1. Prints the player's exact Map / Zone / Area / X,Y,Z — so you can read
         off real coordinates to put into game_tele / spawns.
      2. Reads the terrain/object height under the player's feet (the collision
         the SERVER actually has, from vmaps/maps) and compares it to the
         player's Z. A big gap means the server has NO ground there = you forgot
         to re-extract vmaps and the player will fall through.
      3. Summons a temporary dummy NPC that tries to path to the player, proving
         mmaps work. If it can't move, your mmaps are missing for this map.

  HOW TO APPLY
    Drop this file in your server's Eluna script folder:
      AzerothCore (mod-eluna):  modules/mod-eluna/lua_scripts/
      TrinityCore:              lua_scripts/
    Then in game:  .reload eluna   (or restart),  stand on your new terrain,
    and type in chat:  .worldcheck
========================================================================= ]]--

local DUMMY_ENTRY = 6   -- a harmless existing creature to use as a path tester

local function WorldCheck(event, player, msg, _type, lang)
    if msg ~= ".worldcheck" then return end  -- let other commands pass through

    local map  = player:GetMapId()
    local zone = player:GetZoneId()
    local area = player:GetAreaId()
    local x, y, z, o = player:GetX(), player:GetY(), player:GetZ(), player:GetO()

    player:SendBroadcastMessage(string.format(
        "|cff33ff99[WorldCheck]|r Map=%d Zone=%d Area=%d", map, zone, area))
    player:SendBroadcastMessage(string.format(
        "|cff33ff99[WorldCheck]|r XYZO = %.3f, %.3f, %.3f, %.3f", x, y, z, o))

    -- Ground height the SERVER knows about, just below the player.
    local groundMap = player:GetMap()
    local groundZ = nil
    if groundMap and groundMap.GetHeight then
        groundZ = groundMap:GetHeight(x, y, z + 5)  -- search from slightly above
    end
    if groundZ and groundZ > -100000 then
        local gap = z - groundZ
        if gap > 5.0 then
            player:SendBroadcastMessage(
                "|cffff4444[WorldCheck] WARNING:|r ground is " .. string.format("%.1f", gap) ..
                " yds below you. Server may be missing vmaps/maps here — re-extract collision.")
        else
            player:SendBroadcastMessage(
                "|cff33ff99[WorldCheck]|r Ground found at Z=" .. string.format("%.2f", groundZ) ..
                " (gap " .. string.format("%.1f", gap) .. " yds) — collision OK.")
        end
    else
        player:SendBroadcastMessage(
            "|cffff4444[WorldCheck] WARNING:|r no server ground under you at all. " ..
            "vmaps/maps were NOT generated for map " .. map .. ".")
    end

    -- Pathing test: spawn a dummy that should walk to you.
    local dummy = player:SpawnCreature(DUMMY_ENTRY, x + 6, y + 6, z, o, 8, 20000) -- TEMPSUMMON, 20s
    if dummy then
        dummy:MoveTo(1, x, y, z, true)  -- ordered move to the player
        player:SendBroadcastMessage(
            "|cff33ff99[WorldCheck]|r Dummy spawned — watch it. If it reaches you, mmaps are good. " ..
            "If it stands still, mmaps are missing for this map.")
    else
        player:SendBroadcastMessage(
            "|cffff4444[WorldCheck]|r Could not spawn dummy (entry " .. DUMMY_ENTRY .. ").")
    end

    return false  -- swallow the command so it doesn't show "unknown command"
end

RegisterPlayerEvent(42, WorldCheck)  -- 42 = PLAYER_EVENT_ON_COMMAND
print(">> 15-world-editing-verify.lua loaded — type .worldcheck in game.")
