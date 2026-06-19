-- ==================================================================
--  EXAMPLE - Trigger a true DBC camera cutscene (Approach B)
--  Engine: Eluna (AzerothCore / TrinityCore)
--
--  DBC camera cutscenes are the swooping "official" camera flights (zone
--  intros, Wrathgate-style). The camera path is baked into a camera .m2 and
--  wired up by two client DBCs (CinematicSequences.dbc -> CinematicCamera.dbc).
--  The SERVER does almost nothing - it just tells the client "play sequence N".
--  The sequence id MUST already exist inside the player's client MPQ.
--
--  This script shows three common triggers and the combo pattern where a DBC
--  camera flight sets the scene, then an Eluna "director" scene (Approach A)
--  plays the action once the camera returns.
--
--  APPLY:
--    1) ship your CinematicSequences.dbc + CinematicCamera.dbc + camera .m2
--       inside the CLIENT  patch-MOD.MPQ  (lesson 18). Note your seq id.
--    2) drop this file in  lua_scripts/   (ModKit: 20-source/lua/).
--    3) console / in-game GM:   .reload eluna
--
--  KEY IDEA: player:SendCinematicStart(seqId) is the ONLY server call needed.
--    Everything visual lives client-side. If nothing plays, the seq id does
--    not exist in THAT player's MPQ - it is a client data problem, not Lua.
-- ==================================================================

local MY_SEQUENCE = 9001     -- the CinematicSequences.dbc row id you authored
local INTRO_QUEST = 800020   -- quest whose acceptance plays the intro flight
local INTRO_AREA  = 4922     -- area id whose first-entry plays the flight

-- ---- Trigger 1: on accepting a quest -----------------------------------
RegisterPlayerEvent(31, function(event, player, quest)   -- 31 = ON_QUEST_ACCEPT
    if quest == INTRO_QUEST then
        player:SendCinematicStart(MY_SEQUENCE)
    end
end)

-- ---- Trigger 2: a GM/test chat command  .playcine -----------------------
RegisterPlayerEvent(42, function(event, player, msg, _, lang)  -- 42 = ON_CHAT
    if msg == ".playcine" then
        player:SendCinematicStart(MY_SEQUENCE)
        return false   -- swallow the command so it is not sent as chat
    end
end)

-- ---- Trigger 3: first time a player enters a zone/area ------------------
--    UPDATE_ZONE fires on area change; gate with a flag so it plays once.
RegisterPlayerEvent(27, function(event, player, newZone, newArea)  -- 27 = ON_UPDATE_ZONE
    if newArea == INTRO_AREA and not player:GetData("saw_intro") then
        player:SetData("saw_intro", true)
        player:SendCinematicStart(MY_SEQUENCE)
    end
end)

-- ---- Combo: DBC flight THEN an Eluna director scene ---------------------
--    Play the baked camera flight, then after its run-time hand off to a
--    scripted scene. There is no "cinematic finished" event in 3.3.5 Eluna,
--    so we wait the flight's known duration with a timer, then continue.
local FLIGHT_MS = 12000   -- measured length of your camera flight, in ms

local function PlayIntroThenScene(player)
    player:SendCinematicStart(MY_SEQUENCE)         -- B: the camera flight
    player:RegisterEvent(function()
        -- A: now run a director beat (see 14-cutscenes-director-finale.lua)
        player:SetCinematicMode(true)
        player:SetRooted(true)
        player:SendBroadcastMessage("|cffffd700...and so it begins.|r")
        player:RegisterEvent(function()
            player:SetRooted(false)
            player:SetCinematicMode(false)
        end, 4000, 1)
    end, FLIGHT_MS, 1)
end

-- call PlayIntroThenScene(player) from any trigger above to chain them.
