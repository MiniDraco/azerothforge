-- ==================================================================
--  EXAMPLE - Eluna interactivity for GameObjects
--  Drop into your Eluna lua_scripts/ folder; reload with  .reload eluna
--
--  Demonstrates:
--    * RegisterGameObjectEvent(entry, 14, fn)  -- 14 = GAMEOBJECT_EVENT_ON_USE
--    * a clickable lever that opens a nearby door
--    * a portal GO that teleports the user (server-authoritative)
--    * GO state control: SetGoState(0)=active/open, 1=ready/closed
--
--  CORE NOTE: Eluna runs on both AzerothCore and TrinityCore. The
--  GameObject event ID 14 (ON_USE) and the GO methods used here are
--  the same on both. See lesson 05 for the full Eluna event model.
-- ==================================================================

local LEVER_ENTRY  = 900301
local DOOR_ENTRY   = 900302
local PORTAL_ENTRY = 900303

-- 1) Lever opens the closest door within 30 yards ---------------------------
local function OnLeverUsed(event, go, player)
    -- find the nearest door GO of DOOR_ENTRY around the lever
    local door = go:GetNearObject(30, 1, DOOR_ENTRY)   -- type 1 = GameObject
    if door then
        door:SetGoState(0)                              -- 0 = open/active
        player:SendBroadcastMessage("The ancient mechanism grinds to life...")
    else
        player:SendBroadcastMessage("Nothing happens. (No door nearby.)")
    end
end
RegisterGameObjectEvent(LEVER_ENTRY, 14, OnLeverUsed)   -- 14 = ON_USE

-- 2) Portal teleports the user - SERVER decides where (never trust client) --
--    See lesson 33 (Security): rewards/teleports must be validated server-side.
local DEST = { map = 1, x = 1629.36, y = -4373.39, z = 31.27, o = 6.18 }  -- Orgrimmar

local function OnPortalUsed(event, go, player)
    if player:IsInCombat() then
        player:SendBroadcastMessage("You cannot use the portal in combat.")
        return
    end
    player:Teleport(DEST.map, DEST.x, DEST.y, DEST.z, DEST.o)
end
RegisterGameObjectEvent(PORTAL_ENTRY, 14, OnPortalUsed)

-- ==================================================================
-- APPLY:  save under  lua_scripts/  then  .reload eluna
-- VERIFY: click the lever -> door opens; click the portal -> you teleport.
-- ==================================================================
